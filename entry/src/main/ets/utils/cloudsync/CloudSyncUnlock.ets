import { DEBUG } from 'BuildProfile';
import Constant from '../../model/Constant';
import UserPreferences from '../../model/UserPreferences';

/**
 * 云同步的解锁状态。
 *
 * 权益只有一个来源：支付服务返回并通过校验的凭据（见 CloudSyncPurchase）。
 * 这里存的是那次校验的结果，不是凭据本身，也不接受任何其它写入路径。
 *
 * 非消耗型商品的权益挂在华为账号上而不是这台设备上，所以换机、重装后
 * 本机标记会没有——那时候走"恢复购买"重新查一次，不是让用户再买一遍。
 */
export class CloudSyncUnlock {
  private static readonly ENTITLED_KEY: string = 'cloud_sync_entitled';
  private static readonly DEBUG_KEY: string = 'cloud_sync_debug_unlocked';
  private static readonly DEBUG_PURCHASABLE_KEY: string = 'cloud_sync_debug_purchasable';

  static isUnlocked(): boolean {
    if (CloudSyncUnlock.isEntitled()) {
      return true;
    }
    // 调试构建可以跳过购买看 READY 段；正式构建这里恒为 false
    return DEBUG && UserPreferences.getSync(Constant.USER_PREFERENCES,
      CloudSyncUnlock.DEBUG_KEY, false) as boolean === true;
  }

  private static isEntitled(): boolean {
    return UserPreferences.getSync(Constant.USER_PREFERENCES,
      CloudSyncUnlock.ENTITLED_KEY, false) as boolean === true;
  }

  /** 仅供 CloudSyncPurchase 在凭据通过校验后调用 */
  static grant(): void {
    CloudSyncUnlock.persist(true);
  }

  /** 权益的唯一落盘口。调用方只有 CloudSyncPurchase：购买成功、或与支付服务对账之后 */
  static persist(entitled: boolean): void {
    UserPreferences.putCriticalSync(Constant.USER_PREFERENCES,
      CloudSyncUnlock.ENTITLED_KEY, entitled);
  }

  static isCached(): boolean {
    return CloudSyncUnlock.isEntitled();
  }

  /**
   * 商品是否已经可以购买。由页面在查到支付环境与商品信息后设置，
   * 查不到就维持 false，界面显示"暂未开放"，不给一个点了没反应的按钮。
   */
  static isPurchaseAvailable(): boolean {
    return DEBUG && UserPreferences.getSync(Constant.USER_PREFERENCES,
      CloudSyncUnlock.DEBUG_PURCHASABLE_KEY, false) as boolean === true;
  }

  /** 仅调试构建可用：渲染商品上线后的售卖界面，用于 AGC 商品审核截图 */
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
