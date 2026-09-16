import { describe, it, expect } from '@ohos/hypium';
import { CloudIdentityPort, CloudSnapshotReader, CloudSnapshotWriter, CloudProfileSink,
  CloudRestoreProbe } from '../main/ets/model/cloudsync/CloudRestoreProbe';
import { CloudAccountProfile, CloudAccountProfiles } from '../main/ets/model/cloudsync/CloudAccountProfile';

const SNAPSHOT: string = '{"schemaVersion":1,"ownerOpenId":"owner-a","profiles":[' +
  '{"schemaVersion":1,"siteUrl":"https://cloud.example.com","username":"alice","displayName":"Alice",' +
  '"cookie":"must-not-leak"}]}';

class ProbeIdentity implements CloudIdentityPort {
  checks: number = 0;
  changeOnSecondCheck: boolean = false;
  async signIn(): Promise<string> { return 'owner-a'; }
  async assertCurrent(_openId: string): Promise<void> {
    this.checks++;
    if (this.changeOnSecondCheck && this.checks === 2) {
      throw new Error('account changed');
    }
  }
}

class ProbeReader implements CloudSnapshotReader {
  probe?: CloudRestoreProbe;
  document: string = SNAPSHOT;
  fail: boolean = false;
  async read(): Promise<string> {
    this.probe?.invalidate();
    if (this.fail) { throw new Error('unavailable cloud file'); }
    return this.document;
  }
}

class ProbeWriter implements CloudSnapshotWriter {
  written: string = '';
  writes: number = 0;
  removed: number = 0;
  present: boolean = true;
  async write(document: string): Promise<void> {
    this.writes++;
    this.written = document;
  }
  async remove(): Promise<boolean> {
    this.removed++;
    return this.present;
  }
}

/** 模拟调用方多塞字段：ArkTS 不允许对接口做下标写入，只能显式扩展 */
interface ProfileWithSecret extends CloudAccountProfile {
  cookie: string;
}

class ProbeSink implements CloudProfileSink {
  ownerScope: string = '';
  restores: number = 0;
  cleared: number = 0;
  stored: CloudAccountProfile[] = [];
  restore(ownerScope: string, document: string): CloudAccountProfile[] {
    this.restores++;
    this.ownerScope = ownerScope;
    this.stored = CloudAccountProfiles.decode(document);
    return this.stored;
  }
  list(ownerScope: string): CloudAccountProfile[] {
    this.ownerScope = ownerScope;
    return this.stored;
  }
  clear(ownerScope: string): number {
    this.ownerScope = ownerScope;
    this.cleared++;
    const removed = this.stored.length;
    this.stored = [];
    return removed;
  }
}

function sampleProfiles(): CloudAccountProfile[] {
  return [{
    schemaVersion: 1,
    siteUrl: 'https://cloud.example.com',
    username: 'alice',
    displayName: 'Alice'
  }];
}

async function mustReject(action: () => Promise<void>): Promise<void> {
  let rejected = false;
  try { await action(); } catch (_) { rejected = true; }
  expect(rejected).assertTrue();
}

