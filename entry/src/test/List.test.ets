import localUnitTest from './LocalUnit.test';
import cloudSyncDataTest from './CloudSyncData.test';
import cloudSyncStatusTextTest from './CloudSyncStatusText.test';
import cloudPreferencesTest from './CloudPreferences.test';
import cloudSyncRecordsTest from './CloudSyncRecords.test';
import cloudDeletionLogTest from './CloudDeletionLog.test';

export default function testsuite() {
  localUnitTest();
  cloudSyncDataTest();
  cloudSyncStatusTextTest();
  cloudPreferencesTest();
  cloudSyncRecordsTest();
  cloudDeletionLogTest();
}
