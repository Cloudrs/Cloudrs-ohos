import { describe, it, expect } from '@ohos/hypium';
import { CloudPurchaseRecord, CloudPurchaseRecords }
  from '../main/ets/model/cloudsync/CloudPurchaseRecord';

function doc(productId: string, state: number, token: string = 'tok', order: string = 'ord'): string {
  return JSON.stringify({
    productId: productId, purchaseState: state, purchaseToken: token, purchaseOrderId: order
  });
}

export default function cloudPurchaseRecordTest() {
  describe('CloudPurchaseRecords', () => {
    it('grantsEntitlementForOurOwnPurchasedProduct', 0, () => {
      const record = CloudPurchaseRecords.parse(
        doc(CloudPurchaseRecords.PRODUCT_ID, CloudPurchaseRecords.STATE_PURCHASED));
      expect(CloudPurchaseRecords.grantsEntitlement(record)).assertTrue();
    });

    it('anotherProductsOrderDoesNotUnlockCloudSync', 0, () => {
      // 同一个账号在本应用买过别的东西，那条订单不该顺带把云同步打开
      const record = CloudPurchaseRecords.parse(
        doc('some_other_product', CloudPurchaseRecords.STATE_PURCHASED));
      expect(CloudPurchaseRecords.grantsEntitlement(record)).assertFalse();
    });

    it('cancelledOrRefundedOrdersGrantNothing', 0, () => {
      for (const state of [1, 2, -1, 99]) {
        const record = CloudPurchaseRecords.parse(doc(CloudPurchaseRecords.PRODUCT_ID, state));
        expect(CloudPurchaseRecords.grantsEntitlement(record)).assertFalse();
      }
    });

    it('missingPurchaseStateIsTreatedAsNotPurchased', 0, () => {
      // 缺字段时宁可当没买过，也不能默认成 0 直接放行
      const record = CloudPurchaseRecords.parse(
        `{"productId":"${CloudPurchaseRecords.PRODUCT_ID}","purchaseToken":"t"}`);
      expect(record?.purchaseState).assertEqual(-1);
      expect(CloudPurchaseRecords.grantsEntitlement(record)).assertFalse();
    });

    it('malformedCredentialIsIgnoredRatherThanThrown', 0, () => {
      expect(CloudPurchaseRecords.parse('not json') === undefined).assertTrue();
      expect(CloudPurchaseRecords.parse('') === undefined).assertTrue();
      expect(CloudPurchaseRecords.parse('[1,2,3]') === undefined).assertTrue();
      expect(CloudPurchaseRecords.grantsEntitlement(undefined)).assertFalse();
    });

    it('picksOurProductOutOfAMixedOwnedList', 0, () => {
      const list: string[] = [
        doc('other_a', CloudPurchaseRecords.STATE_PURCHASED),
        'broken',
        doc(CloudPurchaseRecords.PRODUCT_ID, 1),
        doc(CloudPurchaseRecords.PRODUCT_ID, CloudPurchaseRecords.STATE_PURCHASED, 'tk', 'od')
      ];
      const found = CloudPurchaseRecords.findEntitlement(list) as CloudPurchaseRecord;
      expect(found.purchaseToken).assertEqual('tk');
    });

    it('ownedListWithoutOurProductFindsNothing', 0, () => {
      expect(CloudPurchaseRecords.findEntitlement([doc('other', 0)]) === undefined).assertTrue();
      expect(CloudPurchaseRecords.findEntitlement([]) === undefined).assertTrue();
    });

    it('knowsWhenTheOrderCannotBeFinished', 0, () => {
      // 收尾接口要 token 和订单号，缺一个就调不了
      const full = CloudPurchaseRecords.parse(
        doc(CloudPurchaseRecords.PRODUCT_ID, 0, 'tk', 'od'));
      expect(CloudPurchaseRecords.canFinish(full)).assertTrue();
      const noToken = CloudPurchaseRecords.parse(
        doc(CloudPurchaseRecords.PRODUCT_ID, 0, '', 'od'));
      expect(CloudPurchaseRecords.canFinish(noToken)).assertFalse();
      const noOrder = CloudPurchaseRecords.parse(
        doc(CloudPurchaseRecords.PRODUCT_ID, 0, 'tk', ''));
      expect(CloudPurchaseRecords.canFinish(noOrder)).assertFalse();
    });
  });
}
