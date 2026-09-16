import { relationalStore } from '@kit.ArkData';
import { CloudAccountProfile, CloudAccountProfiles } from './CloudAccountProfile';
import { CloudProfileSink } from './CloudRestoreProbe';

/** Staging store for restored metadata; has no access to UserDatabase or active sessions. */
export class CloudProfileStore implements CloudProfileSink {
  private store?: relationalStore.RdbStore;

  async init(context: Context): Promise<void> {
    if (this.store) {
      return;
    }
    const config: relationalStore.StoreConfig = {
      name: 'CloudSyncProfiles.db',
      securityLevel: relationalStore.SecurityLevel.S4
    };
    const store = await relationalStore.getRdbStore(context.getApplicationContext(), config);
    if (store.version > 1) {
      throw new Error('Unsupported cloud profile database version');
    }
    store.executeSync('CREATE TABLE IF NOT EXISTS profiles (' +
      'owner_scope TEXT NOT NULL, account_key TEXT NOT NULL, payload TEXT NOT NULL, ' +
      'PRIMARY KEY (owner_scope, account_key))');
    store.version = 1;
    this.store = store;
  }

  /** ownerScope must come from verified Huawei identity, never from the downloaded document. */
  list(ownerScope: string): CloudAccountProfile[] {
    CloudProfileStore.checkOwner(ownerScope);
    const store = this.requireStore();
    const predicates = new relationalStore.RdbPredicates('profiles');
    predicates.equalTo('owner_scope', ownerScope);
    const rows = store.querySync(predicates, ['payload']);
    const profiles: CloudAccountProfile[] = [];
    try {
      if (rows.rowCount > CloudAccountProfiles.MAX_PROFILES) {
        throw new Error('Too many stored account profiles');
      }
      while (rows.goToNextRow()) {
        const document = rows.getString(rows.getColumnIndex('payload'));
        const decoded = CloudAccountProfiles.decode(document);
        if (decoded.length !== 1) {
          throw new Error('Invalid stored account profile');
        }
        profiles.push(decoded[0]);
      }
    } finally {
      rows.close();
    }
    return profiles;
  }

  /** Atomic additive restore. Empty input does not delete existing records or credentials. */
  restore(ownerScope: string, document: string): CloudAccountProfile[] {
    CloudProfileStore.checkOwner(ownerScope);
    const incoming = CloudAccountProfiles.decode(document);
    const store = this.requireStore();
    store.beginTransaction();
    try {
      const merged = CloudAccountProfiles.mergeInitial(this.list(ownerScope), incoming);
      for (const profile of merged) {
        const rowId = store.insertSync('profiles', {
          owner_scope: ownerScope,
          account_key: CloudAccountProfiles.key(profile),
          payload: CloudAccountProfiles.encode([profile])
        }, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
        if (rowId < 0) {
          throw new Error('Account profile restore failed');
        }
      }
      store.commit();
      return merged;
    } catch (error) {
      store.rollBack();
      throw error as Error;
    }
  }

  /** 只清当前 owner 分区，别的华为账号恢复的资料不受影响。返回删掉的条数。 */
  clear(ownerScope: string): number {
    CloudProfileStore.checkOwner(ownerScope);
    const store = this.requireStore();
    const predicates = new relationalStore.RdbPredicates('profiles');
    predicates.equalTo('owner_scope', ownerScope);
    return store.deleteSync(predicates);
  }

  private requireStore(): relationalStore.RdbStore {
    if (!this.store) {
      throw new Error('Cloud profile store is not initialized');
    }
    return this.store;
  }

  private static checkOwner(ownerScope: string): void {
    if (typeof ownerScope !== 'string' || ownerScope.trim().length === 0 || ownerScope.length > 512) {
      throw new Error('Verified Huawei owner scope is required');
    }
  }
}
