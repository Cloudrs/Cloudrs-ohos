import { CloudAccountProfile, CloudAccountProfiles } from './CloudAccountProfile';
import { CloudPreference } from './CloudPreferencePolicy';
import { CloudPreferences } from './CloudPreferences';

export interface CloudIdentityPort {
  signIn(): Promise<string>;
  assertCurrent(openId: string): Promise<void>;
}

export interface CloudSnapshotReader {
  read(): Promise<string>;
}

/** DEBUG 联调专用：只管理那一个固定诊断文件，不是正式同步的写入协议。 */
export interface CloudSnapshotWriter {
  write(document: string): Promise<void>;
  remove(): Promise<boolean>;
}

/** 本机资料仓库。ownerScope 由 probe 内部的已验证身份提供，调用方拿不到也传不进来。 */
export interface CloudProfileSink {
  restore(ownerScope: string, document: string): CloudAccountProfile[];
  list(ownerScope: string): CloudAccountProfile[];
  clear(ownerScope: string): number;
}

interface CloudProfileSnapshot {
  schemaVersion: number;
  ownerOpenId: string;
  profiles: CloudAccountProfile[];
  /** 旧快照没有这个字段，解出来按空处理，不能因此判定整份快照无效 */
  preferences?: CloudPreference[];
}

/** 解码结果。账号与配置分开返回，调用方各取所需。 */
export interface CloudSnapshot {
  profiles: CloudAccountProfile[];
  preferences: CloudPreference[];
}

/** 恢复结果。账号已落库；配置只解出来交给调用方，**不在这里自动应用**。 */
export interface CloudRestoreResult {
  profiles: CloudAccountProfile[];
  preferences: CloudPreference[];
}

/** Diagnostic snapshot only, not the future multi-writer operation log. */
export class CloudRestoreProbe {
  private generation: number = 0;

  invalidate(): void {
    this.generation++;
  }

  async read(identity: CloudIdentityPort, reader: CloudSnapshotReader,
    onStage: (stage: string) => void = () => {}): Promise<CloudAccountProfile[]> {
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
    const document = await reader.read();
    this.assertActive(generation);
    onStage('snapshot_validate');
    const snapshot = CloudRestoreProbe.decode(document, openId);
    onStage('account_check_after');
    await identity.assertCurrent(openId);
    this.assertActive(generation);
    onStage('complete');
    return snapshot.profiles;
  }

  /**
   * 读云端快照并合并进本机资料仓库，返回合并后的全量资料。
   * openID 只在方法内部流转，既不返回也不交给调用方，避免身份散进页面状态。
   */
  async restoreProfiles(identity: CloudIdentityPort, reader: CloudSnapshotReader, sink: CloudProfileSink,
    onStage: (stage: string) => void = () => {}): Promise<CloudRestoreResult> {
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
    const document = await reader.read();
    this.assertActive(generation);
    onStage('snapshot_validate');
    const snapshot = CloudRestoreProbe.decode(document, openId);
    onStage('account_check_after');
    // 落库前再确认一次：账号被切走时不能把上一个身份的资料并进新账号的分区
    await identity.assertCurrent(openId);
    this.assertActive(generation);
    onStage('profile_store');
    const merged = sink.restore(openId, CloudAccountProfiles.encode(snapshot.profiles));
    this.assertActive(generation);
    onStage('complete');
    // 配置不在这里落地：覆盖本机设置必须经用户确认，交由调用方决定
    return { profiles: merged, preferences: snapshot.preferences };
  }

  /** 读本机已恢复的资料，不碰云端。用于进页面时把上次的恢复结果显示回来。 */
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

  /** 写入前后都校验账号：签名后账号若被切走，绝不能把旧身份的快照写进新账号的云目录。 */
  async writeDiagnostic(identity: CloudIdentityPort, writer: CloudSnapshotWriter,
    profiles: CloudAccountProfile[], onStage: (stage: string) => void = () => {},
    preferences: CloudPreference[] = []): Promise<number> {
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
    const document = CloudRestoreProbe.encode(profiles, openId, preferences);
    // 用读路径自检一遍：写出去的必须是读得回来的，否则联调只会验出自己的编码 bug
    const checked = CloudRestoreProbe.decode(document, openId);
    onStage('account_check_after');
    await identity.assertCurrent(openId);
    this.assertActive(generation);
    onStage('cloud_file_write');
    await writer.write(document);
    this.assertActive(generation);
    onStage('complete');
    return checked.profiles.length;
  }

  /** 只删自己写的那个固定文件；返回它此前是否存在。 */
  async removeDiagnostic(identity: CloudIdentityPort, writer: CloudSnapshotWriter,
    onStage: (stage: string) => void = () => {}): Promise<boolean> {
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
    onStage('cloud_file_delete');
    const existed = await writer.remove();
    this.assertActive(generation);
    onStage('complete');
    return existed;
  }

  static encode(profiles: CloudAccountProfile[], openId: string,
    preferences: CloudPreference[] = []): string {
    if (typeof openId !== 'string' || openId.length === 0 || openId.length > 256) {
      throw new Error('INVALID_HUAWEI_IDENTITY');
    }
    const snapshot: CloudProfileSnapshot = {
      schemaVersion: 1,
      ownerOpenId: openId,
      // 走一遍 encode/decode，拿到的是校验并重建过的对象，调用方多塞的字段进不来
      profiles: CloudAccountProfiles.decode(CloudAccountProfiles.encode(profiles)),
      preferences: CloudPreferences.decode(CloudPreferences.encode(preferences))
    };
    const document = JSON.stringify(snapshot);
    if (document.length > CloudAccountProfiles.MAX_DOCUMENT_LENGTH) {
      throw new Error('SNAPSHOT_TOO_LARGE');
    }
    return document;
  }

  static decode(document: string, openId: string): CloudSnapshot {
    if (typeof openId !== 'string' || openId.length === 0 || openId.length > 256) {
      throw new Error('INVALID_HUAWEI_IDENTITY');
    }
    if (document.length > CloudAccountProfiles.MAX_DOCUMENT_LENGTH) {
      throw new Error('SNAPSHOT_TOO_LARGE');
    }
    const snapshot = JSON.parse(document) as CloudProfileSnapshot;
    if (!snapshot || typeof snapshot !== 'object' || snapshot.schemaVersion !== 1 ||
      typeof snapshot.ownerOpenId !== 'string' || snapshot.ownerOpenId !== openId) {
      throw new Error('SNAPSHOT_OWNER_OR_VERSION_MISMATCH');
    }
    if (!Array.isArray(snapshot.profiles)) {
      throw new Error('INVALID_PROFILE_SNAPSHOT');
    }
    return {
      profiles: CloudAccountProfiles.decode(JSON.stringify(snapshot.profiles)),
      // 配置走宽容解码：云端可能是更新版本写的，带了本机还不认识的键
      preferences: CloudPreferences.decodeLenient(snapshot.preferences ?? [])
    };
  }

  private assertActive(generation: number): void {
    if (generation !== this.generation) {
      throw new Error('STALE_CLOUD_READ');
    }
  }
}
