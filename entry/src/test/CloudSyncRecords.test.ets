import { describe, it, expect } from '@ohos/hypium';
import { CloudProfileRecord, CloudPreferenceRecord, CloudSyncRecords }
  from '../main/ets/model/cloudsync/CloudSyncRecords';
import { CloudDeviceSnapshots } from '../main/ets/model/cloudsync/CloudDeviceSnapshot';
import Constant from '../main/ets/model/Constant';

const NOW: number = 1_700_000_000_000;
const HOUR: number = 60 * 60 * 1000;

function profile(username: string, displayName: string, updatedAt: number,
  deleted: boolean = false): CloudProfileRecord {
  return {
    siteUrl: 'https://cloud.example.com',
    username: username,
    displayName: displayName,
    updatedAt: updatedAt,
    deleted: deleted
  };
}

export default function cloudSyncRecordsTest() {
  describe('CloudSyncRecords', () => {
    it('newerRevisionWinsAcrossDevices', 0, () => {
      const merged = CloudSyncRecords.mergeProfiles([
        [profile('alice', '旧昵称', NOW - HOUR)],
        [profile('alice', '新昵称', NOW)]
      ]);
      expect(merged.length).assertEqual(1);
      expect(merged[0].displayName).assertEqual('新昵称');
    });
    it('deleteOnOneDevicePropagatesToOthers', 0, () => {
      // 设备 A 还留着这个账号，设备 B 删了；合并后必须是删除态，否则就是幽灵账号
      const merged = CloudSyncRecords.mergeProfiles([
        [profile('alice', 'Alice', NOW - HOUR)],
        [profile('alice', '', NOW, true)]
      ]);
      expect(merged.length).assertEqual(1);
      expect(merged[0].deleted).assertTrue();
      expect(CloudSyncRecords.liveProfiles(merged).length).assertEqual(0);
    });
    it('reAddAfterDeleteBringsAccountBack', 0, () => {
      // 删完又重新加回来：更新的那条是新增，账号应当复活
      const merged = CloudSyncRecords.mergeProfiles([
        [profile('alice', '', NOW - HOUR, true)],
        [profile('alice', 'Alice', NOW)]
      ]);
      expect(CloudSyncRecords.liveProfiles(merged).length).assertEqual(1);
    });
    it('deleteWinsWhenTimestampsTie', 0, () => {
      // 时间戳打平时删除优先：幽灵账号比多删一次烦人得多
      const merged = CloudSyncRecords.mergeProfiles([
        [profile('alice', 'Alice', NOW)],
        [profile('alice', '', NOW, true)]
      ]);
      expect(merged[0].deleted).assertTrue();
    });
    it('missingTimestampNeverBeatsARealOne', 0, () => {
      // 云端来的 JSON 缺字段是真实场景，用 parse 造而不是硬转类型
      const noTimestamp = JSON.parse('{"siteUrl":"https://cloud.example.com","username":"alice",' +
        '"displayName":"没时间戳","deleted":false}') as CloudProfileRecord;
      const merged = CloudSyncRecords.mergeProfiles([
        [profile('alice', '有时间戳', NOW)],
        [noTimestamp]
      ]);
      expect(merged[0].displayName).assertEqual('有时间戳');
    });
    it('corruptRecordDoesNotSinkTheWholeMerge', 0, () => {
      const merged = CloudSyncRecords.mergeProfiles([
        [profile('alice', 'Alice', NOW)],
        [{
          siteUrl: 'not-a-url', username: '', displayName: '',
          updatedAt: NOW, deleted: false
        }]
      ]);
      expect(merged.length).assertEqual(1);
      expect(merged[0].username).assertEqual('alice');
    });
    it('tombstonesExpireButOnlyAfterTheTtl', 0, () => {
      const fresh = profile('alice', '', NOW - HOUR, true);
      const stale = profile('bob', '', NOW - CloudSyncRecords.TOMBSTONE_TTL_MS - HOUR, true);
      const kept = CloudSyncRecords.pruneTombstones([fresh, stale], NOW);
      expect(kept.length).assertEqual(1);
      expect(kept[0].username).assertEqual('alice');
    });
    it('clockRollbackCannotProduceAStaleTimestamp', 0, () => {
      // 设备时钟往回跳，本次写入仍必须比自己上一版新，否则改动永远赢不过旧值
      expect(CloudSyncRecords.monotonicNow(NOW, NOW - HOUR)).assertEqual(NOW + 1);
      expect(CloudSyncRecords.monotonicNow(NOW - HOUR, NOW)).assertEqual(NOW);
    });
    it('preferencesAlsoTakeTheNewerRevision', 0, () => {
      const older: CloudPreferenceRecord = {
        key: Constant.APP_THEME_MODE, value: Constant.APP_THEME_LIGHT, updatedAt: NOW - HOUR
      };
      const newer: CloudPreferenceRecord = {
        key: Constant.APP_THEME_MODE, value: Constant.APP_THEME_DARK, updatedAt: NOW
      };
      const merged = CloudSyncRecords.mergePreferences([[older], [newer]]);
      expect(merged.length).assertEqual(1);
      expect(merged[0].value).assertEqual(Constant.APP_THEME_DARK);
    });
    it('deviceTagRoundTripsThroughFileName', 0, () => {
      const name = CloudDeviceSnapshots.fileName('a1b2c3d4e5f60718');
      expect(CloudDeviceSnapshots.deviceTagFromFileName(name)).assertEqual('a1b2c3d4e5f60718');
      // 不属于本协议的文件一律认不出来，枚举时会被跳过
      expect(CloudDeviceSnapshots.deviceTagFromFileName('random.json') === undefined).assertTrue();
      expect(CloudDeviceSnapshots.deviceTagFromFileName(
        'cloudrs-profiles-../escape-v2.json') === undefined).assertTrue();
    });
    it('foreignOwnerFileIsRejectedEvenInOurOwnDirectory', 0, () => {
      const document = CloudDeviceSnapshots.encode({
        schemaVersion: 2, ownerOpenId: 'owner-a', deviceTag: 'a1b2c3d4e5f60718',
        updatedAt: NOW, profiles: [profile('alice', 'Alice', NOW)], preferences: []
      });
      let rejected = false;
      try {
        CloudDeviceSnapshots.decode(document, 'owner-b', 'a1b2c3d4e5f60718');
      } catch (_) {
        rejected = true;
      }
      expect(rejected).assertTrue();
    });
    it('fileNameTagMustMatchContentTag', 0, () => {
      const document = CloudDeviceSnapshots.encode({
        schemaVersion: 2, ownerOpenId: 'owner-a', deviceTag: 'a1b2c3d4e5f60718',
        updatedAt: NOW, profiles: [], preferences: []
      });
      let rejected = false;
      try {
        // 文件被改名冒充另一台设备：内容里的标记对不上，必须拒
        CloudDeviceSnapshots.decode(document, 'owner-a', 'ffffffffffffffff');
      } catch (_) {
        rejected = true;
      }
      expect(rejected).assertTrue();
    });
  });
}
