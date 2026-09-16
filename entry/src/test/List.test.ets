import localUnitTest from './LocalUnit.test';
import cloudSyncDataTest from './CloudSyncData.test';
import cloudRestoreProbeTest from './CloudRestoreProbe.test';
import cloudSyncStatusTextTest from './CloudSyncStatusText.test';
import cloudPreferencesTest from './CloudPreferences.test';
import cloudSyncRecordsTest from './CloudSyncRecords.test';

export default function testsuite() {
  localUnitTest();
  cloudSyncDataTest();
  cloudRestoreProbeTest();
  cloudSyncStatusTextTest();
  cloudPreferencesTest();
  cloudSyncRecordsTest();
}
