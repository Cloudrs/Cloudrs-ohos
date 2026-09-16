import { describe, it, expect } from '@ohos/hypium';
import { CloudPreferences } from '../main/ets/model/cloudsync/CloudPreferences';
import { CloudPreference, CloudPreferencePolicy } from '../main/ets/model/cloudsync/CloudPreferencePolicy';
import { CloudRestoreProbe } from '../main/ets/model/cloudsync/CloudRestoreProbe';
import { CloudAccountProfile } from '../main/ets/model/cloudsync/CloudAccountProfile';
import Constant from '../main/ets/model/Constant';
import { ShowType, SortType } from '../main/ets/model/MenuModel';

function sampleProfile(): CloudAccountProfile {
  return {
    schemaVersion: 1,
    siteUrl: 'https://cloud.example.com',
    username: 'alice',
    displayName: 'Alice'
  };
}

async function mustReject(action: () => void): Promise<void> {
  let rejected = false;
  try {
    action();
  } catch (_) {
    rejected = true;
  }
  expect(rejected).assertTrue();
}

export default function cloudPreferencesTest() {
  describe('CloudPreferences', () => {
    it('roundTripsWhitelistedPreferences', 0, () => {
      const source: CloudPreference[] = [
        { key: Constant.APP_THEME_MODE, value: Constant.APP_THEME_DARK },
        { key: Constant.CURRENT_SHOW_TYPE, value: ShowType.SHOW_LIST },
        { key: Constant.TEXT_EDITOR_LINE_WRAP, value: false }
      ];
      const decoded = CloudPreferences.decode(CloudPreferences.encode(source));
      expect(decoded.length).assertEqual(3);
    });
    it('sortDirectionKeysRoundTrip', 0, () => {
      const sorts: SortType[] = [SortType.SORT_BY_TIME, SortType.SORT_BY_TYPE,
        SortType.SORT_BY_NAME, SortType.SORT_BY_SIZE];
      const keys = new Set<string>();
      for (const sort of sorts) {
        const key = CloudPreferencePolicy.sortDirectionKey(sort);
        keys.add(key);
        expect(CloudPreferencePolicy.sortTypeFromKey(key)).assertEqual(sort);
      }
      // 四个排序类型必须各有各的线上键，不能互相撞车
      expect(keys.size).assertEqual(sorts.length);
      expect(CloudPreferencePolicy.sortTypeFromKey('sortDirection.unknown') === undefined).assertTrue();
    });
    it('strictDecodeRejectsUnknownKeys', 0, async () => {
      await mustReject(() => {
        CloudPreferences.decode('[{"key":"app_lock_enabled","value":true}]');
      });
    });
    it('lenientDecodeDropsOnlyTheBadEntry', 0, () => {
      // 云端可能是更新版本写的，带了本机不认识的键：丢那一条，别让整份快照作废
      const mixed: CloudPreference[] = [
        { key: Constant.APP_THEME_MODE, value: Constant.APP_THEME_DARK },
        { key: 'app_lock_enabled', value: true },
        { key: Constant.TEXT_EDITOR_FONT_SIZE, value: 9999 }
      ];
      const kept = CloudPreferences.decodeLenient(mixed);
      expect(kept.length).assertEqual(1);
      expect(kept[0].key).assertEqual(Constant.APP_THEME_MODE);
    });
    it('conflictingDuplicatesAreRejected', 0, async () => {
      await mustReject(() => {
        CloudPreferences.checkedList([
          { key: Constant.APP_THEME_MODE, value: Constant.APP_THEME_DARK },
          { key: Constant.APP_THEME_MODE, value: Constant.APP_THEME_LIGHT }
        ]);
      });
    });
    it('credentialsCannotRideAlongAsPreferences', 0, () => {
      // 白名单之外的一切都进不来，尤其是凭据类的键
      const kept = CloudPreferences.decodeLenient([
        { key: 'cookie', value: 'must-not-leak' },
        { key: 'password', value: 'must-not-leak' },
        { key: Constant.CURRENT_SORT_TYPE, value: SortType.SORT_BY_SIZE }
      ]);
      expect(kept.length).assertEqual(1);
      expect(JSON.stringify(kept).includes('must-not-leak')).assertFalse();
    });
    it('snapshotCarriesPreferencesAndStaysBackwardCompatible', 0, () => {
      const document = CloudRestoreProbe.encode([sampleProfile()], 'owner-a',
        [{ key: Constant.APP_THEME_MODE, value: Constant.APP_THEME_DARK }]);
      const snapshot = CloudRestoreProbe.decode(document, 'owner-a');
      expect(snapshot.profiles.length).assertEqual(1);
      expect(snapshot.preferences.length).assertEqual(1);

      // 旧快照没有 preferences 字段，必须按空处理而不是判定整份无效
      const legacy = '{"schemaVersion":1,"ownerOpenId":"owner-a","profiles":[' +
        '{"schemaVersion":1,"siteUrl":"https://cloud.example.com","username":"alice","displayName":"Alice"}]}';
      const legacySnapshot = CloudRestoreProbe.decode(legacy, 'owner-a');
      expect(legacySnapshot.profiles.length).assertEqual(1);
      expect(legacySnapshot.preferences.length).assertEqual(0);
    });
  });
}
