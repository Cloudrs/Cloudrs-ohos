import Constant from '../../model/Constant';
import UserPreferences from '../../model/UserPreferences';
import {
  CloudSyncScheduleDecision,
  CloudSyncSchedulePolicy,
  CloudSyncScheduleState
} from '../../model/cloudsync/CloudSyncSchedulePolicy';
import AppLogger from '../AppLogger';

const TAG: string = 'CloudSyncScheduler';
const REQUEUED_SUFFIX: string = '-requeued';

/**
 * 自动同步的节流调度（定时器与存储外壳，判定逻辑在 CloudSyncSchedulePolicy）。
 *
 * 三条硬约束决定了这里的设计：
 *   1. 云同步尚未开放，**默认关闭**。用户没有明确打开过，一个字节都不许自动传——
 *      把账号列表在不知情的情况下传上云是隐私事故，不是功能特性。
 *   2. `FileSync.start()` 官方写明仅支持有限并发、调用频率过高会导致整机异常，
 *      所以发布之间必须有最小间隔。
 *   3. 账号增删可能连着来（批量删号），逐个发布既浪费又踩第 2 条，因此要防抖成一次。
 *
 * 待发布标记落盘，不放内存：账号是在"我的"里删的，那时云同步页没开、publisher 没绑，
 * 变更只能先记账，等页面下次打开或退后台时补发。进程被回收也不该把这笔账丢了。
 *
 * 已知限制：真正干活的 publisher 是云同步页注入的，页面没开时发不出去，只能攒着。
 * 要做到"全程后台自动同步"，得先把 publishSnapshot 从页面里剥出来。
 */
export class CloudSyncScheduler {
  private static readonly ENABLED_KEY: string = 'cloud_sync_auto_enabled';
  private static readonly PENDING_KEY: string = 'cloud_sync_pending';

  private static timer: number = -1;
  private static lastPublishAt: number = 0;
  private static publishing: boolean = false;
  /** 由页面注入，避免这里反向依赖 UI 层 */
  private static publisher?: () => Promise<void>;

  /** 用户是否明确打开过自动同步。默认 false，未开放期间不给任何隐式开启的路径。 */
  static isEnabled(): boolean {
    return UserPreferences.getSync(Constant.USER_PREFERENCES,
      CloudSyncScheduler.ENABLED_KEY, false) as boolean === true;
  }

  static setEnabled(enabled: boolean): void {
    UserPreferences.putCriticalSync(Constant.USER_PREFERENCES, CloudSyncScheduler.ENABLED_KEY, enabled);
    if (!enabled) {
      CloudSyncScheduler.cancelTimer();
    }
  }

  /** 本机是否还有没发布出去的变更 */
  static hasPending(): boolean {
    return UserPreferences.getSync(Constant.USER_PREFERENCES,
      CloudSyncScheduler.PENDING_KEY, false) as boolean === true;
  }

  /**
   * 注册真正干活的发布动作。传 undefined 注销，页面销毁时务必调用。
   * 绑定时若有积压的变更，按防抖窗口补发一次。
   */
  static bindPublisher(publisher?: () => Promise<void>): void {
    CloudSyncScheduler.publisher = publisher;
    if (!publisher) {
      CloudSyncScheduler.cancelTimer();
      return;
    }
    if (CloudSyncScheduler.isEnabled() && CloudSyncScheduler.hasPending()) {
      CloudSyncScheduler.schedule('pending-on-bind');
    }
  }

  /**
   * 标记本机有变更待发布。连续调用只会安排一次发布。
   *
   * 关闭状态下只记账不发布——变更仍留在本机（删除账本、账号库），
   * 用户哪天打开同步时自然会被带上去，不会丢。
   */
  static markDirty(reason: string): void {
    AppLogger.info(TAG, `dirty: ${reason}`);
    CloudSyncScheduler.setPending(true);
    if (!CloudSyncScheduler.isEnabled() || !CloudSyncScheduler.publisher) {
      return;
    }
    CloudSyncScheduler.schedule(reason);
  }

  /**
   * 立即发布，不等防抖窗口。用于退到后台这种"再不写就没机会了"的时刻，
   * 此时也不再受最小间隔限制，否则攒着的变更可能永远发不出去。
   * 没有待发布内容时什么都不做——无谓的发布是在白烧 FileSync 配额。
   */
  static async flush(reason: string): Promise<void> {
    CloudSyncScheduler.cancelTimer();
    await CloudSyncScheduler.run(reason, true);
  }

  /**
   * 手动发布成功后调用。手动那一次已经把本机全量写上去了，
   * 不清账的话退后台时还会再发一遍同样的内容。
   */
  static notePublished(): void {
    CloudSyncScheduler.lastPublishAt = Date.now();
    CloudSyncScheduler.setPending(false);
  }

  private static schedule(reason: string): void {
    CloudSyncScheduler.cancelTimer();
    CloudSyncScheduler.timer = setTimeout(() => {
      CloudSyncScheduler.timer = -1;
      CloudSyncScheduler.run(reason, false);
    }, CloudSyncSchedulePolicy.DEBOUNCE_MS);
  }

  private static async run(reason: string, force: boolean): Promise<void> {
    const publisher = CloudSyncScheduler.publisher;
    if (!publisher) {
      return;
    }
    const state: CloudSyncScheduleState = {
      enabled: CloudSyncScheduler.isEnabled(),
      pending: CloudSyncScheduler.hasPending(),
      publishing: CloudSyncScheduler.publishing,
      lastPublishAt: CloudSyncScheduler.lastPublishAt,
      now: Date.now(),
      force: force
    };
    const decision = CloudSyncSchedulePolicy.decide(state);
    if (decision === CloudSyncScheduleDecision.SKIP) {
      return;
    }
    if (decision === CloudSyncScheduleDecision.REQUEUE) {
      // 离上次发布太近：重新排一次队，而不是丢掉这次变更。
      // 后缀只加一次，否则连着排几轮会攒出 reason-requeued-requeued-… 这种没用的长串
      CloudSyncScheduler.schedule(reason.endsWith(REQUEUED_SUFFIX) ? reason : `${reason}${REQUEUED_SUFFIX}`);
      return;
    }
    CloudSyncScheduler.publishing = true;
    try {
      await publisher();
      CloudSyncScheduler.lastPublishAt = Date.now();
      // 发布成功才清账；失败留着，下次触发会再试
      CloudSyncScheduler.setPending(false);
      AppLogger.info(TAG, `published: ${reason}`);
    } catch (err) {
      // 自动同步失败不打扰用户：变更还在本机，下次触发会再试
      AppLogger.error(TAG, `publish failed (${reason}): ${(err as Error)?.message ?? err}`);
    } finally {
      CloudSyncScheduler.publishing = false;
    }
  }

  private static setPending(pending: boolean): void {
    if (CloudSyncScheduler.hasPending() === pending) {
      return;
    }
    // 同步落盘：进程被回收后丢了这笔账，这次变更就再也发不出去了
    UserPreferences.putCriticalSync(Constant.USER_PREFERENCES, CloudSyncScheduler.PENDING_KEY, pending);
  }

  private static cancelTimer(): void {
    if (CloudSyncScheduler.timer !== -1) {
      clearTimeout(CloudSyncScheduler.timer);
      CloudSyncScheduler.timer = -1;
    }
  }
}
