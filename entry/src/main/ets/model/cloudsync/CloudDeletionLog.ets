import Constant from '../Constant';
import UserPreferences from '../UserPreferences';
import { CloudDeletionLedger } from './CloudDeletionLedger';

/**
 * 本机删除意图的记账（存储薄壳，逻辑在 CloudDeletionLedger）。
 *
 * 账号从 UserDatabase 删掉之后就查不到了，但别的设备还得知道"它被删了"，
 * 否则下次合并会把它当新账号带回来。所以删除的那一刻必须单独记一笔，
 * 等发布时转成墓碑写进云端；发布成功后清账。
 */
export class CloudDeletionLog {
  private static readonly KEY: string = 'cloud_sync_deleted_keys';

  static record(siteUrl: string, username: string): void {
    const before = CloudDeletionLog.pending();
    const after = CloudDeletionLedger.append(before, siteUrl, username);
    if (after.length !== before.length) {
      CloudDeletionLog.save(after);
    }
  }

  static pending(): string[] {
    return CloudDeletionLedger.parse(
      UserPreferences.getSync(Constant.USER_PREFERENCES, CloudDeletionLog.KEY, '[]') as string);
  }

  static clear(published: string[]): void {
    if (published.length === 0) {
      return;
    }
    CloudDeletionLog.save(CloudDeletionLedger.removePublished(CloudDeletionLog.pending(), published));
  }

  private static save(keys: string[]): void {
    // 删除意图必须同步落盘：进程被回收后丢了这笔账，删除就再也传不出去了
    UserPreferences.putCriticalSync(Constant.USER_PREFERENCES, CloudDeletionLog.KEY,
      JSON.stringify(keys.slice(0, CloudDeletionLedger.MAX_ENTRIES)));
  }
}
