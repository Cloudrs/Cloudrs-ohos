import { CloudAccountProfile, CloudAccountProfiles } from '../../model/cloudsync/CloudAccountProfile';
import { DbUserInfo } from '../../model/net/ApiTypes';
import UserDatabase from '../../model/UserDatabase';
import AppLogger from '../AppLogger';

const TAG: string = 'CloudAccountGateway';

/**
 * 本机账号列表的只读投影。
 *
 * 只取站点、用户名和昵称——密码、cookie、refresh_token 这些在 project() 里
 * 就进不来，这里再强调一次：同步的是"有哪些账号"，不是"怎么登进去"。
 */
export class LocalAccountGateway {
  /** 读本机账号并投影。单个账号校验不过就跳过，不让一条坏记录挡住整次发布。 */
  static collect(): CloudAccountProfile[] {
    const profiles: CloudAccountProfile[] = [];
    let users: DbUserInfo[] = [];
    try {
      users = UserDatabase.listUserInfo();
    } catch (err) {
      AppLogger.error(TAG, `list local accounts failed: ${(err as Error)?.message ?? err}`);
      return profiles;
    }
    const seen = new Set<string>();
    for (const user of users) {
      try {
        const profile = CloudAccountProfiles.project(user);
        const key = CloudAccountProfiles.key(profile);
        // 同一站点同一用户名只留一条，重复记录不该在云端各占一份
        if (seen.has(key)) {
          continue;
        }
        seen.add(key);
        profiles.push(profile);
      } catch (_) {
        // 站点地址不合规、用户名为空等历史数据：不导出，免得把坏值同步到别的设备
      }
    }
    return profiles;
  }
}
