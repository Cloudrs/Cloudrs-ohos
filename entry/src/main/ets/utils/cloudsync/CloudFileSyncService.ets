import { cloudSync, fileUri } from '@kit.CoreFileKit';

/** 同步状态的可读快照，页面只消费这个，不直接碰 cloudSync 的枚举 */
export interface CloudSyncStatus {
  /** 未取到进度时为 undefined，表示"还没有同步活动" */
  state?: cloudSync.SyncState;
  error: cloudSync.ErrorType;
  /** 毫秒时间戳；0 表示从未同步过 */
  lastSyncTime: number;
}

/**
 * 端云协同的同步侧。写进 cloudFileDir 只是落本地沙箱，系统受功耗管控可能迟迟不上传，
 * 应用必须自己订阅进度并主动触发，否则跨设备永远不通。
 *
 * 监听和触发必须是同一个 FileSync 实例，所以这里全程只持有一个。
 */
export class CloudFileSyncService {
  /** 官方写明 start() 仅支持有限并发，调用频率过高会导致整机异常 */
  private static readonly MIN_START_INTERVAL_MS: number = 5000;
  private fileSync: cloudSync.FileSync = new cloudSync.FileSync();
  private listener?: (progress: cloudSync.SyncProgress) => void;
  private lastStartAt: number = 0;
  private latest: CloudSyncStatus = { error: cloudSync.ErrorType.NO_ERROR, lastSyncTime: 0 };

  /** 订阅同步进度。重复订阅会先摘掉上一个，避免页面来回进出时回调叠加 */
  observe(onChange: (status: CloudSyncStatus) => void): void {
    this.unobserve();
    this.listener = (progress: cloudSync.SyncProgress) => {
      this.latest = {
        state: progress.state,
        error: progress.error,
        lastSyncTime: this.latest.lastSyncTime
      };
      onChange(this.latest);
    };
    this.fileSync.on('progress', this.listener);
  }

  unobserve(): void {
    if (!this.listener) {
      return;
    }
    try {
      this.fileSync.off('progress', this.listener);
    } catch (_) {
      // 页面销毁路径上取消订阅失败不值得打扰用户，也不该阻断后续清理
    }
    this.listener = undefined;
  }

  /** 主动触发一次同步。返回 false 表示被节流挡下，没有真的发起 */
  async start(): Promise<boolean> {
    const now = Date.now();
    if (now - this.lastStartAt < CloudFileSyncService.MIN_START_INTERVAL_MS) {
      return false;
    }
    this.lastStartAt = now;
    await this.fileSync.start();
    return true;
  }

  async stop(): Promise<void> {
    await this.fileSync.stop();
  }

  /** 读上次同步完成时间并并入最新状态；取不到时按"从未同步"处理，不编造时间 */
  async refreshLastSyncTime(): Promise<CloudSyncStatus> {
    let lastSyncTime = 0;
    try {
      lastSyncTime = await this.fileSync.getLastSyncTime();
    } catch (_) {
      lastSyncTime = 0;
    }
    this.latest = {
      state: this.latest.state,
      error: this.latest.error,
      lastSyncTime: typeof lastSyncTime === 'number' && lastSyncTime > 0 ? lastSyncTime : 0
    };
    return this.latest;
  }

  status(): CloudSyncStatus {
    return this.latest;
  }

  /** 单个文件到底上云没有。这是判断"写成功"与"已同步"差别的唯一直接依据。 */
  static fileState(path: string): cloudSync.FileState {
    const uri = fileUri.getUriFromPath(path);
    return cloudSync.getCoreFileSyncState(uri);
  }
}
