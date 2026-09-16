import { common } from '@kit.AbilityKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { CloudAccountProfile } from '../../model/cloudsync/CloudAccountProfile';
import { CloudDeletionLog } from '../../model/cloudsync/CloudDeletionLog';
import { CloudDiagnosticProfiles } from '../../model/cloudsync/CloudDiagnosticProfiles';
import { CloudPreference } from '../../model/cloudsync/CloudPreferencePolicy';
import { CloudSyncCoordinator } from '../../model/cloudsync/CloudSyncCoordinator';
import AppLogger from '../AppLogger';
import { CloudDeviceFileStore } from './CloudDeviceFileStore';
import { CloudDeviceTag } from './CloudDeviceTag';
import { HuaweiCloudIdentity } from './HuaweiCloudIdentity';
import { LocalAccountGateway } from './LocalAccountGateway';
import { LocalPreferenceGateway } from './LocalPreferenceGateway';

const TAG: string = 'CloudWriteProbe';

/** 诊断轨迹。失败时页面要说清卡在哪一步，而这些细节只有发布过程自己知道。 */
export interface CloudPublishTrace {
  stage: string;
  /** 文件存储自己的细分阶段，只有走到写文件才会有 */
  storeStage?: string;
}

export interface CloudPublishOptions {
  /**
   * 本机一条账号都没有时，是否退回合成资料（example.com）。
   * 只给 DEBUG 的手动入口用：自动发布绝不能把假账号悄悄写进用户云空间。
   */
  allowDiagnosticProfiles?: boolean;
  trace?: CloudPublishTrace;
}

export interface CloudPublishOutcome {
  profileCount: number;
  preferenceCount: number;
  tombstoneCount: number;
  /** 这次发的是合成资料而不是本机真实账号 */
  usedDiagnosticProfiles: boolean;
}

/**
 * 把本机状态发布到自己那份云文件。
 *
 * 从 CloudSyncPage 里剥出来的原因很直接：自动同步不该依赖某个页面开着。
 * 之前 publisher 由云同步页在 aboutToAppear 注入，用户正常用 App 根本不会
 * 停在那一页，等于自动同步只在"盯着它看"的时候才工作。
 *
 * 这里只做发布，不碰任何 UI 状态；提示文案与忙碌态留在页面。
 */
export class CloudSyncPublisher {
  private static context?: common.UIAbilityContext;
  /** 自己的协调器：页面离开时会 invalidate 它那个，不能连带掐掉后台发布 */
  private static coordinator: CloudSyncCoordinator = new CloudSyncCoordinator();

  /** 由 MainAbility 在启动时注入，使发布不依赖任何页面的生命周期 */
  static bindContext(context?: common.UIAbilityContext): void {
    CloudSyncPublisher.context = context;
  }

  static isReady(): boolean {
    return CloudSyncPublisher.context !== undefined;
  }

  /**
   * 写进云文件的设备名，只为了让别的设备把这台列成人话而不是一串随机十六进制。
   * marketName 拿不到时退回 productModel，两个都没有就不写——宁可不显示也不编。
   */
  private static localDeviceName(): string | undefined {
    try {
      const market = deviceInfo.marketName;
      if (typeof market === 'string' && market.length > 0) {
        return market;
      }
      return deviceInfo.productModel;
    } catch (_) {
      return undefined;
    }
  }

  static async publish(options: CloudPublishOptions = {}): Promise<CloudPublishOutcome> {
    const context = CloudSyncPublisher.context;
    if (!context) {
      throw new Error('CLOUD_PUBLISH_CONTEXT_MISSING');
    }
    const trace: CloudPublishTrace = options.trace ?? { stage: 'context' };
    const store = new CloudDeviceFileStore(context);
    const preferences: CloudPreference[] = new LocalPreferenceGateway(context).collect();
    const deviceTag = CloudDeviceTag.current();
    const local: CloudAccountProfile[] = LocalAccountGateway.collect();
    const useDiagnostic = local.length === 0 && options.allowDiagnosticProfiles === true;
    const profiles = useDiagnostic ? CloudDiagnosticProfiles.build() : local;
    const deletedKeys = CloudDeletionLog.pending();
    try {
      // 只写本机那一份文件，别的设备的文件一律不碰
      const count = await CloudSyncPublisher.coordinator.publish(new HuaweiCloudIdentity(context),
        store, deviceTag, profiles, preferences, deletedKeys, (nextStage: string) => {
          trace.stage = nextStage;
          AppLogger.info(TAG, `stage=${nextStage}`);
        }, CloudSyncPublisher.localDeviceName());
      // 墓碑已经进了自己那份云文件，本机不必再记；只清这次真发出去的那些
      CloudDeletionLog.clear(deletedKeys);
      return {
        profileCount: count,
        preferenceCount: preferences.length,
        tombstoneCount: deletedKeys.length,
        usedDiagnosticProfiles: useDiagnostic
      };
    } catch (error) {
      trace.storeStage = store.diagnosticStage;
      throw error as Error;
    }
  }
}
