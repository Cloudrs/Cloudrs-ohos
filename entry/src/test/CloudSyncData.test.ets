import { describe, it, expect } from '@ohos/hypium';
import { CloudAccountProfile, CloudAccountProfiles } from '../main/ets/model/cloudsync/CloudAccountProfile';
import { CloudPreferencePolicy } from '../main/ets/model/cloudsync/CloudPreferencePolicy';
import { CloudProfileStore } from '../main/ets/model/cloudsync/CloudProfileStore';
import { CloudAccountLogin } from '../main/ets/model/cloudsync/CloudAccountLogin';
import { DbUserInfo } from '../main/ets/model/net/ApiTypes';
import Constant from '../main/ets/model/Constant';
import { ShowType } from '../main/ets/model/MenuModel';

function profile(site: string = 'https://cloud.example.com/sub', label: string = 'Alice'): CloudAccountProfile {
  return { schemaVersion: 1, siteUrl: site, username: 'alice', displayName: label };
}

/** 只有 url/username/nickname 会被同步出去，其余字段都是本机凭据 */
function user(nickname: string, cookie: string = 'cookie-1', refresh: string = 'refresh-1'): DbUserInfo {
  return JSON.parse(`{"url":"https://cloud.example.com","username":"alice","password":"",` +
    `"cookie":"${cookie}","expires":"e","refresh_token":"${refresh}",` +
    `"userinfo":{"nickname":"${nickname}"}}`) as DbUserInfo;
}

function rejects(action: () => void): void {
  let rejected = false;
  try {
    action();
  } catch (_) {
    rejected = true;
  }
  expect(rejected).assertTrue();
}

