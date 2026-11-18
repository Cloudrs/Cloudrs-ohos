import Constant from '../model/Constant';
import { LoginParam } from '../model/net/LoginParam';
import { FileSearchParam, ImagePreview, PhotoLocalPreviewParam, TextPreviewParam, VideoPreview } from '../model/Params';
import { CloudThemeToken } from '../model/CloudTheme';
import { CloudMaterial } from '../model/CloudMaterial';
import { CloudRouter, UserSwitchResult } from '../utils/CloudRouter';
import { AppBoot } from '../utils/AppBoot';
import { HomePage } from './HomePage';
import { LoginPage } from './LoginPage';
import { ImagePreviewPage } from './ImagePreview';
import { VideoPreviewPage } from './VideoPreview';
import { TextPreviewPage } from './TextPreview';
import { CloudSyncPage } from './CloudSyncPage';
import { SettingsPage } from './SettingsPage';
import { AccountSecurityPage } from './AccountSecurityPage';
import { PhotoBackupPage } from './PhotoBackupPage';
import { FileSearchPage } from './FileSearchPage';
import { PhotoLocalPreviewPage } from './PhotoLocalPreview';
import { WindowControls } from '../components/WindowControls';
import { TabId } from '../model/TabData';
import { window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import AppLogger from '../utils/AppLogger';
import { initToastUiContext, showToastTips, ToastType } from '../utils/ToastUtil';
import { ContinuationCenter, VideoContinuationState } from '../utils/ContinuationCenter';
import { showCloudConfirmDialog, showCloudNoticeDialog } from '../utils/CloudDialogUtil';

@Entry
@Component
struct Index {
  private pathStack: NavPathStack = new NavPathStack();
  @State rootPage: string = '';
  @State rootLoginParam: LoginParam = new LoginParam(false, Constant.HOME_PAGE);
  @State overlayPage: string = '';
  @StorageProp(Constant.WINDOW_CONTROLS_CUSTOM) windowControlsCustom: boolean = false;
  @StorageProp(Constant.HOME_TAB_INDEX) homeTabIndex: number = TabId.FILES;
  @StorageProp(Constant.WINDOW_WIDTH_VP) windowWidthVp: number = 0;
  @State fileSearchVisible: boolean = false;
  @State imagePreviewParam: ImagePreview = new ImagePreview('', '', '');
  @State videoPreviewParam: VideoPreview = new VideoPreview('', '', '');
  @State textPreviewParam: TextPreviewParam = new TextPreviewParam('', '', 0);
  @State fileSearchParam: FileSearchParam = new FileSearchParam();
  @State photoLocalPreviewParam: PhotoLocalPreviewParam = new PhotoLocalPreviewParam([], 0, false);
  private startPageScheduled: boolean = false;
  @State restoredAccountLoginParam: LoginParam = new LoginParam();
  private mainWindow: window.Window | undefined = undefined;
  private windowSizeListener: ((size: window.Size) => void) | undefined = undefined;
  private keyboardHeightListener: ((heightPx: number) => void) | undefined = undefined;

  aboutToAppear(): void {
    // 触一下，把「本机走哪条材质路径」记进启动日志
    CloudMaterial.supported;
    CloudMaterial.logDiagnostics();
    initToastUiContext(this.getUIContext());
    this.setupWindowMetrics();
    CloudRouter.init(
      this.pathStack,
      (pageUrl: string, param: Object) => {
        if (pageUrl === Constant.LOGIN_PAGE) {
          this.rootLoginParam = param as LoginParam;
        }
        this.rootPage = pageUrl;
      },
      (pageUrl: string, param: Object) => {
        if (pageUrl === Constant.IAMGE_PREVIEW_PAGE) {
          this.imagePreviewParam = param as ImagePreview;
        } else if (pageUrl === Constant.VIDEO_PREVIEW_PAGE) {
          this.videoPreviewParam = param as VideoPreview;
        } else if (pageUrl === Constant.TEXT_PREVIEW_PAGE) {
          this.textPreviewParam = param as TextPreviewParam;
        } else if (pageUrl === Constant.FILE_SEARCH_PAGE) {
          this.fileSearchParam = param as FileSearchParam;
        } else if (pageUrl === Constant.PHOTO_LOCAL_PREVIEW_PAGE) {
          this.photoLocalPreviewParam = param as PhotoLocalPreviewParam;
        } else if (pageUrl === Constant.RESTORED_ACCOUNT_LOGIN_PAGE) {
          this.restoredAccountLoginParam = param as LoginParam;
        }
        if (pageUrl === Constant.FILE_SEARCH_PAGE) {
          this.fileSearchVisible = true;
        } else if (pageUrl.length === 0) {
          this.fileSearchVisible = false;
        }
        this.overlayPage = pageUrl;
      }
    );
    // 热启动接续走 onNewWant，那时本组件早已建好，由中枢回调驱动恢复
    ContinuationCenter.setRestoreHandler(() => {
      this.restoreContinuation();
    });
    if (!this.startPageScheduled) {
      this.startPageScheduled = true;
      // 登录态判定依赖 UserDatabase，等首帧后的延迟初始化完成再决策启动页
      AppBoot.whenReady().then(() => {
        if (ContinuationCenter.hasPendingRestore()) {
          this.restoreContinuation();
          return;
        }
        if (this.pathStack.size() === 0) {
          CloudRouter.showStartPage();
        }
        // 冷启动接续被判不兼容：界面就绪后才告知得到
        this.noticeContinuationIncompatible();
      });
    }
  }

  /**
   * 恢复接续过来的视频播放。
   * 直链是短时效签名地址，不跨设备传递，这里只带 fileId 让对端自己重新取；
   * 前提是对端已登录同一站点的同一账号。账号对不上时挂起接续、引导登录，
   * 登录成功后由 CloudRouter.goAfterLogin 回调本方法续播。
   */
  /**
   * 告知"对端版本更新、本机读不懂载荷"。
   * 这条提示不能在 acceptPayload 当场弹——那时应用正被系统拉起、窗口还在切换，
   * toast/弹窗都出不来，只能等界面就绪后补。
   */
  private noticeContinuationIncompatible(): void {
    if (!ContinuationCenter.consumeIncompatibleNotice()) {
      return;
    }
    showCloudNoticeDialog(this.getUIContext(), {
      title: '无法接续',
      message: '发起接续的设备上应用版本较新，请将本机应用升级到相同版本后重试。'
    });
  }

  private restoreContinuation(): void {
    // 热启动接续走这里，不兼容的告知也要能弹出来
    this.noticeContinuationIncompatible();
    const state: VideoContinuationState | undefined = ContinuationCenter.peekPendingRestore();
    if (!state) {
      return;
    }
    // 站点地址缺失时不能只按用户名匹配：UserDatabase 会退化成模糊命中，
    // 可能切到同名的另一个站点账号，拿着本站 fileId 去别的站取直链
    if (state.siteUrl.length === 0 || state.userName.length === 0) {
      AppLogger.warn('Index', 'continuation payload missing account identity, give up');
      ContinuationCenter.consumePendingRestore();
      showToastTips('接续信息不完整，已取消接续', ToastType.Warn);
      CloudRouter.showStartPage();
      return;
    }

    const switchResult = CloudRouter.switchToUserSilently(state.userName, state.siteUrl);
    if (switchResult === UserSwitchResult.Ok) {
      ContinuationCenter.consumePendingRestore();
      AppLogger.info('Index',
        `restore continuation fileId=${state.fileId} time=${Math.floor(state.currentTime)}`);
      CloudRouter.replaceRoot(Constant.HOME_PAGE);
      CloudRouter.push(Constant.VIDEO_PREVIEW_PAGE, new VideoPreview(
        state.fileName, state.fileId, state.fileExtension, state.sharePath,
        state.currentTime, state.isPlaying));
      return;
    }

    // 已引导过一轮仍对不上：用户登的是别的账号。静默保持挂起，
    // 等他哪次切到接续来源账号再续播，别反复弹提示打扰
    if (ContinuationCenter.isAwaitingLogin()) {
      AppLogger.info('Index',
        `continuation still pending: user=${state.userName} result=${switchResult}`);
      return;
    }

    AppLogger.info('Index',
      `continuation pending login: user=${state.userName} result=${switchResult}`);
    ContinuationCenter.markAwaitingLogin();

    // 本机已登着别的账号：不抢占它，也不能只弹个 toast 就把用户丢在原界面——
    // 用户点了接续却什么都没发生，且无从知道该登哪个站点。明确询问，让他自己决定。
    // （直接 replaceRoot 到登录页不行：登录页没有返回出口，返回键会直接退出应用）
    if (CloudRouter.hasActiveSession()) {
      CloudRouter.replaceRoot(Constant.HOME_PAGE);
      showCloudConfirmDialog(this.getUIContext(), {
        title: '继续播放接续内容',
        message: `《${state.fileName}》来自账号 ${state.userName}（${state.siteUrl}）。本机当前登录的是其他账号，登录后将自动续播。`,
        confirmText: '去登录',
        cancelText: '暂不',
        onConfirm: () => {
          CloudRouter.replaceRoot(Constant.LOGIN_PAGE,
            new LoginParam(false, Constant.HOME_PAGE, state.siteUrl, state.userName));
        },
        onCancel: () => {
          ContinuationCenter.consumePendingRestore();
        }
      });
      return;
    }

    showToastTips(switchResult === UserSwitchResult.Expired
      ? '接续来源账号登录已过期，重新登录后自动续播'
      : '接续需要先登录该账号，登录后自动续播', ToastType.Warn);
    // 预填站点与用户名，登录成功后 goAfterLogin 会回调本方法完成续播
    CloudRouter.replaceRoot(Constant.LOGIN_PAGE,
      new LoginParam(false, Constant.HOME_PAGE, state.siteUrl, state.userName));
  }

  aboutToDisappear(): void {
    ContinuationCenter.setRestoreHandler(undefined);
    if (this.mainWindow && this.windowSizeListener) {
      try {
        this.mainWindow.off('windowSizeChange', this.windowSizeListener);
      } catch (_) {
      }
    }
    if (this.mainWindow && this.keyboardHeightListener) {
      try {
        this.mainWindow.off('keyboardHeightChange', this.keyboardHeightListener);
      } catch (_) {
      }
    }
    this.mainWindow = undefined;
    this.windowSizeListener = undefined;
    this.keyboardHeightListener = undefined;
  }

  private setupWindowMetrics(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (!context) {
      return;
    }
    window.getLastWindow(context).then((win) => {
      this.mainWindow = win;
      this.publishWindowSize();
      const listener: (size: window.Size) => void = (size: window.Size) => {
        this.publishWindowSize(size);
      };
      this.windowSizeListener = listener;
      try {
        win.on('windowSizeChange', listener);
      } catch (err) {
        AppLogger.warn('Index', `register windowSizeChange failed: ${(err as Error)?.message ?? err}`);
      }
      // 键盘高度进 AppStorage，输入类弹窗据此手动避让（bindSheet 单挡 FIT_CONTENT 时系统避让只保证光标可见）
      const kbListener: (heightPx: number) => void = (heightPx: number) => {
        AppStorage.setOrCreate(Constant.KEYBOARD_HEIGHT_VP, this.getUIContext().px2vp(heightPx));
      };
      this.keyboardHeightListener = kbListener;
      try {
        win.on('keyboardHeightChange', kbListener);
      } catch (err) {
        AppLogger.warn('Index', `register keyboardHeightChange failed: ${(err as Error)?.message ?? err}`);
      }
    }).catch((err: Error) => {
      AppLogger.warn('Index', `getLastWindow failed: ${err.message}`);
    });
  }

  private publishWindowSize(size?: window.Size): void {
    if (!this.mainWindow) {
      return;
    }
    try {
      const uiContext = this.getUIContext();
      // 兜底：把 status bar 高度也在这里刷新；EntryAbility 早期可能抛 1300002 走 catch，留下 0
      try {
        const topAreaPx = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM).topRect.height;
        const topAreaVp = uiContext.px2vp(topAreaPx);
        if (topAreaVp > 0) {
          AppStorage.setOrCreate(Constant.SYSTEM_TOP_RECT_HEIGHT, topAreaVp);
        }
        const bottomAreaPx = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR).bottomRect.height;
        const bottomAreaVp = uiContext.px2vp(bottomAreaPx);
        if (bottomAreaVp > 0) {
          AppStorage.setOrCreate(Constant.NAV_BOTTOM_RECT_HEIGHT, bottomAreaVp);
        }
      } catch (_) {
      }
      let widthPx: number;
      let heightPx: number;
      if (size) {
        widthPx = size.width;
        heightPx = size.height;
      } else {
        const props = this.mainWindow.getWindowProperties();
        widthPx = props.windowRect.width;
        heightPx = props.windowRect.height;
      }
      const heightVp = uiContext.px2vp(heightPx);
      let widthVp = uiContext.px2vp(widthPx);
      // 2in1 上窗口含两侧装饰条（约 5.4vp x 2），扣掉才能得到真实内容宽
      if (deviceInfo.deviceType === '2in1') {
        widthVp = widthVp - 2 * CloudThemeToken.twoInOneDecorPaddingVp;
      }
      // 2in1 设备 PC 风格，达到 lg 阈值就直接进入 xl 布局（带文字侧边栏 + 居中 sheet）
      // 平板/折叠屏继续按宽度断点，因为它们在 lg 段更适合紧凑图标导航
      const rawWidthVp = widthVp;
      if (deviceInfo.deviceType === '2in1' && widthVp >= CloudThemeToken.breakpointLg) {
        widthVp = Math.max(widthVp, CloudThemeToken.breakpointXl);
      }
      const bp = CloudThemeToken.getBreakpoint(widthVp);
      AppStorage.setOrCreate(Constant.WINDOW_WIDTH_VP, widthVp);
      AppStorage.setOrCreate(Constant.WINDOW_HEIGHT_VP, heightVp);
      AppStorage.setOrCreate(Constant.LAYOUT_MODE, bp);
      AppLogger.info('Index',
        `window metrics rawWidthVp=${rawWidthVp.toFixed(1)} effectiveWidthVp=${widthVp.toFixed(1)} heightVp=${heightVp.toFixed(1)} bp=${bp} deviceType=${deviceInfo.deviceType}`);
    } catch (err) {
      AppLogger.warn('Index', `publishWindowSize failed: ${(err as Error)?.message ?? err}`);
    }
  }

  onBackPress(): boolean {
    if (CloudRouter.hasOverlay()) {
      CloudRouter.pop();
      return true;
    }
    if (this.pathStack.size() > 0) {
      return false;
    }
    if (this.rootPage === Constant.LOGIN_PAGE) {
      // 切到过期账号会把用户送到登录页，但原来那个有效账号并没被动；
      // 此时返回键应该退回首页，而不是直接退出应用。
      if (CloudRouter.hasActiveSession()) {
        CloudRouter.replaceRoot(Constant.HOME_PAGE);
        return true;
      }
      return CloudRouter.handleExitBack(this.getUIContext());
    }
    return CloudRouter.handleHomeBack(this.getUIContext());
  }

  build() {
    Stack() {
      Navigation(this.pathStack) {
        this.rootBuilder()
      }
      .width('100%')
      .height('100%')
      .mode(NavigationMode.Stack)
      .navBarWidth('100%')
      .hideTitleBar(true)
      .hideToolBar(true)
      .hideBackButton(true)
      .navDestination((name: string, param: Object) => {
        this.destinationBuilder(name, param);
      })
      // 二级页滑入时底下的页面联动左移
      .translate({ x: this.isSlideOverlayVisible() ? -this.windowWidthVp * CloudThemeToken.pageSlideUnderlayShift : 0 })
      .animation({ duration: CloudThemeToken.pageSlideDuration, curve: Curve.Friction })

      // 二级页滑入时压暗底下的页面；不拦截触摸
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(Color.Black)
        .opacity(this.isSlideOverlayVisible() ? CloudThemeToken.pageSlideUnderlayDim : 0)
        .animation({ duration: CloudThemeToken.pageSlideDuration, curve: Curve.Friction })
        .hitTestBehavior(HitTestMode.None)

      this.overlayBuilder()

      // 2in1 自绘窗口三键：叠在所有页面与覆盖层之上，各页标题栏右侧已按 TITLE_BUTTON_INSET_END 让位
      if (this.windowControlsCustom) {
        WindowControls({
          hideInFullScreen: this.overlayPage === Constant.VIDEO_PREVIEW_PAGE,
          showDivider: this.windowControlsDividerVisible()
        })
          .position({ top: 0, right: 0 })
          .zIndex(CloudThemeToken.overlayZIndex + 1)
      }
    }
    .width('100%')
    .height('100%')
  }


  // 窗口三键左侧紧挨着页面自己的标题栏按钮时才显示分隔竖线：
  // 文件/相册/下载 Tab、搜索、图片与文本预览有按钮；我的、登录、视频与本地照片预览没有
  private windowControlsDividerVisible(): boolean {
    if (this.overlayPage.length > 0) {
      return this.overlayPage === Constant.IAMGE_PREVIEW_PAGE || this.overlayPage === Constant.TEXT_PREVIEW_PAGE ||
        this.overlayPage === Constant.FILE_SEARCH_PAGE;
    }
    if (this.rootPage !== Constant.HOME_PAGE) {
      return false;
    }
    return this.homeTabIndex !== TabId.MINE;
  }

  // 走整页滑入转场的覆盖层是否在屏上；图片、视频、本地照片预览有各自的进出方式，不在此列。
  // 原先这些页面是淡入 + 右移 40vp，淡入过程中新页半透明，底下我的页的白卡片会透出来、看起来闪一下
  private isSlideOverlayVisible(): boolean {
    return this.fileSearchVisible || this.overlayPage === Constant.TEXT_PREVIEW_PAGE ||
      this.overlayPage === Constant.SETTINGS_PAGE || this.overlayPage === Constant.ACCOUNT_SECURITY_PAGE ||
      this.overlayPage === Constant.PHOTO_BACKUP_PAGE || this.overlayPage === Constant.CLOUD_SYNC_PAGE ||
      this.overlayPage === Constant.RESTORED_ACCOUNT_LOGIN_PAGE;
  }

  private pageSlideTransition(): TransitionEffect {
    return TransitionEffect.translate({ x: this.windowWidthVp })
      .animation({ duration: CloudThemeToken.pageSlideDuration, curve: Curve.Friction });
  }

  @Builder rootBuilder() {
    if (this.rootPage === Constant.LOGIN_PAGE) {
      LoginPage({ routeParam: this.rootLoginParam })
    } else if (this.rootPage === Constant.HOME_PAGE) {
      HomePage()
    } else {
      Stack()
        .width('100%')
        .height('100%')
        .backgroundColor(CloudThemeToken.background)
    }
  }

  @Builder overlayBuilder() {
    // 搜索页作为预览的父覆盖层时保持挂载，返回预览即可恢复原关键词、
    // 搜索范围、结果、滚动位置和多选状态。
    if (this.fileSearchVisible) {
      FileSearchPage({ routeParam: this.fileSearchParam })
        .width('100%')
        .height('100%')
        .transition(this.pageSlideTransition())
        .zIndex(CloudThemeToken.overlayZIndex)
    }

    if (this.overlayPage === Constant.IAMGE_PREVIEW_PAGE) {
      ImagePreviewPage({ routeParam: this.imagePreviewParam })
        .zIndex(CloudThemeToken.overlayZIndex)
    } else if (this.overlayPage === Constant.VIDEO_PREVIEW_PAGE) {
      VideoPreviewPage({ routeParam: this.videoPreviewParam })
        .zIndex(CloudThemeToken.overlayZIndex)
    } else if (this.overlayPage === Constant.TEXT_PREVIEW_PAGE) {
      TextPreviewPage({ routeParam: this.textPreviewParam })
        .width('100%')
        .height('100%')
        .transition(this.pageSlideTransition())
        .zIndex(CloudThemeToken.overlayZIndex)
    } else if (this.overlayPage === Constant.CLOUD_SYNC_PAGE) {
      CloudSyncPage()
        .width('100%')
        .height('100%')
        .transition(this.pageSlideTransition())
        .zIndex(CloudThemeToken.overlayZIndex)
    } else if (this.overlayPage === Constant.RESTORED_ACCOUNT_LOGIN_PAGE) {
      this.restoredLoginBuilder(this.restoredAccountLoginParam)
    } else if (this.overlayPage === Constant.SETTINGS_PAGE) {
      SettingsPage()
        .width('100%')
        .height('100%')
        .transition(this.pageSlideTransition())
        .zIndex(CloudThemeToken.overlayZIndex)
    } else if (this.overlayPage === Constant.ACCOUNT_SECURITY_PAGE) {
      AccountSecurityPage()
        .width('100%')
        .height('100%')
        .transition(this.pageSlideTransition())
        .zIndex(CloudThemeToken.overlayZIndex)
    } else if (this.overlayPage === Constant.PHOTO_BACKUP_PAGE) {
      PhotoBackupPage()
        .width('100%')
        .height('100%')
        .transition(this.pageSlideTransition())
        .zIndex(CloudThemeToken.overlayZIndex)
    } else if (this.overlayPage === Constant.PHOTO_LOCAL_PREVIEW_PAGE) {
      PhotoLocalPreviewPage({ routeParam: this.photoLocalPreviewParam })
        .width('100%')
        .height('100%')
        .zIndex(CloudThemeToken.overlayZIndex)
    }
  }

  // LoginPage 自带 HdsNavigation MINI 标题栏（含返回键），这里不再包标题
  @Builder restoredLoginBuilder(param: LoginParam) {
    LoginPage({ routeParam: param, showCloudRestoreEntry: false })
      .width('100%')
      .height('100%')
      .backgroundColor(CloudThemeToken.background)
      .zIndex(CloudThemeToken.overlayZIndex)
  }

  @Builder destinationBuilder(name: string, param: Object) {
    if (name === Constant.IAMGE_PREVIEW_PAGE) {
      NavDestination() {
        Stack() {
          ImagePreviewPage({ routeParam: param as ImagePreview })
        }
        .width('100%')
        .height('100%')
        .backgroundColor(CloudThemeToken.background)
      }
      .hideTitleBar(true)
      .width('100%')
      .height('100%')
      .backgroundColor(CloudThemeToken.background)
    } else if (name === Constant.VIDEO_PREVIEW_PAGE) {
      NavDestination() {
        Stack() {
          VideoPreviewPage({ routeParam: param as VideoPreview })
        }
        .width('100%')
        .height('100%')
        .backgroundColor(CloudThemeToken.background)
      }
      .hideTitleBar(true)
      .width('100%')
      .height('100%')
      .backgroundColor(CloudThemeToken.background)
    } else if (name === Constant.TEXT_PREVIEW_PAGE) {
      NavDestination() {
        Stack() {
          TextPreviewPage({ routeParam: param as TextPreviewParam })
        }
        .width('100%')
        .height('100%')
        .backgroundColor(CloudThemeToken.background)
      }
      .hideTitleBar(true)
      .width('100%')
      .height('100%')
      .backgroundColor(CloudThemeToken.background)
      // 有未保存修改时由页面拦下，overlay 形态走 Index.onBackPress → CloudRouter.pop
      .onBackPressed(() => {
        return CloudRouter.interceptBack();
      })
    } else if (name === Constant.CLOUD_SYNC_PAGE) {
      NavDestination() {
        CloudSyncPage()
      }
      .hideTitleBar(true)
      .backgroundColor(CloudThemeToken.background)
    } else if (name === Constant.RESTORED_ACCOUNT_LOGIN_PAGE) {
      NavDestination() {
        this.restoredLoginBuilder(param as LoginParam)
      }
      .hideTitleBar(true)
      .backgroundColor(CloudThemeToken.background)
    } else if (name === Constant.SETTINGS_PAGE) {
      NavDestination() {
        Stack() {
          SettingsPage()
        }
        .width('100%')
        .height('100%')
        .backgroundColor(CloudThemeToken.background)
      }
      .hideTitleBar(true)
      .width('100%')
      .height('100%')
      .backgroundColor(CloudThemeToken.background)
    } else if (name === Constant.ACCOUNT_SECURITY_PAGE) {
      NavDestination() {
        Stack() {
          AccountSecurityPage()
        }
        .width('100%')
        .height('100%')
        .backgroundColor(CloudThemeToken.background)
      }
      .hideTitleBar(true)
      .width('100%')
      .height('100%')
      .backgroundColor(CloudThemeToken.background)
    } else if (name === Constant.PHOTO_BACKUP_PAGE) {
      NavDestination() {
        Stack() {
          PhotoBackupPage()
        }
        .width('100%')
        .height('100%')
        .backgroundColor(CloudThemeToken.background)
      }
      .hideTitleBar(true)
      .width('100%')
      .height('100%')
      .backgroundColor(CloudThemeToken.background)
    } else if (name === Constant.FILE_SEARCH_PAGE) {
      NavDestination() {
        Stack() {
          FileSearchPage({ routeParam: param as FileSearchParam })
        }
        .width('100%')
        .height('100%')
        .backgroundColor(CloudThemeToken.surface)
      }
      .hideTitleBar(true)
      .width('100%')
      .height('100%')
      .backgroundColor(CloudThemeToken.surface)
    } else if (name === Constant.PHOTO_LOCAL_PREVIEW_PAGE) {
      NavDestination() {
        Stack() {
          PhotoLocalPreviewPage({ routeParam: param as PhotoLocalPreviewParam })
        }
        .width('100%')
        .height('100%')
        .backgroundColor(CloudThemeToken.previewBackground)
      }
      .hideTitleBar(true)
      .width('100%')
      .height('100%')
      .backgroundColor(CloudThemeToken.previewBackground)
    } else {
      NavDestination() {
        Stack() {
          HomePage()
        }
        .width('100%')
        .height('100%')
        .backgroundColor(CloudThemeToken.background)
      }
      .hideTitleBar(true)
      .width('100%')
      .height('100%')
      .backgroundColor(CloudThemeToken.background)
      .onBackPressed(() => {
        return CloudRouter.handleHomeBack(this.getUIContext());
      })
    }
  }
}
