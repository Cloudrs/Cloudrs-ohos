import { describe, it, expect } from '@ohos/hypium';
import {
  CloudSyncStage,
  CloudSyncStagePolicy,
  HuaweiIdentityState
} from '../main/ets/model/cloudsync/CloudSyncStage';

export default function cloudSyncStageTest() {
  describe('CloudSyncStagePolicy', () => {
    it('identityStillLoadingDoesNotFlashTheLoginPrompt', 0, () => {
      // 默认成"未登录"的话，每次进页面都先闪一帧登录引导再跳走
      expect(CloudSyncStagePolicy.resolve(HuaweiIdentityState.UNKNOWN, false))
        .assertEqual(CloudSyncStage.CHECKING);
      expect(CloudSyncStagePolicy.resolve(HuaweiIdentityState.UNKNOWN, true))
        .assertEqual(CloudSyncStage.CHECKING);
    });

    it('signedOutAlwaysAsksForHuaweiLoginEvenIfAlreadyPaid', 0, () => {
      // 解锁凭据挂在华为账号上，没账号就无从校验，不能凭本机标记放行
      expect(CloudSyncStagePolicy.resolve(HuaweiIdentityState.SIGNED_OUT, true))
        .assertEqual(CloudSyncStage.NEEDS_HUAWEI);
      expect(CloudSyncStagePolicy.resolve(HuaweiIdentityState.SIGNED_OUT, false))
        .assertEqual(CloudSyncStage.NEEDS_HUAWEI);
    });

    it('signedInSplitsOnEntitlement', 0, () => {
      expect(CloudSyncStagePolicy.resolve(HuaweiIdentityState.SIGNED_IN, false))
        .assertEqual(CloudSyncStage.LOCKED);
      expect(CloudSyncStagePolicy.resolve(HuaweiIdentityState.SIGNED_IN, true))
        .assertEqual(CloudSyncStage.READY);
    });

    it('syncStatusOnlyShowsWhereItMeansSomething', 0, () => {
      // 引导页上挂一个"尚未同步"只会让人困惑：还没开通，同步什么
      expect(CloudSyncStagePolicy.showsSyncStatus(CloudSyncStage.READY)).assertTrue();
      expect(CloudSyncStagePolicy.showsSyncStatus(CloudSyncStage.LOCKED)).assertFalse();
      expect(CloudSyncStagePolicy.showsSyncStatus(CloudSyncStage.NEEDS_HUAWEI)).assertFalse();
      expect(CloudSyncStagePolicy.showsSyncStatus(CloudSyncStage.CHECKING)).assertFalse();
    });
  });
}
