import localUnitTest from './LocalUnit.test';
import cloudSyncDataTest from './CloudSyncData.test';
import cloudRestoreProbeTest from './CloudRestoreProbe.test';

export default function testsuite() {
  localUnitTest();
  cloudSyncDataTest();
  cloudRestoreProbeTest();
}
