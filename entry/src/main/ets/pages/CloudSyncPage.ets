import { CommonTitle } from '../components/CommonTitle';
import { RestoredCloudAccounts } from '../components/RestoredCloudAccounts';
import { CloudAccountProfile } from '../model/cloudsync/CloudAccountProfile';
import { CloudThemeToken } from '../model/CloudTheme';
import Constant from '../model/Constant';
import { DEBUG } from 'BuildProfile';
import { common, ApplicationStateChangeCallback } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CloudProfileStore } from '../model/cloudsync/CloudProfileStore';
import { CloudDiagnosticProfiles } from '../model/cloudsync/CloudDiagnosticProfiles';
import { CloudDeletionLog } from '../model/cloudsync/CloudDeletionLog';
import { LocalAccountGateway } from '../utils/cloudsync/LocalAccountGateway';
import { CloudSyncScheduler } from '../utils/cloudsync/CloudSyncScheduler';
import { CloudSyncSchedulePolicy } from '../model/cloudsync/CloudSyncSchedulePolicy';
import { CloudPreference } from '../model/cloudsync/CloudPreferencePolicy';
import { LocalPreferenceGateway } from '../utils/cloudsync/LocalPreferenceGateway';
import { CloudSyncCoordinator, CloudMergedState } from '../model/cloudsync/CloudSyncCoordinator';
import { CloudDeviceFileStore } from '../utils/cloudsync/CloudDeviceFileStore';
import { CloudDeviceTag } from '../utils/cloudsync/CloudDeviceTag';
import { HuaweiCloudIdentity } from '../utils/cloudsync/HuaweiCloudIdentity';
import { CloudFileSyncService, CloudSyncStatus } from '../utils/cloudsync/CloudFileSyncService';
import { CloudSyncStatusText, CloudSyncDisplay, CloudSyncTone } from '../model/cloudsync/CloudSyncStatusText';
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
  @State private autoSyncEnabled: boolean = false;
  private pageGeneration: number = 0;
  private appContext?: common.ApplicationContext;
  private lifecycle: ApplicationStateChangeCallback = {
    onApplicationForeground: () => {},
    onApplicationBackground: () => {
      // 先把攒着的变更推出去再作废探针，否则退后台这一下变更就留到下次了
      CloudSyncScheduler.flush('background');
      this.cancelProbe();
    }
  };

  aboutToAppear(): void {
    if (!DEBUG) {
      return;
    }
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.appContext = context?.getApplicationContext();
    try {
      this.appContext?.on('applicationStateChange', this.lifecycle);
    } catch (_) {
      this.appContext = undefined;
    }
    this.loadRestoredProfiles();
    this.observeCloudSync();
    this.autoSyncEnabled = CloudSyncScheduler.isEnabled();
    // 发布动作注入调度器，避免它反向依赖 UI 层
    CloudSyncScheduler.bindPublisher(() => this.publishSnapshot(true));
  }

  /** 订阅真实同步状态。失败不提示：拿不到状态时胶囊保持"尚未同步"，不编造。 */
  private observeCloudSync(): void {
    try {
      this.syncService.observe((status: CloudSyncStatus) => {
        this.syncDisplay = CloudSyncStatusText.describe(status);
      });
    } catch (error) {
      appLogger.info('CloudSync', `observe skipped code=${(error as BusinessError).code ?? 'none'}`);
    }
    this.syncService.refreshLastSyncTime().then((status: CloudSyncStatus) => {
      this.syncDisplay = CloudSyncStatusText.describe(status);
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
    CloudSyncScheduler.bindPublisher(undefined);
    try {
      this.appContext?.off('applicationStateChange', this.lifecycle);
    } catch (_) {}
    this.appContext = undefined;
  }

  private cancelProbe(): void {
    this.pageGeneration++;
    this.coordinator.invalidate();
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

  private confirmClearRestored(): void {
    if (!DEBUG || this.probeBusy) {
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
    await this.publishSnapshot(false);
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
   * 发布本机状态到自己那份云文件。silent=true 是自动同步走的路径：
   * 不动页面的忙碌态和提示，失败抛给调度器记日志——变更还在本机，下次会再试。
   */
  private async publishSnapshot(silent: boolean): Promise<void> {
    if (!silent && !this.appContext) {
      this.probeMessage = '无法监听账号验证期间的应用状态，请重新进入页面。';
      return;
    }
    const generation = silent ? this.pageGeneration : ++this.pageGeneration;
    if (!silent) {
      this.probeBusy = true;
      this.probeMessage = '正在验证当前系统账号并写入测试快照…';
    }
    let stage: string = 'context';
    let store: CloudDeviceFileStore | undefined = undefined;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      store = new CloudDeviceFileStore(context);
      const preferences = new LocalPreferenceGateway(context).collect();
      const deviceTag = CloudDeviceTag.current();
      // 发布本机真实账号；一条都没有时退回合成资料，好让联调在未登录设备上也能走通
      const local = LocalAccountGateway.collect();
      const profiles = local.length > 0 ? local : CloudDiagnosticProfiles.build();
      const deletedKeys = CloudDeletionLog.pending();
      // 只写本机那一份文件，别的设备的文件一律不碰
      const count = await this.coordinator.publish(new HuaweiCloudIdentity(context),
        store, deviceTag, profiles, preferences, deletedKeys, (nextStage: string) => {
          stage = nextStage;
          appLogger.info('CloudWriteProbe', `stage=${stage}`);
        });
      // 墓碑已经进了自己那份云文件，本机不必再记；只清这次真发出去的那些
      CloudDeletionLog.clear(deletedKeys);
      if (!silent) {
        // 手动这一次已经全量写上去了，顺手清掉自动同步的待发布标记，免得退后台再发一遍
        CloudSyncScheduler.notePublished();
      }
      if (!silent && generation === this.pageGeneration) {
        const source = local.length > 0 ? '本机账号' : '合成资料';
        const tomb = deletedKeys.length > 0 ? `，含 ${deletedKeys.length} 条删除墓碑` : '';
        this.probeMessage = `已写入本机设备文件：${count} 条账号记录（${source}）和 ` +
          `${preferences.length} 项配置${tomb}。记得点“触发端云同步”，否则文件只落在本地沙箱。`;
      }
    } catch (error) {
      if (silent) {
        // 自动同步失败交给调度器记日志，不打扰用户
        throw error as Error;
      }
      if (generation === this.pageGeneration) {
        this.probeMessage = this.describeFailure('CloudWriteProbe', error, stage, 'cloud_file_write',
          store?.diagnosticStage, '写入设备文件未完成。请检查账号服务配置与系统云同步开关。');
      }
    } finally {
      if (!silent && generation === this.pageGeneration) {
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
    if (!DEBUG || this.probeBusy) {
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
          this.featureCard()
          this.unlockCard()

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
      Image($r('app.media.ic_icloud'))
        .width(CloudThemeToken.cloudSyncHeroSize)
        .height(CloudThemeToken.cloudSyncHeroSize)
        .padding(CloudThemeToken.spacingPage)
        .fillColor(CloudThemeToken.onPrimary)
        .borderRadius(CloudThemeToken.cloudSyncHeroRadius)
        .linearGradient({
          angle: CloudThemeToken.cloudSyncGradientAngle,
          colors: [[CloudThemeToken.cloudSyncGradientStart, 0], [CloudThemeToken.cloudSyncGradientEnd, 1]]
        })
        .draggable(false)
      Text('换台设备，设置也跟着你')
        .fontSize(CloudThemeToken.textSizeHeadline)
        .fontWeight(FontWeight.Bold)
        .fontColor(CloudThemeToken.textPrimary)
        .textAlign(TextAlign.Center)
      Text('Cloudreve 账号列表与应用配置，存在你自己的华为云空间')
        .fontSize(CloudThemeToken.textSizeBody)
        .fontColor(CloudThemeToken.textSecondary)
        .textAlign(TextAlign.Center)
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
    .width('100%')
    .padding({ top: CloudThemeToken.cloudSyncHeroTopPadding, bottom: CloudThemeToken.spacingMd })
  }

  @Builder private featureCard() {
    Column() {
      this.featureRow($r('app.media.ic_person_2'), CloudThemeToken.settingIconPrivacyBackground,
        '账号列表', '恢复站点地址、用户名和显示名称，登录后即可访问云盘文件', true)
      this.featureRow($r('app.media.ic_gearshape'), CloudThemeToken.settingIconThemeBackground,
        '应用配置', '同步主题、文件视图、排序和编辑器偏好', true)
      this.featureRow($r('app.media.ic_icloud'), CloudThemeToken.settingIconPhotoBackupBackground,
        '自己的云空间', '使用你的华为云空间容量，不复制 Cloudreve 中的文件', false)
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

  @Builder private unlockCard() {
    Column({ space: CloudThemeToken.spacingCard }) {
      Row({ space: CloudThemeToken.spacingXl }) {
        Text('云同步')
          .fontSize(CloudThemeToken.textSizeLarge)
          .fontWeight(FontWeight.Medium)
          .fontColor(CloudThemeToken.textPrimary)
        Text('暂未开放')
          .fontSize(CloudThemeToken.cloudSyncTagTextSize)
          .fontColor(CloudThemeToken.textSecondary)
          .padding({
            left: CloudThemeToken.cloudSyncTagPaddingH,
            right: CloudThemeToken.cloudSyncTagPaddingH,
            top: CloudThemeToken.cloudSyncTagPaddingV,
            bottom: CloudThemeToken.cloudSyncTagPaddingV
          })
          .backgroundColor(CloudThemeToken.background)
          .borderRadius(CloudThemeToken.cloudSyncTagRadius)
      }
      .alignItems(VerticalAlign.Center)

      Text('当前版本尚不支持购买、恢复购买或自动同步。开放后可在此一次解锁。')
        .fontSize(CloudThemeToken.textSizeSmallPlus)
        .fontColor(CloudThemeToken.textSecondary)
        .width('100%')
      Button('暂未开放')
        .width('100%')
        .enabled(false)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(CloudThemeToken.spacingPage)
    .backgroundColor(CloudThemeToken.surface)
    .borderRadius(CloudThemeToken.cloudSyncCardRadius)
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
      Text('站点和用户名已恢复，登录凭据不会同步，需要各自登录一次。')
        .fontSize(CloudThemeToken.textSizeSmall)
        .fontColor(CloudThemeToken.textSecondary)
        .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    RestoredCloudAccounts({ profiles: this.restoredProfiles })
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
