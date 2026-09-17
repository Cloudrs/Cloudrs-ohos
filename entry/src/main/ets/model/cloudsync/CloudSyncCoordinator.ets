import { CloudAccountProfile, CloudAccountProfiles } from './CloudAccountProfile';
import { CloudPreference } from './CloudPreferencePolicy';
import { CloudDeviceSnapshot, CloudDeviceSnapshots } from './CloudDeviceSnapshot';
import { CloudProfileRecord, CloudPreferenceRecord, CloudSyncRecords } from './CloudSyncRecords';
import { CloudIdentityPort, CloudProfileSink } from './CloudSyncPorts';

/** 云目录里的多设备文件。实现见 utils/cloudsync/CloudDeviceFileStore。 */
export interface CloudDeviceStore {
  readAll(): Promise<CloudDeviceDocumentLike[]>;
  readOwn(deviceTag: string): Promise<string | undefined>;
  writeOwn(deviceTag: string, document: string): Promise<void>;
  removeOwn(deviceTag: string): Promise<boolean>;
}

export interface CloudDeviceDocumentLike {
  deviceTag: string;
  document: string;
}

/** 一台参与合并的设备。够页面把"其它设备"列出来，不含任何身份信息 */
export interface CloudDeviceSummary {
  deviceTag: string;
  deviceName?: string;
  updatedAt: number;
  /** 这台设备当前还在的账号数，墓碑不算 */
  profileCount: number;
}

export interface CloudMergedState {
  profiles: CloudAccountProfile[];
  preferences: CloudPreference[];
  /** 参与合并的设备文件数，含本机；新设备恢复时这个数说明"从几台设备拿到了数据" */
  deviceCount: number;
  /** 每台设备的摘要，顺序按最近更新在前 */
  devices: CloudDeviceSummary[];
}

/**
 * 多设备协调。读把所有设备的文件合并（新设备/重装靠这个拿回数据），
 * 写只改本机那一份——每个文件单写者，不会触发端云协同的整文件写冲突。
 */
export class CloudSyncCoordinator {
  private generation: number = 0;

  invalidate(): void {
    this.generation++;
  }

  /** 合并读取。单份文件坏掉只跳过它，不让一份坏文件毁掉整次恢复。 */
  async mergeAll(identity: CloudIdentityPort, store: CloudDeviceStore,
    onStage: (stage: string) => void = () => {},
    sink?: CloudProfileSink): Promise<CloudMergedState> {
    const generation = ++this.generation;
    onStage('huawei_login');
    const openId = await identity.signIn();
    this.assertActive(generation);
    if (typeof openId !== 'string' || openId.length === 0 || openId.length > 256) {
      throw new Error('INVALID_HUAWEI_IDENTITY');
    }
    onStage('account_check_before');
    await identity.assertCurrent(openId);
    this.assertActive(generation);
    onStage('cloud_file_read');
    const documents = await store.readAll();
    this.assertActive(generation);
    onStage('snapshot_merge');
    const profileGroups: CloudProfileRecord[][] = [];
    const preferenceGroups: CloudPreferenceRecord[][] = [];
    let deviceCount = 0;
    const devices: CloudDeviceSummary[] = [];
    for (const entry of documents) {
      try {
        // 归属校验不放水：别的华为账号的文件即使在同一目录也绝不读进来
        const snapshot = CloudDeviceSnapshots.decode(entry.document, openId, entry.deviceTag);
        profileGroups.push(snapshot.profiles);
        preferenceGroups.push(snapshot.preferences);
        devices.push({
          deviceTag: snapshot.deviceTag,
          deviceName: snapshot.deviceName,
          updatedAt: snapshot.updatedAt,
          profileCount: CloudSyncRecords.liveProfiles(snapshot.profiles).length
        });
        deviceCount++;
      } catch (_) {
        // 版本不认、归属不符、内容损坏：跳过这台设备，其余照常合并
      }
    }
    const mergedProfiles = CloudSyncRecords.mergeProfiles(profileGroups);
    const mergedPreferences = CloudSyncRecords.mergePreferences(preferenceGroups);
    const live = CloudSyncRecords.liveProfiles(mergedProfiles);
    onStage('account_check_after');
    // 落库前再确认一次账号：被切走时不能把上一个身份的资料并进新账号的分区
    await identity.assertCurrent(openId);
    this.assertActive(generation);
    if (sink) {
      onStage('profile_store');
      // ownerScope 用已验证的 openID，只在这里流转，不交给调用方
      sink.restore(openId, CloudAccountProfiles.encode(live));
      this.assertActive(generation);
    }
    onStage('complete');
    return {
      profiles: live,
      preferences: CloudSyncRecords.livePreferences(mergedPreferences),
      deviceCount: deviceCount,
      // 最近更新的排前面：用户找的通常是"刚在那台上改过"的设备
      devices: devices.sort((a: CloudDeviceSummary, b: CloudDeviceSummary) => b.updatedAt - a.updatedAt)
    };
  }