export default function cloudSyncDataTest() {
  describe('CloudSyncData', () => {
    it('restoredLogin_prefillsOnlySiteAndUsername', 0, () => {
      const param = CloudAccountLogin.createParam(profile());
      expect(param.url).assertEqual('https://cloud.example.com/sub');
      expect(param.username).assertEqual('alice');
      expect(param.password).assertEqual('');
      expect(param.isAdd).assertTrue();
      expect(param.nextPage).assertEqual(Constant.HOME_PAGE);
    });
    it('restoredLogin_rejectsCredentialUrlBeforeNavigation', 0, () => {
      rejects(() => { CloudAccountLogin.createParam(profile('https://alice:secret@cloud.example.com')); });
    });
    it('projection_excludesCredentialsAndRawUserInfo', 0, () => {
      const user = JSON.parse('{"url":"https://cloud.example.com/sub","username":"alice",' +
        '"password":"password-secret","cookie":"cookie-secret","refresh_token":"refresh-secret",' +
        '"expires":"expires-secret","userinfo":{"nickname":"Alice","avatar":"avatar-secret"}}') as DbUserInfo;
      const original = JSON.stringify(user);
      const encoded = CloudAccountProfiles.encode([CloudAccountProfiles.project(user)]);
      expect(encoded.includes('secret')).assertFalse();
      expect(encoded.includes('userinfo')).assertFalse();
      expect(JSON.stringify(user)).assertEqual(original);
      expect(CloudAccountProfiles.decode(encoded)[0].displayName).assertEqual('Alice');
    });
    it('cloudVisibleChange_ignoresTokenRefresh', 0, () => {
      // insertUserInfo 也承担 v4 token 每小时续期。凭据本来就不同步，
      // 跟着它排自动同步等于每小时白写一次云文件
      const before = user('Alice', 'cookie-1', 'refresh-1');
      const afterRefresh = user('Alice', 'cookie-2', 'refresh-2');
      expect(CloudAccountProfiles.isCloudVisibleChange(before, afterRefresh)).assertFalse();
    });
    it('cloudVisibleChange_catchesNewAccountAndRename', 0, () => {
      expect(CloudAccountProfiles.isCloudVisibleChange(null, user('Alice'))).assertTrue();
      expect(CloudAccountProfiles.isCloudVisibleChange(undefined, user('Alice'))).assertTrue();
      // 昵称是同步出去的显示名，改了别的设备要跟上
      expect(CloudAccountProfiles.isCloudVisibleChange(user('Alice'), user('Alicia'))).assertTrue();
      // 昵称从无到有同样算变化：合并时空显示名会被有值的那条顶掉
      expect(CloudAccountProfiles.isCloudVisibleChange(user(''), user('Alice'))).assertTrue();
    });
    it('decode_stripsUnexpectedFields', 0, () => {
      const document = '[{"schemaVersion":1,"siteUrl":"https://cloud.example.com",' +
        '"username":"alice","displayName":"Alice","cookie":"secret"}]';
      expect(CloudAccountProfiles.encode(CloudAccountProfiles.decode(document)).includes('cookie')).assertFalse();
    });
    it('rejectsCredentialUrlsAndAmbiguousUrls', 0, () => {
      for (const site of ['https://alice:secret@cloud.example.com', 'https://cloud.example.com?token=secret',
        'https://cloud.example.com/#secret', 'file:///data/test', 'https://cloud.example.com\\@other']) {
        rejects(() => { CloudAccountProfiles.validate(profile(site)); });
      }
    });
    it('restore_preservesSitesSubpathsAndProtocol', 0, () => {
      const merged = CloudAccountProfiles.mergeInitial([profile()], [profile('https://other.example.com/sub'),
        profile('https://cloud.example.com/another'), profile('http://cloud.example.com/sub')]);
      expect(merged.length).assertEqual(4);
    });
    it('restore_isIdempotentAndKeepsLocalLabel', 0, () => {
      const existing = [profile()];
      const original = JSON.stringify(existing);
      const first = CloudAccountProfiles.mergeInitial(existing, [profile('https://cloud.example.com/sub', 'Other device label')]);
      const second = CloudAccountProfiles.mergeInitial(first, [profile()]);
      expect(JSON.stringify(first)).assertEqual(JSON.stringify(second));
      expect(first[0].displayName).assertEqual('Alice');
      expect(JSON.stringify(existing)).assertEqual(original);
    });
    it('restore_fillsMissingLabelButEmptyInputDoesNotDelete', 0, () => {
      const merged = CloudAccountProfiles.mergeInitial([profile('https://cloud.example.com/sub', '')], [profile()]);
      expect(merged[0].displayName).assertEqual('Alice');
      expect(CloudAccountProfiles.mergeInitial(merged, []).length).assertEqual(1);
    });
    it('rejectsMalformedFutureAndConflictingInput', 0, () => {
      for (const document of ['{', '{}', '[null]', '[{"schemaVersion":2}]']) {
        rejects(() => { CloudAccountProfiles.decode(document); });
      }
      rejects(() => { CloudAccountProfiles.encode([profile(), profile('https://cloud.example.com/sub', 'Conflict')]); });
    });
    it('enforcesProfileCountBeforeProcessing', 0, () => {
      const profiles: CloudAccountProfile[] = [];
      for (let i = 0; i <= CloudAccountProfiles.MAX_PROFILES; i++) {
        profiles.push(profile());
      }
      rejects(() => { CloudAccountProfiles.encode(profiles); });
    });
    it('preferenceRejectsDeviceStateAndCredentials', 0, () => {
      for (const key of [Constant.LAYOUT_MODE, Constant.ACTIVE_USER_KEY, Constant.PHOTO_BACKUP_SETTINGS,
        'cookie', 'refresh_token', Constant.APP_LOCKED]) {
        rejects(() => { CloudPreferencePolicy.sanitize({ key, value: true }); });
      }
    });
    it('preferenceAllowsRealFileViewAndTypedValues', 0, () => {
      expect(CloudPreferencePolicy.sanitize({ key: Constant.CURRENT_SHOW_TYPE, value: ShowType.SHOW_LIST })
        .value).assertEqual(ShowType.SHOW_LIST);
      expect(CloudPreferencePolicy.sanitize({ key: 'sortDirection.time', value: false }).value).assertFalse();
      rejects(() => { CloudPreferencePolicy.sanitize({ key: Constant.TEXT_EDITOR_LINE_WRAP, value: 'true' }); });
      rejects(() => { CloudPreferencePolicy.sanitize({ key: Constant.APP_THEME_MODE, value: 'invalid' }); });
    });
    it('preferenceRejectsOutOfRangeAndNonFiniteFontSize', 0, () => {
      for (const value of [10, 25, 15.5, NaN, Infinity]) {
        rejects(() => { CloudPreferencePolicy.sanitize({ key: Constant.TEXT_EDITOR_FONT_SIZE, value }); });
      }
      expect(CloudPreferencePolicy.sanitize({ key: Constant.TEXT_EDITOR_FONT_SIZE, value: 15 }).value).assertEqual(15);
    });
    it('storeRequiresIdentityAndInitialization', 0, () => {
      const store = new CloudProfileStore();
      rejects(() => { store.list(''); });
      rejects(() => { store.restore(' ', '[]'); });
      rejects(() => { store.list('verified-owner'); });
      rejects(() => { store.restore('verified-owner', '[]'); });
    });
  });
}
