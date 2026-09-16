import { cloudSync } from '@kit.CoreFileKit';
import { CloudSyncStatus } from '../../utils/cloudsync/CloudFileSyncService';

/** 胶囊圆点的语义，页面据此取色；不直接在这里引 CloudTheme，保持纯逻辑可测 */
export enum CloudSyncTone {
  IDLE = 0,
  BUSY = 1,
  DONE = 2,
  FAILED = 3
}

export interface CloudSyncDisplay {
  text: string;
  tone: CloudSyncTone;
}

/** 把 cloudSync 的状态与错误翻成一句人话。停滞原因优先于状态：用户更需要知道"为什么不动"。 */
export class CloudSyncStatusText {
  private static readonly MINUTE_MS: number = 60 * 1000;
  private static readonly HOUR_MS: number = 60 * 60 * 1000;
  private static readonly DAY_MS: number = 24 * 60 * 60 * 1000;
  private static readonly JUST_NOW_MS: number = 60 * 1000;

  static describe(status: CloudSyncStatus, now: number = Date.now()): CloudSyncDisplay {
    const reason = CloudSyncStatusText.describeError(status.error);
    if (reason.length > 0) {
      return { text: reason, tone: CloudSyncTone.FAILED };
    }
    if (status.state === cloudSync.SyncState.UPLOADING) {
      return { text: '正在上传…', tone: CloudSyncTone.BUSY };
    }
    if (status.state === cloudSync.SyncState.DOWNLOADING) {
      return { text: '正在下载…', tone: CloudSyncTone.BUSY };
    }
    if (status.state === cloudSync.SyncState.UPLOAD_FAILED) {
      return { text: '上传失败', tone: CloudSyncTone.FAILED };
    }
    if (status.state === cloudSync.SyncState.DOWNLOAD_FAILED) {
      return { text: '下载失败', tone: CloudSyncTone.FAILED };
    }
    if (status.lastSyncTime > 0) {
      const when = CloudSyncStatusText.describeTime(status.lastSyncTime, now);
      return {
        text: status.state === cloudSync.SyncState.COMPLETED ? `已同步 · ${when}` : `上次同步 · ${when}`,
        tone: CloudSyncTone.DONE
      };
    }
    if (status.state === cloudSync.SyncState.STOPPED) {
      return { text: '同步已停止', tone: CloudSyncTone.IDLE };
    }
    return { text: '尚未同步', tone: CloudSyncTone.IDLE };
  }

  private static describeError(error: cloudSync.ErrorType): string {
    if (error === cloudSync.ErrorType.NETWORK_UNAVAILABLE) {
      return '等待网络';
    }
    if (error === cloudSync.ErrorType.WIFI_UNAVAILABLE) {
      return '等待 Wi-Fi';
    }
    if (error === cloudSync.ErrorType.BATTERY_LEVEL_LOW) {
      return '电量过低，同步暂停';
    }
    if (error === cloudSync.ErrorType.BATTERY_LEVEL_WARNING) {
      return '电量偏低，同步受限';
    }
    if (error === cloudSync.ErrorType.CLOUD_STORAGE_FULL) {
      return '云空间已满';
    }
    if (error === cloudSync.ErrorType.LOCAL_STORAGE_FULL) {
      return '本机存储已满';
    }
    if (error === cloudSync.ErrorType.DEVICE_TEMPERATURE_TOO_HIGH) {
      return '设备过热，同步暂停';
    }
    if (error === cloudSync.ErrorType.REMOTE_SERVER_ABNORMAL) {
      return '云端服务异常';
    }
    return '';
  }

  /** 未来时间按"刚刚"处理，设备时钟偏差不该显示成"-3 分钟前" */
  private static describeTime(timestamp: number, now: number): string {
    const elapsed = now - timestamp;
    if (elapsed < CloudSyncStatusText.JUST_NOW_MS) {
      return '刚刚';
    }
    if (elapsed < CloudSyncStatusText.HOUR_MS) {
      return `${Math.floor(elapsed / CloudSyncStatusText.MINUTE_MS)} 分钟前`;
    }
    if (elapsed < CloudSyncStatusText.DAY_MS) {
      return `${Math.floor(elapsed / CloudSyncStatusText.HOUR_MS)} 小时前`;
    }
    return `${Math.floor(elapsed / CloudSyncStatusText.DAY_MS)} 天前`;
  }

  /** 单文件上云状态，用于判断"写成功"是否真的等于"已上云" */
  static describeFileState(state: cloudSync.FileState): string {
    if (state === cloudSync.FileState.UPLOAD_SUCCESS) {
      return '已上云';
    }
    if (state === cloudSync.FileState.UPLOADING) {
      return '正在上传';
    }
    if (state === cloudSync.FileState.TO_BE_UPLOADED) {
      return '待上传';
    }
    if (state === cloudSync.FileState.UPLOAD_FAILURE) {
      return '上传失败';
    }
    if (state === cloudSync.FileState.STOPPED) {
      return '上传已停止';
    }
    if (state === cloudSync.FileState.INITIAL_AFTER_DOWNLOAD) {
      return '刚从云端下载';
    }
    return '未知';
  }
}
