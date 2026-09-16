import { CommonTitle } from '../components/CommonTitle';
import { RestoredCloudAccounts } from '../components/RestoredCloudAccounts';
import { CloudAccountProfile } from '../model/cloudsync/CloudAccountProfile';
import { CloudThemeToken } from '../model/CloudTheme';
import Constant from '../model/Constant';
import { DEBUG } from 'BuildProfile';
import { common, ApplicationStateChangeCallback } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CloudRestoreProbe } from '../model/cloudsync/CloudRestoreProbe';
import { CloudProfileStore } from '../model/cloudsync/CloudProfileStore';
import { CloudDiagnosticProfiles } from '../model/cloudsync/CloudDiagnosticProfiles';
import { HuaweiCloudIdentity } from '../utils/cloudsync/HuaweiCloudIdentity';
import { CloudProfileFileReader } from '../utils/cloudsync/CloudProfileFileReader';
import { CloudProfileFileWriter } from '../utils/cloudsync/CloudProfileFileWriter';
import { showCloudConfirmDialog } from '../utils/CloudDialogUtil';
import appLogger from '../utils/AppLogger';

@Component
export struct CloudSyncPage {
  @StorageProp(Constant.NAV_BOTTOM_RECT_HEIGHT) bottomRectHeight: number = 0;
  // 只接受当前已验证华为身份的恢复结果，绝不从偏好里读任意 owner，也不塞演示账号
  @State private restoredProfiles: CloudAccountProfile[] = [];
  @State private probeBusy: boolean = false;
  @State private probeMessage: string = '';
  private probe: CloudRestoreProbe = new CloudRestoreProbe();
  private profileStore: CloudProfileStore = new CloudProfileStore();
  private storeReady: boolean = false;
  private pageGeneration: number = 0;
  private appContext?: common.ApplicationContext;
  private lifecycle: ApplicationStateChangeCallback = {
    onApplicationForeground: () => {},
    onApplicationBackground: () => { this.cancelProbe(); }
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
  }

  /** 进页面时把上次恢复的资料显示回来。失败一律静默：没登录华为账号时这里不该打扰用户。 */
  private async loadRestoredProfiles(): Promise<void> {
    const generation = this.pageGeneration;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await this.requireProfileStore(context);
      const profiles = await this.probe.listRestored(new HuaweiCloudIdentity(context), this.profileStore);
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
    try {
      this.appContext?.off('applicationStateChange', this.lifecycle);
    } catch (_) {}
    this.appContext = undefined;
  }

