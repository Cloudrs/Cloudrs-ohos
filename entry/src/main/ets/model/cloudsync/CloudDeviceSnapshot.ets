import { CloudProfileRecord, CloudPreferenceRecord, CloudSyncRecords } from './CloudSyncRecords';

/**
 * v2 单设备快照。每台设备只写自己那一份，所以文件永远只有一个写者，
 * 端云协同的整文件同步不会在这里产生写冲突。
 */
export interface CloudDeviceSnapshot {
  schemaVersion: number;
  ownerOpenId: string;
  deviceTag: string;
  /**
   * 设备的市场名，只为了在"其它设备"列表里显示得像人话——deviceTag 是随机十六进制，
   * 给用户看等于没说。可选字段：老文件没有这一项，读到 undefined 属正常。
   */
  deviceName?: string;
  updatedAt: number;
  profiles: CloudProfileRecord[];
  preferences: CloudPreferenceRecord[];
}

export class CloudDeviceSnapshots {
  static readonly SCHEMA_VERSION: number = 2;
  static readonly MAX_DOCUMENT_LENGTH: number = 2 * 1024 * 1024;
  /** 设备标记进文件名，必须限死字符集，免得拼出奇怪路径 */
  static readonly DEVICE_TAG_PATTERN: RegExp = /^[a-z0-9]{8,32}$/;
  static readonly FILE_PREFIX: string = 'cloudrs-profiles-';
  static readonly FILE_SUFFIX: string = '-v2.json';

  /** 设备名最多这么长，超了截断。这是展示用的标签，不是标识符 */
  static readonly MAX_DEVICE_NAME_LENGTH: number = 64;

  /**
   * 设备名进的是用户自己的云文件，但仍要清洗：控制字符会把 JSON 和列表渲染搞乱，
   * 超长的名字会挤掉整行。拿不到干净值就返回 undefined，宁可不显示也不显示垃圾。
   */
  static sanitizeDeviceName(name: string | undefined): string | undefined {
    if (typeof name !== 'string') {
      return undefined;
    }
    const trimmed = name.replace(/[\u0000-\u001f\u007f]/g, '').trim();
    if (trimmed.length === 0) {
      return undefined;
    }
    return trimmed.substring(0, CloudDeviceSnapshots.MAX_DEVICE_NAME_LENGTH);
  }

  static checkDeviceTag(deviceTag: string): string {
    if (typeof deviceTag !== 'string' || !CloudDeviceSnapshots.DEVICE_TAG_PATTERN.test(deviceTag)) {
      throw new Error('INVALID_DEVICE_TAG');
    }
    return deviceTag;
  }

  static fileName(deviceTag: string): string {
    return `${CloudDeviceSnapshots.FILE_PREFIX}` +
      `${CloudDeviceSnapshots.checkDeviceTag(deviceTag)}${CloudDeviceSnapshots.FILE_SUFFIX}`;
  }

  /** 从文件名取回设备标记；不是本协议的文件返回 undefined，调用方据此跳过 */
  static deviceTagFromFileName(fileName: string): string | undefined {
    if (typeof fileName !== 'string' || !fileName.startsWith(CloudDeviceSnapshots.FILE_PREFIX) ||
      !fileName.endsWith(CloudDeviceSnapshots.FILE_SUFFIX)) {
      return undefined;
    }
    const tag = fileName.substring(CloudDeviceSnapshots.FILE_PREFIX.length,
      fileName.length - CloudDeviceSnapshots.FILE_SUFFIX.length);
    return CloudDeviceSnapshots.DEVICE_TAG_PATTERN.test(tag) ? tag : undefined;
  }

  static encode(snapshot: CloudDeviceSnapshot): string {
    CloudDeviceSnapshots.checkDeviceTag(snapshot.deviceTag);
    if (typeof snapshot.ownerOpenId !== 'string' || snapshot.ownerOpenId.length === 0 ||
      snapshot.ownerOpenId.length > 256) {
      throw new Error('INVALID_HUAWEI_IDENTITY');
    }
    const checked: CloudDeviceSnapshot = {
      schemaVersion: CloudDeviceSnapshots.SCHEMA_VERSION,
      ownerOpenId: snapshot.ownerOpenId,
      deviceTag: snapshot.deviceTag,
      deviceName: CloudDeviceSnapshots.sanitizeDeviceName(snapshot.deviceName),
      updatedAt: snapshot.updatedAt,
      // 重建每一条：调用方多塞的字段进不来
      profiles: snapshot.profiles.map((record: CloudProfileRecord) =>
        CloudSyncRecords.validateProfileRecord(record)),
      preferences: snapshot.preferences.map((record: CloudPreferenceRecord) =>
        CloudSyncRecords.validatePreferenceRecord(record))
    };
    const document = JSON.stringify(checked);
    if (document.length > CloudDeviceSnapshots.MAX_DOCUMENT_LENGTH) {
      throw new Error('SNAPSHOT_TOO_LARGE');
    }
    return document;
  }

  /**
   * 解析一份设备快照。归属必须等于当前已验证身份——这条不能宽容，
   * 别的账号的文件即使躺在同一个目录里也绝不能读进来。
   */
  static decode(document: string, openId: string, expectedDeviceTag?: string): CloudDeviceSnapshot {
    if (typeof openId !== 'string' || openId.length === 0 || openId.length > 256) {
      throw new Error('INVALID_HUAWEI_IDENTITY');
    }
    if (document.length > CloudDeviceSnapshots.MAX_DOCUMENT_LENGTH) {
      throw new Error('SNAPSHOT_TOO_LARGE');
    }
    const parsed = JSON.parse(document) as CloudDeviceSnapshot;
    if (!parsed || typeof parsed !== 'object' ||
      parsed.schemaVersion !== CloudDeviceSnapshots.SCHEMA_VERSION ||
      typeof parsed.ownerOpenId !== 'string' || parsed.ownerOpenId !== openId) {
      throw new Error('SNAPSHOT_OWNER_OR_VERSION_MISMATCH');
    }
    CloudDeviceSnapshots.checkDeviceTag(parsed.deviceTag);
    // 文件名里的标记和内容里的必须一致，否则文件被改过名或被伪造
    if (expectedDeviceTag !== undefined && parsed.deviceTag !== expectedDeviceTag) {
      throw new Error('DEVICE_TAG_MISMATCH');
    }
    if (!Array.isArray(parsed.profiles) || !Array.isArray(parsed.preferences)) {
      throw new Error('INVALID_PROFILE_SNAPSHOT');
    }
    return {
      schemaVersion: parsed.schemaVersion,
      ownerOpenId: parsed.ownerOpenId,
      deviceTag: parsed.deviceTag,
      // 别的设备写的名字同样要清洗：文件可能来自旧版本，也可能被改过
      deviceName: CloudDeviceSnapshots.sanitizeDeviceName(parsed.deviceName),
      updatedAt: typeof parsed.updatedAt === 'number' ? parsed.updatedAt : 0,
      profiles: parsed.profiles,
      preferences: parsed.preferences
    };
  }
}
