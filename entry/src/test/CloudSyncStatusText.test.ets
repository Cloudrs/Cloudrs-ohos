import { describe, it, expect } from '@ohos/hypium';
import { cloudSync } from '@kit.CoreFileKit';
import { CloudSyncAdvice, CloudSyncStatusText, CloudSyncTone }
  from '../main/ets/model/cloudsync/CloudSyncStatusText';
import { CloudSyncStatus } from '../main/ets/utils/cloudsync/CloudFileSyncService';

const NOW: number = 1_600_000_000_000;

function status(state: cloudSync.SyncState | undefined, error: cloudSync.ErrorType,
  lastSyncTime: number): CloudSyncStatus {
  return { state: state, error: error, lastSyncTime: lastSyncTime };
}

export default function cloudSyncStatusTextTest() {
  describe('CloudSyncStatusText', () => {
    it('deviceNeverSyncedReadsAsSuchInsteadOf1970', 0, () => {
      // updatedAt 为 0 的设备文件是存在的（刚建还没发布过），
      // 直接丢进相对时间会显示成"几万天前更新"
      expect(CloudSyncStatusText.describeUpdatedAt(0, NOW)).assertEqual('尚未同步');
      expect(CloudSyncStatusText.describeUpdatedAt(-1, NOW)).assertEqual('尚未同步');
      expect(CloudSyncStatusText.describeUpdatedAt(NOW - 3 * 60 * 1000, NOW))
        .assertEqual('3 分钟前更新');
      // 别的设备时钟快一点会给出未来时间戳，不能显示成负数
      expect(CloudSyncStatusText.describeUpdatedAt(NOW + 60 * 1000, NOW)).assertEqual('刚刚更新');
    });

    it('onlyProblemsTheUserMustActOnGetAnAdvice', 0, () => {
      // 等网络、等 Wi-Fi、电量低、过热都会自己恢复，弹条幅只会制造焦虑
      const transient: cloudSync.ErrorType[] = [
        cloudSync.ErrorType.NETWORK_UNAVAILABLE,
        cloudSync.ErrorType.WIFI_UNAVAILABLE,
        cloudSync.ErrorType.BATTERY_LEVEL_LOW,
        cloudSync.ErrorType.BATTERY_LEVEL_WARNING,
        cloudSync.ErrorType.DEVICE_TEMPERATURE_TOO_HIGH,
        cloudSync.ErrorType.REMOTE_SERVER_ABNORMAL,
        cloudSync.ErrorType.NO_ERROR
      ];
      for (const error of transient) {
        expect(CloudSyncStatusText.advise(status(undefined, error, 0)) === undefined).assertTrue();
      }
    });

    it('storageFullTellsTheUserChangesAreNotLost', 0, () => {
      // 满盘时最要紧的一句话是"变更没丢"，否则用户会以为白改了
      const full = CloudSyncStatusText.advise(
        status(undefined, cloudSync.ErrorType.CLOUD_STORAGE_FULL, 0)) as CloudSyncAdvice;
      expect(full.title.length > 0).assertTrue();
      expect(full.detail.includes('不会丢')).assertTrue();
      const local = CloudSyncStatusText.advise(
        status(undefined, cloudSync.ErrorType.LOCAL_STORAGE_FULL, 0)) as CloudSyncAdvice;
      expect(local.title.length > 0).assertTrue();
    });

    it('writeDeniedCoversBothCausesBecauseTheCodeCannotTellThemApart', 0, () => {
      // 13900012 在真机上既可能是没装云空间，也可能是开关被关，系统不区分
      const denied = CloudSyncStatusText.adviceForWriteFailure(
        CloudSyncStatusText.CLOUD_DIR_DENIED) as CloudSyncAdvice;
      expect(denied.detail.includes('云空间')).assertTrue();
      const absent = CloudSyncStatusText.adviceForWriteFailure(
        CloudSyncStatusText.HUAWEI_ID_ABSENT) as CloudSyncAdvice;
      expect(absent.title.includes('华为账号')).assertTrue();
    });

    it('unknownWriteFailureGetsNoInventedAdvice', 0, () => {
      // 猜不出成因就别编，页面上那条通用错误提示比瞎指路强
      expect(CloudSyncStatusText.adviceForWriteFailure(undefined) === undefined).assertTrue();
      expect(CloudSyncStatusText.adviceForWriteFailure(13900042) === undefined).assertTrue();
    });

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