  private cancelProbe(): void {
    this.pageGeneration++;
    this.probe.invalidate();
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
    let reader: CloudProfileFileReader | undefined = undefined;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      reader = new CloudProfileFileReader(context);
      const profiles = await this.probe.read(new HuaweiCloudIdentity(context), reader, (nextStage: string) => {
        stage = nextStage;
        appLogger.info('CloudReadProbe', `stage=${stage}`);
      });
      if (generation === this.pageGeneration) {
        this.probeMessage = `已验证读取 ${profiles.length} 个账号资料，未导入本机账号，也未上传任何数据。`;
      }
    } catch (error) {
      if (generation === this.pageGeneration) {
        const code = (error as BusinessError).code;
        const location = stage === 'cloud_file_read' ? `${stage}/${reader?.diagnosticStage}` : stage;
        // Only fixed stage names and numeric codes: never log identity, tokens or snapshot contents.
        const safeCode = typeof code === 'number' ? `${code}` : 'none';
        appLogger.error('CloudReadProbe', `failed stage=${location} code=${safeCode}`);
        this.probeMessage = code === 1001502001 ? '请先在系统设置中登录华为账号。' :
          code === 1001502002 ? '应用尚未获得华为账号服务权限，请完成开发者平台配置。' :
          '只读验证未完成。请检查账号服务配置、系统云同步开关以及云端测试资料是否可读取。';
        if (stage === 'cloud_file_read' && code === 13900002) {
          this.probeMessage = reader?.diagnosticStage === 'file_open' ?
            '华为账号验证通过，应用云目录可访问，但未找到测试资料。点“生成测试快照”写一份，再回来验证读取。' :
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
      const removed = await this.probe.clearRestored(new HuaweiCloudIdentity(context), this.profileStore);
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
    if (!this.appContext) {
      this.probeMessage = '无法监听账号验证期间的应用状态，请重新进入页面。';
      return;
    }
    const generation = ++this.pageGeneration;
    this.probeBusy = true;
    this.probeMessage = '正在验证当前系统账号并写入测试快照…';
    let stage: string = 'context';
    let writer: CloudProfileFileWriter | undefined = undefined;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      writer = new CloudProfileFileWriter(context);
      const count = await this.probe.writeDiagnostic(new HuaweiCloudIdentity(context), writer,
        CloudDiagnosticProfiles.build(), (nextStage: string) => {
          stage = nextStage;
          appLogger.info('CloudWriteProbe', `stage=${stage}`);
        });
      if (generation === this.pageGeneration) {
        this.probeMessage = `已写入 ${count} 条测试资料，归属为当前系统账号。现在可以点“验证账号与云目录”验证读取，` +
          `或在另一台登录同一账号的设备上验证跨设备同步。`;
      }
    } catch (error) {
      if (generation === this.pageGeneration) {
        this.probeMessage = this.describeFailure('CloudWriteProbe', error, stage, 'cloud_file_write',
          writer?.diagnosticStage, '写入测试快照未完成。请检查账号服务配置与系统云同步开关。');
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
    let writer: CloudProfileFileWriter | undefined = undefined;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      writer = new CloudProfileFileWriter(context);
      const existed = await this.probe.removeDiagnostic(new HuaweiCloudIdentity(context), writer,
        (nextStage: string) => {
          stage = nextStage;
          appLogger.info('CloudWriteProbe', `stage=${stage}`);
        });
      if (generation === this.pageGeneration) {
        this.probeMessage = existed ? '测试快照已删除，云目录恢复到没有诊断文件的状态。' : '云目录里本来就没有测试快照。';
      }
    } catch (error) {
      if (generation === this.pageGeneration) {
        this.probeMessage = this.describeFailure('CloudWriteProbe', error, stage, 'cloud_file_delete',
          writer?.diagnosticStage, '删除测试快照未完成。');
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
    let reader: CloudProfileFileReader | undefined = undefined;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await this.requireProfileStore(context);
      reader = new CloudProfileFileReader(context);
      const merged = await this.probe.restoreProfiles(new HuaweiCloudIdentity(context), reader,
        this.profileStore, (nextStage: string) => {
          stage = nextStage;
          appLogger.info('CloudRestore', `stage=${stage}`);
        });
      if (generation === this.pageGeneration) {
        this.restoredProfiles = merged;
        // 只恢复站点与用户名，凭据不同步，所以每个账号仍要各自登录一次
        this.probeMessage = `已恢复 ${merged.length} 个账号资料。凭据不会同步，请在下方逐个登录。`;
      }
    } catch (error) {
      if (generation === this.pageGeneration) {
        this.probeMessage = this.describeFailure('CloudRestore', error, stage, 'cloud_file_read',
          reader?.diagnosticStage, '恢复未完成。云端没有可用快照时请先生成测试快照，或检查系统云同步开关。');
      }
    } finally {
      if (generation === this.pageGeneration) {
        this.probeBusy = false;
      }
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
          Column({ space: CloudThemeToken.spacingMd }) {
            Image($r('app.media.cloudrs'))
              .width(CloudThemeToken.aboutLogoSize)
              .height(CloudThemeToken.aboutLogoSize)
              .borderRadius(CloudThemeToken.surfaceRadius)
            Text('换台设备，设置也跟着你')
              .fontSize(CloudThemeToken.textSizeHeadline)
              .fontWeight(FontWeight.Bold)
              .fontColor(CloudThemeToken.textPrimary)
              .textAlign(TextAlign.Center)
            Text('Cloudreve 账号列表与应用配置，存入你自己的华为云空间。')
              .fontSize(CloudThemeToken.textSizeBody)
              .fontColor(CloudThemeToken.textSecondary)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding({ top: CloudThemeToken.spacingPanel, bottom: CloudThemeToken.spacingPanel })

          Column({ space: CloudThemeToken.spacingPanel }) {
            this.feature('账号列表', '恢复站点地址、用户名和显示名称。登录后即可访问云盘文件。')
            this.feature('应用配置', '同步主题、文件视图、排序和编辑器偏好。')
            this.feature('自己的云空间', '使用你的华为云空间容量，不复制 Cloudreve 中的文件。')
          }
          .width('100%')
          .padding(CloudThemeToken.spacingPanel)
          .backgroundColor(CloudThemeToken.surface)
          .borderRadius(CloudThemeToken.cardRadius)

          Column({ space: CloudThemeToken.spacingMd }) {
            Text('云同步暂未开放')
              .fontSize(CloudThemeToken.textSizeLarge)
              .fontWeight(FontWeight.Medium)
              .fontColor(CloudThemeToken.textPrimary)
            Text('当前版本尚不支持购买、恢复购买或自动同步。开放后可在此一次解锁。')
              .fontSize(CloudThemeToken.textSizeBody)
              .fontColor(CloudThemeToken.textSecondary)
            Button('暂未开放')
              .width('100%')
              .enabled(false)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(CloudThemeToken.spacingPanel)
          .backgroundColor(CloudThemeToken.surface)
          .borderRadius(CloudThemeToken.cardRadius)

          if (this.restoredProfiles.length > 0) {
            Column({ space: CloudThemeToken.spacingSm }) {
              Text(`恢复的账号 · ${this.restoredProfiles.length}`)
                .fontSize(CloudThemeToken.textSizeLarge)
                .fontWeight(FontWeight.Medium)
                .fontColor(CloudThemeToken.textPrimary)
                .width('100%')
              Text('站点和用户名已恢复，登录凭据不会同步，需要各自登录一次。')
                .fontSize(CloudThemeToken.textSizeBody)
                .fontColor(CloudThemeToken.textSecondary)
                .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            RestoredCloudAccounts({ profiles: this.restoredProfiles })
          }

          if (DEBUG) {
            Column({ space: CloudThemeToken.spacingMd }) {
              Text('开发验证 · 只读')
                .fontSize(CloudThemeToken.textSizeLarge)
                .fontColor(CloudThemeToken.textPrimary)
              Text('“验证账号与云目录”只读不落库；“恢复账号资料到本机”会把云端快照合并进本机资料库并显示在上方。')
                .fontSize(CloudThemeToken.textSizeBody)
                .fontColor(CloudThemeToken.textSecondary)
              Button(this.probeBusy ? '处理中…' : '验证账号与云目录')
                .enabled(!this.probeBusy)
                .onClick(() => { this.verifyCloudRead(); })
              Text('测试快照只写合成资料（example.com），归属绑定当前系统账号，只占用你自己的云空间。')
                .fontSize(CloudThemeToken.textSizeBody)
                .fontColor(CloudThemeToken.textSecondary)
              Button(this.probeBusy ? '处理中…' : '恢复账号资料到本机')
                .enabled(!this.probeBusy)
                .onClick(() => { this.restoreIntoProfiles(); })
              Row({ space: CloudThemeToken.spacingMd }) {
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
              if (this.probeMessage.length > 0) {
                Text(this.probeMessage)
                  .fontSize(CloudThemeToken.textSizeBody)
                  .fontColor(CloudThemeToken.textSecondary)
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(CloudThemeToken.spacingPanel)
            .backgroundColor(CloudThemeToken.surface)
            .borderRadius(CloudThemeToken.cardRadius)
          }

          Text('账号密码和登录凭据不会同步。相册自动备份、应用锁和本机下载任务保持设备独立。')
            .fontSize(CloudThemeToken.textSizeBody)
            .fontColor(CloudThemeToken.textSecondary)
            .width('100%')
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

  @Builder private feature(title: string, description: string) {
    Column({ space: CloudThemeToken.spacingSm }) {
      Text(title)
        .fontSize(CloudThemeToken.textSizeLarge)
        .fontWeight(FontWeight.Medium)
        .fontColor(CloudThemeToken.textPrimary)
      Text(description)
        .fontSize(CloudThemeToken.textSizeBody)
        .fontColor(CloudThemeToken.textSecondary)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
