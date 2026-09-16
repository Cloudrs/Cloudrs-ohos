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

/**
 * 需要用户动手才能恢复的那类问题。
 *
 * 和胶囊文案分开是因为两者的门槛不同：等网络、等 Wi-Fi、电量低、设备过热
 * 都会自己恢复，弹条幅只会制造焦虑；而云空间满、本机空间满、云目录不可写
 * 不动手就永远不会好，必须显式告诉用户该做什么。
 */
export interface CloudSyncAdvice {
  title: string;
  detail: string;
}

/*
 * 这里刻意不带"前往系统设置"的跳转：真机上 action.settings.app.info 解析不了
 * （弹"暂无可用打开方式"），云空间那一页更没有公开的 want。与其放一个点不动的
 * 按钮，不如把路径直接写进文案里。
 */

/** 把 cloudSync 的状态与错误翻成一句人话。停滞原因优先于状态：用户更需要知道"为什么不动"。 */
export class CloudSyncStatusText {
  private static readonly MINUTE_MS: number = 60 * 1000;
  private static readonly HOUR_MS: number = 60 * 60 * 1000;
  private static readonly DAY_MS: number = 24 * 60 * 60 * 1000;
  private static readonly JUST_NOW_MS: number = 60 * 1000;
  /** 云目录不可写。真机上"没装云空间"和"云空间开关没开"共用这一个码 */
  static readonly CLOUD_DIR_DENIED: number = 13900012;
  static readonly HUAWEI_ID_ABSENT: number = 1001502001;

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

  /**
   * 只为"不动手就永远不会好"的问题给建议。等网络、电量低这类会自行恢复的一律返回
   * undefined——把它们做成条幅只会让用户以为出了大事。
   */
  static advise(status: CloudSyncStatus): CloudSyncAdvice | undefined {
    if (status.error === cloudSync.ErrorType.CLOUD_STORAGE_FULL) {
      return {
        title: '华为云空间已满',
        detail: '快照写不进去，本机的变更会先攒着。腾出空间后会自动补发，不会丢。'
      };
    }
    if (status.error === cloudSync.ErrorType.LOCAL_STORAGE_FULL) {
      return {
        title: '本机存储已满',
        detail: '清理一些空间后同步会自己继续。'
      };
    }
    return undefined;
  }

  /**
   * 写云目录失败时的建议。13900012 在真机上有两种成因——设备没有华为云空间，
   * 或者云空间里这个应用的开关被关了——系统不区分，所以文案要同时覆盖两种。
   */
  static adviceForWriteFailure(code: number | undefined): CloudSyncAdvice | undefined {
    if (code === CloudSyncStatusText.CLOUD_DIR_DENIED) {
      return {
        title: '应用云目录不可写',
        detail: '请确认设备装有华为云空间，并在 设置 → 云空间 里打开 Cloudrs 的同步开关。本机数据不受影响。'
      };
    }
    if (code === CloudSyncStatusText.HUAWEI_ID_ABSENT) {
      return {
        title: '尚未登录华为账号',
        detail: '请先在系统设置中登录华为账号，再回到这里开启同步。'
      };
    }
    return undefined;
  }

  /** 设备列表用的相对时间。0 表示这台设备还没写过东西 */
  static describeUpdatedAt(timestamp: number, now: number = Date.now()): string {
    if (typeof timestamp !== 'number' || timestamp <= 0) {
      return '尚未同步';
    }
    return `${CloudSyncStatusText.describeTime(timestamp, now)}更新`;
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
