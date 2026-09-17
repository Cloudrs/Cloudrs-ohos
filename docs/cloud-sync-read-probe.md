# 华为云空间只读验证

此功能用于联调，不是正式同步或免费恢复入口。仅 DEBUG 构建在“华为云同步”页面显示“验证账号与云目录”。

## 当前实现

- HuaweiCloudIdentity 使用 Account Kit 的原生登录请求获取当前系统账号 OpenID，校验请求 state；不通过解析未验签 JWT 来建立身份，不存储授权码或 Token。
- forceLogin=false：未登录时提示用户去系统设置登录，不自动拉起账号登录页面。
- getHuaweiIDState 在读取前后检查 OpenID 与当前系统账号一致。
- CloudRestoreProbe 通过会话代次丢弃失效结果；页面离开、应用退到后台均使当前读取失效。
- CloudProfileFileReader 只读取 context.cloudFileDir 下固定文件，不创建目录或文件、不上传、不删除。
- 文件必须为普通文件，不跟随最终文件的符号链接，最大 2 MiB；分块读取，校验大小及修改时间，使用严格 UTF-8 解码。
- 缺失文件、未缓存、系统同步关闭或读取失败不会转换为“空账号列表恢复成功”。
- 调试结果仅展示读取数量，不持久化到正式账号库，也不向恢复账号 UI 注入数据。

## 平台配置

AppScope/app.json5 已设置 cloudFileSyncEnabled=true，使应用具备云文件同步配置。此开关不会替代用户在 设置 → 云空间 里的本应用同步开关。正式构建不向云目录写任何文件；写入仅存在于 DEBUG 的快照入口。

用户已提供 App ID `5765880207856084893`，已以字符串写入 entry/src/main/module.json5 的 module.metadata.app_id。

用户已提供 Client ID `112699293`，已以字符串配置 module.metadata.client_id。App ID 与 Client ID 分别配置，客户端不保存 Client Secret。

2026-09-15 设备验证结果（HarmonyOS API 24 phone，debug 签名）：Account Kit 调用链路已跑通，`authentication` 返回 OpenID、`getHuaweiIDState` 判定为 AUTHORIZED，全程未出现 1001502002（应用未授权）或 1001500001（指纹校验失败）。这说明 app_id、client_id 与调试签名被账号服务接受。系统账号未登录时返回 1001502001，与预期一致。

未修改版本号或签名材料。正式签名下的归属仍需在 release 包上复验。

## 登录页入口

登录页页脚用 Account Kit 官方组件 `LoginWithHuaweiIDButton` 渲染华为账号图标（`Style.ICON_BLACK` + `supportDarkMode`，`iconRadius` 18 对齐相邻 36vp 圆形图标按钮），与扫码、历史账号并排，下方一行说明文案。标识由系统绘制，应用不自绘、不改文案，避免违反按钮视觉规范。

协议状态跟随页面的隐私勾选框：未勾选时控制器为 `NOT_ACCEPTED`，点击只触发 `onClickEvent`，由应用弹自己的隐私弹框；用户同意后置为 `ACCEPTED` 并调用 `continueLogin()` 续上这一次点击。已在设备上验证：未勾选点击不会发起华为登录，同意后直接完成授权并进入云同步页。

登录成功只用于确认系统账号可用，本轮不持久化、不携带 OpenID 到恢复流程；云同步页仍自行验证当前账号。错误码按接入指南分支提示，日志只记录错误码，不记录 OpenID、authorizationCode 或 idToken。

## DEBUG 快照写入口

仅 DEBUG 构建在“华为云同步”页提供“生成测试快照”和“删除测试快照”，两者都先弹确认框。这是联调工具，不是同步协议的写入端。

- 只写 `CloudDiagnosticProfiles` 的合成资料（example.com 保留域），不从 UserDatabase 投影；现有账号库不可直接复制成测试文件。
- 写入顺序是 登录 → 校验当前账号 → 编码 → **再校验一次当前账号** → 落盘。签名之后账号若被切走，绝不能把旧身份的快照写进新账号的云目录。
- 编码后先用读路径 `CloudRestoreProbe.decode` 自检，保证写出去的就是读得回来的，否则联调只会验出自己的编码 bug。
- 就地 TRUNC 覆写，不留 `.tmp` 残骸；写一半失败留下的是读路径能识别的损坏文件，重跑即可修好。写完 fsync 并核对 size。
- 删除只 `unlink` 那一个固定文件名，不递归、不跟随符号链接、不碰云目录里的其他内容。
- 两个入口都复用同一个忙碌闸和会话代次，与读取探针互斥。

