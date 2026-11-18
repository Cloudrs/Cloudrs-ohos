import { CloudBreakpoint } from '../utils/BreakpointType'

export class CloudThemeToken {
  static readonly zero: number = 0
  static readonly lineWidth: number = 1
  static readonly searchBorderWidth: number = 1.5
  static readonly strongLineWidth: number = 2
  static readonly inputFocusLineWidth: number = 1.5
  static readonly halfDivisor: number = 2
  static readonly hairlinePx: number = 1
  static readonly strongProgressStrokeWidth: number = 4
  static readonly storageProgressStrokeWidth: number = 10
  static readonly textSizeTiny: number = 10
  static readonly textSizeMicro: number = 11
  static readonly textSizeSmall: number = 12
  static readonly textSizeSmallPlus: number = 13
  static readonly textSizeBody: number = 14
  static readonly textSizeBodyPlus: number = 15
  static readonly textSizeLarge: number = 16
  static readonly textSizeLargePlus: number = 17
  static readonly textSizeTitle: number = 18
  static readonly textSizeHeadline: number = 20
  static readonly textSizeHero: number = 22
  static readonly textSizeDisplay: number = 24
  /** 让读数本身成为主角的字号，用于进度这类"只此一个数字"的场合 */
  static readonly textSizeMetric: number = 34
  static readonly spacingTiny: number = 3
  static readonly spacingXs: number = 4
  static readonly spacingSm: number = 5
  static readonly spacingMd: number = 6
  static readonly spacingLg: number = 7
  static readonly spacingXl: number = 8
  static readonly spacingCard: number = 10
  static readonly spacingSection: number = 12
  static readonly spacingPanel: number = 14
  static readonly spacingPage: number = 16
  static readonly spacingSheetTop: number = 18
  static readonly spacingSheetHorizontal: number = 20
  static readonly spacingSheetBottom: number = 28
  static readonly iconXs: number = 12
  static readonly iconSm: number = 14
  static readonly iconMd: number = 16
  static readonly iconLg: number = 18
  static readonly iconXl: number = 20
  static readonly icon2xl: number = 22
  static readonly icon3xl: number = 24
  static readonly icon4xl: number = 28
  static readonly iconBoxXs: number = 30
  static readonly iconBoxSm: number = 36
  static readonly iconBoxMd: number = 38
  static readonly iconBoxLg: number = 40
  static readonly iconBoxXl: number = 44
  static readonly iconBox2xl: number = 48
  static readonly iconBox3xl: number = 52
  static readonly rowHeightSm: number = 34
  static readonly rowHeightMd: number = 36
  static readonly rowHeightLg: number = 38
  static readonly rowHeightXl: number = 44
  static readonly rowHeight2xl: number = 48
  static readonly rowHeight3xl: number = 50
  static readonly rowHeight4xl: number = 52
  static readonly rowHeight5xl: number = 58
  // HDS MINI 标题栏按钮的居中基准行高（实测其返回/菜单键中心距窗口顶 28vp）；
  // 2in1 自绘的顶行（窗口三键、侧栏品牌行/折叠键、我的/下载页标题行）按它居中，才能与 HDS 按钮齐平
  static readonly titleRowHeight: number = 56
  // 相册页标题旁备份状态胶囊
  static readonly backupPillHeight: number = 28
  static readonly backupPillDotSize: number = 6
  static readonly backupPillRingStroke: number = 2
  static readonly cardHeightSm: number = 64
  static readonly cardHeightMd: number = 70
  static readonly cardHeightLg: number = 76
  static readonly cardHeightXl: number = 92
  static readonly cardHeight2xl: number = 96
  static readonly cardHeight3xl: number = 104
  static readonly avatarLargeSize: number = 64
  static readonly panelLargeSize: number = 96
  static readonly percentageFull: number = 100
  static readonly percentageAlmostFull: number = 99
  static readonly squareAspectRatio: number = 1
  static readonly controlRadiusSm: number = 8
  static readonly controlRadiusMd: number = 10
  static readonly controlRadiusLg: number = 12
  // 输入框圆角：与半模态里的按钮（controlRadiusLg）一致，不做胶囊
  static readonly inputRadius: number = 12
  static readonly controlRadiusXl: number = 14
  static readonly controlRadiusRoundMd: number = 18
  static readonly controlRadiusRoundLg: number = 19
  static readonly controlRadiusRoundXl: number = 26
  static readonly pageTopPadding: number = 20
  static readonly pageBottomPadding: number = 20
  static readonly tabContentBottomGap: number = 10
  static readonly tabContentBottomPadding: number = 32
  static readonly refreshOffset: number = 77
  static readonly refreshShadowRadius: number = 12
  static readonly refreshShadowOffsetY: number = 4
  static readonly sheetShadowRadius: number = 24
  static readonly sheetShadowOffsetY: number = -8
  static readonly overlayZIndex: number = 100
  static readonly gridGap: number = 7
  static readonly layoutChangeThreshold: number = 1
  static readonly scrollProgressUpdateThreshold: number = 0.01
  static readonly singleColumnTemplate: string = '1fr'
  static readonly singleColumnMaxCount: number = 1
  static readonly fileGridPhoneColumns: number = 2
  static readonly fileGridMediumColumns: number = 3
  static readonly fileGridTabletColumns: number = 4
  static readonly fileGridWideColumns: number = 5
  static readonly fileGridXlColumns: number = 6
  static readonly fileGridXxlColumns: number = 7
  static readonly fileGrid3xlColumns: number = 8
  static readonly fileGrid4xlColumns: number = 9
  static readonly fileNameDisplayMaxLength: number = 28
  static readonly fileNameEdgeSegmentLength: number = 8
  static readonly photoBackupGridPhoneColumns: number = 3
  static readonly photoBackupGridMediumColumns: number = 4
  static readonly photoBackupGridTabletColumns: number = 5
  static readonly photoBackupGridWideColumns: number = 6
  static readonly compactListCachedCount: number = 3
  static readonly fileGridCachedCount: number = 5
  static readonly thinProgressHeight: number = 6
  static readonly storageProgressHeight: number = 8
  static readonly detailSpacerHeight: number = 4
  static readonly mineSelectWidth: number = 70
  static readonly settingGroupRadius: number = 16
  // 设置行线性图标 24vp；有图标时分隔线缩进 = 行左内边距 14 + 图标 24 + 间距 12
  static readonly settingLineIconSize: number = 24
  static readonly settingDividerInsetIcon: number = 50
  // 「我的」存储卡圆环中心「已用」小字
  static readonly storageRingCaptionSize: number = 11
  static readonly settingValueMaxWidth: number = 160
  // 设置 →「文件图标」主题选项：预览图标尺寸、图标间最小间距、选中角标尺寸与探出卡片的距离
  static readonly fileIconPreviewSize: number = 30
  static readonly fileIconPreviewMinGap: number = 8
  static readonly fileIconOptionCheckSize: number = 20
  static readonly fileIconOptionCheckGlyphSize: number = 12
  static readonly fileIconOptionCheckOffset: number = 7
  static readonly fileIconOptionSelected: ResourceColor = $r('app.color.file_icon_option_selected')
  static readonly settingSectionTitleSize: number = 13
  static readonly settingChipRadius: number = 22
  static readonly settingSegmentHeight: number = 32
  static readonly settingSegmentRadius: number = 16
  static readonly qrCodeSize: number = 112
  static readonly defaultAnimationDuration: number = 300
  // 二级页推入（Index 覆盖层）：新页不透明、整页从右侧滑入，底下的页面联动左移并略微压暗
  static readonly pageSlideDuration: number = 400
  static readonly pageSlideUnderlayShift: number = 0.3
  static readonly pageSlideUnderlayDim: number = 0.12
  // 二级页标题栏入场：先内容后标题栏，页面滑到约四分之三时返回键和标题再从屏幕最右侧滑入
  static readonly subPageTitleEnterDelay: number = 160
  static readonly subPageTitleEnterDuration: number = 260
  // 文件页换目录：旧列表先淡到 dirSwitchDimOpacity 并锁点击，超过 dirSwitchLoadingDelay 还没回来才清空出转圈
  // （内网几十毫秒就回来，不闪转圈）；新列表从进入方向（进子目录从右、回上级从左）位移 dirSwitchEnterOffset 滑入并淡入
  static readonly dirSwitchDimOpacity: number = 0.45
  static readonly dirSwitchDimDuration: number = 120
  static readonly dirSwitchLoadingDelay: number = 300
  static readonly dirSwitchEnterOffset: number = 24
  static readonly dirSwitchEnterDuration: number = 260
  static readonly loadingFadeDuration: number = 150
  static readonly fullOpacity: number = 1
  static readonly pressedScale: number = 0.95
  static readonly invisibleOpacity: number = 0.01
  static readonly disabledOpacity: number = 0.45
  static readonly hiddenScale: number = 0
  static readonly primarySegmentIndex: number = 0
  static readonly secondarySegmentIndex: number = 1
  static readonly pagePadding: number = 16
  static readonly sectionGap: number = 16
  static readonly cardRadius: number = 8
  static readonly surfaceRadius: number = 24
  static readonly controlRadius: number = 22
  static readonly inputInnerRadius: number = 0
  static readonly otpCellRadius: number = 10
  static readonly tabBarHeight: number = 78
  static readonly tabBarRadius: number = 32
  static readonly hdsTabBarBottomMargin: number = 0
  static readonly hdsTabBarBlurStyle: BlurStyle = BlurStyle.BACKGROUND_THIN
  static readonly hdsTabBarLightColor: ResourceColor = '#66FFFFFF'
  static readonly hiddenTabBarBottomMargin: number = -120
  static readonly bottomTabBarItemPadding: number = 2
  static readonly twoColumnBreakpoint: number = 520
  static readonly systemTopFallbackHeight: number = 48
  static readonly scaffoldTopPadding: number = 12
  static readonly scaffoldBottomPadding: number = 24
  // 内容容器宽度阈值（TabFiles 文件网格列数切换用，跟窗口断点解耦）
  static readonly tabletBreakpoint: number = 720
  static readonly wideBreakpoint: number = 920
  static readonly contentXlBreakpoint: number = 1000
  static readonly contentXxlBreakpoint: number = 1250
  static readonly content3xlBreakpoint: number = 1500
  static readonly content4xlBreakpoint: number = 1750
  // 窗口宽度断点 - 对齐官方 sm / md / lg / xl
  static readonly breakpointMd: number = 600
  static readonly breakpointLg: number = 840
  static readonly breakpointXl: number = 1440
  // 2in1 窗口左右各占 5.4vp 装饰条，参与断点计算时需扣掉
  static readonly twoInOneDecorPaddingVp: number = 5.4
  // 平板/折叠屏全屏下 status bar 高度的保底值，避免 topRectHeight 拿不到时控制按钮跑到状态栏
  static readonly statusBarFallbackHeight: number = 28
  static readonly iconButtonSize: number = 40
  static readonly hdsIconButtonLightHeight: number = 18
  static readonly hdsIconButtonLightIntensity: number = 0.42
  static readonly hdsIconButtonLightBloom: number = 0.36
  static readonly actionIconSize: number = 22
  static readonly compactIconSize: number = 20
  static readonly titleBarHeight: number = 50
  static readonly topBarTitleSize: number = 28
  static readonly topBarSubtitleSize: number = 13
  static readonly topBarTextGap: number = 4
  static readonly topBarActionGap: number = 8
  static readonly inputHeight: number = 48
  static readonly menuWidth: number = 220
  static readonly menuItemLabelHeight: number = 50
  static readonly transferFileIconSize: number = 40
  static readonly transferStateIconSize: number = 12
  static readonly transferProgressWidth: number = 60
  static readonly transferProgressHeight: number = 30
  static readonly transferListGap: number = 10
  static readonly transferItemGap: number = 10
  static readonly transferItemPadding: number = 10
  static readonly transferTextGap: number = 8
  static readonly transferMetaGap: number = 5
  static readonly transferNameSize: number = 16
  static readonly transferMetaSize: number = 12
  static readonly transferSpeedRightMargin: number = 10
  static readonly transferProgressLabelSize: number = 11
  static readonly transferSwipeActionWidth: number = 72
  static readonly transferSwipeButtonSize: number = 48
  static readonly transferSwipeIconSize: number = 22
  static readonly transferSwipeGap: number = 12
  static readonly sheetActionIconSize: number = 16
  static readonly sheetOptionIconSize: number = 40
  static readonly sheetOptionTileSize: number = 88
  static readonly sheetOptionRowHeight: number = 112
  static readonly uploadSourceRowHeight: number = 72
  static readonly uploadSourceIconBoxSize: number = 46
  static readonly uploadSourceSheetGap: number = 16
  static readonly uploadSourceTitleSize: number = 18
  static readonly uploadSourceListGap: number = 10
  static readonly uploadSourceItemGap: number = 12
  static readonly uploadSourceTextGap: number = 4
  static readonly uploadSourceTitleTextSize: number = 16
  static readonly uploadSourceDescriptionSize: number = 12
  static readonly uploadSourceItemHorizontalPadding: number = 14
  static readonly uploadSourceSheetHorizontalPadding: number = 20
  static readonly uploadSourceSheetTopPadding: number = 18
  static readonly uploadSourceSheetBottomPadding: number = 28
  // 系统半模态标题区：右侧给关闭键让出的宽度比左边距多出的部分（Pura 实测约 48vp）；
  // 自定义标题左侧补上这段，内容才落在整张半模态的正中
  static readonly sheetTitleCloseInset: number = 48
  static readonly sheetConfirmHeight: number = 36
  static readonly pathRowHeight: number = 45
  static readonly pathInnerRowHeight: number = 43
  static readonly pathLabelHeight: number = 32
  static readonly pathFolderIconSize: number = 30
  // 行尾箭头：占 pathChevronWidth 见方的位置，里面是原尺寸的 › （12×24），展开时转 90° 成 ⌄
  static readonly pathChevronWidth: number = 24
  static readonly pathChevronGlyphWidth: number = 12
  static readonly pathChevronGlyphHeight: number = 24
  static readonly pathSheetTitleGap: number = 2
  static readonly pathSheetConfirmTextSize: number = 16
  static readonly pathItemGap: number = 10
  static readonly pathItemNameGap: number = 5
  // 缩进：顶层目录 pathItemBasePadding + pathItemDepthPadding，往下每深一级再加 pathItemLevelIndent
  static readonly pathItemBasePadding: number = 15
  static readonly pathItemDepthPadding: number = 10
  static readonly pathItemLevelIndent: number = 20
  // 展开 / 收起：子目录区域随 animateTo 撑开 / 收拢，子目录行淡入并从上方 pathExpandOffset 滑下；箭头旋转稍快
  static readonly pathExpandDuration: number = 240
  static readonly pathExpandOffset: number = 6
  static readonly pathChevronRotateDuration: number = 200
  // 展开还没加载过的文件夹：超过这个时间数据还没回来，箭头位置才换成小转圈（内网不闪）
  static readonly pathLoadingSpinnerDelay: number = 200
  // 路径选择的选中行：左右各内缩 pathRowInset 的圆角块，底色 selectedTint；展开子目录加载时箭头位置换成小转圈
  static readonly pathRowInset: number = 8
  static readonly pathRowRadius: number = 12
  // 半模态里的选中态底色：半透明主色浅染，透出材质（路径选择选中行、两步验证当前步骤标签）
  static readonly selectedTint: ResourceColor = $r('app.color.selected_tint')
  static readonly pathRowLoadingSize: number = 16
  static readonly objectItemGap: number = 12
  static readonly objectMetaGap: number = 3
  static readonly objectListIconSize: number = 36
  static readonly objectGridFolderIconSize: number = 40
  static readonly objectGridFileIconSize: number = 56
  static readonly objectVideoPlayButtonSize: number = 40
  static readonly objectVideoPlayIconSize: number = 20
  static readonly objectTextBlockHeight: number = 42
  static readonly objectChevronSize: number = 12
  static readonly objectListRowHeight: number = 58
  static readonly objectGridFolderHeight: number = 54
  static readonly objectGridFileHeight: number = 160
  static readonly objectGridTextHeight: number = 40
  static readonly objectGridGap: number = 10
  static readonly objectHorizontalPadding: number = 12
  static readonly objectGridTextHorizontalPadding: number = 7
  static readonly objectGridTextBottomPadding: number = 5
  static readonly objectMenuTextSize: number = 15
  static readonly objectMenuIconSize: number = 24
  static readonly objectMenuHorizontalPadding: number = 20
  static readonly detailSheetGap: number = 16
  static readonly detailSheetHorizontalPadding: number = 20
  static readonly detailSheetBottomPadding: number = 20
  static readonly detailSheetMinHeight: number = 360
  static readonly logViewerBodyHeight: number = 360
  static readonly textPreviewTextSize: number = 13
  static readonly textPreviewLineHeight: number = 20
  static readonly textPreviewStatusBarHeight: number = 32
  static readonly mdToolbarHeight: number = 52
  static readonly mdToolbarButtonSize: number = 40
  static readonly mdToolbarIconSize: number = 22
  static readonly mdToolbarDividerHeight: number = 24
  static readonly mdToolbarLabelSize: number = 15
  static readonly textPreviewTitleSize: number = 17
  static readonly textPreviewMetaSize: number = 13
  static readonly detailSheetHeaderHeight: number = 44
  static readonly detailSheetSummaryGap: number = 12
  static readonly detailSheetSummaryPadding: number = 14
  static readonly detailSheetIconBoxSize: number = 56
  static readonly detailSheetTextGap: number = 6
  static readonly detailSheetListHorizontalPadding: number = 14
  static readonly detailSheetRowGap: number = 16
  static readonly detailSheetRowHeight: number = 48
  static readonly actionButtonHeight: number = 40
  static readonly actionButtonIconSize: number = 20
  static readonly actionButtonTextSize: number = 15
  static readonly actionButtonContentGap: number = 8
  static readonly actionButtonIconPadding: number = 10
  static readonly actionButtonTextPadding: number = 14
  static readonly emptyStateGap: number = 12
  static readonly emptyStateIconSize: number = 56
  static readonly emptyStateTitleSize: number = 17
  static readonly emptyStateDescriptionSize: number = 13
  static readonly emptyStateDescriptionLineHeight: number = 19
  static readonly emptyStatePrimaryActionHeight: number = 38
  static readonly emptyStateSecondaryActionHeight: number = 34
  static readonly emptyStateSecondaryActionSize: number = 14
  static readonly emptyStatePadding: number = 24
  static readonly sectionHeaderTitleSize: number = 17
  static readonly sectionHeaderCountSize: number = 13
  static readonly sectionHeaderCountGap: number = 8
  static readonly sectionHeaderActionSize: number = 13
  static readonly sectionHeaderActionHeight: number = 32
  static readonly sectionHeaderHeight: number = 36
  static readonly sectionHeaderTopMargin: number = 4
  static readonly glassSurfaceBorderWidth: number = 1
  static readonly commonTitleGap: number = 10
  static readonly commonTitleIconPadding: number = 5
  static readonly commonTitleTextSize: number = 20
  static readonly aboutPageGap: number = 10
  static readonly aboutLogoTopGap: number = 20
  static readonly aboutLogoGap: number = 10
  static readonly aboutLogoSize: number = 100
  static readonly aboutTitleSize: number = 20
  static readonly aboutInfoHorizontalPadding: number = 10
  // 应用名与信息卡之间的间距。半模态里可视高度紧张，这段纯留白压到 16
  static readonly aboutInfoTopMargin: number = 16
  static readonly aboutInfoTitleSize: number = 16
  static readonly aboutInfoTextSize: number = 14
  static readonly aboutInfoRowHeight: number = 50
  static readonly aboutSourceLinkGap: number = 8
  static readonly aboutSourceLinkHeight: number = 28
  static readonly aboutSourceLinkPadding: number = 12
  static readonly aboutSourceLinkRadius: number = 14
  static readonly aboutIcpHeight: number = 12
  // 备案号与信息卡之间的保底间距：内容超出可滚时撑开的 Blank 会塌成 0，
  // 只剩 aboutPageGap 会让两者贴在一起
  static readonly aboutIcpTopGap: number = 12
  static readonly filesHeaderGap: number = 10
  static readonly filesHeaderPadding: number = 10
  static readonly filesHeaderActionWidth: number = 100
  static readonly filesHeaderIconPadding: number = 10
  static readonly filesHeaderBackIconPadding: number = 5
  static readonly filesHeaderBadgeSize: number = 12
  static readonly filesHeaderCollapsedContentLift: number = 10
  static readonly filesHeaderZIndex: number = 5
  static readonly filesHeaderTransitionDuration: number = 200
  static readonly filesTransportContentTopMargin: number = 10
  static readonly filesTransportPaddingBottom: number = 20
  static readonly filesSegmentWidth: number = 160
  // 传输进度半模态标题行里的下载 / 上传分段：比离线下载页的宽、高一些，便于点按（高约 40vp）
  static readonly transferSegmentWidth: number = 240
  static readonly transferSegmentButtonPaddingVertical: number = 10
  static readonly filesTitleMainSize: number = 22
  static readonly filesTitleSubtitleSize: number = 12
  static readonly filesTitleTextHeight: number = 44
  static readonly filesTitleActionGap: number = 8
  static readonly filesTitleActionIconSize: number = 18
  static readonly filesTitleHorizontalPadding: number = 20
  static readonly filesTitleBarContentOffsetY: number = 2
  static readonly filesTitleHeight: number = 56
  static readonly filesGridTopGap: number = 4
  static readonly aria2CreateGap: number = 15
  static readonly aria2InputHeight: number = 200
  static readonly aria2InputPadding: number = 12
  static readonly aria2PathGap: number = 10
  static readonly aria2PathIconSize: number = 24
  static readonly aria2PathTextSize: number = 16
  static readonly aria2PathPadding: number = 14
  static readonly aria2ButtonGap: number = 10
  static readonly aria2ButtonIconSize: number = 22
  static readonly aria2ButtonTextSize: number = 16
  static readonly aria2SheetTopPadding: number = 18
  // 离线下载详情：失败原因块最多 3 行；文件名最多 2 行（剧集号等区分信息常在中段）；超过预览数先折叠
  static readonly aria2DetailErrorLineHeight: number = 18
  static readonly aria2DetailErrorMaxLines: number = 3
  static readonly aria2DetailFileNameLineHeight: number = 20
  static readonly aria2DetailFileNameMaxLines: number = 2
  static readonly aria2DetailFilePreviewCount: number = 3
  static readonly aria2CancelButtonSize: number = 30
  static readonly aria2CancelButtonRadius: number = 15
  static readonly aria2CancelIconSize: number = 16
  // 离线下载 / 任务队列到底提示两侧的细线长度
  static readonly aria2ListEndLineWidth: number = 40
  // 任务队列卡片右上角状态标签的高度
  static readonly aria2TaskChipHeight: number = 20
  // 任务详情里路径行最多折几行（长路径完整显示）
  static readonly aria2TaskDetailPathMaxLines: number = 3
  // 压缩 / 解压浮条：高度、圆角、与上传按钮之间的间距、「查看」按钮高度
  static readonly archiveBannerHeight: number = 48
  static readonly archiveBannerRadius: number = 24
  static readonly archiveBannerBottomGap: number = 12
  static readonly archiveBannerActionHeight: number = 32
  static readonly imagePreviewErrorImageSize: number = 128
  static readonly imagePreviewSaveTopPadding: number = 10
  static readonly imagePreviewSaveBottomPadding: number = 10
  static readonly imagePreviewSaveBottomLift: number = 24
  static readonly imagePreviewArrowButtonSize: number = 36
  static readonly imagePreviewArrowIconSize: number = 20
  static readonly imagePreviewHeaderButtonPadding: number = 5
  static readonly imagePreviewTitleSize: number = 16
  static readonly imagePreviewHeaderPadding: number = 10
  static readonly imagePreviewDividerWidth: number = 1
  static readonly imagePreviewCounterTextSize: number = 13
  static readonly imagePreviewCounterHeight: number = 28
  static readonly imagePreviewCounterAreaHeight: number = 36
  static readonly videoPreviewControlSize: number = 42
  static readonly videoPreviewControlIconSize: number = 18
  static readonly videoPreviewCloseIconSize: number = 18
  // 本地预览返回键与远程预览 HDS titleBar 返回图标(24vp)保持一致
  static readonly videoPreviewControlsPanelRadius: number = 20
  // 续播浮条：胶囊高度即圆角基准，内嵌的"从头播放"按钮再小一号
  static readonly videoPreviewResumeBannerHeight: number = 40
  static readonly videoPreviewResumeActionHeight: number = 28
  static readonly loginPageGap: number = 10
  static readonly loginPageVerticalPadding: number = 20
  static readonly loginBackRowHeight: number = 30
  static readonly loginBackTopMargin: number = 20
  static readonly loginTransitionDuration: number = 500
  static readonly loginContentGap: number = 10
  static readonly loginContentMaxWidth: number = 480
  static readonly loginTipsTextSize: number = 11
  static readonly loginTipsHorizontalMargin: number = 10
  static readonly loginFooterGap: number = 12
  static readonly loginLogoWidth: number = 180
  // 键盘弹出时的 logo 宽度：腾出高度，保证登录按钮在键盘上方完整可见，余下空间再放底部入口与隐私勾选
  static readonly loginLogoCompactWidth: number = 56
  static readonly loginTitleSize: number = 20
  static readonly loginContinueTopMargin: number = 10
  static readonly loginProtocolMenuWidth: number = 200
  static readonly loginProtocolDividerWidthPx: number = 1
  static readonly loginInputIconSize: number = 20
  static readonly loginWebsiteIconHorizontalMargin: number = 5
  static readonly loginInputIconHorizontalMargin: number = 10
  static readonly loginOtpGap: number = 16
  static readonly loginOtpHintSize: number = 13
  static readonly loginOtpCellGap: number = 8
  static readonly loginOtpCellTextSize: number = 22
  static readonly loginOtpCellWidth: number = 44
  static readonly loginOtpCellHeight: number = 52
  static readonly loginOtpBorderWidth: number = 2
  static readonly loginOtpLength: number = 6
  static readonly loginOtpFocusDelayMs: number = 50
  static readonly loginOtpFocusRetryCount: number = 3
  static readonly loginInputGroupGap: number = 10
  static readonly loginPasswordTransitionOffsetY: number = -30
  static readonly loginInputDisappearDuration: number = 150
  // 云同步页
  static readonly cloudSyncHeroSize: number = 72
  static readonly cloudSyncHeroRadius: number = 22
  static readonly cloudSyncHeroIconSize: number = 38
  static readonly cloudSyncHeroTopPadding: number = 18
  static readonly cloudSyncStatusRadius: number = 14
  static readonly cloudSyncStatusDotSize: number = 6
  static readonly cloudSyncStatusPaddingH: number = 12
  static readonly cloudSyncStatusPaddingV: number = 5
  static readonly cloudSyncCardRadius: number = 14
  static readonly cloudSyncRowPaddingV: number = 13
  static readonly cloudSyncFeatureIconRadius: number = 9
  static readonly cloudSyncFeatureIconPadding: number = 7
  static readonly cloudSyncAvatarSize: number = 38
  static readonly cloudSyncAvatarRadius: number = 12
  static readonly cloudSyncGoRadius: number = 14
  static readonly cloudSyncGoPaddingH: number = 13
  static readonly cloudSyncGoPaddingV: number = 5
  static readonly cloudSyncTagRadius: number = 8
  static readonly cloudSyncTagPaddingH: number = 8
  static readonly cloudSyncTagPaddingV: number = 2
  static readonly cloudSyncTagTextSize: number = 11
  static readonly cloudSyncNoteIconSize: number = 15
  static readonly cloudSyncDebugDashWidth: number = 1
  static readonly cloudSyncGradientAngle: number = 145
  // 正式入口的主行动按钮，和卡片圆角拉开一档才不显得是卡片的一部分
  static readonly cloudSyncActionRadius: number = 20
  // 渐变卡上的说明文字：压到 0.9 既能退到标题后面，又不至于在浅色渐变上糊掉
  static readonly cloudSyncBuyBodyOpacity: number = 0.9
  static readonly cloudSyncBuyTagBackground: ResourceColor = 'rgba(255, 255, 255, 0.22)'
  // 渐变卡上的失效按钮：系统默认的 disabled 灰压在蓝底上几乎看不见，
  // 改成半透明白底 + 实心白字——看得出不可点，但字要读得清
  static readonly cloudSyncBuyDisabledBackground: ResourceColor = 'rgba(255, 255, 255, 0.24)'
  static readonly cloudSyncBuyDisabledText: ResourceColor = 'rgba(255, 255, 255, 0.75)'
  // 官方华为账号图标按钮的内边距与边长：边长取 iconRadius 的两倍，对齐 smallIconButtonSize
  static readonly loginFooterIconPadding: number = 5
  static readonly loginFooterHuaweiIconRadius: number = 18
  // 网址 / 用户名历史候选浮层：贴在输入框下沿，临时盖住下方「继续」按钮；最多露 4.5 行，半行提示还能滚
  static readonly loginSuggestGap: number = 6
  static readonly loginSuggestPadding: number = 4
  static readonly loginSuggestHeaderHeight: number = 28
  static readonly loginSuggestItemHeight: number = 56
  static readonly loginSuggestMaxVisibleRows: number = 4.5
  static readonly loginSuggestAvatarSize: number = 32
  static readonly loginSuggestRemoveSize: number = 32
  // 获焦后等软键盘回调的兜底上限，只防异常（没接实体键盘却始终等不到软键盘），正常都由键盘回调接管
  static readonly loginSuggestKeyboardWaitMs: number = 1000
  // 底部「扫码登录 / 已保存账号」：线性图标 + 文字，与我的页图标同一套
  static readonly loginFooterButtonGap: number = 28
  static readonly loginFooterIconSize: number = 24
  static readonly loginFooterLabelGap: number = 4
  static readonly loginFooterItemPadding: number = 6
  // 键盘弹出时底部入口 / 隐私勾选放不下而收起时，向下移出的距离
  static readonly loginPrivacyExitOffsetY: number = 24
  static readonly loginPrivacyTextSize: number = 11
  static readonly loginPrivacyLinkHeight: number = 13
  static readonly loginPrivacyCheckboxSize: number = 16
  static readonly loginPrivacyCheckboxGap: number = 4
  static readonly photoBackupPreviewProgress: number = 65
  static readonly photoBackupPreviewDelayMs: number = 400
  static readonly photoBackupPreviewDelayStepMs: number = 120
  static readonly photoBackupPreviewFlushMs: number = 1600
  static readonly photoBackupHistoryPreviewLimit: number = 4
  static readonly photoBackupPickerMaxSelect: number = 50
  static readonly photoBackupWaitingPreviewLimit: number = 24
  static readonly photoBackupCompletedPreviewLimit: number = 18
  static readonly photoBackupActiveCompletedPreviewLimit: number = 8
  static readonly photoBackupFailedPreviewLimit: number = 12
  static readonly photoBackupGridCachedCount: number = 6
  static readonly photoBackupGridFallbackWidth: number = 360
  static readonly photoBackupThumbnailSize: number = 180
  static readonly photoBackupThumbnailCacheLimit: number = 80
  static readonly photoBackupDateMatchToleranceMs: number = 1000
  static readonly photoBackupDefaultConcurrent: number = 5
  static readonly photoBackupMinConcurrent: number = 1
  static readonly photoBackupMaxConcurrent: number = 10
  static readonly photoBackupAutoScanDelayMs: number = 800
  static readonly photoBackupStaleRefreshDelayMs: number = 600
  static readonly photoBackupAutoScanMinIntervalMs: number = 60000
  static readonly photoBackupSaveDebounceMs: number = 800
  static readonly photoBackupStartProgress: number = 8
  static readonly photoBackupCopyProgress: number = 45
  static readonly photoBackupUploadStartProgress: number = 55
  static readonly photoBackupCompactDotSize: number = 10
  static readonly photoBackupCompactBadgeWidth: number = 52
  static readonly photoBackupMetricWidth: string = '18%'

