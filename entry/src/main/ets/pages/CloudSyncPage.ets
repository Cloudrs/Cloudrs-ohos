import { CommonTitle } from '../components/CommonTitle';
import { RestoredCloudAccounts } from '../components/RestoredCloudAccounts';
import { CloudAccountProfile } from '../model/cloudsync/CloudAccountProfile';
import { CloudThemeToken } from '../model/CloudTheme';
import Constant from '../model/Constant';
import { DEBUG } from 'BuildProfile';
import { common, ApplicationStateChangeCallback } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CloudRestoreProbe } from '../model/cloudsync/CloudRestoreProbe';
import { CloudDiagnosticProfiles } from '../model/cloudsync/CloudDiagnosticProfiles';
import { HuaweiCloudIdentity } from '../utils/cloudsync/HuaweiCloudIdentity';
import { CloudProfileFileReader } from '../utils/cloudsync/CloudProfileFileReader';
import { CloudProfileFileWriter } from '../utils/cloudsync/CloudProfileFileWriter';
import { showCloudConfirmDialog } from '../utils/CloudDialogUtil';
import appLogger from '../utils/AppLogger';

@Component
export struct CloudSyncPage {
  @StorageProp(Constant.NAV_BOTTOM_RECT_HEIGHT) bottomRectHeight: number = 0;
  // Filled by the verified-owner restore coordinator in the cloud-service integration batch.
  // Never read an arbitrary owner from preferences or substitute a local/demo account here.
  @Prop restoredProfiles: CloudAccountProfile[] = [];
  @State private probeBusy: boolean = false;
  @State private probeMessage: string = '';
  private probe: CloudRestoreProbe = new CloudRestoreProbe();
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
            Text('恢复的账号')
              .fontSize(CloudThemeToken.textSizeLarge)
              .fontColor(CloudThemeToken.textPrimary)
              .width('100%')
            RestoredCloudAccounts({ profiles: this.restoredProfiles })
          }

          if (DEBUG) {
            Column({ space: CloudThemeToken.spacingMd }) {
              Text('开发验证 · 只读')
                .fontSize(CloudThemeToken.textSizeLarge)
                .fontColor(CloudThemeToken.textPrimary)
              Text('检查系统华为账号并读取应用专属测试资料。读取不会上传、删除或导入账号。')
                .fontSize(CloudThemeToken.textSizeBody)
                .fontColor(CloudThemeToken.textSecondary)
              Button(this.probeBusy ? '处理中…' : '验证账号与云目录')
                .enabled(!this.probeBusy)
                .onClick(() => { this.verifyCloudRead(); })
              Text('测试快照只写合成资料（example.com），归属绑定当前系统账号，只占用你自己的云空间。')
                .fontSize(CloudThemeToken.textSizeBody)
                .fontColor(CloudThemeToken.textSecondary)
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
