import localUnitTest from './LocalUnit.test';
import cloudSyncDataTest from './CloudSyncData.test';
import cloudSyncStatusTextTest from './CloudSyncStatusText.test';
import cloudPreferencesTest from './CloudPreferences.test';
import cloudSyncRecordsTest from './CloudSyncRecords.test';
import cloudDeletionLogTest from './CloudDeletionLog.test';
import cloudSyncSchedulePolicyTest from './CloudSyncSchedulePolicy.test';
import cloudSyncStageTest from './CloudSyncStage.test';
import cloudSyncCoordinatorTest from './CloudSyncCoordinator.test';
import cloudPurchaseRecordTest from './CloudPurchaseRecord.test';
import cloudEntitlementPolicyTest from './CloudEntitlementPolicy.test';
import settingsRulesTest from './SettingsRules.test';
import loginHistoryRulesTest from './LoginHistoryRules.test';
import archiveRulesTest from './ArchiveRules.test';

export default function testsuite() {
  localUnitTest();
  cloudSyncDataTest();
  cloudSyncStatusTextTest();
  cloudPreferencesTest();
  cloudSyncRecordsTest();
  cloudDeletionLogTest();
  cloudSyncSchedulePolicyTest();
  cloudSyncStageTest();
  cloudSyncCoordinatorTest();
  cloudPurchaseRecordTest();
  cloudEntitlementPolicyTest();
  settingsRulesTest();
  loginHistoryRulesTest();
  archiveRulesTest();
}
