import { describe, it, expect } from '@ohos/hypium';
import {
  CloudSyncScheduleDecision,
  CloudSyncSchedulePolicy,
  CloudSyncScheduleState
} from '../main/ets/model/cloudsync/CloudSyncSchedulePolicy';

const NOW: number = 1_700_000_000_000;

interface StatePatch {
  enabled?: boolean;
  pending?: boolean;
  publishing?: boolean;
  lastPublishAt?: number;
  now?: number;
  force?: boolean;
}

/** 默认是"打开了自动同步、有变更待发、上次发布已过很久"，各用例只改自己关心的那一项 */
function state(patch: StatePatch = {}): CloudSyncScheduleState {
  const base: CloudSyncScheduleState = {
    enabled: true,
    pending: true,
    publishing: false,
    lastPublishAt: NOW - CloudSyncSchedulePolicy.MIN_INTERVAL_MS * 2,
    now: NOW,
    force: false
  };
  return {
    enabled: patch.enabled ?? base.enabled,
    pending: patch.pending ?? base.pending,
    publishing: patch.publishing ?? base.publishing,
    lastPublishAt: patch.lastPublishAt ?? base.lastPublishAt,
    now: patch.now ?? base.now,
    force: patch.force ?? base.force
  };
}

export default function cloudSyncSchedulePolicyTest() {
  describe('CloudSyncSchedulePolicy', () => {
    it('publishesWhenEnabledAndDirty', 0, () => {
      expect(CloudSyncSchedulePolicy.decide(state())).assertEqual(CloudSyncScheduleDecision.PUBLISH);
    });

    it('switchedOffMeansNotOneByteLeavesTheDevice', 0, () => {
      // 这条是隐私底线：关着的时候连"退到后台"都不许发
      expect(CloudSyncSchedulePolicy.decide(state({ enabled: false })))
        .assertEqual(CloudSyncScheduleDecision.SKIP);
      expect(CloudSyncSchedulePolicy.decide(state({ enabled: false, force: true })))
        .assertEqual(CloudSyncScheduleDecision.SKIP);
    });

    it('nothingChangedMeansNothingToPublish', 0, () => {
      // 没变更也发的话，每次退后台都白写一次云文件，纯烧 FileSync 配额
      expect(CloudSyncSchedulePolicy.decide(state({ pending: false })))
        .assertEqual(CloudSyncScheduleDecision.SKIP);
      expect(CloudSyncSchedulePolicy.decide(state({ pending: false, force: true })))
        .assertEqual(CloudSyncScheduleDecision.SKIP);
    });

    it('doesNotStartASecondPublishOnTopOfOneInFlight', 0, () => {
      expect(CloudSyncSchedulePolicy.decide(state({ publishing: true })))
        .assertEqual(CloudSyncScheduleDecision.SKIP);
      expect(CloudSyncSchedulePolicy.decide(state({ publishing: true, force: true })))
        .assertEqual(CloudSyncScheduleDecision.SKIP);
    });

    it('tooSoonAfterLastPublishGetsRequeuedNotDropped', 0, () => {
      // 丢掉才是真出事：这次变更就再也发不出去了
      expect(CloudSyncSchedulePolicy.decide(state({ lastPublishAt: NOW - 1000 })))
        .assertEqual(CloudSyncScheduleDecision.REQUEUE);
      expect(CloudSyncSchedulePolicy.decide(
        state({ lastPublishAt: NOW - CloudSyncSchedulePolicy.MIN_INTERVAL_MS + 1 })))
        .assertEqual(CloudSyncScheduleDecision.REQUEUE);
    });

    it('exactlyAtTheMinimumIntervalIsAllowed', 0, () => {
      expect(CloudSyncSchedulePolicy.decide(
        state({ lastPublishAt: NOW - CloudSyncSchedulePolicy.MIN_INTERVAL_MS })))
        .assertEqual(CloudSyncScheduleDecision.PUBLISH);
    });

    it('goingToBackgroundBeatsTheMinimumInterval', 0, () => {
      // 退后台是"再不写就没机会了"，攒着的变更必须现在出去
      expect(CloudSyncSchedulePolicy.decide(state({ lastPublishAt: NOW - 1000, force: true })))
        .assertEqual(CloudSyncScheduleDecision.PUBLISH);
    });

    it('firstEverPublishDoesNotWaitForAnInterval', 0, () => {
      expect(CloudSyncSchedulePolicy.decide(state({ lastPublishAt: 0 })))
        .assertEqual(CloudSyncScheduleDecision.PUBLISH);
    });

    it('clockRollbackDoesNotStrandThePendingChange', 0, () => {
      // 时间被往回调后 now - lastPublishAt 是负数，按"还没到间隔"处理就永远发不出去了
      expect(CloudSyncSchedulePolicy.decide(state({ lastPublishAt: NOW + 86_400_000 })))
        .assertEqual(CloudSyncScheduleDecision.PUBLISH);
    });
  });
}
