import { CloudAccountProfile } from './CloudAccountProfile';

/** 华为身份。实现见 utils/cloudsync/HuaweiCloudIdentity。 */
export interface CloudIdentityPort {
  signIn(): Promise<string>;
  assertCurrent(openId: string): Promise<void>;
}

/**
 * 本机资料仓库。ownerScope 由协调器内部的已验证身份提供，
 * 调用方拿不到也传不进来——这条约束是在类型层面成立的，不靠自觉。
 */
export interface CloudProfileSink {
  restore(ownerScope: string, document: string): CloudAccountProfile[];
  list(ownerScope: string): CloudAccountProfile[];
  clear(ownerScope: string): number;
}