## 恢复结果落地

`CloudRestoreProbe` 通过 `CloudProfileSink` 端口操作本机资料仓库，`CloudProfileStore` 显式实现该端口（ArkTS 不吃结构化匹配）。

- `restoreProfiles`：读云端快照 → 校验 → **落库前再校验一次账号** → 合并进 owner 分区，返回合并后的全量资料
- `listRestored`：只读本机分区，进页面时静默回填上次结果；失败一律静默，没登录华为账号时不打扰用户
- `clearRestored`：只清当前 owner 分区，删之前同样先确认账号没变，否则会清掉另一个华为账号名下的资料

openID 只在 probe 内部流转，既不返回也不交给页面。文档里「ownerScope 必须来自已验证身份、不能从下载的文档读」这条约束因此在类型层面就成立了——页面想传错都传不进来。

2026-09-16 真机验证：写快照 → 恢复（`profile_store → complete`，2 条）→ 列表渲染 → 「去登录」带站点预填跳转 → 退出重进静默回填仍显示 2 条 → 清空（`已清空 2 条`）→ 列表消失。覆盖安装后资料仍在，跨版本持久化正常。

列表同时验证了两条模型规则：同站不同子路径各算一条（`cloud.example.com` 与 `cloud.example.com/drive` 未被合并），空昵称回落显示用户名。

## 同步侧：写进云目录 ≠ 已上云

**这是本功能最容易踩的坑。** `fileIo` 写进 `cloudFileDir` 只是落本地沙箱；端云协同服务受网络、电量、温度管控，不保证何时上传，应用不接 `cloudSync` 就完全无从感知，也没有任何手段催促。

2026-09-16 用 `getCoreFileSyncState` 实测了这条因果链：

| 时刻 | FileState | 含义 |
|---|---|---|
| 写入 `complete` 之后立刻查 | 3 | `TO_BE_UPLOADED` — 待上传，**根本没上云** |
| 调 `FileSync.start()` 之后再查 | 4 | `UPLOAD_SUCCESS` — 已上云 |

在补上 `FileSync` 之前，所有"写入成功"的日志验证的都只是本地读写；单设备读回来一直是通的，因为读的就是本地那份，这个盲区被掩盖到第二台设备接入才暴露。

`CloudFileSyncService` 封装同步侧：

- 全程只持有一个 `FileSync` 实例——监听对象和触发对象必须一致，否则回调收不到
- `start()` 有 5 秒节流。官方写明该接口仅支持有限并发，**调用频率过高会导致整机异常**，所以这里宁可挡下也不硬发
- `getLastSyncTime()` 取不到时按"从未同步"处理，不编造时间
- `CloudFileSyncService.fileState(path)` 查单文件上云状态，是区分"写成功"与"已同步"的唯一直接依据

`CloudSyncStatusText` 把状态翻成人话，**停滞原因优先于状态**：正在上传但断网时显示「等待网络」而不是「正在上传…」，用户需要知道的是为什么不动。九种 ErrorType 各有各的说法，不退化成同一句。页面顶部状态胶囊消费这个结果，圆点颜色按 IDLE / BUSY / DONE / FAILED 取色。

## 配置导入导出

快照结构加了可选的 `preferences` 字段。旧快照没有这个字段，解出来按空处理，**不能因此判定整份快照无效**。

- 导出 `LocalPreferenceGateway.collect()`：读本机白名单配置，取不到或越界的项跳过，不用默认值凑数
- 导入 `LocalPreferenceGateway.apply()`：单条失败不影响其余；排序方向先攒齐 Map 再一次性写，避免每条都触发一次 UI 刷新
- 配置分两条存储路径，导入时各走各的：主题与编辑器偏好在 `UserPreferences`，文件视图与排序在 `AppStorage` + `PersistentStorage`
- **主题最容易漏**：只写存储不改镜像键、不调 `setColorMode`，设置存下了但界面纹丝不动

