import { authentication } from '@kit.AccountKit';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { CloudIdentityPort } from '../../model/cloudsync/CloudRestoreProbe';

/** Trust only the platform response and local account-state check, never a decoded JWT payload. */
export class HuaweiCloudIdentity implements CloudIdentityPort {
  private context: common.UIAbilityContext;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  async signIn(): Promise<string> {
    const provider = new authentication.HuaweiIDProvider();
    const request = provider.createLoginWithHuaweiIDRequest();
    // Diagnostic action checks the current system account without opening sign-in UI.
    request.forceLogin = false;
    const state = util.generateRandomUUID();
    request.state = state;
    const controller = new authentication.AuthenticationController(this.context);
    const response = await controller.executeRequest(request) as authentication.LoginWithHuaweiIDResponse;
    if (response.state !== state || !response.data || typeof response.data.openID !== 'string' ||
      response.data.openID.length === 0 || response.data.openID.length > 256) {
      throw new Error('INVALID_HUAWEI_IDENTITY_RESPONSE');
    }
    // Neither ID token nor authorization code is logged, persisted or used as an encryption key.
    return response.data.openID;
  }

  async assertCurrent(openId: string): Promise<void> {
    const provider = new authentication.HuaweiIDProvider();
    const request: authentication.StateRequest = {
      idType: authentication.IdType.OPEN_ID,
      idValue: openId
    };
    const result = await provider.getHuaweiIDState(request);
    if (result.state !== authentication.State.AUTHORIZED) {
      throw new Error('HUAWEI_ACCOUNT_CHANGED');
    }
  }
}
