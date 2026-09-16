import { CloudAccountProfile } from './CloudAccountProfile';

/**
 * DEBUG 联调用的合成资料。用 example.com 保留域，不含任何真实站点、用户名或凭据。
 * 不要改成从 UserDatabase 投影：现有账号库不可直接复制成测试文件。
 */
export class CloudDiagnosticProfiles {
  static build(): CloudAccountProfile[] {
    return [
      {
        schemaVersion: 1,
        siteUrl: 'https://cloud.example.com',
        username: 'test-user',
        displayName: '联调测试资料'
      },
      // 同站不同子路径必须各算一条；空昵称留给恢复侧补齐逻辑
      {
        schemaVersion: 1,
        siteUrl: 'https://cloud.example.com/drive',
        username: 'test-user',
        displayName: ''
      }
    ];
  }
}