解码分两档：`decode` 严格（写入前自检用，任何不合法直接拒），`decodeLenient` 宽容（恢复侧用，云端可能是更新版本写的，带了本机还不认识的键，丢那一条而不是让整份快照作废）。

**配置不自动应用。** `restoreProfiles` 只把 preferences 解出来交给调用方，覆盖本机设置必须用户点头——文档里「显式配置选择与默认值的区分」这笔欠债因此不必现在还：用户当场的确认就是显式意图，比猜"这个值是默认的还是他选的"可靠。

2026-09-16 跨设备验证：设备 A 写入 2 条资料 + 9 项配置（主题、字号、换行、视图、排序、4 个排序方向）→ 触发同步 → 设备 B 恢复后 `preferences applied=9 skipped=0`。

## 多设备协议 v2

**每台设备只写自己的 `cloudrs-profiles-<设备标记>-v2.json`，读时枚举全部再合并。**

选这个结构的理由是硬的：端云协同是整文件同步，两台设备同时改同一文件必然冲突——SDK 提供 `FileVersion.isFileConflict` / `clearFileConflict` / `replaceFileWithHistoryVersion` 这组 API 本身就是证据，系统只负责检测，解决权甩给应用。改成单写者之后，冲突从源头上不存在，那套冲突恢复 API 一行都不用碰。

「新设备/重装从其它设备恢复」不是额外功能，是这个结构的自然结果：本机没有自己的文件不是错误，是新设备的正常状态，数据从别人的文件里来。

- 记录带 `updatedAt` 与删除墓碑，同一条按时间取新。**时间戳打平时删除优先**——幽灵账号比多删一次烦人得多
- 缺失或非法时间戳归零，让它在比较里必输而不是赢
- `monotonicNow` 防时钟回拨：本次写入不能早于自己上一版，否则设备时钟往回跳时这次修改永远赢不过旧值
- 墓碑保留 90 天后清理，且只清自己文件里的
- 发布时只有内容真变了才更新时间戳，否则每次发布都把自己刷成最新、白白赢过别的设备的修改
- 设备标记限死 `[a-z0-9]{8,32}` 再拼文件名；文件名里的标记必须与内容里的一致，防改名冒充
- 归属校验不放水：别的华为账号的文件即使躺在同一目录也绝不读进来
- 单份文件坏掉只跳过它，其余设备照常合并

设备标记是本地随机十六进制，**不含任何真实设备标识**。重装换新标记、旧文件成孤儿——这不是缺陷，旧文件仍被合并读取，重装后数据照样回得来；代价是文件会累积，读取上限 32 份，清理留后续。

2026-09-16 跨设备验证：设备 A 写自己那份并触发同步；设备 B（本机从未写过任何文件）触发同步后「已从 1 台设备合并出 2 个账号资料」，配置 9 项也一并带到。

## 真实账号与删除传播

发布时用 `LocalAccountGateway.collect()` 读本机 `UserDatabase` 并经 `CloudAccountProfiles.project()` 投影；本机一个账号都没有时退回合成资料，好让联调在未登录设备上也能走通。只取站点、用户名和昵称——密码、cookie、refresh_token 在 `project()` 里就进不来。

**删除必须单独记账。** 账号从 `UserDatabase` 删掉之后就查不到了，但别的设备得知道"它被删了"，否则下次合并会把它当新账号带回来。所以两个删除入口（`UserSwitchSheet` 的垃圾桶、`TabMine` 的删除当前凭证）都在删的那一刻调 `CloudDeletionLog.record`，发布时转成墓碑，发布成功后清账。

清账只去掉这次真的发布出去的那些——发布期间新删的账号不能被一起抹掉，否则那条删除永远传不出去。

逻辑放在 `CloudDeletionLedger`（纯函数，可测），读写偏好的薄壳是 `CloudDeletionLog`。分开是因为薄壳依赖 `UserPreferences`，而单测环境里它没有 context，读写都是空操作——混在一起就整个测不了。

## 固定诊断文件

名称：cloudrs-account-profiles-v1.json，位于应用自己的 cloudFileDir 根目录。

这是测试快照，独立于未来的多设备变更日志协议；不要拿它做整文件覆盖的正式同步。

