import { describe, it, expect } from '@ohos/hypium';
import { CloudDeletionLedger } from '../main/ets/model/cloudsync/CloudDeletionLedger';
import { CloudSyncRecords } from '../main/ets/model/cloudsync/CloudSyncRecords';

const SITE: string = 'https://cloud.example.com';

function keyOf(siteUrl: string, username: string): string {
  return CloudSyncRecords.profileKey({
    siteUrl: siteUrl, username: username, displayName: '', updatedAt: 0, deleted: true
  });
}

export default function cloudDeletionLogTest() {
  describe('CloudDeletionLedger', () => {
    it('keyMatchesWhatTheMergeSideUses', 0, () => {
      // 两边对"同一个账号"的理解必须一致，否则墓碑对不上要删的那条
      expect(CloudDeletionLedger.keyOf(SITE, 'alice')).assertEqual(keyOf(SITE, 'alice'));
    });

    it('recordsDeletionSoOtherDevicesCanLearnAboutIt', 0, () => {
      const after = CloudDeletionLedger.append([], SITE, 'alice');
      expect(after.length).assertEqual(1);
      expect(after[0]).assertEqual(keyOf(SITE, 'alice'));
    });

    it('sameAccountDeletedTwiceIsRecordedOnce', 0, () => {
      const once = CloudDeletionLedger.append([], SITE, 'alice');
      const twice = CloudDeletionLedger.append(once, SITE, 'alice');
      expect(twice.length).assertEqual(1);
    });

    it('invalidAccountIsNotRecorded', 0, () => {
      // 这条本来也同步不上去，记了只会让发布带一条无效墓碑
      expect(CloudDeletionLedger.keyOf('not-a-url', 'alice') === undefined).assertTrue();
      expect(CloudDeletionLedger.keyOf(SITE, '') === undefined).assertTrue();
      expect(CloudDeletionLedger.append([], 'not-a-url', 'alice').length).assertEqual(0);
    });

    it('clearOnlyRemovesWhatWasActuallyPublished', 0, () => {
      let ledger = CloudDeletionLedger.append([], SITE, 'alice');
      ledger = CloudDeletionLedger.append(ledger, SITE, 'bob');
      const published = [keyOf(SITE, 'alice')];
      // 发布期间又删了一个：不能被一起抹掉，否则这条删除永远传不出去
      ledger = CloudDeletionLedger.append(ledger, SITE, 'carol');
      const remaining = CloudDeletionLedger.removePublished(ledger, published);
      expect(remaining.length).assertEqual(2);
      expect(remaining.includes(keyOf(SITE, 'bob'))).assertTrue();
      expect(remaining.includes(keyOf(SITE, 'carol'))).assertTrue();
      expect(remaining.includes(keyOf(SITE, 'alice'))).assertFalse();
    });

    it('clearWithNothingPublishedKeepsTheLedger', 0, () => {
      const ledger = CloudDeletionLedger.append([], SITE, 'alice');
      expect(CloudDeletionLedger.removePublished(ledger, []).length).assertEqual(1);
    });

    it('corruptLedgerDoesNotBlockPublishing', 0, () => {
      // 账本坏了就当没有待办，不能让它把整次发布卡住
      expect(CloudDeletionLedger.parse('not json').length).assertEqual(0);
      expect(CloudDeletionLedger.parse('{"a":1}').length).assertEqual(0);
      expect(CloudDeletionLedger.parse('').length).assertEqual(0);
      expect(CloudDeletionLedger.parse('["a", 1, null, "b"]').length).assertEqual(2);
    });

    it('ledgerStopsGrowingAtTheCap', 0, () => {
      let ledger: string[] = [];
      for (let i = 0; i < CloudDeletionLedger.MAX_ENTRIES + 5; i++) {
        ledger = CloudDeletionLedger.append(ledger, SITE, `user${i}`);
      }
      expect(ledger.length).assertEqual(CloudDeletionLedger.MAX_ENTRIES);
    });
  });
}