  /**
   * 把本机状态写进自己那份文件。删除以墓碑表达，否则别的设备下次合并会把账号带回来。
   * 落盘前后都校验账号：签名后账号若被切走，不能把旧身份的数据写进新账号的云目录。
   */
  async publish(identity: CloudIdentityPort, store: CloudDeviceStore, deviceTag: string,
    profiles: CloudAccountProfile[], preferences: CloudPreference[],
    deletedKeys: string[] = [], onStage: (stage: string) => void = () => {},
    deviceName?: string): Promise<number> {
    const generation = ++this.generation;
    onStage('huawei_login');
    const openId = await identity.signIn();
    this.assertActive(generation);
    if (typeof openId !== 'string' || openId.length === 0 || openId.length > 256) {
      throw new Error('INVALID_HUAWEI_IDENTITY');
    }
    onStage('account_check_before');
    await identity.assertCurrent(openId);
    this.assertActive(generation);

    onStage('snapshot_encode');
    const previous = await this.readOwnSnapshot(store, deviceTag, openId);
    // 时钟回拨保护：本次时间戳不能早于自己上一版，否则这次修改永远赢不过旧值
    const now = CloudSyncRecords.monotonicNow(previous?.updatedAt ?? 0);
    const records = CloudSyncCoordinator.buildRecords(previous, profiles, deletedKeys, now);
    const snapshot: CloudDeviceSnapshot = {
      schemaVersion: CloudDeviceSnapshots.SCHEMA_VERSION,
      ownerOpenId: openId,
      deviceTag: deviceTag,
      deviceName: deviceName,
      updatedAt: now,
      profiles: CloudSyncRecords.pruneTombstones(records, now),
      preferences: preferences.map((preference: CloudPreference) => {
        const record: CloudPreferenceRecord = {
          key: preference.key,
          value: preference.value,
          updatedAt: now
        };
        return CloudSyncRecords.validatePreferenceRecord(record);
      })
    };
    const document = CloudDeviceSnapshots.encode(snapshot);
    // 用读路径自检：写出去的必须是读得回来的
    CloudDeviceSnapshots.decode(document, openId, deviceTag);

    onStage('account_check_after');
    await identity.assertCurrent(openId);
    this.assertActive(generation);
    onStage('cloud_file_write');
    await store.writeOwn(deviceTag, document);
    this.assertActive(generation);
    onStage('complete');
    return snapshot.profiles.length;
  }

  /** 只删本机那一份文件，别的设备的不碰 */
  async withdraw(identity: CloudIdentityPort, store: CloudDeviceStore,
    deviceTag: string): Promise<boolean> {
    const generation = ++this.generation;
    const openId = await identity.signIn();
    this.assertActive(generation);
    await identity.assertCurrent(openId);
    this.assertActive(generation);
    const removed = await store.removeOwn(deviceTag);
    this.assertActive(generation);
    return removed;
  }

  /**
   * 移除另一台设备的那份文件。
   *
   * 为什么需要这个：设备标记是本机随机生成的，重装后会换一个新的，
   * 旧文件永远留在云目录里，在"其它设备"列表上表现为一台永远不会消失的幽灵设备。
   * 而"很久没更新"并不等于"已失效"——一台关机一个月的设备看起来一模一样，
   * 所以不能按时间自动删，只能由用户对着列表点。
   *
   * 删之前必须先把文件解出来并通过归属校验：解不开或归属对不上就拒删。
   * 宁可留一份删不掉的垃圾，也不能误删别人的文件。
   */
  async forget(identity: CloudIdentityPort, store: CloudDeviceStore,
    deviceTag: string): Promise<boolean> {
    const generation = ++this.generation;
    const openId = await identity.signIn();
    this.assertActive(generation);
    if (typeof openId !== 'string' || openId.length === 0 || openId.length > 256) {
      throw new Error('INVALID_HUAWEI_IDENTITY');
    }
    await identity.assertCurrent(openId);
    this.assertActive(generation);
    const document = await store.readOwn(CloudDeviceSnapshots.checkDeviceTag(deviceTag));
    this.assertActive(generation);
    if (document === undefined) {
      // 文件本来就不在了，当作已移除
      return false;
    }
    // 归属校验：decode 会同时核对 ownerOpenId 与文件名里的设备标记，不通过就抛
    CloudDeviceSnapshots.decode(document, openId, deviceTag);
    this.assertActive(generation);
    const removed = await store.removeOwn(deviceTag);
    this.assertActive(generation);
    return removed;
  }

