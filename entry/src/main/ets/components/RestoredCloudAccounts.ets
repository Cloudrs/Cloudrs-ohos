import { CloudAccountProfile, CloudAccountProfiles } from '../model/cloudsync/CloudAccountProfile';
import { CloudThemeToken } from '../model/CloudTheme';
import { CloudRouter } from '../utils/CloudRouter';

/** Only provide profiles from the current verified owner's restore result. No sample accounts. */
@Component
export struct RestoredCloudAccounts {
  @Prop profiles: CloudAccountProfile[] = [];

  build() {
    Column({ space: CloudThemeToken.spacingCard }) {
      ForEach(this.profiles, (profile: CloudAccountProfile) => {
        Column({ space: CloudThemeToken.spacingSm }) {
          Text(profile.displayName || profile.username)
            .fontSize(CloudThemeToken.textSizeLarge)
            .fontColor(CloudThemeToken.textPrimary)
            .fontWeight(FontWeight.Medium)
            .width('100%')
          Text(profile.siteUrl)
            .fontSize(CloudThemeToken.textSizeBody)
            .fontColor(CloudThemeToken.textSecondary)
            .width('100%')
            .wordBreak(WordBreak.BREAK_ALL)
          Text(`${profile.username} · 需要登录`)
            .fontSize(CloudThemeToken.textSizeBody)
            .fontColor(CloudThemeToken.textSecondary)
            .width('100%')
          Button('去登录', { buttonStyle: ButtonStyleMode.TEXTUAL })
            .fontColor(CloudThemeToken.primary)
            .onClick(() => CloudRouter.loginRestoredAccount(profile))
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(CloudThemeToken.spacingPanel)
        .backgroundColor(CloudThemeToken.surface)
        .borderRadius(CloudThemeToken.cardRadius)
      }, (profile: CloudAccountProfile) => CloudAccountProfiles.key(profile))
    }
    .width('100%')
  }
}