```json
{
  "schemaVersion": 1,
  "ownerOpenId": "替换为该应用在当前系统账号下获得的真实OpenID",
  "profiles": [
    {
      "schemaVersion": 1,
      "siteUrl": "https://cloud.example.com",
      "username": "test-user",
      "displayName": "联调测试资料"
    }
  ]
}
```

仅用无真实凭据的测试资料。OpenID 从受控联调环境获取，不加入源码、诊断日志或公开报告。现有账号数据库不可直接复制为测试文件。

## 下一轮设备验收

1. 确认设备装有华为云空间（`bm dump -a | grep clouddrive`），版本满足 6.0.0.300+；模拟器没有，直接跳过。
2. 在两部受支持的真机登录同一华为账号，在 设置 → 云空间 里打开 Cloudrs 的同步开关。
3. 设备 A 点“生成测试快照”，确认写入成功；再点“验证账号与云目录”，确认读回的条数与合成资料一致。
4. 设备 B 点“验证账号与云目录”，确认能读到设备 A 写的快照并通过归属校验。
5. 测试未登录、账号不一致、文件未缓存、无文件、损坏 UTF-8、超限、读取过程中切换账号或退后台。
6. 验完在任一设备点“删除测试快照”收尾，别把诊断文件留在用户云空间里。
7. 不支持或缺少服务配置时检查错误提示，不把编译成功视作服务开通成功。

## 验证边界

2026-09-16 Mate 70 Pro（ALN-AL80，API 24）上**写—读—删闭环已全部跑通**：

| 步骤 | 结果 |
|---|---|
| 登录页官方按钮 → 协议门控 → 华为授权 → 进云同步页 | 通过，无二次登录 |
| 生成测试快照 | 写入 2 条，`cloud_file_write → complete` |
| 验证账号与云目录 | 读回 2 条，归属校验通过，`snapshot_validate → complete` |
| 删除测试快照 | `cloud_file_delete → complete`，提示已删除 |
| 删除后再次验证读取 | `cloud_file_read/file_open` 返回 13900002，符合预期 |

全程未出现 1001502002（应用未授权）或 13900012（云目录不可写）。测试快照已清理，用户云空间没有残留诊断文件。

另外顺带验证了生命周期护栏：锁屏使应用退到后台，`onApplicationBackground` 触发 `cancelProbe`，页面的诊断结果被清空，解锁回来不会展示过期结论。

这同时证实了三件事：app_id / client_id / 调试签名被账号服务接受；该真机的端云协同可用；写路径的“写前再校验账号 + 写前用读路径自检”没有引入额外失败。

2026-09-15 模拟器（API 24 phone）上已验证：官方登录按钮渲染与协议门控、Account Kit 取 OpenID、账号一致性校验、写入流程的登录与编码自检各阶段。

**模拟器验不了端云协同。** 它装了 `com.huawei.hms.huaweiid`（所以账号能登），但**没有华为云空间**（真机上是 `com.huawei.hmos.clouddrive`）。表现为：`cloudFileDir` 能 stat 成、读不存在的文件返回 13900002，但写入返回 **13900012（EACCES）**。所以目录能 stat 成功**不等于**端云协同可用，别拿模拟器的读取结果当服务已开通的证据。

适配指导里写明的前置条件也印证了这点：需要 HarmonyOS 6.0.0.115+、云空间 6.0.0.300+，并且要在 设置 → 云空间 里打开本应用的同步开关。

**2026-09-16 跨设备同步已验通。** 设备 A（Mate 70 Pro，API 24）生成快照 → 触发同步 → 文件状态转为已上云；设备 B（MateBook HAD-W32，2in1，API 26）触发同步后「验证账号与云目录」读到 2 条，`CloudReadProbe stage=complete`。两台登录同一华为账号，云空间里 Cloudrs 的同步开关**装完即为开启，不需要手动打开**。

注意设备 B 装 debug 包前需要卸载正式签名版本（`install provision type not same`），这会清掉那台设备上的账号数据，务必先确认。

**2026-09-16 自动同步已验通（Mate 70 Pro）。** 账号增删后延迟发布一次，三条节流规则都在真机上量到了：

