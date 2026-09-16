/** 一次发布请求的判定输入。全部显式传入，便于覆盖时钟回拨这类没法在真机上复现的情况。 */
export interface CloudSyncScheduleState {
  /** 用户是否明确打开了自动同步 */
  enabled: boolean;
  /** 本机是否有尚未发布出去的变更 */
  pending: boolean;
  /** 上一次发布是否还在进行 */
  publishing: boolean;
  /** 上次发布成功的时刻，0 表示从未发布 */
  lastPublishAt: number;
  now: number;
  /** 退到后台这种"再不写就没机会了"的时刻，跳过最小间隔 */
  force: boolean;
}

export enum CloudSyncScheduleDecision {
  /** 什么都不做 */
  SKIP = 0,
  /** 现在就发 */
  PUBLISH = 1,
  /** 离上次发布太近，重新排队，不能丢 */
  REQUEUE = 2,
}

/**
 * 自动同步的发布判定。抽成纯函数是因为真正会出错的地方——没有待发布内容却发、
 * 时钟回拨导致永远发不出去——在真机上要么看不见要么复现不了。
 * 定时器与存储的外壳见 utils/cloudsync/CloudSyncScheduler。
 */
export class CloudSyncSchedulePolicy {
  /** 连续变更合并成一次发布的等待窗口 */
  static readonly DEBOUNCE_MS: number = 8000;
  /** 两次发布之间的最小间隔。FileSync.start() 官方写明高频调用会导致整机异常 */
  static readonly MIN_INTERVAL_MS: number = 30000;

  static decide(state: CloudSyncScheduleState): CloudSyncScheduleDecision {
    if (!state.enabled || !state.pending || state.publishing) {
      // 没打开、没变更、正在发：一律不发。尤其是"没变更也发"，
      // 会让每次退后台都白写一次云文件，纯烧 FileSync 配额
      return CloudSyncScheduleDecision.SKIP;
    }
    if (state.force || state.lastPublishAt <= 0) {
      return CloudSyncScheduleDecision.PUBLISH;
    }
    const elapsed = state.now - state.lastPublishAt;
    if (elapsed < 0) {
      // 时钟被回拨：按"已经过足够久"处理。宁可多发一次，
      // 也不能让待发布的变更卡到用户下次手动改表为止
      return CloudSyncScheduleDecision.PUBLISH;
    }
    return elapsed < CloudSyncSchedulePolicy.MIN_INTERVAL_MS
      ? CloudSyncScheduleDecision.REQUEUE
      : CloudSyncScheduleDecision.PUBLISH;
  }
}
