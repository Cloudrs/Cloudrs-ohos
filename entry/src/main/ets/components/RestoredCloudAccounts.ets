import { CloudAccountProfile, CloudAccountProfiles } from '../model/cloudsync/CloudAccountProfile';
import { CloudThemeToken } from '../model/CloudTheme';
import { CloudRouter } from '../utils/CloudRouter';

/** Only provide profiles from the current verified owner's restore result. No sample accounts. */
@Component
export struct RestoredCloudAccounts {
  @Prop profiles: CloudAccountProfile[] = [];
  /** 本机已经登录过的账号键。登录过的就不该再给一个"登录"按钮 */
  @Prop signedInKeys: string[] = [];

  private alreadySignedIn(profile: CloudAccountProfile): boolean {
    return this.signedInKeys.includes(CloudAccountProfiles.key(profile));
  }

  /** 站点徽章只取首个字符，昵称为空时回落到用户名 */
  private initial(profile: CloudAccountProfile): string {
    const label = profile.displayName.length > 0 ? profile.displayName : profile.username;
    return label.substring(0, CloudThemeToken.lineWidth).toUpperCase();
  }

  /** 列表里不必重复协议头，去掉 https:// 更容易一眼比较站点 */
  private shortSite(siteUrl: string): string {
    if (siteUrl.startsWith('https://')) {
      return siteUrl.substring('https://'.length);
    }
    if (siteUrl.startsWith('http://')) {
      return siteUrl.substring('http://'.length);
    }
    return siteUrl;
  }

  build() {
    Column() {
      ForEach(this.profiles, (profile: CloudAccountProfile, index: number) => {
        Column() {
          Row({ space: CloudThemeToken.spacingSection }) {
            Text(this.initial(profile))
              .fontSize(CloudThemeToken.textSizeLarge)
              .fontWeight(FontWeight.Bold)
              .fontColor(CloudThemeToken.onPrimary)
              .textAlign(TextAlign.Center)
              .width(CloudThemeToken.cloudSyncAvatarSize)
              .height(CloudThemeToken.cloudSyncAvatarSize)
              .borderRadius(CloudThemeToken.cloudSyncAvatarRadius)
              .linearGradient({
                angle: CloudThemeToken.cloudSyncGradientAngle,
                colors: [[CloudThemeToken.cloudSyncGradientStart, 0],
                  [CloudThemeToken.cloudSyncGradientEnd, 1]]
              })

            Column({ space: CloudThemeToken.spacingTiny }) {
              Text(profile.displayName.length > 0 ? profile.displayName : profile.username)
                .fontSize(CloudThemeToken.textSizeBodyPlus)
                .fontWeight(FontWeight.Medium)
                .fontColor(CloudThemeToken.textPrimary)
                .maxLines(CloudThemeToken.singleColumnMaxCount)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
              Text(`${profile.username} · ${this.shortSite(profile.siteUrl)}`)
                .fontSize(CloudThemeToken.textSizeSmall)
                .fontColor(CloudThemeToken.textSecondary)
                .maxLines(CloudThemeToken.singleColumnMaxCount)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            // 已登录的置灰且不可点：再点一次只会把用户送去重复输一遍密码
            Text(this.alreadySignedIn(profile) ? '已登录' : '登录')
              .fontSize(CloudThemeToken.textSizeSmallPlus)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.alreadySignedIn(profile)
                ? CloudThemeToken.textSecondary : CloudThemeToken.primary)
              .padding({
                left: CloudThemeToken.cloudSyncGoPaddingH,
                right: CloudThemeToken.cloudSyncGoPaddingH,
                top: CloudThemeToken.cloudSyncGoPaddingV,
                bottom: CloudThemeToken.cloudSyncGoPaddingV
              })
              .border({
                width: CloudThemeToken.lineWidth,
                color: this.alreadySignedIn(profile) ? CloudThemeToken.line : CloudThemeToken.primary
              })
              .borderRadius(CloudThemeToken.cloudSyncGoRadius)
              .onClick(() => {
                if (!this.alreadySignedIn(profile)) {
                  CloudRouter.loginRestoredAccount(profile);
                }
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding({
            top: CloudThemeToken.spacingSection,
            bottom: CloudThemeToken.spacingSection
          })

          if (index < this.profiles.length - CloudThemeToken.lineWidth) {
            Divider().color(CloudThemeToken.line).strokeWidth(CloudThemeToken.lineWidth)
          }
        }
        .width('100%')
      }, (profile: CloudAccountProfile) => CloudAccountProfiles.key(profile))
    }
    .width('100%')
    .padding({ left: CloudThemeToken.spacingPanel, right: CloudThemeToken.spacingPanel })
    .backgroundColor(CloudThemeToken.surface)
    .borderRadius(CloudThemeToken.cloudSyncCardRadius)
  }
}
