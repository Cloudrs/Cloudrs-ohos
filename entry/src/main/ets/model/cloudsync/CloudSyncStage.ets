/** 华为账号在本机的登录状态。UNKNOWN 不是"没登录"，是"还没查出来"。 */
export enum HuaweiIdentityState {
  UNKNOWN = 0,
  SIGNED_OUT = 1,
  SIGNED_IN = 2,
}

export enum CloudSyncStage {
  /** 身份还在查。不能当成未登录处理，否则每次进页面都先闪一下登录引导 */
  CHECKING = 0,
  NEEDS_HUAWEI = 1,
  LOCKED = 2,
  READY = 3,
}

/**
 * 云同步页展示哪一段的判定。
 *
 * 抽成纯函数是因为这里有两条容易写错、错了又很难在真机上复现的规则：
 *   1. 身份未知时必须停在 CHECKING。默认成"未登录"的话，每次进页面都会先闪一帧
 *      登录引导再跳走，用户以为自己被登出了。
 *   2. 买过但当前没登录华为账号，仍然要先登录。解锁凭据是挂在华为账号上的，
 *      没有账号就无从校验，不能因为本机存着"已解锁"就放行。
 */
export class CloudSyncStagePolicy {
  static resolve(identity: HuaweiIdentityState, unlocked: boolean): CloudSyncStage {
    if (identity === HuaweiIdentityState.UNKNOWN) {
      return CloudSyncStage.CHECKING;
    }
    if (identity === HuaweiIdentityState.SIGNED_OUT) {
      return CloudSyncStage.NEEDS_HUAWEI;
    }
    return unlocked ? CloudSyncStage.READY : CloudSyncStage.LOCKED;
  }

  /** 只有真正可用时才显示同步状态胶囊，免得在引导页上挂一个"尚未同步" */
  static showsSyncStatus(stage: CloudSyncStage): boolean {
    return stage === CloudSyncStage.READY;
  }
}