  static readonly background: ResourceColor = $r('app.color.cloud_background')
  static readonly surface: ResourceColor = $r('app.color.cloud_surface')
  static readonly surfaceSubtle: ResourceColor = $r('app.color.cloud_surface_subtle')
  static readonly surfaceTranslucent: ResourceColor = $r('app.color.cloud_surface_translucent')
  // 登录页历史候选的选中 / 按压底：半透明叠色，压在气泡材质上不成实色块，<26 实底上也是浅灰
  static readonly suggestHighlight: ResourceColor = $r('app.color.cloud_suggest_highlight')
  static readonly surfaceGlassStrong: ResourceColor = $r('app.color.cloud_surface_glass_strong')
  // 光边：HDS 标题栏键 / 底部悬浮页签边缘那圈 2~3px 的白光（Pura X View 实测），自绘控件同款
  static readonly controlRim: ResourceColor = $r('app.color.cloud_control_rim')
  static readonly controlRimWidth: number = 0.7
  // 内容区磨砂键（仿底部悬浮页签）：极淡染色 + 强背景模糊，纯色底上与页底同色、只靠光边与投影显形，压在内容上透出模糊后的内容
  static readonly controlFrost: ResourceColor = $r('app.color.cloud_control_frost')
  static readonly controlFrostBlur: number = 30
  // 视频底部控制面板与续播浮条：随深浅色的磨砂（浅色白磨砂 + 深色图标，深色深磨砂 + 浅色图标），
  // 内容区挂不上官方材质，按上传 FAB 同一套磨砂（淡染 + 背景模糊 + 白光边 + 投影）贴近沉浸光感
  static readonly videoControlsFrost: ResourceColor = $r('app.color.cloud_video_controls_frost')
  static readonly videoControlButtonFrost: ResourceColor = $r('app.color.cloud_video_control_button')
  static readonly videoSliderTrack: ResourceColor = $r('app.color.cloud_video_slider_track')
  // 内容区浮动键（不在沉浸光感生效范围，无材质交互形变）的按压缩放反馈
  static readonly fabPressedScale: number = 0.92
  static readonly fabPressAnimDuration: number = 160
  static readonly searchFieldBackground: ResourceColor = $r('app.color.cloud_search_field_background')
  static readonly headerGlass: ResourceColor = $r('app.color.cloud_header_glass')
  static readonly searchGlass: ResourceColor = $r('app.color.cloud_search_glass')
  static readonly searchBorderHighlight: ResourceColor = $r('app.color.cloud_search_border_highlight')
  static readonly searchBorderLowlight: ResourceColor = $r('app.color.cloud_search_border_lowlight')
  static readonly searchBorderShadow: ResourceColor = $r('app.color.cloud_search_border_shadow')
  static readonly previewCloseButtonBackground: ResourceColor = $r('app.color.cloud_preview_close_background')
  static readonly previewCloseIcon: ResourceColor = $r('app.color.cloud_preview_close_icon')
  static readonly line: ResourceColor = $r('app.color.cloud_line')
  static readonly segmentSelected: ResourceColor = $r('app.color.cloud_segment_selected')
  // 滚动条滑块：比分隔线重一档（压在白卡上要看得见），比次要文字轻一档（不抢视线）
  static readonly scrollBar: ResourceColor = $r('app.color.cloud_scroll_bar')
  static readonly primary: ResourceColor = $r('app.color.cloud_primary')
  static readonly primarySoft: ResourceColor = $r('app.color.cloud_primary_soft')
  static readonly textPrimary: ResourceColor = $r('app.color.cloud_text_primary')
  static readonly textSecondary: ResourceColor = $r('app.color.cloud_text_secondary')
  static readonly onPrimary: Color = Color.White
  static readonly transparent: Color = Color.Transparent
  static readonly previewBackground: Color = Color.Black
  static readonly cloudSyncGradientStart: ResourceColor = $r('app.color.cloud_sync_gradient_start')
  static readonly cloudSyncGradientEnd: ResourceColor = $r('app.color.cloud_sync_gradient_end')
  static readonly danger: ResourceColor = $r('app.color.cloud_danger')
  static readonly dangerSoft: ResourceColor = $r('app.color.cloud_danger_soft')
  static readonly success: ResourceColor = $r('app.color.cloud_success')
  static readonly warning: ResourceColor = $r('app.color.cloud_warning')
  static readonly warningSoft: ResourceColor = $r('app.color.cloud_warning_soft')
  static readonly successSoft: ResourceColor = $r('app.color.cloud_success_soft')
  static readonly uploadFileSoft: ResourceColor = '#EAF2FF'
  static readonly uploadPhotoSoft: ResourceColor = '#EAF9F0'
  static readonly uploadVideoSoft: ResourceColor = '#F1EAFF'
  static readonly settingIconPrivacyBackground: ResourceColor = $r('app.color.setting_icon_privacy_background')
  static readonly settingIconThemeBackground: ResourceColor = $r('app.color.setting_icon_theme_background')
  static readonly settingIconMoreBackground: ResourceColor = $r('app.color.setting_icon_more_background')
  static readonly settingIconAboutBackground: ResourceColor = $r('app.color.setting_icon_about')
  static readonly settingIconPhotoBackupBackground: ResourceColor = $r('app.color.setting_icon_photo_backup_background')
  static readonly settingIconWebJumpBackground: ResourceColor = $r('app.color.icon_web_jump')
  static readonly glassHighlight: ResourceColor = '#8CFFFFFF'
  static readonly floatingShadow: ResourceColor = '#260A59F7'
  static readonly selectedGlow: ResourceColor = '#33115DFC'
  static readonly selectedHighlight: ResourceColor = '#66FFFFFF'
  static readonly videoPreviewControlBackground: ResourceColor = 'rgba(18, 22, 30, 0.72)'
  static readonly videoPreviewControlsBackground: ResourceColor = 'rgba(0, 0, 0, 0.54)'
  static readonly refreshShadow: ResourceColor = 'rgba(24, 36, 56, 0.12)'
  static readonly sheetShadow: ResourceColor = 'rgba(0, 0, 0, 0.18)'

