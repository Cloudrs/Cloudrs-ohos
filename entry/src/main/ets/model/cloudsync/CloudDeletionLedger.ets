import { CloudSyncRecords } from './CloudSyncRecords';

/**
 * 删除账本的纯逻辑。不碰任何存储，便于单测覆盖去重、清账与非法输入这些真正会出错的地方；
 * 读写偏好的薄壳见 CloudDeletionLog。
 */
export class CloudDeletionLedger {
  /** 删得再多也不该无限攒；超出说明本机在异常地批量删，不再继续记 */
  static readonly MAX_ENTRIES: number = 500;

  /** 与合并侧同一个键构造，避免两边对"同一个账号"的理解出现偏差 */
  static keyOf(siteUrl: string, username: string): string | undefined {
    try {
      return CloudSyncRecords.profileKey(CloudSyncRecords.validateProfileRecord({
        siteUrl: siteUrl, username: username, displayName: '', updatedAt: 0, deleted: true
      }));
    } catch (_) {
      // 站点或用户名不合法：这条本来也同步不上去
      return undefined;
    }
  }

  static parse(raw: string): string[] {
    if (typeof raw !== 'string' || raw.length === 0) {
      return [];
    }
    try {
      const parsed = JSON.parse(raw) as string[];
      if (!Array.isArray(parsed)) {
        return [];
      }
      return parsed.filter((key: string) => typeof key === 'string' && key.length > 0);
    } catch (_) {
      // 账本本身坏了：当作没有待办，不要让它阻断发布
      return [];
    }
  }

  static append(existing: string[], siteUrl: string, username: string): string[] {
    const key = CloudDeletionLedger.keyOf(siteUrl, username);
    if (key === undefined || existing.includes(key) ||
      existing.length >= CloudDeletionLedger.MAX_ENTRIES) {
      return existing;
    }
    return existing.concat([key]);
  }

  /** 只去掉这次真的发布出去的那些；期间新删的账号不能被一起抹掉 */
  static removePublished(existing: string[], published: string[]): string[] {
    if (published.length === 0) {
      return existing;
    }
    return existing.filter((key: string) => !published.includes(key));
  }
}
