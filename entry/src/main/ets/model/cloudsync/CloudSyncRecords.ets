import { CloudAccountProfile, CloudAccountProfiles } from './CloudAccountProfile';
import { CloudPreference, CloudPreferencePolicy } from './CloudPreferencePolicy';

/** 账号记录的线上形态：资料本身 + 修订时间 + 删除墓碑 */
export interface CloudProfileRecord {
  siteUrl: string;
  username: string;
  displayName: string;
  updatedAt: number;
  /** 墓碑。删除必须留痕，否则别的设备下次同步会把它当新账号"恢复"回来 */
  deleted: boolean;
}

export interface CloudPreferenceRecord {
  key: string;
  value: string | number | boolean;
  updatedAt: number;
}

/**
 * 多设备合并。每台设备只写自己的文件，读时把所有设备的文件并起来，
 * 同一条记录按 updatedAt 取新的——包括墓碑，所以删除能跨设备传播。
 */
export class CloudSyncRecords {
  static readonly MAX_RECORDS: number = 500;
  /** 墓碑不能永久留着，但也不能删太早，否则还没同步到的设备会把账号带回来 */
  static readonly TOMBSTONE_TTL_MS: number = 90 * 24 * 60 * 60 * 1000;

  static profileKey(record: CloudProfileRecord): string {
    return JSON.stringify([record.siteUrl, record.username]);
  }

  /** 时间戳必须是有限正整数。缺失或非法一律归零，让它在比较里必输而不是赢。 */
  private static checkedTime(value: number): number {
    if (typeof value !== 'number' || !Number.isFinite(value) || value < 0) {
      return 0;
    }
    return Math.floor(value);
  }

  static validateProfileRecord(source: CloudProfileRecord): CloudProfileRecord {
    if (!source || typeof source !== 'object' || typeof source.deleted !== 'boolean') {
      throw new Error('Invalid profile record');
    }
    // 墓碑的 displayName 可以是空串，但站点和用户名必须仍然合法，否则无法标识要删哪条
    const profile = CloudAccountProfiles.validate({
      schemaVersion: 1,
      siteUrl: source.siteUrl,
      username: source.username,
      displayName: typeof source.displayName === 'string' ? source.displayName : ''
    });
    return {
      siteUrl: profile.siteUrl,
      username: profile.username,
      displayName: profile.displayName,
      updatedAt: CloudSyncRecords.checkedTime(source.updatedAt),
      deleted: source.deleted
    };
  }

  static validatePreferenceRecord(source: CloudPreferenceRecord): CloudPreferenceRecord {
    const checked = CloudPreferencePolicy.sanitize({ key: source.key, value: source.value });
    return {
      key: checked.key,
      value: checked.value,
      updatedAt: CloudSyncRecords.checkedTime(source.updatedAt)
    };
  }

  /**
   * 合并多份账号记录。同一条取 updatedAt 大的；完全同时则删除优先——
   * 宁可让用户重新加一次账号，也好过删不掉的幽灵账号。
   */
  static mergeProfiles(groups: CloudProfileRecord[][]): CloudProfileRecord[] {
    const merged = new Map<string, CloudProfileRecord>();
    for (const group of groups) {
      for (const source of group) {
        let record: CloudProfileRecord;
        try {
          record = CloudSyncRecords.validateProfileRecord(source);
        } catch (_) {
          continue;
        }
        const key = CloudSyncRecords.profileKey(record);
        const current = merged.get(key);
        if (!current || CloudSyncRecords.profileWins(record, current)) {
          merged.set(key, record);
        }
      }
    }
    if (merged.size > CloudSyncRecords.MAX_RECORDS) {
      throw new Error('Too many merged records');
    }
    return Array.from(merged.values());
  }

  private static profileWins(candidate: CloudProfileRecord, current: CloudProfileRecord): boolean {
    if (candidate.updatedAt !== current.updatedAt) {
      return candidate.updatedAt > current.updatedAt;
    }
    // 时间戳打平：删除赢。幽灵账号比"多删一次"烦人得多
    return candidate.deleted && !current.deleted;
  }

  static mergePreferences(groups: CloudPreferenceRecord[][]): CloudPreferenceRecord[] {
    const merged = new Map<string, CloudPreferenceRecord>();
    for (const group of groups) {
      for (const source of group) {
        let record: CloudPreferenceRecord;
        try {
          record = CloudSyncRecords.validatePreferenceRecord(source);
        } catch (_) {
          // 本机不认识的配置项跳过，不让一条陌生配置毁掉整次合并
          continue;
        }
        const current = merged.get(record.key);
        if (!current || record.updatedAt > current.updatedAt) {
          merged.set(record.key, record);
        }
      }
    }
    return Array.from(merged.values());
  }

  /** 合并结果里活着的账号，供 UI 展示 */
  static liveProfiles(records: CloudProfileRecord[]): CloudAccountProfile[] {
    const live: CloudAccountProfile[] = [];
    for (const record of records) {
      if (record.deleted) {
        continue;
      }
      live.push({
        schemaVersion: 1,
        siteUrl: record.siteUrl,
        username: record.username,
        displayName: record.displayName
      });
    }
    return live;
  }

  static livePreferences(records: CloudPreferenceRecord[]): CloudPreference[] {
    const live: CloudPreference[] = [];
    for (const record of records) {
      live.push({ key: record.key, value: record.value });
    }
    return live;
  }

  /** 过期墓碑清理。只在写自己的文件时做，不动别的设备的文件。 */
  static pruneTombstones(records: CloudProfileRecord[], now: number = Date.now()): CloudProfileRecord[] {
    const kept: CloudProfileRecord[] = [];
    for (const record of records) {
      if (record.deleted && now - record.updatedAt > CloudSyncRecords.TOMBSTONE_TTL_MS) {
        continue;
      }
      kept.push(record);
    }
    return kept;
  }

  /**
   * 时钟回拨保护：新写入的时间戳不能早于这份文件上次的时间戳。
   * 设备时钟往回跳时，本次修改会因为"更旧"而永远赢不过旧值。
   */
  static monotonicNow(previous: number, now: number = Date.now()): number {
    const checked = CloudSyncRecords.checkedTime(now);
    return checked > previous ? checked : previous + 1;
  }
}
