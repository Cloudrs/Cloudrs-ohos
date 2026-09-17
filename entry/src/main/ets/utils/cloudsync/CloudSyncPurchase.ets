import { iap } from '@kit.IAPKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CloudPurchaseRecord, CloudPurchaseRecords } from '../../model/cloudsync/CloudPurchaseRecord';
import AppLogger from '../AppLogger';
import { CloudSyncUnlock } from './CloudSyncUnlock';

const TAG: string = 'CloudPurchase';

/** 商品信息。价格取 AGC 里配置的本地化字符串，不在客户端写死。 */
export interface CloudProductInfo {
  name: string;
  price: string;
}

/**
 * 云同步的一次性内购。
 *
 * 几条硬约束：
 *   - 商品是**非消耗型**：买过就一直有，不能走消耗接口，否则会被扣掉再要求重买。
 *   - 购买成功后必须调 `finishPurchase` 收尾，否则订单停在未完成状态，
 *     下次查询还会把它当待处理，用户会看到重复的发货提示。
 *   - 权益只从支付服务返回的凭据里得出，本机不接受任何其它来源。
 *
 * **尚未做签名校验**：凭据里的 signature 需要用 AGC 的支付公钥验签，
 * 公钥还没拿到。没有服务端的情况下这层校验只能放客户端，挡不住改机，
 * 但至少能挡住随手伪造的凭据——拿到公钥后必须补上。
 */
export class CloudSyncPurchase {
  /** 支付环境是否可用。不可用时界面不该显示购买入口。 */
  static async isAvailable(context: common.UIAbilityContext): Promise<boolean> {
    try {
      await iap.queryEnvironmentStatus(context);
      return true;
    } catch (error) {
      AppLogger.info(TAG, `environment unavailable code=${(error as BusinessError).code ?? 'none'}`);
      return false;
    }
  }

  /** 读商品信息。拿不到就返回 undefined，界面退回"暂未开放"，不显示写死的价格。 */
  static async loadProduct(context: common.UIAbilityContext): Promise<CloudProductInfo | undefined> {
    try {
      const products = await iap.queryProducts(context, {
        productType: iap.ProductType.NONCONSUMABLE,
        productIds: [CloudPurchaseRecords.PRODUCT_ID]
      });
      for (const product of products) {
        if (product.id === CloudPurchaseRecords.PRODUCT_ID) {
          return { name: product.name, price: product.price };
        }
      }
      AppLogger.error(TAG, 'product not found in AGC response');
      return undefined;
    } catch (error) {
      AppLogger.error(TAG, `query product failed code=${(error as BusinessError).code ?? 'none'}`);
      return undefined;
    }
  }

  /** 发起购买。成功返回 true 并已写下权益。 */
  static async purchase(context: common.UIAbilityContext): Promise<boolean> {
    const result = await iap.purchase(context, {
      productId: CloudPurchaseRecords.PRODUCT_ID,
      productType: iap.ProductType.NONCONSUMABLE
    });
    return await CloudSyncPurchase.acceptCredential(context, result.inAppPurchaseData);
  }

  /**
   * 恢复购买。换机、重装后走这里——非消耗型商品的权益挂在华为账号上，
   * 不是挂在这台设备上。
   */
  static async restore(context: common.UIAbilityContext): Promise<boolean> {
    const owned = await iap.queryOwnedPurchases(context, {
      productType: iap.ProductType.NONCONSUMABLE
    });
    const record = CloudPurchaseRecords.findEntitlement(owned.inAppPurchaseDataList ?? []);
    if (!record) {
      return false;
    }
    return await CloudSyncPurchase.grant(context, record);
  }

  private static async acceptCredential(context: common.UIAbilityContext,
    document: string): Promise<boolean> {
    const record = CloudPurchaseRecords.parse(document);
    if (!CloudPurchaseRecords.grantsEntitlement(record)) {
      // 支付流程走完了但凭据不认：可能是别的商品，也可能状态不是已购买
      AppLogger.error(TAG, 'purchase credential rejected');
      return false;
    }
    return await CloudSyncPurchase.grant(context, record as CloudPurchaseRecord);
  }

  private static async grant(context: common.UIAbilityContext,
    record: CloudPurchaseRecord): Promise<boolean> {
    // 先落权益再收尾：收尾失败只是订单状态没销账，不该让用户买了却用不上
    CloudSyncUnlock.grant();
    if (!CloudPurchaseRecords.canFinish(record)) {
      AppLogger.error(TAG, 'credential lacks token or order id, cannot finish');
      return true;
    }
    try {
      await iap.finishPurchase(context, {
        productType: iap.ProductType.NONCONSUMABLE,
        purchaseToken: record.purchaseToken,
        purchaseOrderId: record.purchaseOrderId
      });
    } catch (error) {
      // 未收尾的订单下次查询还会出现，恢复购买能再走一遍，不影响用户已得的权益
      AppLogger.error(TAG, `finish purchase failed code=${(error as BusinessError).code ?? 'none'}`);
    }
    return true;
  }
}