export default function cloudRestoreProbeTest() {
  describe('CloudRestoreProbe', () => {
    it('checksIdentityBeforeAndAfterReadAndStripsCredentials', 0, async () => {
      const identity = new ProbeIdentity();
      const result = await new CloudRestoreProbe().read(identity, new ProbeReader());
      expect(identity.checks).assertEqual(2);
      expect(result.length).assertEqual(1);
      expect(JSON.stringify(result).includes('must-not-leak')).assertFalse();
    });
    it('accountChangeDuringReadRejectsResult', 0, async () => {
      const identity = new ProbeIdentity();
      identity.changeOnSecondCheck = true;
      await mustReject(async () => { await new CloudRestoreProbe().read(identity, new ProbeReader()); });
    });
    it('pageInvalidationDiscardsLateResult', 0, async () => {
      const probe = new CloudRestoreProbe();
      const reader = new ProbeReader();
      reader.probe = probe;
      await mustReject(async () => { await probe.read(new ProbeIdentity(), reader); });
    });
    it('snapshotOwnerCannotSelectLocalIdentity', 0, async () => {
      const reader = new ProbeReader();
      reader.document = SNAPSHOT.replace('owner-a', 'owner-b');
      await mustReject(async () => { await new CloudRestoreProbe().read(new ProbeIdentity(), reader); });
    });
    it('missingFileIsNotAnEmptyRestore', 0, async () => {
      const reader = new ProbeReader();
      reader.fail = true;
      await mustReject(async () => { await new CloudRestoreProbe().read(new ProbeIdentity(), reader); });
    });
    it('malformedAndFutureSnapshotsAreRejected', 0, async () => {
      for (const document of ['{}', 'null', '[]', '{',
        '{"schemaVersion":2,"ownerOpenId":"owner-a","profiles":[]}']) {
        const reader = new ProbeReader();
        reader.document = document;
        await mustReject(async () => { await new CloudRestoreProbe().read(new ProbeIdentity(), reader); });
      }
    });
    it('writeChecksIdentityTwiceAndProducesReadableSnapshot', 0, async () => {
      const identity = new ProbeIdentity();
      const writer = new ProbeWriter();
      const count = await new CloudRestoreProbe().writeDiagnostic(identity, writer, sampleProfiles());
      expect(count).assertEqual(1);
      expect(identity.checks).assertEqual(2);
      expect(writer.writes).assertEqual(1);
      // 写出去的必须是读路径解得回来的
      expect(CloudRestoreProbe.decode(writer.written, 'owner-a').profiles.length).assertEqual(1);
    });
    it('accountChangeBeforeWriteLeavesCloudUntouched', 0, async () => {
      const identity = new ProbeIdentity();
      identity.changeOnSecondCheck = true;
      const writer = new ProbeWriter();
      await mustReject(async () => {
        await new CloudRestoreProbe().writeDiagnostic(identity, writer, sampleProfiles());
      });
      // 账号被切走时绝不能落盘，否则旧身份的快照会写进新账号的云目录
      expect(writer.writes).assertEqual(0);
    });
    it('encodeRebuildsProfilesAndRejectsForeignOwner', 0, async () => {
      // 调用方多塞的字段不能进快照
      const tainted: ProfileWithSecret = {
        schemaVersion: 1,
        siteUrl: 'https://cloud.example.com',
        username: 'alice',
        displayName: 'Alice',
        cookie: 'must-not-leak'
      };
      const document = CloudRestoreProbe.encode([tainted], 'owner-a');
      expect(document.includes('must-not-leak')).assertFalse();
      await mustReject(async () => { CloudRestoreProbe.decode(document, 'owner-b'); return; });
    });
    it('restoreStoresUnderVerifiedOwnerAndStripsCredentials', 0, async () => {
      const identity = new ProbeIdentity();
      const sink = new ProbeSink();
      const result = await new CloudRestoreProbe().restoreProfiles(identity, new ProbeReader(), sink);
      expect(result.profiles.length).assertEqual(1);
      // ownerScope 只能来自已验证身份，不能来自下载下来的文档
      expect(sink.ownerScope).assertEqual('owner-a');
      expect(identity.checks).assertEqual(2);
      expect(JSON.stringify(sink.stored).includes('must-not-leak')).assertFalse();
    });
    it('accountChangeBeforeStoreLeavesProfilesUntouched', 0, async () => {
      const identity = new ProbeIdentity();
      identity.changeOnSecondCheck = true;
      const sink = new ProbeSink();
      await mustReject(async () => {
        await new CloudRestoreProbe().restoreProfiles(identity, new ProbeReader(), sink);
      });
      // 账号被切走时不能把上一个身份的资料并进新账号分区
      expect(sink.restores).assertEqual(0);
    });
    it('listRestoredReadsOwnerPartitionWithoutCloudAccess', 0, async () => {
      const sink = new ProbeSink();
      sink.stored = sampleProfiles();
      const profiles = await new CloudRestoreProbe().listRestored(new ProbeIdentity(), sink);
      expect(profiles.length).assertEqual(1);
      expect(sink.ownerScope).assertEqual('owner-a');
      expect(sink.restores).assertEqual(0);
    });
    it('clearOnlyTouchesVerifiedOwnerPartition', 0, async () => {
      const sink = new ProbeSink();
      sink.stored = sampleProfiles();
      const removed = await new CloudRestoreProbe().clearRestored(new ProbeIdentity(), sink);
      expect(removed).assertEqual(1);
      expect(sink.ownerScope).assertEqual('owner-a');
      expect(sink.stored.length).assertEqual(0);
    });
    it('clearIsRefusedWhenAccountCheckFails', 0, async () => {
      const identity = new ProbeIdentity();
      // 第一次校验就失败：账号已经不是签名时那个，绝不能动任何分区
      identity.changeOnSecondCheck = true;
      identity.checks = 1;
      const sink = new ProbeSink();
      sink.stored = sampleProfiles();
      await mustReject(async () => {
        await new CloudRestoreProbe().clearRestored(identity, sink);
      });
      expect(sink.cleared).assertEqual(0);
      expect(sink.stored.length).assertEqual(1);
    });
    it('removeReportsWhetherSnapshotExisted', 0, async () => {
      const writer = new ProbeWriter();
      expect(await new CloudRestoreProbe().removeDiagnostic(new ProbeIdentity(), writer)).assertTrue();
      const empty = new ProbeWriter();
      empty.present = false;
      expect(await new CloudRestoreProbe().removeDiagnostic(new ProbeIdentity(), empty)).assertFalse();
      expect(empty.removed).assertEqual(1);
    });
  });
}
