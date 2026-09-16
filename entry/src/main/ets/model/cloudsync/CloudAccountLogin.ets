import { CloudAccountProfile, CloudAccountProfiles } from './CloudAccountProfile';
import { LoginParam } from '../net/LoginParam';
import Constant from '../Constant';

/** Validate before navigation; no credentials, session switch or automatic site request. */
export class CloudAccountLogin {
  static createParam(profile: CloudAccountProfile): LoginParam {
    const checked = CloudAccountProfiles.validate(profile);
    // isAdd keeps the site-confirmation step and prevents active-user prefill.
    return new LoginParam(true, Constant.HOME_PAGE, checked.siteUrl, checked.username);
  }
}
