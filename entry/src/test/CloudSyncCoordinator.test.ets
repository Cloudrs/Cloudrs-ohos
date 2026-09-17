import { describe, it, expect } from '@ohos/hypium';
import { CloudDeviceStore, CloudDeviceDocumentLike, CloudSyncCoordinator }
  from '../main/ets/model/cloudsync/CloudSyncCoordinator';
import { CloudDeviceSnapshots } from '../main/ets/model/cloudsync/CloudDeviceSnapshot';
import { CloudIdentityPort } from '../main/ets/model/cloudsync/CloudSyncPorts';

const OWNER: string = 'open-id-owner';
const STRANGER: string = 'open-id-stranger';
const OWN_TAG: string = 'aaaabbbbccccdddd';
const OTHER_TAG: string = '1111222233334444';

class FakeIdentity implements CloudIdentityPort {
  private openId: string;

  constructor(openId: string = OWNER) {
    this.openId = openId;
  }

  async signIn(): Promise<string> {
    return this.openId;
  }

  async assertCurrent(openId: string): Promise<void> {
    if (openId !== this.openId) {
      throw new Error('HUAWEI_ACCOUNT_CHANGED');
    }
  }
}

class FakeStore implements CloudDeviceStore {
  files: Map<string, string> = new Map<string, string>();

  async readAll(): Promise<CloudDeviceDocumentLike[]> {
    const all: CloudDeviceDocumentLike[] = [];
    for (const entry of this.files.entries()) {
      all.push({ deviceTag: entry[0], document: entry[1] });
    }
    return all;
  }

  async readOwn(deviceTag: string): Promise<string | undefined> {
    return this.files.get(deviceTag);
  }

  async writeOwn(deviceTag: string, document: string): Promise<void> {
    this.files.set(deviceTag, document);
  }

  async removeOwn(deviceTag: string): Promise<boolean> {
    return this.files.delete(deviceTag);
  }
}

/** 造一份合法的设备快照文档 */
function snapshot(owner: string, tag: string, name?: string): string {
  return CloudDeviceSnapshots.encode({
    schemaVersion: CloudDeviceSnapshots.SCHEMA_VERSION,
    ownerOpenId: owner,
    deviceTag: tag,
    deviceName: name,
    updatedAt: 1_700_000_000_000,
    profiles: [],
    preferences: []
  });
}

async function refuses(action: () => Promise<void>): Promise<boolean> {
  try {
    await action();
    return false;
  } catch (_) {
    return true;
  }
}

export default function cloudSyncCoordinatorTest() {
  describe('CloudSyncCoordinator.forget', () => {
    it('removesTheDeviceFileWhenOwnershipChecksOut', 0, async (done: Function) => {
      const store = new FakeStore();
      store.files.set(OTHER_TAG, snapshot(OWNER, OTHER_TAG, 'HUAWEI MateBook Pro'));
      const removed = await new CloudSyncCoordinator().forget(new FakeIdentity(), store, OTHER_TAG);
      expect(removed).assertTrue();
      expect(store.files.size).assertEqual(0);
      done();
    });

    it('refusesToDeleteAFileBelongingToAnotherHuaweiAccount', 0, async (done: Function) => {
      // 宁可留一份删不掉的垃圾，也不能误删别人的文件
      const store = new FakeStore();
      store.files.set(OTHER_TAG, snapshot(STRANGER, OTHER_TAG));
      const threw = await refuses(async () => {
        await new CloudSyncCoordinator().forget(new FakeIdentity(), store, OTHER_TAG);
      });
      expect(threw).assertTrue();
      expect(store.files.size).assertEqual(1);
      done();
    });

    it('refusesWhenTheFileNameTagDoesNotMatchTheContent', 0, async (done: Function) => {
      // 文件被改过名或被伪造：内容里写的是别的设备，不能按文件名删
      const store = new FakeStore();
      store.files.set(OTHER_TAG, snapshot(OWNER, OWN_TAG));
      const threw = await refuses(async () => {
        await new CloudSyncCoordinator().forget(new FakeIdentity(), store, OTHER_TAG);
      });
      expect(threw).assertTrue();
      expect(store.files.size).assertEqual(1);
      done();
    });

    it('refusesWhenTheDocumentIsCorrupt', 0, async (done: Function) => {
      const store = new FakeStore();
      store.files.set(OTHER_TAG, 'not json at all');
      const threw = await refuses(async () => {
        await new CloudSyncCoordinator().forget(new FakeIdentity(), store, OTHER_TAG);
      });
      expect(threw).assertTrue();
      expect(store.files.size).assertEqual(1);
      done();
    });

    it('missingFileIsNotAnError', 0, async (done: Function) => {
      // 别的设备可能刚好也把它删了，这不算失败
      const store = new FakeStore();
      const removed = await new CloudSyncCoordinator().forget(new FakeIdentity(), store, OTHER_TAG);
      expect(removed).assertFalse();
      done();
    });

    it('rejectsAMalformedDeviceTagBeforeTouchingStorage', 0, async (done: Function) => {
      const store = new FakeStore();
      store.files.set(OTHER_TAG, snapshot(OWNER, OTHER_TAG));
      const threw = await refuses(async () => {
        await new CloudSyncCoordinator().forget(new FakeIdentity(), store, '../../etc/passwd');
      });
      expect(threw).assertTrue();
      expect(store.files.size).assertEqual(1);
      done();
    });
  });

  describe('CloudSyncCoordinator.mergeAll', () => {
    it('reportsEveryDeviceItMergedWithNewestFirst', 0, async (done: Function) => {
      const store = new FakeStore();
      const older = CloudDeviceSnapshots.encode({
        schemaVersion: CloudDeviceSnapshots.SCHEMA_VERSION,
        ownerOpenId: OWNER, deviceTag: OWN_TAG, deviceName: '旧设备',
        updatedAt: 1_600_000_000_000, profiles: [], preferences: []
      });
      store.files.set(OWN_TAG, older);
      store.files.set(OTHER_TAG, snapshot(OWNER, OTHER_TAG, '新设备'));
      const merged = await new CloudSyncCoordinator().mergeAll(new FakeIdentity(), store);
      expect(merged.deviceCount).assertEqual(2);
      // 用户找的通常是"刚在那台上改过"的设备
      expect(merged.devices[0].deviceName).assertEqual('新设备');
      expect(merged.devices[1].deviceName).assertEqual('旧设备');
      done();
    });

    it('oneForeignFileDoesNotSpoilTheWholeMerge', 0, async (done: Function) => {
      // 单份文件坏掉或归属不符只跳过它，其余照常合并
      const store = new FakeStore();
      store.files.set(OWN_TAG, snapshot(OWNER, OWN_TAG, '自己的'));
      store.files.set(OTHER_TAG, snapshot(STRANGER, OTHER_TAG, '别人的'));
      const merged = await new CloudSyncCoordinator().mergeAll(new FakeIdentity(), store);
      expect(merged.deviceCount).assertEqual(1);
      expect(merged.devices[0].deviceName).assertEqual('自己的');
      done();
    });
  });
}