| 场景 | 观测 |
|---|---|
| 标记变更 → 自动发布 | `dirty: debug-simulated` 15:47:28.118 → `published:` 15:47:36.382，间隔 **8.0s** = 防抖窗口 |
| 刚发完又变更 | `dirty` 15:48:10.622 → `published: …-requeued` 15:48:42.858，排队三轮后发出，距上次发布 **34.5s ≥ 30s** 下限 |
| 无变更时退到后台 | `MainAbility background` 之后**没有任何** `published:`，一个字节都没写 |
| 开关默认态 | 全新安装后为关，关着时连退后台都不发 |

验的时候踩出两个设计缺陷，已修：

1. **`flush` 不看有没有待发布内容就发。** 每次退到后台都白写一次云文件，纯烧 FileSync 配额。改成待发布标记为空时直接跳过。
2. **`markDirty` 在 publisher 没绑时直接丢弃。** 账号是在"我的"里删的，那会儿云同步页没开、publisher 没注入，这笔变更就永远发不出去了。改成标记落盘（`putCriticalSync`），页面下次打开时补发。

判定逻辑抽到 `CloudSyncSchedulePolicy`（纯函数，分支全覆盖），定时器与存储留在 `CloudSyncScheduler`——理由和 `CloudDeletionLedger`/`CloudDeletionLog` 那次拆分一样：真正会出错的地方（时钟回拨导致永远发不出去、没变更也发）在真机上要么看不见要么复现不了。

还有一个容易漏的坑：`UserDatabase.insertUserInfo` **不只用于"新增账号"**，v4 token 每小时续期、用户信息刷新、接续恢复都走同一个写入口。照"一律当账号变了"处理，自动同步会被 token 续期每小时唤醒一次，而凭据本来就不同步。现在只在云端可见的三项（站点、用户名、昵称）真的变了才排同步，判据是 `CloudAccountProfiles.isCloudVisibleChange`。

**仍未用真实 Cloudreve 账号验过。** 两台测试设备的 `UserDatabase` 都是空的，走不到 `insertUserInfo`/`deleteUserInfo`，所以真机上的触发是靠 DEBUG 的"模拟一次账号变动"按钮（只写待发布标记，不碰账号库）。真实账号的增删→自动发布这一跳，要等有账号的设备上再验一次。

**2026-09-16 发布路径已从页面剥离。** `publishSnapshot` 搬进 `CloudSyncPublisher`，上下文由 `MainAbility.onCreate` 注入，退后台补发移到 `MainAbility.onBackground`。云同步页只剩忙碌态、结果文案和过期结论的丢弃。三条路径都在 Mate 70 Pro 上量过：

| 场景 | 观测 |
|---|---|
| 标记变更后**立刻退出云同步页** | `dirty` 22:00:46.393 → `published` 22:00:54.694，页面已回到登录页。剥离前这里什么都不会发生 |
| 标记后**杀进程**再启动 | 重启后 `published: pending-on-start` 22:03:14.799，距启动 8.5s。待发布标记跨进程存活 |
| 无变更退到后台 | `MainAbility background` 之后零发布 |

剥离时踩了一个初始化顺序的坑：`resumePending()` 一开始放在 `onCreate`，而 `UserPreferences.init` 在 `onWindowStageCreate` 里，读到的是默认值 false，积压被**静默漏掉**——日志里连一行都不会有。已挪到 `UserPreferences.init` 之后。这种问题单测看不见，只有真机上"杀进程再启动"才暴露。

另外把合成资料的退路收紧成了显式开关：`CloudPublishOptions.allowDiagnosticProfiles` 只有 DEBUG 手动入口才传 true。自动发布在本机没有账号时发空列表，**绝不把 example.com 假账号悄悄写进用户云空间**。

**2026-09-17 正式界面补齐三块并跨设备验通**（Mate 70 Pro + MateBook Pro）：

| 验证项 | 结果 |
|---|---|
| 其它设备列表 | 手机上显示「HUAWEI MateBook Pro · 2 个账号 · 2 分钟前更新」，设备名跨设备写读正确 |
| 从其它设备恢复 | 恢复出 2 个账号，列表与「密码需要你再输一次」文案正确 |
| 清除恢复记录 | 「已清空 2 条本机恢复资料，云端快照未受影响」 |