  static getSafeTopInset(topRectHeight: number): number {
    // 仅当读取失败（负数 / NaN）才走 fallback；2in1 隐藏装饰条后 topRectHeight 确实是 0，应直接返回 0
    if (topRectHeight < CloudThemeToken.zero || Number.isNaN(topRectHeight)) {
      return CloudThemeToken.systemTopFallbackHeight
    }
    return Math.min(topRectHeight, CloudThemeToken.systemTopFallbackHeight)
  }

  /** HdsNavigation MINI 标题栏（含状态栏）总高：内容从标题栏底下滚过时，滚动容器顶部要留出这么多 */
  static hdsTitleBarHeight(topRectHeight: number): number {
    return CloudThemeToken.getSafeTopInset(topRectHeight) + CloudThemeToken.rowHeight5xl
  }

  static getBreakpoint(widthVp: number): CloudBreakpoint {
    if (widthVp >= CloudThemeToken.breakpointXl) {
      return CloudBreakpoint.XL
    }
    if (widthVp >= CloudThemeToken.breakpointLg) {
      return CloudBreakpoint.LG
    }
    if (widthVp >= CloudThemeToken.breakpointMd) {
      return CloudBreakpoint.MD
    }
    return CloudBreakpoint.SM
  }

  static isWideBreakpoint(bp: CloudBreakpoint): boolean {
    return bp === CloudBreakpoint.LG || bp === CloudBreakpoint.XL
  }

