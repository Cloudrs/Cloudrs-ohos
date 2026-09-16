# 云同步数据基础（批次 A）

目前提供可独立调用的数据模块，尚未接入页面、华为账号、IAP 或真实云文件传输。

## 模块

- `CloudAccountProfiles`：从 DbUserInfo 显式投影站点、用户名、昵称；校验与序列化时重建对象，排除额外字段。保留站点子路径、协议、用户名语义。含初次恢复的增加记录与补齐空昵称逻辑。
- `CloudPreferencePolicy`：只接受主题、文件图标/列表视图、排序类型、各排序方向、编辑器字体大小与换行。拒绝屏幕断点 `LAYOUT_MODE`、相册备份、当前账号、应用锁及凭据等数据。
- `CloudProfileStore`：独立 `CloudSyncProfiles.db`，按调用方提供的已验证华为身份分区；事务保存恢复资料，不访问 UserDatabase，不切换本机 Cloudreve 会话。

## 调用约束

1. 必须先完成权益与华为身份验证，再由可信调用方传入 ownerScope；不能从云文件读取 ownerScope。
2. `restore` 仅处理首次合并，不传播删除、不处理跨设备修订冲突。不要作为完整实时同步协议使用。
3. 同一身份重复恢复去重；已有昵称保留，空昵称可被补齐；不同站点或子路径保持独立。
4. 账号恢复后仍需重新认证；后续 UI 应合并元数据仓库与本机凭据列表，禁止使用空凭据调用 UserDatabase.insertUserInfo。
5. 显式配置选择与默认值的区分、配置实际导入、变更队列、删除标记与云文件协议留在后续批次。
6. URL 输入采用保守策略：拒绝 userinfo、查询串、fragment、空白与反斜杠；不能同步的站点由调用方提示，不能静默漏掉。
7. 初始化与数据库方法可能抛出异常，调用层需要转换为用户可重试的状态；不得把异常当空云端资料。

## 测试

测试位于 `entry/src/test/CloudSyncData.test.ets`，已注册到本地及设备测试入口。

DevEco 本地测试：`hvigorw --mode module -p product=default -p module=entry@default test --no-daemon`。

2026-09-15 验证：DevEco 本地测试 13 项通过，其中新增 12 项；主应用 assembleHap 成功。真实 RDB 的跨设备/跨进程持久化、账号隔离与事务故障恢复尚未进行设备验证。本地测试中的存储用例只验证身份和初始化门槛。

下一步：原生恢复入口、资料/凭据关联展示与设备侧数据库测试，随后接入真实华为服务。