**快照加了可选 `deviceName`。** 之前只有随机 `deviceTag`，给用户看等于没说。
`decode()` 是逐字段重建、不拒未知字段，所以这是前后兼容的改动，**不需要升 schemaVersion**：
老版本读新文件忽略该字段，新版本读老文件拿到 undefined，界面退回「未命名设备」。
名字取 `deviceInfo.marketName`，写入前清洗（去控制字符、截断 64 字符）。

**验证时挖出一个并发缺陷**：`CloudSyncCoordinator` 用自增代次作废过期请求，
而 `loadRestoredProfiles()`（走 listRestored）和 `loadDevices()`（走 mergeAll）
在 aboutToAppear 里并发跑、共用同一个实例，后启动的把先启动的判成过期——
表现为设备列表**永远读不出来**，日志只有一行 `device list skipped code=none`。
已给设备列表单独一个协调器实例。

**异常态只覆盖"不动手就永远不会好"的问题**：云空间满、本机空间满（来自
`cloudSync.ErrorType`，是可探测的——早先判断"探测不到"是错的）、以及写云目录
被拒（13900012）。等网络、等 Wi-Fi、电量低、设备过热都会自愈，只更新胶囊不弹条幅。

条幅**刻意不带"前往系统设置"按钮**：真机实测 `action.settings.app.info` 解析不了
（弹「暂无可用打开方式」），云空间那一页更没有公开的 want。路径直接写进文案。

**2026-09-17 正式签名已验通（Mate 70 Pro）。** 此前所有验证都是 debug 签名下跑的，
而账号服务与端云协同是绑在证书上的，这条一直是发版阻塞项。现在验掉了：

| 验证项（正式证书） | 结果 |
|---|---|
| 登录页官方按钮拉起华为登录 | 通过 |
| `resolveStage()` 静默 `signIn()` | 成功 → 页面落在 LOCKED 段而不是"未登录"引导页，说明账号服务接受这张证书 |
| 写云目录 | 「已写入本机设备文件：2 条账号记录和 9 项配置」，**无 13900012** |
| 触发端云同步 + 查文件状态 | 「测试快照当前状态：已上云」 |

**怎么做到侧载的**：`CloudrsRelease.p7b` 是 `type: release` 且没有 `device-ids`，
只能走应用市场分发，hdc 装会报 `9568322 not trusted app source`。
改用 AGC 的**指定设备发布**生成 `DebugRelease.p7b`——同样是 `type: release`、
`distribution-certificate` 指纹与正式证书一致（`1E:85:71:A9:…:87`），但带两台测试机的
UDID 白名单，于是可以侧载。build-profile.json5 里加了 `releaseTest` 签名配置与同名产品：

```
hvigorw --mode module -p product=releaseTest -p buildMode=release -p module=entry@default assembleHap
```

注意 `build-profile.json5` 不入库（见 [[project_build_profile_not_tracked]]），
换机器或重新 clone 后要重新加这段配置。

**正式签名下的两个差异**，后续调试要记住：
- `hdc file recv` 读不了应用沙箱了（`permission denied`），应用日志拿不到，只能用 `hilog`。
- 首次启动有隐私同意页，不点"同意"就停在那儿。第一次看以为是卡死，其实不是——
  截图时别把底部按钮裁掉。

仍未验证：文件缓存与 Location 状态流转（`CloudFileCache`）、损坏 UTF-8 / 超限 / 读取途中切换账号或退后台等边界。这些边界都需要往云目录里放畸形文件，而 hdc 没有写权限，只能靠 DevEco Device File Browser 或再加临时的 DEBUG 构造入口。

顺带记一个死路：`hdc shell` 只有 uid 2000，写不进应用云目录，`hdc file send` 同样被拒，`hdc shell -b <bundle>` 在这个版本没真进沙箱。手工塞测试文件只能用 DevEco Device File Browser——这也是加 DEBUG 写入口的直接原因：快照里的 ownerOpenId 必须等于本机账号的真实 OpenID，而代码刻意不记录也不展示它，手工根本拼不出能过归属校验的文件。

依据：[端云文件协同适配指导](https://developer.huawei.com/consumer/cn/doc/doccenter-capabilities/app-cloud-sync-filesync) 与本机 SDK 的 AccountKit、authentication、Context、fileIo 接口声明。
