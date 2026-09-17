import { LoginWithHuaweiIDButton, loginComponentManager } from '@kit.AccountKit';
import { CommonTitle } from '../components/CommonTitle';
import { RestoredCloudAccounts } from '../components/RestoredCloudAccounts';
import { CloudAccountProfile, CloudAccountProfiles } from '../model/cloudsync/CloudAccountProfile';
import { CloudThemeToken } from '../model/CloudTheme';
import Constant from '../model/Constant';
import { DEBUG } from 'BuildProfile';
import { common, ApplicationStateChangeCallback } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CloudProfileStore } from '../model/cloudsync/CloudProfileStore';
import { CloudSyncScheduler } from '../utils/cloudsync/CloudSyncScheduler';
import { CloudSyncUnlock } from '../utils/cloudsync/CloudSyncUnlock';
import { CloudSyncPurchase, CloudProductInfo } from '../utils/cloudsync/CloudSyncPurchase';
import { LocalAccountGateway } from '../utils/cloudsync/LocalAccountGateway';
import { CloudSyncStage, CloudSyncStagePolicy, HuaweiIdentityState }
  from '../model/cloudsync/CloudSyncStage';
import { CloudSyncPublisher, CloudPublishTrace } from '../utils/cloudsync/CloudSyncPublisher';
import { CloudSyncSchedulePolicy } from '../model/cloudsync/CloudSyncSchedulePolicy';
import { CloudPreference } from '../model/cloudsync/CloudPreferencePolicy';
import { LocalPreferenceGateway } from '../utils/cloudsync/LocalPreferenceGateway';
import { CloudSyncCoordinator, CloudMergedState, CloudDeviceSummary }
  from '../model/cloudsync/CloudSyncCoordinator';
import { CloudDeviceFileStore } from '../utils/cloudsync/CloudDeviceFileStore';
import { CloudDeviceTag } from '../utils/cloudsync/CloudDeviceTag';
import { HuaweiCloudIdentity } from '../utils/cloudsync/HuaweiCloudIdentity';
import { CloudFileSyncService, CloudSyncStatus } from '../utils/cloudsync/CloudFileSyncService';
import { CloudSyncStatusText, CloudSyncDisplay, CloudSyncTone, CloudSyncAdvice }
  from '../model/cloudsync/CloudSyncStatusText';
import { showCloudConfirmDialog } from '../utils/CloudDialogUtil';
import appLogger from '../utils/AppLogger';

@Component
export struct CloudSyncPage {
  @StorageProp(Constant.NAV_BOTTOM_RECT_HEIGHT) bottomRectHeight: number = 0;
  // 只接受当前已验证华为身份的恢复结果，绝不从偏好里读任意 owner，也不塞演示账号
  @State private restoredProfiles: CloudAccountProfile[] = [];
  @State private probeBusy: boolean = false;
  @State private probeMessage: string = '';
  private profileStore: CloudProfileStore = new CloudProfileStore();
  private storeReady: boolean = false;
  @State private syncDisplay: CloudSyncDisplay = { text: '尚未同步', tone: CloudSyncTone.IDLE };
  private syncService: CloudFileSyncService = new CloudFileSyncService();
  /** 云端解出来但尚未应用的配置：覆盖本机设置必须用户点头，不静默生效 */
  @State private pendingPreferences: CloudPreference[] = [];
  /** 上次合并读到的设备数，用来说明"从几台设备拿到了数据" */
  @State private mergedDeviceCount: number = 0;
  private coordinator: CloudSyncCoordinator = new CloudSyncCoordinator();
  /**
   * 设备列表单独一个协调器。协调器用自增代次作废过期请求，
   * 和 listRestored 共用一个实例时，两者在 aboutToAppear 里并发跑，
   * 后启动的会把先启动的判成过期——表现为设备列表永远读不出来。
   */
  private deviceCoordinator: CloudSyncCoordinator = new CloudSyncCoordinator();
  /** IAP 的“用户取消支付”，不是故障，不弹错误 */
  private static readonly PURCHASE_CANCELLED: number = 1001500004;
  @State private autoSyncEnabled: boolean = false;
  /** 页面展示哪一段。初值 CHECKING，别让引导登录闪一帧 */
  @State private stage: CloudSyncStage = CloudSyncStage.CHECKING;
  @State private debugUnlocked: boolean = false;
  @State private hasPendingChanges: boolean = false;
  /** 商品是否已可购买。IAP 未接入时为 false，解锁卡显示“暂未开放” */
  @State private purchasable: boolean = false;
  /** AGC 里配置的商品名与本地化价格。查不到就不显示价格，也不给购买按钮 */
  @State private product: CloudProductInfo | undefined = undefined;
  @State private purchaseBusy: boolean = false;
  /** 需要用户动手才能恢复的问题。等网络、电量低这类会自愈的不进这里 */
  @State private advice: CloudSyncAdvice | undefined = undefined;
  /** 已经在本机登录过的账号键，用来把恢复列表里那几条标成“已登录” */
  @State private signedInKeys: string[] = [];
  /** 云目录里读到的每台设备，含本机；用来回答“我的东西到底在哪几台上” */
  @State private devices: CloudDeviceSummary[] = [];
  private identityState: HuaweiIdentityState = HuaweiIdentityState.UNKNOWN;
  /** 华为账号标识受品牌规范约束，登录只能由官方组件发起，按钮文案不可自定义 */
  private huaweiSignInController: loginComponentManager.LoginWithHuaweiIDButtonController =
    new loginComponentManager.LoginWithHuaweiIDButtonController()
      .onClickLoginWithHuaweiIDButton((error: BusinessError, _c: loginComponentManager.HuaweiIDCredential) => {
        if (error) {
          appLogger.error('CloudSync', `huawei sign-in failed: ${error.code}`);
          return;
        }
        this.resolveStage();
      });
  private pageGeneration: number = 0;
  private appContext?: common.ApplicationContext;
  private lifecycle: ApplicationStateChangeCallback = {
    onApplicationForeground: () => {},
    onApplicationBackground: () => {
      // 攒着的变更由 MainAbility.onBackground 统一推出去，这里只作废页面上的过期结论
      this.cancelProbe();
    }
  };

  aboutToAppear(): void {
    // 这里不再按 DEBUG 分叉：下面每一项正式界面都要用——
    // 状态胶囊、自动同步开关、待发布标记，以及 publishSnapshot 依赖的 appContext。
    // 早先整段跳过只是因为正式构建到不了 READY 段，IAP 一接上就会暴露。
    // 调试专用的探针入口各自在方法里和 build() 里已经门控过了。
    this.resolveStage();
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.appContext = context?.getApplicationContext();
    try {
      this.appContext?.on('applicationStateChange', this.lifecycle);
    } catch (_) {
      this.appContext = undefined;
    }
    this.loadRestoredProfiles();
    this.loadDevices();
    this.observeCloudSync();
    this.autoSyncEnabled = CloudSyncScheduler.isEnabled();
    this.debugUnlocked = CloudSyncUnlock.isUnlocked();
    this.purchasable = CloudSyncUnlock.isPurchaseAvailable();
    this.hasPendingChanges = CloudSyncScheduler.hasPending();
    this.refreshSignedInKeys();
  }

