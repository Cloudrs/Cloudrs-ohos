/**
 * 一条支付凭据里我们真正关心的字段。
 * 完整结构见 IAP Kit 的 InAppPurchaseData 数据模型，这里只取够用的几项。
 */
export interface CloudPurchaseRecord {
  productId: string;
  purchaseToken: string;
  purchaseOrderId: string;
  purchaseState: number;
}

/**
 * 支付凭据的解析与判定。
 *
 * 抽成纯逻辑是因为这里几条规则一旦写漏，后果是"没买过的人被解锁"或者
 * "买过的人恢复不了"，而这两种都很难在真机上凑出来：退款、取消、
 * 一个账号买过别的商品——这些状态没法按需制造。
 */
export class CloudPurchaseRecords {
  /** AGC 里登记的商品 ID */
  static readonly PRODUCT_ID: string = 'huawei_cloud_sync';
  /**
   * InAppPurchaseData.purchaseState 里表示"已购买"的取值。
   * 其余取值（已取消、已退款）一律不给权益。
   */
  static readonly STATE_PURCHASED: number = 0;

  static parse(document: string): CloudPurchaseRecord | undefined {
    if (typeof document !== 'string' || document.length === 0) {
      return undefined;
    }
    try {
      const parsed = JSON.parse(document) as CloudPurchaseRecord;
      if (!parsed || typeof parsed !== 'object' || typeof parsed.productId !== 'string') {
        return undefined;
      }
      return {
        productId: parsed.productId,
        purchaseToken: typeof parsed.purchaseToken === 'string' ? parsed.purchaseToken : '',
        purchaseOrderId: typeof parsed.purchaseOrderId === 'string' ? parsed.purchaseOrderId : '',
        // 缺字段时给一个绝不等于"已购买"的值，宁可当没买过
        purchaseState: typeof parsed.purchaseState === 'number' ? parsed.purchaseState : -1
      };
    } catch (_) {
      // 凭据不是合法 JSON：当作没有，不抛给调用方
      return undefined;
    }
  }

  /**
   * 这条凭据能不能解锁云同步。
   *
   * 两条都必须成立：商品 ID 得是我们这个——同一个账号在本应用买过别的东西，
   * 那条订单不该顺带把云同步打开；状态得是已购买——取消和退款过的订单不给权益。
   */
  static grantsEntitlement(record: CloudPurchaseRecord | undefined): boolean {
    if (!record) {
      return false;
    }
    return record.productId === CloudPurchaseRecords.PRODUCT_ID &&
      record.purchaseState === CloudPurchaseRecords.STATE_PURCHASED;
  }

  /** 从"已购商品"列表里挑出本商品那一条。恢复购买用。 */
  static findEntitlement(documents: string[]): CloudPurchaseRecord | undefined {
    if (!Array.isArray(documents)) {
      return undefined;
    }
    for (const document of documents) {
      const record = CloudPurchaseRecords.parse(document);
      if (CloudPurchaseRecords.grantsEntitlement(record)) {
        return record;
      }
    }
    return undefined;
  }

  /** 收尾接口要 token 和订单号，缺一个就调不了，得能提前判出来 */
  static canFinish(record: CloudPurchaseRecord | undefined): boolean {
    return record !== undefined && record.purchaseToken.length > 0 &&
      record.purchaseOrderId.length > 0;
  }
}
