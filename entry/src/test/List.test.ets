import localUnitTest from './LocalUnit.test';
import cloudSyncDataTest from './CloudSyncData.test';
import cloudRestoreProbeTest from './CloudRestoreProbe.test';
import cloudSyncStatusTextTest from './CloudSyncStatusText.test';

export default function testsuite() {
  localUnitTest();
  cloudSyncDataTest();
  cloudRestoreProbeTest();
  cloudSyncStatusTextTest();
}