  /**
   * 把本机现状与自己上一版比对，得出这次要写的记录。
   * 只有内容真的变了才更新时间戳，否则每次发布都把自己刷成最新、白白赢过别的设备。
   */
  private static buildRecords(previous: CloudDeviceSnapshot | undefined,
    profiles: CloudAccountProfile[], deletedKeys: string[], now: number): CloudProfileRecord[] {
    const previousByKey = new Map<string, CloudProfileRecord>();
    if (previous) {
      for (const record of previous.profiles) {
        try {
          const checked = CloudSyncRecords.validateProfileRecord(record);
          previousByKey.set(CloudSyncRecords.profileKey(checked), checked);
        } catch (_) {
          // 自己上一版里的坏记录：丢掉，不要带进新版本
        }
      }
    }
    const result = new Map<string, CloudProfileRecord>();
    for (const profile of profiles) {
      const candidate: CloudProfileRecord = {
        siteUrl: profile.siteUrl,
        username: profile.username,
        displayName: profile.displayName,
        updatedAt: now,
        deleted: false
      };
      const key = CloudSyncRecords.profileKey(candidate);
      const old = previousByKey.get(key);
      if (old && !old.deleted && old.displayName === candidate.displayName) {
        // 没变就沿用旧时间戳，别去抢别的设备的修改
        candidate.updatedAt = old.updatedAt;
      }
      result.set(key, CloudSyncRecords.validateProfileRecord(candidate));
    }
    // 删除的账号留墓碑；本机不再有这条，但别的设备还得知道它被删了
    for (const key of deletedKeys) {
      const old = previousByKey.get(key);
      if (result.has(key)) {
        continue;
      }
      const parsed = JSON.parse(key) as string[];
      if (!Array.isArray(parsed) || parsed.length !== 2) {
        continue;
      }
      try {
        result.set(key, CloudSyncRecords.validateProfileRecord({
          siteUrl: parsed[0],
          username: parsed[1],
          displayName: old?.displayName ?? '',
          updatedAt: old?.deleted === true ? old.updatedAt : now,
          deleted: true
        }));
      } catch (_) {
        // 删除键本身不合法：跳过，不要写一条标识不出账号的墓碑
      }
    }
    // 自己上一版里的墓碑要继续带着，直到过期被 pruneTombstones 清掉
    for (const entry of previousByKey.entries()) {
      if (!result.has(entry[0]) && entry[1].deleted) {
        result.set(entry[0], entry[1]);
      }
    }
    return Array.from(result.values());
  }

  private async readOwnSnapshot(store: CloudDeviceStore, deviceTag: string,
    openId: string): Promise<CloudDeviceSnapshot | undefined> {
    const document = await store.readOwn(deviceTag);
    if (document === undefined) {
      return undefined;
    }
    try {
      return CloudDeviceSnapshots.decode(document, openId, deviceTag);
    } catch (_) {
      // 自己上一版损坏或归属变了：当作没有，从头写一份新的
      return undefined;
    }
  }

  /** 读本机已合并的资料，不碰云端。进页面时把上次结果显示回来用。 */
  async listRestored(identity: CloudIdentityPort, sink: CloudProfileSink): Promise<CloudAccountProfile[]> {
    const generation = ++this.generation;
    const openId = await identity.signIn();
    this.assertActive(generation);
    if (typeof openId !== 'string' || openId.length === 0 || openId.length > 256) {
      throw new Error('INVALID_HUAWEI_IDENTITY');
    }
    await identity.assertCurrent(openId);
    this.assertActive(generation);
    const profiles = sink.list(openId);
    this.assertActive(generation);
    return profiles;
  }

  /** 清空当前身份名下的本机资料，返回删掉的条数。不碰云端，也不碰别的 owner 分区。 */
  async clearRestored(identity: CloudIdentityPort, sink: CloudProfileSink): Promise<number> {
    const generation = ++this.generation;
    const openId = await identity.signIn();
    this.assertActive(generation);
    if (typeof openId !== 'string' || openId.length === 0 || openId.length > 256) {
      throw new Error('INVALID_HUAWEI_IDENTITY');
    }
    // 删之前确认账号没变，否则会清掉另一个华为账号名下的资料
    await identity.assertCurrent(openId);
    this.assertActive(generation);
    const removed = sink.clear(openId);
    this.assertActive(generation);
    return removed;
  }

  private assertActive(generation: number): void {
    if (generation !== this.generation) {
      throw new Error('STALE_CLOUD_READ');
    }
  }
}
