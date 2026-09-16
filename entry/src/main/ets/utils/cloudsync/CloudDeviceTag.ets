import { util } from '@kit.ArkTS';
import Constant from '../../model/Constant';
import { CloudDeviceSnapshots } from '../../model/cloudsync/CloudDeviceSnapshot';
import UserPreferences from '../../model/UserPreferences';

/**
 * 本机设备标记。只是一串本地生成的随机十六进制，**不含任何真实设备标识**，
 * 作用仅仅是让每台设备写自己那份云文件。
 *
 * 重装会丢失标记、生成新的，于是旧文件成为"孤儿"——这不是缺陷：
 * 旧文件仍会被读取合并，重装后数据照样回得来。
 */
export class CloudDeviceTag {
  private static readonly KEY: string = 'cloud_sync_device_tag';
  private static readonly LENGTH: number = 16;

  static current(): string {
    const stored = UserPreferences.getSync(Constant.USER_PREFERENCES, CloudDeviceTag.KEY, '') as string;
    if (typeof stored === 'string' && stored.length > 0) {
      try {
        return CloudDeviceSnapshots.checkDeviceTag(stored);
      } catch (_) {
        // 存着的值不合法（历史遗留或被改过）：重新生成一个，不要拿它去拼文件名
      }
    }
    const generated = CloudDeviceTag.generate();
    UserPreferences.putCriticalSync(Constant.USER_PREFERENCES, CloudDeviceTag.KEY, generated);
    return generated;
  }

  private static generate(): string {
    // UUID 去掉连字符后取前 16 位，落在 [a-z0-9]{8,32} 的约定内
    const uuid = util.generateRandomUUID().replace(/-/g, '').toLowerCase();
    return uuid.substring(0, CloudDeviceTag.LENGTH);
  }
}
