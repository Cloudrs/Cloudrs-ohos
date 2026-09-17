import { describe, it, expect } from '@ohos/hypium';
import { CloudEntitlementCheck, CloudEntitlementDecision, CloudEntitlementPolicy }
  from '../main/ets/model/cloudsync/CloudEntitlementPolicy';

export default function cloudEntitlementPolicyTest() {
  describe('CloudEntitlementPolicy', () => {
    it('offlineDoesNotLockOutAPayingUser', 0, () => {
      // 飞机上打开应用就说"请购买"，比放过一个改机的人严重得多
      const decision: CloudEntitlementDecision =
        CloudEntitlementPolicy.resolve(true, CloudEntitlementCheck.UNAVAILABLE);
      expect(decision.entitled).assertTrue();
      // 问不到时一个字节都不该改
      expect(decision.persist === undefined).assertTrue();
    });

    it('offlineDoesNotHandOutEntitlementEither', 0, () => {
      const decision = CloudEntitlementPolicy.resolve(false, CloudEntitlementCheck.UNAVAILABLE);
      expect(decision.entitled).assertFalse();
      expect(decision.persist === undefined).assertTrue();
    });

    it('refundRevokesTheEntitlement', 0, () => {
      // 退款之后还留着权益等于白送，这条是撤销的唯一入口
      const decision = CloudEntitlementPolicy.resolve(true, CloudEntitlementCheck.NOT_OWNED);
      expect(decision.entitled).assertFalse();
      expect(decision.persist).assertFalse();
    });

    it('neverOwnedStaysLockedWithoutRewritingStorage', 0, () => {
      const decision = CloudEntitlementPolicy.resolve(false, CloudEntitlementCheck.NOT_OWNED);
      expect(decision.entitled).assertFalse();
      expect(decision.persist === undefined).assertTrue();
    });

    it('serviceOwnedFillsTheCacheOnANewDevice', 0, () => {
      // 换机后本机没有缓存，服务说有就得补上，否则每次开应用都要再查一次
      const decision = CloudEntitlementPolicy.resolve(false, CloudEntitlementCheck.OWNED);
      expect(decision.entitled).assertTrue();
      expect(decision.persist).assertTrue();
    });

    it('serviceOwnedWithCacheAlreadySetWritesNothing', 0, () => {
      const decision = CloudEntitlementPolicy.resolve(true, CloudEntitlementCheck.OWNED);
      expect(decision.entitled).assertTrue();
      expect(decision.persist === undefined).assertTrue();
    });
  });
}
