/** 向支付服务核对权益的结果 */
export enum CloudEntitlementCheck {
  /** 服务明确说这个华为账号拥有本商品 */
  OWNED = 0,
  /** 服务明确说没有：没买过，或者已退款 */
  NOT_OWNED = 1,
  /** 没问成：离线、服务未开通、接口报错 */
  UNAVAILABLE = 2,
}

export interface CloudEntitlementDecision {
  entitled: boolean;
  /** 需要改写本机缓存时给出目标值；不需要改就是 undefined */
  persist?: boolean;
}

/**
 * 权益判定。
 *
 * 本应用没有服务端，验本地存着的签名块意义有限——能改存储的人也能改验签结果。
 * 所以权威来源是支付服务的「这个账号拥有哪些商品」，本机标记只当离线缓存。
 * （客户端验签用的 RSA 公钥接口，AGC 上已标注 HarmonyOS NEXT 正在下线。）
 *
 * 两条规则容易写反，而且都很难在真机上复现：
 *   1. 问不到服务时**不能**把已付费用户锁在门外。飞机上打开应用就说"请购买"，
 *      比放过一个改机的人严重得多。
 *   2. 服务明确说没有时**必须**撤销。退款之后还留着权益，等于白送。
 */
export class CloudEntitlementPolicy {
  static resolve(cached: boolean, check: CloudEntitlementCheck): CloudEntitlementDecision {
    if (check === CloudEntitlementCheck.OWNED) {
      // 服务说有：给权益，并把缓存补上（换机后第一次恢复就走这里）
      return { entitled: true, persist: cached ? undefined : true };
    }
    if (check === CloudEntitlementCheck.NOT_OWNED) {
      // 服务说没有：撤销，并清掉缓存。退款场景全靠这一条
      return { entitled: false, persist: cached ? false : undefined };
    }
    // 问不到：维持现状，一个字节都不改。离线不是撤销权益的理由
    return { entitled: cached };
  }
}
