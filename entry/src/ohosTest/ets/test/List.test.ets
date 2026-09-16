import abilityTest from './Ability.test';
import photoBackupSettingsStoreTest from './PhotoBackupSettingsStore.test';
import photoGalleryModelTest from './PhotoGalleryModel.test';
import commonUtilTest from './CommonUtil.test';
import textFileCodecTest from './TextFileCodec.test';
import cloudSyncDataTest from '../../../test/CloudSyncData.test';
import cloudSyncStatusTextTest from '../../../test/CloudSyncStatusText.test';
import cloudPreferencesTest from '../../../test/CloudPreferences.test';
import cloudSyncRecordsTest from '../../../test/CloudSyncRecords.test';
import cloudDeletionLogTest from '../../../test/CloudDeletionLog.test';

export default function testsuite() {
  abilityTest();
  photoBackupSettingsStoreTest();
  photoGalleryModelTest();
  commonUtilTest();
  textFileCodecTest();
  cloudSyncDataTest();
  cloudSyncStatusTextTest();
  cloudPreferencesTest();
  cloudSyncRecordsTest();
  cloudDeletionLogTest();
}
