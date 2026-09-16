import { describe, it, expect } from '@ohos/hypium';
import { cloudSync } from '@kit.CoreFileKit';
import { CloudSyncStatusText, CloudSyncTone } from '../main/ets/model/cloudsync/CloudSyncStatusText';
import { CloudSyncStatus } from '../main/ets/utils/cloudsync/CloudFileSyncService';

const NOW: number = 1_600_000_000_000;

function status(state: cloudSync.SyncState | undefined, error: cloudSync.ErrorType,
  lastSyncTime: number): CloudSyncStatus {
  return { state: state, error: error, lastSyncTime: lastSyncTime };
}

export default function cloudSyncStatusTextTest() {
  describe('CloudSyncStatusText', () => {
    it('stallReasonWinsOverState', 0, () => {
      // 正在上传但网络断了：用户需要知道的是"为什么不动"，不是"在上传"
      const display = CloudSyncStatusText.describe(
        status(cloudSync.SyncState.UPLOADING, cloudSync.ErrorType.NETWORK_UNAVAILABLE, 0), NOW);
      expect(display.text).assertEqual('等待网络');
      expect(display.tone).assertEqual(CloudSyncTone.FAILED);
    });
    it('everyStallReasonHasItsOwnWording', 0, () => {
      const errors: cloudSync.ErrorType[] = [
        cloudSync.ErrorType.WIFI_UNAVAILABLE,
        cloudSync.ErrorType.BATTERY_LEVEL_LOW,
        cloudSync.ErrorType.BATTERY_LEVEL_WARNING,
        cloudSync.ErrorType.CLOUD_STORAGE_FULL,
        cloudSync.ErrorType.LOCAL_STORAGE_FULL,
        cloudSync.ErrorType.DEVICE_TEMPERATURE_TOO_HIGH,
        cloudSync.ErrorType.REMOTE_SERVER_ABNORMAL
      ];
      const seen = new Set<string>();
      for (const error of errors) {
        const display = CloudSyncStatusText.describe(status(undefined, error, 0), NOW);
        expect(display.text.length > 0).assertTrue();
        expect(display.tone).assertEqual(CloudSyncTone.FAILED);
        seen.add(display.text);
      }
      // 每种停滞原因都要有自己的说法，不能全都退化成同一句
      expect(seen.size).assertEqual(errors.length);
    });
    it('neverSyncedIsNotDressedUpAsSynced', 0, () => {
      const display = CloudSyncStatusText.describe(
        status(undefined, cloudSync.ErrorType.NO_ERROR, 0), NOW);
      expect(display.text).assertEqual('尚未同步');
      expect(display.tone).assertEqual(CloudSyncTone.IDLE);
    });
    it('completedShowsRelativeTime', 0, () => {
      const display = CloudSyncStatusText.describe(
        status(cloudSync.SyncState.COMPLETED, cloudSync.ErrorType.NO_ERROR, NOW - 2 * 60 * 60 * 1000), NOW);
      expect(display.text).assertEqual('已同步 · 2 小时前');
      expect(display.tone).assertEqual(CloudSyncTone.DONE);
    });
    it('clockSkewDoesNotProduceNegativeAges', 0, () => {
      // 设备时钟偏差会让上次同步时间落在未来，不能显示成"-3 分钟前"
      const display = CloudSyncStatusText.describe(
        status(cloudSync.SyncState.COMPLETED, cloudSync.ErrorType.NO_ERROR, NOW + 3 * 60 * 1000), NOW);
      expect(display.text).assertEqual('已同步 · 刚刚');
    });
    it('inFlightStatesAreBusyNotFailed', 0, () => {
      expect(CloudSyncStatusText.describe(
        status(cloudSync.SyncState.UPLOADING, cloudSync.ErrorType.NO_ERROR, 0), NOW).tone)
        .assertEqual(CloudSyncTone.BUSY);
      expect(CloudSyncStatusText.describe(
        status(cloudSync.SyncState.DOWNLOADING, cloudSync.ErrorType.NO_ERROR, 0), NOW).tone)
        .assertEqual(CloudSyncTone.BUSY);
      expect(CloudSyncStatusText.describe(
        status(cloudSync.SyncState.UPLOAD_FAILED, cloudSync.ErrorType.NO_ERROR, 0), NOW).tone)
        .assertEqual(CloudSyncTone.FAILED);
    });
    it('fileStateWordingCoversUploadLifecycle', 0, () => {
      expect(CloudSyncStatusText.describeFileState(cloudSync.FileState.UPLOAD_SUCCESS)).assertEqual('已上云');
      expect(CloudSyncStatusText.describeFileState(cloudSync.FileState.TO_BE_UPLOADED)).assertEqual('待上传');
      expect(CloudSyncStatusText.describeFileState(cloudSync.FileState.UPLOAD_FAILURE)).assertEqual('上传失败');
    });
  });
}