  static isWideWidth(widthVp: number): boolean {
    return CloudThemeToken.isWideBreakpoint(CloudThemeToken.getBreakpoint(widthVp))
  }

  // HDS 在 PC/宽屏自由窗口形态把标题栏按钮画成小圆角方形；自定义按钮在宽屏跟随
  // 该形态保持风格统一，手机/窄屏继续用圆形。
  static readonly actionSquircleRadius: number = 10

  static actionRadiusForWidth(widthVp: number, roundRadius: number): number {
    return CloudThemeToken.isWideWidth(widthVp) ? CloudThemeToken.actionSquircleRadius : roundRadius
  }

  // sm/md 不需要（手机端用底部浮动 tab），lg/xl 是侧边栏宽度
  static readonly sideNavWidthLg: number = 96
  static readonly sideNavWidthXl: number = 208
  // XL 原生风侧栏：紧凑导航行、品牌顶行、底部账号卡片（参照系统「文件管理」）
  static readonly sideNavRowHeight: number = 40
  static readonly sideNavRowRadius: number = 10
  static readonly sideNavRowGap: number = 2
  // 平板 / 大屏折叠屏（触屏）用同一套侧栏结构，导航行加高、文字用 textSizeLarge，手指点着更稳
  static readonly sideNavRowHeightTouch: number = 48
  static readonly sideNavRowGapTouch: number = 4
  static readonly sideNavLogoSize: number = 24
  static readonly sideNavItemHeight: number = 56
  static readonly sideNavItemRadius: number = 14
  static readonly sideNavVerticalPadding: number = 24
  static readonly sideNavHorizontalPadding: number = 12
  static readonly sideNavGap: number = 6
  // 与标题栏图标按钮（iconButtonSize 40 / actionIconSize 22 级别）保持一致
  static readonly sideBarToggleSize: number = 40
  // 2in1 自绘窗口三键：与标题栏 HDS 按钮同尺寸（40vp 方块、圆角 actionSquircleRadius），
  // 左侧一条短竖线与页面按钮分组；inset 为整组占用宽度，各页标题栏右侧按它让位
  static readonly windowControlSize: number = 40
  static readonly windowControlIconSize: number = 24
  static readonly windowControlGap: number = 8
  static readonly windowControlEndMargin: number = 12
  static readonly windowControlDividerHeight: number = 20
  static readonly windowControlDividerWidth: number = 1
  static readonly windowControlsInset: number = CloudThemeToken.windowControlDividerWidth +
    CloudThemeToken.windowControlGap * 3 + CloudThemeToken.windowControlSize * 3 + CloudThemeToken.windowControlEndMargin