  /**
   * 查本机华为账号状态并决定展示哪一段。
   * 用 forceLogin=false 的静默请求：没登录会抛错，不会弹登录界面打断用户。
   */
  private async resolveStage(): Promise<void> {
    const generation = this.pageGeneration;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await new HuaweiCloudIdentity(context).signIn();
      this.identityState = HuaweiIdentityState.SIGNED_IN;
    } catch (error) {
      // 没登录华为账号是正常状态，不是故障，所以只记一行不打扰用户
      appLogger.info('CloudSync', `huawei id absent code=${(error as BusinessError).code ?? 'none'}`);
      this.identityState = HuaweiIdentityState.SIGNED_OUT;
    }
    if (generation !== this.pageGeneration) {
      return;
    }
    this.stage = CloudSyncStagePolicy.resolve(this.identityState, CloudSyncUnlock.isUnlocked());
    if (this.identityState !== HuaweiIdentityState.SIGNED_IN) {
      return;
    }
    // 和支付服务对一次账：换机后能自动拿回权益，退款后能被撤销
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    const entitled = await CloudSyncPurchase.reconcile(context);
    if (generation !== this.pageGeneration) {
      return;
    }
    this.stage = CloudSyncStagePolicy.resolve(this.identityState, entitled);
    // 只有确实停在"待解锁"这一段才去问商品信息，已买过的人不必白跑一次网络
    if (this.stage === CloudSyncStage.LOCKED) {
      this.loadProduct();
    }
  }

  /**
   * 读云目录里有哪些设备。只读不落库，失败一律静默——没登录华为账号、
   * 没装云空间时这里失败是常态，不该在页面上报错。
   */
  private async loadDevices(): Promise<void> {
    const generation = this.pageGeneration;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const merged = await this.deviceCoordinator.mergeAll(new HuaweiCloudIdentity(context),
        new CloudDeviceFileStore(context));
      if (generation === this.pageGeneration) {
        this.devices = merged.devices;
      }
    } catch (error) {
      appLogger.info('CloudSync', `device list skipped code=${(error as BusinessError).code ?? 'none'}`);
    }
  }

  /** 除本机以外的设备。本机的情况页面上另有胶囊和"立即同步"在说，不必重复列 */
  private otherDevices(): CloudDeviceSummary[] {
    const own = CloudDeviceTag.current();
    return this.devices.filter((device: CloudDeviceSummary) => device.deviceTag !== own);
  }

  /**
   * 查支付环境与商品信息。任一步失败都维持"暂未开放"——
   * 宁可不显示购买入口，也不给一个点了报错的按钮。
   */
  private async loadProduct(): Promise<void> {
    const generation = this.pageGeneration;
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (!await CloudSyncPurchase.isAvailable(context)) {
      return;
    }
    const info = await CloudSyncPurchase.loadProduct(context);
    if (info && generation === this.pageGeneration) {
      this.product = info;
      this.purchasable = true;
    }
  }

  /** 恢复列表里哪些账号本机已经登录过，登录过的就别再给一个"登录"按钮 */
  private refreshSignedInKeys(): void {
    const keys: string[] = [];
    for (const profile of LocalAccountGateway.collect()) {
      keys.push(CloudAccountProfiles.key(profile));
    }
    this.signedInKeys = keys;
  }

  /** 订阅真实同步状态。失败不提示：拿不到状态时胶囊保持"尚未同步"，不编造。 */
  private observeCloudSync(): void {
    try {
      this.syncService.observe((status: CloudSyncStatus) => {
        this.syncDisplay = CloudSyncStatusText.describe(status);
        this.advice = CloudSyncStatusText.advise(status);
      });
    } catch (error) {
      appLogger.info('CloudSync', `observe skipped code=${(error as BusinessError).code ?? 'none'}`);
    }
    this.syncService.refreshLastSyncTime().then((status: CloudSyncStatus) => {
      this.syncDisplay = CloudSyncStatusText.describe(status);
      this.advice = CloudSyncStatusText.advise(status);
    }).catch(() => {});
  }

  private async triggerCloudSync(): Promise<void> {
    if (!DEBUG || this.probeBusy) {
      return;
    }
    this.probeBusy = true;
    this.probeMessage = '正在触发端云同步…';
    try {
      const started = await this.syncService.start();
      // 官方写明 start() 仅支持有限并发，高频调用会导致整机异常，所以这里节流而不是硬发
      this.probeMessage = started ? '已触发同步，进度见上方状态。系统受网络、电量、温度管控，可能不会立即完成。' :
        '刚触发过同步，请稍后再试。';
      const status = await this.syncService.refreshLastSyncTime();
      this.syncDisplay = CloudSyncStatusText.describe(status);
    } catch (error) {
      this.probeMessage = this.describeFailure('CloudSync', error, 'sync_start', 'sync_start',
        undefined, '触发同步失败。');
    } finally {
      this.probeBusy = false;
    }
  }

  /** 查那份固定快照到底上云没有——写成功不等于已同步 */
  private async inspectSnapshotState(): Promise<void> {
    if (!DEBUG || this.probeBusy) {
      return;
    }
    this.probeBusy = true;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const path = await new CloudDeviceFileStore(context).ownFilePath(CloudDeviceTag.current());
      const state = CloudFileSyncService.fileState(path);
      appLogger.info('CloudSync', `snapshot file state=${state}`);
      this.probeMessage = `测试快照当前状态：${CloudSyncStatusText.describeFileState(state)}。`;
    } catch (error) {
      this.probeMessage = this.describeFailure('CloudSync', error, 'file_state', 'file_state',
        undefined, '查询快照上云状态失败，通常是云目录里还没有这个文件。');
    } finally {
      this.probeBusy = false;
    }
  }

  /** 进页面时把上次恢复的资料显示回来。失败一律静默：没登录华为账号时这里不该打扰用户。 */
  private async loadRestoredProfiles(): Promise<void> {
    const generation = this.pageGeneration;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await this.requireProfileStore(context);
      const profiles = await this.coordinator.listRestored(new HuaweiCloudIdentity(context), this.profileStore);
      if (generation === this.pageGeneration) {
        this.restoredProfiles = profiles;
      }
    } catch (error) {
      appLogger.info('CloudRestore', `silent load skipped code=${(error as BusinessError).code ?? 'none'}`);
    }
  }

  private async requireProfileStore(context: common.UIAbilityContext): Promise<void> {
    if (this.storeReady) {
      return;
    }
    await this.profileStore.init(context);
    this.storeReady = true;
  }

  aboutToDisappear(): void {
    this.cancelProbe();
    this.syncService.unobserve();
    try {
      this.appContext?.off('applicationStateChange', this.lifecycle);
    } catch (_) {}
    this.appContext = undefined;
  }

  private cancelProbe(): void {
    this.pageGeneration++;
    this.coordinator.invalidate();
    this.deviceCoordinator.invalidate();
    this.probeBusy = false;
    this.probeMessage = '';
  }

  private async verifyCloudRead(): Promise<void> {
    if (!DEBUG || this.probeBusy) {
      return;
    }
    if (!this.appContext) {
      this.probeMessage = '无法监听账号验证期间的应用状态，请重新进入页面。';
      return;
    }
    const generation = ++this.pageGeneration;
    this.probeBusy = true;
    this.probeMessage = '正在验证当前系统账号并读取应用云目录…';
    let stage: string = 'context';
    let store: CloudDeviceFileStore | undefined = undefined;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      store = new CloudDeviceFileStore(context);
      // 不传 sink：只读合并，不落库也不上传
      const merged = await this.coordinator.mergeAll(new HuaweiCloudIdentity(context), store,
        (nextStage: string) => {
          stage = nextStage;
          appLogger.info('CloudReadProbe', `stage=${stage}`);
        });
      if (generation === this.pageGeneration) {
        this.probeMessage = `已从 ${merged.deviceCount} 台设备读到 ${merged.profiles.length} 个账号资料，` +
          `未导入本机账号，也未上传任何数据。`;
      }
    } catch (error) {
      if (generation === this.pageGeneration) {
        const code = (error as BusinessError).code;
        const location = stage === 'cloud_file_read' ? `${stage}/${store?.diagnosticStage}` : stage;
        // Only fixed stage names and numeric codes: never log identity, tokens or snapshot contents.
        const safeCode = typeof code === 'number' ? `${code}` : 'none';
        appLogger.error('CloudReadProbe', `failed stage=${location} code=${safeCode}`);
        this.probeMessage = code === 1001502001 ? '请先在系统设置中登录华为账号。' :
          code === 1001502002 ? '应用尚未获得华为账号服务权限，请完成开发者平台配置。' :
          '只读验证未完成。请检查账号服务配置、系统云同步开关以及云端测试资料是否可读取。';
        if (stage === 'cloud_file_read' && code === 13900002) {
          this.probeMessage = store?.diagnosticStage === 'file_open' ?
            '华为账号验证通过，应用云目录可访问，但未找到任何设备文件。点“生成测试快照”写一份，再回来验证读取。' :
            '华为账号验证通过，但应用云目录不存在。请检查系统云同步开关及应用云空间服务配置。';
        }
        this.probeMessage += `\n诊断阶段：${location}，错误码：${safeCode}`;
      }
    } finally {
      if (generation === this.pageGeneration) {
        this.probeBusy = false;
      }
    }
  }

  private confirmWriteSnapshot(): void {
    if (!DEBUG || this.probeBusy) {
      return;
    }
    showCloudConfirmDialog(this.getUIContext(), {
      title: '生成测试快照',
      message: '将在你的华为云空间里写入一个合成的测试文件（example.com 假资料，不含真实站点或凭据）。' +
        '同名文件会被覆盖。确认继续？',
      confirmText: '写入',
      onConfirm: () => { this.writeDiagnosticSnapshot(); }
    });
  }

  private async startPurchase(): Promise<void> {
    if (this.purchaseBusy) {
      return;
    }
    this.purchaseBusy = true;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      if (await CloudSyncPurchase.purchase(context)) {
        this.onEntitled();
      } else {
        this.advice = {
          title: '购买未完成',
          detail: '支付服务没有返回可用的购买凭据。如果已经扣款，可稍后点「恢复购买」重试。'
        };
      }
    } catch (error) {
      // 用户主动取消不算故障，不该弹一条错误吓人
      const code = (error as BusinessError).code;
      appLogger.info('CloudPurchase', `purchase ended code=${code ?? 'none'}`);
      if (code !== undefined && code !== CloudSyncPage.PURCHASE_CANCELLED) {
        this.advice = {
          title: '购买未完成',
          detail: `支付没有完成（错误码 ${code}）。已扣款的话可点「恢复购买」找回。`
        };
      }
    } finally {
      this.purchaseBusy = false;
    }
  }

  /**
   * 恢复购买。非消耗型商品的权益挂在华为账号上，换机、重装后走这里，
   * 不是让用户再买一遍。
   */
  private async restorePurchase(): Promise<void> {
    if (this.purchaseBusy) {
      return;
    }
    this.purchaseBusy = true;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      if (await CloudSyncPurchase.restore(context)) {
        this.onEntitled();
      } else {
        this.advice = {
          title: '没有找到购买记录',
          detail: '当前华为账号名下没有这个商品的有效订单。请确认登录的是当初购买时用的账号。'
        };
      }
    } catch (error) {
      appLogger.error('CloudPurchase', `restore failed code=${(error as BusinessError).code ?? 'none'}`);
      this.advice = {
        title: '恢复购买失败',
        detail: '没能查到订单，稍后再试。'
      };
    } finally {
      this.purchaseBusy = false;
    }
  }

  /** 拿到权益后立刻切到日常态，别让用户买完还停在购买页 */
  private onEntitled(): void {
    this.advice = undefined;
    this.debugUnlocked = CloudSyncUnlock.isUnlocked();
    this.stage = CloudSyncStagePolicy.resolve(this.identityState, CloudSyncUnlock.isUnlocked());
  }

  private confirmForgetDevice(device: CloudDeviceSummary): void {
    if (this.probeBusy) {
      return;
    }
    const label = device.deviceName ?? '这台设备';
    showCloudConfirmDialog(this.getUIContext(), {
      title: '移除设备记录',
      // 说清可逆性：那台设备还在用的话会自己回来，避免用户以为这是个破坏性操作
      message: `将删除“${label}”在云空间里的那份记录，它的账号不再参与合并。` +
        `如果那台设备还在用，它下次同步时会重新出现。本机数据不受影响。`,
      confirmText: '移除',
      onConfirm: () => { this.forgetDevice(device); }
    });
  }

  private async forgetDevice(device: CloudDeviceSummary): Promise<void> {
    if (this.probeBusy) {
      return;
    }
    this.probeBusy = true;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await this.deviceCoordinator.forget(new HuaweiCloudIdentity(context),
        new CloudDeviceFileStore(context), device.deviceTag);
      // 直接从本地列表摘掉，不等下一次读云目录，否则刚点完那一行还杵在那儿
      this.devices = this.devices.filter((item: CloudDeviceSummary) =>
        item.deviceTag !== device.deviceTag);
    } catch (error) {
      this.advice = {
        title: '移除设备记录失败',
        detail: '云目录可能暂时不可写，或这份记录的归属校验没通过。稍后再试。'
      };
      appLogger.error('CloudSync', `forget device failed code=${(error as BusinessError).code ?? 'none'}`);
    } finally {
      this.probeBusy = false;
    }
  }

  private confirmClearRestored(): void {
    // 正式界面的"清除恢复记录"也走这里，所以不按 DEBUG 门控
    if (this.probeBusy) {
      return;
    }
    showCloudConfirmDialog(this.getUIContext(), {
      title: '清空本机恢复资料',
      message: '只清除本机资料库里当前华为账号名下的恢复记录，不动云端快照，也不影响已登录的 Cloudreve 账号。确认清空？',
      confirmText: '清空',
      onConfirm: () => { this.clearRestoredProfiles(); }
    });
  }

  private async clearRestoredProfiles(): Promise<void> {
    if (!DEBUG || this.probeBusy) {
      return;
    }
    const generation = ++this.pageGeneration;
    this.probeBusy = true;
    this.probeMessage = '正在清空本机恢复资料…';
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await this.requireProfileStore(context);
      const removed = await this.coordinator.clearRestored(new HuaweiCloudIdentity(context), this.profileStore);
      if (generation === this.pageGeneration) {
        this.restoredProfiles = [];
        this.probeMessage = removed > 0 ? `已清空 ${removed} 条本机恢复资料，云端快照未受影响。` :
          '本机资料库里当前账号名下没有恢复记录。';
      }
    } catch (error) {
      if (generation === this.pageGeneration) {
        this.probeMessage = this.describeFailure('CloudRestore', error, 'profile_clear', 'profile_clear',
          undefined, '清空本机恢复资料未完成。');
      }
    } finally {
      if (generation === this.pageGeneration) {
        this.probeBusy = false;
      }
    }
  }

  private confirmRemoveSnapshot(): void {
    if (!DEBUG || this.probeBusy) {
      return;
    }
    showCloudConfirmDialog(this.getUIContext(), {
      title: '删除测试快照',
      message: '只删除应用自己写入的那一个测试文件，不会动云空间里的其他内容。确认删除？',
      confirmText: '删除',
      onConfirm: () => { this.removeDiagnosticSnapshot(); }
    });
  }

  private async writeDiagnosticSnapshot(): Promise<void> {
    await this.publishSnapshot(true);
  }

  /**
   * 手工制造一次"账号列表变了"，用来验证自动同步链路。
   * 没有 Cloudreve 账号的设备走不到 UserDatabase 的增删，这条路径就没法在真机上验。
   * 只记待发布标记，不碰账号库——本机数据一个字节都不动。
   */
  private simulateAccountChange(): void {
    if (!DEBUG || this.probeBusy) {
      return;
    }
    CloudSyncScheduler.markDirty('debug-simulated');
    this.probeMessage = CloudSyncScheduler.isEnabled()
      ? `已标记待发布，约 ${CloudSyncSchedulePolicy.DEBOUNCE_MS / 1000} 秒后自动发布一次。`
      : '已标记待发布。自动同步是关的，打开开关或退到后台前不会发出去。';
  }

  /**
   * 手动发布本机状态到自己那份云文件。真正的发布在 CloudSyncPublisher 里，
   * 这里只负责忙碌态、结果文案和过期结论的丢弃。
   *
   * diagnostic=true 仅供调试构建的"生成测试快照"：本机一条账号都没有时
   * 退回合成资料，好让未登录 Cloudreve 的设备也能联调。正式的"立即同步"
   * 必须传 false——没有账号就发空列表，不能把 example.com 假资料写进用户云空间。
   */
  private async publishSnapshot(diagnostic: boolean): Promise<void> {
    if (!this.appContext) {
      this.probeMessage = '无法监听账号验证期间的应用状态，请重新进入页面。';
      return;
    }
    const generation = ++this.pageGeneration;
    this.probeBusy = true;
    this.probeMessage = '正在验证当前系统账号并写入测试快照…';
    const trace: CloudPublishTrace = { stage: 'context' };
    try {
      // 手动入口允许在没有本机账号时发合成资料，好让联调在未登录设备上也走得通；
      // 自动发布没有这个退路，免得把假账号悄悄写进用户云空间
      const outcome = await CloudSyncPublisher.publish({
        allowDiagnosticProfiles: diagnostic, trace: trace });
      // 手动这一次已经把本机全量写上去了，顺手清掉待发布标记，免得退后台再发一遍
      CloudSyncScheduler.notePublished();
      if (diagnostic && generation === this.pageGeneration) {
        const source = outcome.usedDiagnosticProfiles ? '合成资料' : '本机账号';
        const tomb = outcome.tombstoneCount > 0 ? `，含 ${outcome.tombstoneCount} 条删除墓碑` : '';
        this.probeMessage = `已写入本机设备文件：${outcome.profileCount} 条账号记录（${source}）和 ` +
          `${outcome.preferenceCount} 项配置${tomb}。记得点“触发端云同步”，否则文件只落在本地沙箱。`;
      }
    } catch (error) {
      // 写不进云目录多半不是"等一会儿就好"，把成因和该做什么直接摆在页面上
      const written = CloudSyncStatusText.adviceForWriteFailure((error as BusinessError).code);
      if (written) {
        this.advice = written;
      }
      if (generation === this.pageGeneration) {
        this.probeMessage = this.describeFailure('CloudWriteProbe', error, trace.stage, 'cloud_file_write',
          trace.storeStage, '写入设备文件未完成。请检查账号服务配置与系统云同步开关。');
      }
    } finally {
      if (generation === this.pageGeneration) {
        this.probeBusy = false;
      }
    }
  }

  private async removeDiagnosticSnapshot(): Promise<void> {
    if (!this.appContext) {
      this.probeMessage = '无法监听账号验证期间的应用状态，请重新进入页面。';
      return;
    }
    const generation = ++this.pageGeneration;
    this.probeBusy = true;
    this.probeMessage = '正在验证当前系统账号并删除测试快照…';
    let stage: string = 'context';
    let store: CloudDeviceFileStore | undefined = undefined;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      store = new CloudDeviceFileStore(context);
      stage = 'cloud_file_delete';
      // 只删本机那一份，别的设备的文件不碰——那台设备可能只是还没开机
      const existed = await this.coordinator.withdraw(new HuaweiCloudIdentity(context), store,
        CloudDeviceTag.current());
      if (generation === this.pageGeneration) {
        this.probeMessage = existed ? '本机设备文件已删除，别的设备的文件未受影响。' : '云目录里本来就没有本机的设备文件。';
      }
    } catch (error) {
      if (generation === this.pageGeneration) {
        this.probeMessage = this.describeFailure('CloudWriteProbe', error, stage, 'cloud_file_delete',
          store?.diagnosticStage, '删除本机设备文件未完成。');
      }
    } finally {
      if (generation === this.pageGeneration) {
        this.probeBusy = false;
      }
    }
  }

  private async restoreIntoProfiles(): Promise<void> {
    // 正式界面的"从其它设备恢复账号"也走这里，所以不按 DEBUG 门控
    if (this.probeBusy) {
      return;
    }
    if (!this.appContext) {
      this.probeMessage = '无法监听账号验证期间的应用状态，请重新进入页面。';
      return;
    }
    const generation = ++this.pageGeneration;
    this.probeBusy = true;
    this.probeMessage = '正在读取云端快照并合并到本机资料…';
    let stage: string = 'context';
    let store: CloudDeviceFileStore | undefined = undefined;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await this.requireProfileStore(context);
      store = new CloudDeviceFileStore(context);
      // 枚举所有设备的文件再合并：新设备或重装后，数据正是从别的设备那份文件里来的
      const merged: CloudMergedState = await this.coordinator.mergeAll(
        new HuaweiCloudIdentity(context), store, (nextStage: string) => {
          stage = nextStage;
          appLogger.info('CloudRestore', `stage=${stage}`);
        }, this.profileStore);
      if (generation === this.pageGeneration) {
        this.restoredProfiles = merged.profiles;
        this.pendingPreferences = merged.preferences;
        this.mergedDeviceCount = merged.deviceCount;
        // 只恢复站点与用户名，凭据不同步，所以每个账号仍要各自登录一次
        const accounts = `已从 ${merged.deviceCount} 台设备合并出 ${merged.profiles.length} 个账号资料。` +
          `凭据不会同步，请在“恢复的账号”里逐个登录。`;
        this.probeMessage = merged.preferences.length > 0 ?
          `${accounts}
另有 ${merged.preferences.length} 项配置待应用，点“应用云端配置”确认后才会覆盖本机设置。` :
          accounts;
      }
    } catch (error) {
      if (generation === this.pageGeneration) {
        this.probeMessage = this.describeFailure('CloudRestore', error, stage, 'cloud_file_read',
          store?.diagnosticStage, '恢复未完成。云端没有任何设备文件时请先生成测试快照，或检查系统云同步开关。');
      }
    } finally {
      if (generation === this.pageGeneration) {
        this.probeBusy = false;
      }
    }
  }

  /** 正式入口的"立即同步"：先发布本机状态，再主动触发端云同步 */
  private async publishThenSync(): Promise<void> {
    if (this.probeBusy) {
      return;
    }
    await this.publishSnapshot(false);
    this.hasPendingChanges = CloudSyncScheduler.hasPending();
    try {
      await this.syncService.start();
      const status = await this.syncService.refreshLastSyncTime();
      this.syncDisplay = CloudSyncStatusText.describe(status);
    } catch (error) {
      // 发布已经成功，触发失败只是没能立刻上云，系统稍后也会自己传
      appLogger.info('CloudSync', `sync start skipped code=${(error as BusinessError).code ?? 'none'}`);
    }
  }

  private confirmApplyPreferences(): void {
    if (!DEBUG || this.probeBusy || this.pendingPreferences.length === 0) {
      return;
    }
    showCloudConfirmDialog(this.getUIContext(), {
      title: '应用云端配置',
      message: `将用云端的 ${this.pendingPreferences.length} 项配置覆盖本机的主题、文件视图、排序和编辑器偏好。` +
        '账号和凭据不受影响。确认应用？',
      confirmText: '应用',
      onConfirm: () => { this.applyPendingPreferences(); }
    });
  }

  private applyPendingPreferences(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    try {
      const applied = new LocalPreferenceGateway(context).apply(this.pendingPreferences);
      const skipped = this.pendingPreferences.length - applied;
      this.pendingPreferences = [];
      appLogger.info('CloudRestore', `preferences applied=${applied} skipped=${skipped}`);
      this.probeMessage = skipped > 0 ?
        `已应用 ${applied} 项配置，跳过 ${skipped} 项本机不认识的。` :
        `已应用 ${applied} 项配置。`;
    } catch (error) {
      this.probeMessage = this.describeFailure('CloudRestore', error, 'preference_apply', 'preference_apply',
        undefined, '应用云端配置失败。');
    }
  }

  // 只输出固定阶段名与数字错误码，绝不落身份、令牌或快照内容
  private describeFailure(tag: string, error: Object, stage: string, fileStage: string,
    detail: string | undefined, fallback: string): string {
    const code = (error as BusinessError).code;
    const location = stage === fileStage && detail ? `${stage}/${detail}` : stage;
    const safeCode = typeof code === 'number' ? `${code}` : 'none';
    appLogger.error(tag, `failed stage=${location} code=${safeCode}`);
    const message = code === 1001502001 ? '请先在系统设置中登录华为账号。' :
      code === 1001502002 ? '应用尚未获得华为账号服务权限，请完成开发者平台配置。' :
      // 云目录能读不能写，通常是端云协同没真正生效，而不是代码写错了
      code === 13900012 ? '应用云目录不可写。请确认设备装有华为云空间，并在 设置 → 云空间 里打开 Cloudrs 的同步开关；模拟器通常没有云空间，只能用真机验证。' :
      fallback;
    return `${message}\n诊断阶段：${location}，错误码：${safeCode}`;
  }

  build() {
    Column() {
      CommonTitle({ title: '华为云同步' })
      Scroll() {
        Column({ space: CloudThemeToken.spacingPanel }) {
          this.hero()

          if (this.advice) {
            this.adviceBanner()
          }

          if (this.stage === CloudSyncStage.READY) {
            this.readyCard()
          } else {
            this.featureCard()
          }

          if (this.stage === CloudSyncStage.NEEDS_HUAWEI) {
            this.signInCard()
          } else if (this.stage === CloudSyncStage.LOCKED) {
            this.unlockCard()
          }

          if (this.stage === CloudSyncStage.READY && this.otherDevices().length > 0) {
            this.deviceSection()
          }

          if (this.restoredProfiles.length > 0) {
            this.restoredSection()
          }

          this.footnote()

          if (DEBUG) {
            this.debugCard()
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: CloudThemeToken.loginContentMaxWidth })
        .padding(CloudThemeToken.pagePadding)
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
    .padding({ bottom: this.bottomRectHeight + CloudThemeToken.spacingSm })
    .backgroundColor(CloudThemeToken.background)
  }

  private toneColor(tone: CloudSyncTone): ResourceColor {
    if (tone === CloudSyncTone.FAILED) {
      return CloudThemeToken.danger;
    }
    if (tone === CloudSyncTone.BUSY) {
      return CloudThemeToken.primary;
    }
    if (tone === CloudSyncTone.DONE) {
      return CloudThemeToken.settingIconPhotoBackupBackground;
    }
    return CloudThemeToken.textSecondary;
  }

  @Builder private hero() {
    Column({ space: CloudThemeToken.spacingCard }) {
      // 系统符号里的"云套同步环"，语义正好是同步而不是存储
      Column() {
        SymbolGlyph($r('sys.symbol.icloud_badge_arrow_2_circlepath'))
          .fontSize(CloudThemeToken.cloudSyncHeroIconSize)
          .fontColor([CloudThemeToken.onPrimary])
      }
      .width(CloudThemeToken.cloudSyncHeroSize)
      .height(CloudThemeToken.cloudSyncHeroSize)
      .justifyContent(FlexAlign.Center)
      .borderRadius(CloudThemeToken.cloudSyncHeroRadius)
      .linearGradient({
        angle: CloudThemeToken.cloudSyncGradientAngle,
        colors: [[CloudThemeToken.cloudSyncGradientStart, 0], [CloudThemeToken.cloudSyncGradientEnd, 1]]
      })
      Text('换机重装，账号都还在')
        .fontSize(CloudThemeToken.textSizeHeadline)
        .fontWeight(FontWeight.Bold)
        .fontColor(CloudThemeToken.textPrimary)
        .textAlign(TextAlign.Center)
      Text('Cloudreve 站点地址、用户名和应用配置，存在你自己的华为云空间')
        .fontSize(CloudThemeToken.textSizeBody)
        .fontColor(CloudThemeToken.textSecondary)
        .textAlign(TextAlign.Center)
      // 还没开通时挂一个"尚未同步"只会让人困惑：还没开通，同步什么
      if (CloudSyncStagePolicy.showsSyncStatus(this.stage)) {
      Row({ space: CloudThemeToken.spacingMd }) {
        Circle()
          .width(CloudThemeToken.cloudSyncStatusDotSize)
          .height(CloudThemeToken.cloudSyncStatusDotSize)
          .fill(this.toneColor(this.syncDisplay.tone))
        Text(this.syncDisplay.text)
          .fontSize(CloudThemeToken.textSizeSmall)
          .fontColor(CloudThemeToken.textSecondary)
      }
      .padding({
        left: CloudThemeToken.cloudSyncStatusPaddingH,
        right: CloudThemeToken.cloudSyncStatusPaddingH,
        top: CloudThemeToken.cloudSyncStatusPaddingV,
        bottom: CloudThemeToken.cloudSyncStatusPaddingV
      })
      .backgroundColor(CloudThemeToken.surface)
      .border({ width: CloudThemeToken.lineWidth, color: CloudThemeToken.line })
      .borderRadius(CloudThemeToken.cloudSyncStatusRadius)
      }
    }
    .width('100%')
    .padding({ top: CloudThemeToken.cloudSyncHeroTopPadding, bottom: CloudThemeToken.spacingMd })
  }

  @Builder private featureCard() {
    Column() {
      this.featureRow($r('app.media.ic_person_2'), CloudThemeToken.settingIconPrivacyBackground,
        '账号列表', '站点地址、用户名和显示名称，换机后不用一个个回想', true)
      this.featureRow($r('app.media.ic_gearshape'), CloudThemeToken.settingIconThemeBackground,
        '应用配置', '同步主题、文件视图、排序和编辑器偏好', true)
      this.featureRow($r('app.media.ic_icloud'), CloudThemeToken.settingIconPhotoBackupBackground,
        '自己的云空间', '占用你的华为云空间，不复制 Cloudreve 里的文件', false)
    }
    .width('100%')
    .padding({ left: CloudThemeToken.spacingPanel, right: CloudThemeToken.spacingPanel })
    .backgroundColor(CloudThemeToken.surface)
    .borderRadius(CloudThemeToken.cloudSyncCardRadius)
  }

  @Builder private featureRow(icon: ResourceStr, iconBackground: ResourceColor,
    title: string, description: string, divider: boolean) {
    Column() {
      Row({ space: CloudThemeToken.spacingSection }) {
        Image(icon)
          .width(CloudThemeToken.iconBoxXs)
          .height(CloudThemeToken.iconBoxXs)
          .padding(CloudThemeToken.cloudSyncFeatureIconPadding)
          .fillColor(CloudThemeToken.onPrimary)
          .backgroundColor(iconBackground)
          .borderRadius(CloudThemeToken.cloudSyncFeatureIconRadius)
          .draggable(false)
        Column({ space: CloudThemeToken.spacingTiny }) {
          Text(title)
            .fontSize(CloudThemeToken.textSizeBodyPlus)
            .fontWeight(FontWeight.Medium)
            .fontColor(CloudThemeToken.textPrimary)
            .width('100%')
          Text(description)
            .fontSize(CloudThemeToken.textSizeSmallPlus)
            .fontColor(CloudThemeToken.textSecondary)
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .padding({ top: CloudThemeToken.cloudSyncRowPaddingV, bottom: CloudThemeToken.cloudSyncRowPaddingV })

      if (divider) {
        Divider().color(CloudThemeToken.line).strokeWidth(CloudThemeToken.lineWidth)
      }
    }
    .width('100%')
  }

  /** 未登录华为账号：按钮文案由系统固定，"开启云同步"的语境靠上方这句话交代 */
  @Builder private signInCard() {
    Column({ space: CloudThemeToken.spacingCard }) {
      Text('开启后，账号列表会存进你自己的华为云空间。先登录华为账号：')
        .fontSize(CloudThemeToken.textSizeSmallPlus)
        .fontColor(CloudThemeToken.textSecondary)
        .textAlign(TextAlign.Center)
        .width('100%')
      LoginWithHuaweiIDButton({
        params: {
          style: loginComponentManager.Style.BUTTON_RED,
          borderRadius: CloudThemeToken.cloudSyncActionRadius,
          loginType: loginComponentManager.LoginType.ID,
          supportDarkMode: true
        },
        controller: this.huaweiSignInController
      })
      Text('只读取账号标识用于区分归属，不获取你的通讯录、相册或位置。')
        .fontSize(CloudThemeToken.textSizeSmall)
        .fontColor(CloudThemeToken.textSecondary)
        .textAlign(TextAlign.Center)
        .width('100%')
    }
    .width('100%')
    .padding(CloudThemeToken.spacingPage)
    .backgroundColor(CloudThemeToken.surface)
    .borderRadius(CloudThemeToken.cloudSyncCardRadius)
  }

  /** 已登录华为账号但未解锁。IAP 未接入，按钮保持不可用，不给假的购买入口。 */
  @Builder private unlockCard() {
    Column({ space: CloudThemeToken.spacingCard }) {
      Text('一次购买 · 永久可用')
        .fontSize(CloudThemeToken.cloudSyncTagTextSize)
        .fontColor(CloudThemeToken.onPrimary)
        .padding({
          left: CloudThemeToken.cloudSyncTagPaddingH,
          right: CloudThemeToken.cloudSyncTagPaddingH,
          top: CloudThemeToken.cloudSyncTagPaddingV,
          bottom: CloudThemeToken.cloudSyncTagPaddingV
        })
        .backgroundColor(CloudThemeToken.cloudSyncBuyTagBackground)
        .borderRadius(CloudThemeToken.cloudSyncTagRadius)
      Text('解锁云同步')
        .fontSize(CloudThemeToken.textSizeLargePlus)
        .fontWeight(FontWeight.Bold)
        .fontColor(CloudThemeToken.onPrimary)
        .width('100%')
      Text('买断制，不订阅。同一华为账号下的所有设备都能用，换机、重装都不必再买。')
        .fontSize(CloudThemeToken.textSizeSmallPlus)
        .fontColor(CloudThemeToken.onPrimary)
        .opacity(CloudThemeToken.cloudSyncBuyBodyOpacity)
        .width('100%')
      Row({ space: CloudThemeToken.spacingMd }) {
        // 价格取 AGC 里配置的本地化字符串，不在客户端写死
        Text(this.product?.price ?? '¥9.9')
          .fontSize(CloudThemeToken.textSizeDisplay)
          .fontWeight(FontWeight.Bold)
          .fontColor(CloudThemeToken.onPrimary)
        Text('一次性')
          .fontSize(CloudThemeToken.textSizeSmall)
          .fontColor(CloudThemeToken.onPrimary)
          .opacity(CloudThemeToken.cloudSyncBuyBodyOpacity)
      }
      .alignItems(VerticalAlign.Bottom)
      if (this.purchasable) {
        Button(this.purchaseBusy ? '处理中…' : '立即解锁')
          .width('100%')
          .enabled(!this.purchaseBusy)
          .backgroundColor(CloudThemeToken.onPrimary)
          .fontColor(CloudThemeToken.cloudSyncGradientEnd)
          .onClick(() => { this.startPurchase(); })
        Button('已购买过？恢复购买', { buttonStyle: ButtonStyleMode.TEXTUAL })
          .width('100%')
          .enabled(!this.purchaseBusy)
          .fontColor(CloudThemeToken.onPrimary)
          .opacity(CloudThemeToken.cloudSyncBuyBodyOpacity)
          .onClick(() => { this.restorePurchase(); })
      } else {
        Button('暂未开放')
          .width('100%')
          .enabled(false)
          .backgroundColor(CloudThemeToken.cloudSyncBuyDisabledBackground)
          .fontColor(CloudThemeToken.cloudSyncBuyDisabledText)
          .opacity(1)
        Text('当前版本尚不支持购买与恢复购买，开放后可在此一次解锁。')
          .fontSize(CloudThemeToken.textSizeSmall)
          .fontColor(CloudThemeToken.onPrimary)
          .opacity(CloudThemeToken.cloudSyncBuyBodyOpacity)
          .textAlign(TextAlign.Center)
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(CloudThemeToken.spacingPage)
    .borderRadius(CloudThemeToken.cloudSyncCardRadius)
    .linearGradient({
      angle: CloudThemeToken.cloudSyncGradientAngle,
      colors: [[CloudThemeToken.cloudSyncGradientStart, 0], [CloudThemeToken.cloudSyncGradientEnd, 1]]
    })
  }

  /** 已解锁：日常态只保留开关与立即同步，不再重复科普 */
  @Builder private readyCard() {
    Column() {
      Row({ space: CloudThemeToken.spacingSection }) {
        Column({ space: CloudThemeToken.spacingTiny }) {
          Text('自动同步')
            .fontSize(CloudThemeToken.textSizeBodyPlus)
            .fontWeight(FontWeight.Medium)
            .fontColor(CloudThemeToken.textPrimary)
            .width('100%')
          Text('账号增删后自动发布，延迟几秒合并成一次')
            .fontSize(CloudThemeToken.textSizeSmallPlus)
            .fontColor(CloudThemeToken.textSecondary)
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Toggle({ type: ToggleType.Switch, isOn: this.autoSyncEnabled })
          .selectedColor(CloudThemeToken.primary)
          .onChange((isOn: boolean) => {
            this.autoSyncEnabled = isOn;
            CloudSyncScheduler.setEnabled(isOn);
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ top: CloudThemeToken.cloudSyncRowPaddingV, bottom: CloudThemeToken.cloudSyncRowPaddingV })

      Divider().color(CloudThemeToken.line).strokeWidth(CloudThemeToken.lineWidth)

      Row({ space: CloudThemeToken.spacingSection }) {
        Column({ space: CloudThemeToken.spacingTiny }) {
          Text('立即同步')
            .fontSize(CloudThemeToken.textSizeBodyPlus)
            .fontWeight(FontWeight.Medium)
            .fontColor(CloudThemeToken.textPrimary)
            .width('100%')
          // 上方胶囊已经在说"已同步·多久前"，这里再说一遍是白占一行。
          // 换成胶囊给不了的信息：本机还有没有没发出去的变更
          Text(this.hasPendingChanges ? '本机有变更尚未发布' : '本机状态已是最新')
            .fontSize(CloudThemeToken.textSizeSmallPlus)
            .fontColor(CloudThemeToken.textSecondary)
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Button('同步', { buttonStyle: ButtonStyleMode.NORMAL })
          .enabled(!this.probeBusy)
          .onClick(() => { this.publishThenSync(); })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ top: CloudThemeToken.cloudSyncRowPaddingV, bottom: CloudThemeToken.cloudSyncRowPaddingV })
    }
    .width('100%')
    .padding({ left: CloudThemeToken.spacingPanel, right: CloudThemeToken.spacingPanel })
    .backgroundColor(CloudThemeToken.surface)
    .borderRadius(CloudThemeToken.cloudSyncCardRadius)
  }

  /** 只在"不动手就永远不会好"的时候出现。跳转按钮刻意不做：真机上那个 want 解析不了 */
  @Builder private adviceBanner() {
    Row({ space: CloudThemeToken.spacingCard }) {
      SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
        .fontSize(CloudThemeToken.iconMd)
        .fontColor([CloudThemeToken.danger])
      Column({ space: CloudThemeToken.spacingTiny }) {
        Text(this.advice?.title ?? '')
          .fontSize(CloudThemeToken.textSizeSmallPlus)
          .fontWeight(FontWeight.Medium)
          .fontColor(CloudThemeToken.danger)
          .width('100%')
        Text(this.advice?.detail ?? '')
          .fontSize(CloudThemeToken.textSizeSmall)
          .fontColor(CloudThemeToken.danger)
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding(CloudThemeToken.spacingPanel)
    .backgroundColor(CloudThemeToken.dangerSoft)
    .borderRadius(CloudThemeToken.cloudSyncCardRadius)
  }

  /**
   * 其它设备。协议本来就是每台设备一份文件，界面照实呈现比编一个"统一云端"诚实，
   * 也顺带解释了为什么删除能同步过去、为什么两台设备不会互相覆盖。
   */
  @Builder private deviceSection() {
    Column({ space: CloudThemeToken.spacingMd }) {
      Row({ space: CloudThemeToken.spacingXl }) {
        Text('其它设备')
          .fontSize(CloudThemeToken.textSizeBodyPlus)
          .fontWeight(FontWeight.Bold)
          .fontColor(CloudThemeToken.textPrimary)
        Text(`${this.otherDevices().length} 台`)
          .fontSize(CloudThemeToken.textSizeSmall)
          .fontColor(CloudThemeToken.textSecondary)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)

    Column() {
      ForEach(this.otherDevices(), (device: CloudDeviceSummary, index: number) => {
        Column() {
          Row({ space: CloudThemeToken.spacingSection }) {
            SymbolGlyph($r('sys.symbol.mobiledata_and_cloud'))
              .fontSize(CloudThemeToken.iconXl)
              .fontColor([CloudThemeToken.primary])
            Column({ space: CloudThemeToken.spacingTiny }) {
              // 老版本写的文件没有设备名，退回一句中性描述，不拿随机标记糊弄用户
              Text(device.deviceName ?? '未命名设备')
                .fontSize(CloudThemeToken.textSizeBodyPlus)
                .fontWeight(FontWeight.Medium)
                .fontColor(CloudThemeToken.textPrimary)
                .maxLines(CloudThemeToken.singleColumnMaxCount)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
              Text(`${device.profileCount} 个账号 · ${CloudSyncStatusText.describeUpdatedAt(device.updatedAt)}`)
                .fontSize(CloudThemeToken.textSizeSmall)
                .fontColor(CloudThemeToken.textSecondary)
                .width('100%')
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Text('移除')
              .fontSize(CloudThemeToken.textSizeSmallPlus)
              .fontWeight(FontWeight.Medium)
              .fontColor(CloudThemeToken.danger)
              .padding({
                left: CloudThemeToken.cloudSyncGoPaddingH,
                right: CloudThemeToken.cloudSyncGoPaddingH,
                top: CloudThemeToken.cloudSyncGoPaddingV,
                bottom: CloudThemeToken.cloudSyncGoPaddingV
              })
              .border({ width: CloudThemeToken.lineWidth, color: CloudThemeToken.line })
              .borderRadius(CloudThemeToken.cloudSyncGoRadius)
              .onClick(() => { this.confirmForgetDevice(device); })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding({ top: CloudThemeToken.spacingSection, bottom: CloudThemeToken.spacingSection })

          if (index < this.otherDevices().length - CloudThemeToken.lineWidth) {
            Divider().color(CloudThemeToken.line).strokeWidth(CloudThemeToken.lineWidth)
          }
        }
        .width('100%')
      }, (device: CloudDeviceSummary) => device.deviceTag)
    }
    .width('100%')
    .padding({ left: CloudThemeToken.spacingPanel, right: CloudThemeToken.spacingPanel })
    .backgroundColor(CloudThemeToken.surface)
    .borderRadius(CloudThemeToken.cloudSyncCardRadius)

    Button('从其它设备恢复账号', { buttonStyle: ButtonStyleMode.NORMAL })
      .width('100%')
      .enabled(!this.probeBusy)
      .onClick(() => { this.restoreIntoProfiles(); })
    Text('取回账号只会新增，不会覆盖或删除这台设备上已登录的账号。')
      .fontSize(CloudThemeToken.textSizeSmall)
      .fontColor(CloudThemeToken.textSecondary)
      .width('100%')
    Text('重装或换机后这里可能留下已经不用的旧记录，可以直接移除。')
      .fontSize(CloudThemeToken.textSizeSmall)
      .fontColor(CloudThemeToken.textSecondary)
      .width('100%')
  }

  @Builder private restoredSection() {
    Column({ space: CloudThemeToken.spacingMd }) {
      Row({ space: CloudThemeToken.spacingXl }) {
        Text('恢复的账号')
          .fontSize(CloudThemeToken.textSizeBodyPlus)
          .fontWeight(FontWeight.Bold)
          .fontColor(CloudThemeToken.textPrimary)
        Text(`${this.restoredProfiles.length}`)
          .fontSize(CloudThemeToken.textSizeSmall)
          .fontColor(CloudThemeToken.textSecondary)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      Text('站点地址和用户名已经取回，密码需要你再输一次。')
        .fontSize(CloudThemeToken.textSizeSmall)
        .fontColor(CloudThemeToken.textSecondary)
        .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    RestoredCloudAccounts({ profiles: this.restoredProfiles, signedInKeys: this.signedInKeys })
    Button('清除恢复记录', { buttonStyle: ButtonStyleMode.NORMAL })
      .width('100%')
      .fontColor(CloudThemeToken.danger)
      .enabled(!this.probeBusy)
      .onClick(() => { this.confirmClearRestored(); })
    Text('只清除这台设备上的恢复记录，云端快照和别的设备不受影响。')
      .fontSize(CloudThemeToken.textSizeSmall)
      .fontColor(CloudThemeToken.textSecondary)
      .width('100%')
  }

  @Builder private footnote() {
    Row({ space: CloudThemeToken.spacingLg }) {
      Image($r('app.media.ic_privacy_secure'))
        .width(CloudThemeToken.cloudSyncNoteIconSize)
        .height(CloudThemeToken.cloudSyncNoteIconSize)
        .fillColor(CloudThemeToken.textSecondary)
        .draggable(false)
      Text('账号密码和登录凭据不会同步。相册自动备份、应用锁和本机下载任务保持设备独立。')
        .fontSize(CloudThemeToken.textSizeSmall)
        .fontColor(CloudThemeToken.textSecondary)
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  @Builder private debugCard() {
    Column({ space: CloudThemeToken.spacingCard }) {
      Text('开发验证 · 仅调试构建')
        .fontSize(CloudThemeToken.textSizeSmallPlus)
        .fontWeight(FontWeight.Medium)
        .fontColor(CloudThemeToken.textSecondary)
      Text('“验证账号与云目录”只读不落库；“恢复账号资料到本机”会把云端快照合并进本机资料库并显示在上方。')
        .fontSize(CloudThemeToken.textSizeSmall)
        .fontColor(CloudThemeToken.textSecondary)
      Button(this.probeBusy ? '处理中…' : '验证账号与云目录', { buttonStyle: ButtonStyleMode.NORMAL })
        .width('100%')
        .enabled(!this.probeBusy)
        .onClick(() => { this.verifyCloudRead(); })
      Button(this.probeBusy ? '处理中…' : '恢复账号资料到本机', { buttonStyle: ButtonStyleMode.NORMAL })
        .width('100%')
        .enabled(!this.probeBusy)
        .onClick(() => { this.restoreIntoProfiles(); })
      Text('测试快照只写合成资料（example.com），归属绑定当前系统账号，只占用你自己的云空间。')
        .fontSize(CloudThemeToken.textSizeSmall)
        .fontColor(CloudThemeToken.textSecondary)
      Row({ space: CloudThemeToken.spacingCard }) {
        Button('生成测试快照', { buttonStyle: ButtonStyleMode.NORMAL })
          .layoutWeight(1)
          .enabled(!this.probeBusy)
          .onClick(() => { this.confirmWriteSnapshot(); })
        Button('删除测试快照', { buttonStyle: ButtonStyleMode.NORMAL })
          .layoutWeight(1)
          .fontColor(CloudThemeToken.danger)
          .enabled(!this.probeBusy)
          .onClick(() => { this.confirmRemoveSnapshot(); })
      }
      .width('100%')
      Button('清空本机恢复资料', { buttonStyle: ButtonStyleMode.NORMAL })
        .width('100%')
        .fontColor(CloudThemeToken.danger)
        .enabled(!this.probeBusy)
        .onClick(() => { this.confirmClearRestored(); })
      Row({ space: CloudThemeToken.spacingCard }) {
        Column({ space: CloudThemeToken.spacingTiny }) {
          Text('模拟商品可购买')
            .fontSize(CloudThemeToken.textSizeSmallPlus)
            .fontColor(CloudThemeToken.textPrimary)
            .width('100%')
          Text('渲染商品上线后的售卖界面，用于 AGC 商品审核截图。正式构建恒为关。')
            .fontSize(CloudThemeToken.textSizeSmall)
            .fontColor(CloudThemeToken.textSecondary)
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Toggle({ type: ToggleType.Switch, isOn: this.purchasable })
          .selectedColor(CloudThemeToken.primary)
          .onChange((isOn: boolean) => {
            this.purchasable = isOn;
            CloudSyncUnlock.setDebugPurchasable(isOn);
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      Row({ space: CloudThemeToken.spacingCard }) {
        Column({ space: CloudThemeToken.spacingTiny }) {
          Text('模拟已解锁')
            .fontSize(CloudThemeToken.textSizeSmallPlus)
            .fontColor(CloudThemeToken.textPrimary)
            .width('100%')
          Text('只影响调试构建的界面分支，不是购买凭据。正式构建一律锁定。')
            .fontSize(CloudThemeToken.textSizeSmall)
            .fontColor(CloudThemeToken.textSecondary)
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Toggle({ type: ToggleType.Switch, isOn: this.debugUnlocked })
          .selectedColor(CloudThemeToken.primary)
          .onChange((isOn: boolean) => {
            this.debugUnlocked = isOn;
            CloudSyncUnlock.setDebugUnlocked(isOn);
            this.stage = CloudSyncStagePolicy.resolve(this.identityState, isOn);
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      Row({ space: CloudThemeToken.spacingCard }) {
        Column({ space: CloudThemeToken.spacingTiny }) {
          Text('账号变动后自动同步')
            .fontSize(CloudThemeToken.textSizeSmallPlus)
            .fontColor(CloudThemeToken.textPrimary)
            .width('100%')
          Text('默认关闭。云同步尚未开放，不打开就一个字节都不会自动上传。')
            .fontSize(CloudThemeToken.textSizeSmall)
            .fontColor(CloudThemeToken.textSecondary)
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Toggle({ type: ToggleType.Switch, isOn: this.autoSyncEnabled })
          .selectedColor(CloudThemeToken.primary)
          .onChange((isOn: boolean) => {
            this.autoSyncEnabled = isOn;
            CloudSyncScheduler.setEnabled(isOn);
            this.probeMessage = isOn ? '自动同步已开启：账号增删后会延迟几秒发布一次。' : '自动同步已关闭。';
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      Button('模拟一次账号变动', { buttonStyle: ButtonStyleMode.NORMAL })
        .width('100%')
        .enabled(!this.probeBusy)
        .onClick(() => { this.simulateAccountChange(); })
      Text('写进云目录只是落本地沙箱，系统受功耗管控未必立即上传。下面两个按钮用来主动触发同步、查快照到底上云没有。')
        .fontSize(CloudThemeToken.textSizeSmall)
        .fontColor(CloudThemeToken.textSecondary)
      if (this.pendingPreferences.length > 0) {
        Button(`应用云端配置（${this.pendingPreferences.length} 项）`, { buttonStyle: ButtonStyleMode.NORMAL })
          .width('100%')
          .enabled(!this.probeBusy)
          .onClick(() => { this.confirmApplyPreferences(); })
      }
      Row({ space: CloudThemeToken.spacingCard }) {
        Button('触发端云同步', { buttonStyle: ButtonStyleMode.NORMAL })
          .layoutWeight(1)
          .enabled(!this.probeBusy)
          .onClick(() => { this.triggerCloudSync(); })
        Button('查快照上云状态', { buttonStyle: ButtonStyleMode.NORMAL })
          .layoutWeight(1)
          .enabled(!this.probeBusy)
          .onClick(() => { this.inspectSnapshotState(); })
      }
      .width('100%')
      if (this.probeMessage.length > 0) {
        Text(this.probeMessage)
          .fontSize(CloudThemeToken.textSizeSmall)
          .fontColor(CloudThemeToken.textSecondary)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(CloudThemeToken.spacingPage)
    // 虚线描边让调试区明显退到正式内容后面
    .border({
      width: CloudThemeToken.cloudSyncDebugDashWidth,
      color: CloudThemeToken.line,
      style: BorderStyle.Dashed
    })
    .borderRadius(CloudThemeToken.cloudSyncCardRadius)
  }
}
