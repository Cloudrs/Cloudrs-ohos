import { DEBUG } from 'BuildProfile';
import Constant from '../../model/Constant';
import UserPreferences from '../../model/UserPreferences';

/**
 * 云同步的解锁状态。
 *
 * IAP 还没接，正式构建里这里**永远返回 false**——本机偏好不是购买凭据，
 * 真接上之后必须走 Product Kit 校验，不能拿这个开关当数据源。
 * 留这个开关只为一件事：让 READY 段的界面在调试构建上可达、可验。
 */
export class CloudSyncUnlock {
  private static readonly DEBUG_KEY: string = 'cloud_sync_debug_unlocked';
  private static readonly DEBUG_PURCHASABLE_KEY: string = 'cloud_sync_debug_purchasable';

  static isUnlocked(): boolean {
    if (!DEBUG) {
      // 正式构建：尚未开放购买，一律锁定
      return false;
    }
    return UserPreferences.getSync(Constant.USER_PREFERENCES,
      CloudSyncUnlock.DEBUG_KEY, false) as boolean === true;
  }

  /**
   * 商品是否已经可以购买。IAP 尚未接入，正式构建恒为 false——
   * 此时解锁卡显示"暂未开放"，不给一个点了没反应的购买按钮。
   *
   * 调试构建可以打开，用来渲染商品上线后的真实售卖界面
   * （AGC 提交商品审核需要应用内截图）。
   */
  static isPurchaseAvailable(): boolean {
    if (!DEBUG) {
      return false;
    }
    return UserPreferences.getSync(Constant.USER_PREFERENCES,
      CloudSyncUnlock.DEBUG_PURCHASABLE_KEY, false) as boolean === true;
  }

  static setDebugPurchasable(available: boolean): void {
    if (!DEBUG) {
      return;
    }
    UserPreferences.putCriticalSync(Constant.USER_PREFERENCES,
      CloudSyncUnlock.DEBUG_PURCHASABLE_KEY, available);
  }

  /** 仅调试构建可用。正式构建调用无效，避免被误当成解锁入口。 */
  static setDebugUnlocked(unlocked: boolean): void {
    if (!DEBUG) {
      return;
    }
    UserPreferences.putCriticalSync(Constant.USER_PREFERENCES, CloudSyncUnlock.DEBUG_KEY, unlocked);
  }
}