  static readonly sheetCenterWidth: number = 480
  static readonly sheetCenterWideWidth: number = 560

  static sheetTypeForBreakpoint(bp: CloudBreakpoint): SheetType | undefined {
    return CloudThemeToken.isWideBreakpoint(bp) ? SheetType.CENTER : undefined
  }

  static sheetWidthForBreakpoint(bp: CloudBreakpoint): number | undefined {
    if (bp === CloudBreakpoint.XL) {
      return CloudThemeToken.sheetCenterWideWidth
    }
    if (bp === CloudBreakpoint.LG) {
      return CloudThemeToken.sheetCenterWidth
    }
    return undefined
  }

  /** 半模态里输入框的描边：平时 1px 分隔线色，聚焦时换主色并略加粗（底色见 CloudMaterial.fieldBackground） */
  static inputBorder(focused: boolean): BorderOptions {
    return focused ? { width: CloudThemeToken.inputFocusLineWidth, color: CloudThemeToken.primary } :
      { width: CloudThemeToken.lineWidth, color: CloudThemeToken.line }
  }

  static sheetTypeForWidth(widthVp: number): SheetType | undefined {
    return CloudThemeToken.sheetTypeForBreakpoint(CloudThemeToken.getBreakpoint(widthVp))
  }

  static sheetWidthForWidth(widthVp: number): number | undefined {
    return CloudThemeToken.sheetWidthForBreakpoint(CloudThemeToken.getBreakpoint(widthVp))
  }
}

export { CloudBreakpoint } from '../utils/BreakpointType'
