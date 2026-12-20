# 变更日志 (CHANGELOG)

## [0.3.3] - 2026-12-20

- **修改人**：鸿蒙端精细打磨工程师（Antigravity）
- **修改时间**：2026-12-20
- **修改版本**：`0.3.3`
- **版本说明**：同步接入 `@emkit/harmony` `0.3.3`，获得底部输入栏图标尺寸统一与多行 `TextArea` 底对齐、文件卡片收发方文案区分以及图片/视频/文件/语音全附件上传与下载双进度能力。
- **变更内容**：
  - **版本升级**：迭代 `oh-package.json5`、`entry/oh-package.json5` 与 `AppScope/app.json5` 至 `0.3.3`（`versionCode: 6`）。
  - **构建验证**：`hvigorw assembleHap -p module=entry@default` 0 编译错误构建通过。

## [0.3.2] - 2026-12-20

- **修改人**：鸿蒙端富媒体气泡同步工程师（Antigravity）
- **版本说明**：参照 `ios-demo` `v0.2.1` 标准，同步接入 `@emkit/harmony` `0.3.2`，完整示范位置消息地图卡片收发双向扩展点闭环。
- **变更内容**：
  - **位置消息地图卡片示范（`Index.ets`）**：
    - 通过 `emKit.addBeforeSend` 与 `emKit.addAfterReceive` 为 `MessageType.Location` 消息自动写入/兜底补齐 `ext['thumbnailUrl']`（指向 `http://127.0.0.1:3000/api/mock-map?lat=...&lng=...&name=...`）；
    - 通过 `emKit.registerMessageBubbleRenderer(MessageTypeIds.location, wrapBuilder(DemoLocationBubbleBuilder))` 注册微信风位置地图卡片自定义渲染器，在发送方与接收方统一真实渲染 `ext.thumbnailUrl` 动态地图 PNG；
    - 通过 `emKit.override(Ops.locationView, ...)` 点击位置卡片弹窗展示位置名称、地址与经纬度详情。
  - **版本升级**：迭代 `oh-package.json5`、`entry/oh-package.json5` 与 `AppScope/app.json5` 至 `0.3.2`（`versionCode: 5`）。

## [0.3.1] - 2026-12-20

- **修改人**：鸿蒙端全量交互测试工程师（Antigravity）
- **版本说明**：同步接入 `@emkit/harmony` `0.3.1`，修复全量点击交互审查与真实 `server-demo` 联调中发现的交互与容错问题。
- **变更内容**：
  - **防御式登录响应解析（`Index.ets`）**：对 `tokenProvider` 返回的 `nickname` / `signature` / `sessionToken` 增加 `undefined` 判空保护，避免服务端缺失可选字段时抛出运行时异常。
  - **单聊详情点击响应（`Index.ets`）**：补齐 `CatalogIntents.chatInfoTap` 单聊分支弹窗展示对方昵称与用户 ID，消除单聊页点击右上角「详情」无反应问题。
  - **加号面板与语音全量反馈（`Index.ets`）**：新增监听 `EventNames.featureCustom` 与 `EventNames.feedback`（`kind: 'error'`），确保 9 个加号面板入口、语音按钮及消息撤回异常均有清晰提示。
  - **交互细节优化**：为「保持登录状态」文本绑定点击切换事件。

## [0.3.0] - 2026-12-20

- **修改人**：鸿蒙端同步工程师（Antigravity）
- **版本说明**：升级 `harmony-demo` 至 `0.3.0`，对齐父仓库设计稿 `01`/`01b` 及 iOS 端 `v0.2.0` 验收标准，同步接入 `@emkit/harmony` `0.3.0`。
- **变更内容**：
  - **标准登录 / 注册页（`Index.ets` + `demoAuthService.ets`）**：翡翠绿圆角品牌标「环」、登录/注册分段切换胶囊、用户名与密码显隐切换、保持登录状态、注册模式确认密码与选填昵称、「注册并登录」一键闭环（对接 `server-demo` `/api/register`、`/api/login`、`/api/me`）。
  - **三 Tab 主框架与「我的」页**：自定义底部导航栏「消息」「通讯录」「我的」（翡翠绿选中态 + 消息总未读红点 + 好友申请红点）；「我的」页支持展示与编辑昵称/个人签名（对接 `GET/PATCH /api/me`）以及带二次确认弹窗的退出登录。
  - **真模糊搜索与全量路由接入**：通过 `emKit.override(Ops.contactSearchUser, ...)` 对接 `server-demo` `/api/users/search` 实现添加好友页真模糊搜索；绑定添加好友页、多选发起群聊页、反馈事件与后续期「下期见」提示。
  - **键盘避让**：`EntryAbility.ets` 启用 `KeyboardAvoidMode.RESIZE`，保障聊天页软键盘弹起时的布局体验。
  - **构建验证**：`hvigorw assembleHap -p module=entry@default` 0 错误构建通过。

## [0.2.0] - 2026-12-20

- **修改人**：鸿蒙端主程（Antigravity）
- **版本说明**：将 `harmony-demo` 升级为完整 HarmonyOS Stage 模型工程，本地集成 `@emkit/harmony` 0.2.0 与 `@easemob/chatsdk` 5.2.0。
- **变更内容**：
  - 补齐 `AppScope`、`hvigor`、`entry` 模块工程骨架，本地依赖 `../easemob-uikit-harmony5.x/emkit` 与 `chatsdk-5.2.0.har`。
  - 新增 `demoAuthService.ets` 对接本地 `server-demo`（`/api/login`），通过 `tokenProvider` 向 `emKitSdk` 供应登录 token，严守 Demo 与 UIKit 分层边界。
  - 更新 `EntryAbility.ets` 完成环信 SDK 初始化，更新 `Index.ets` 接入登录界面与 `Navigation` + `HarmonyNavAdapter` + `EmKitPageBuilder` 主界面（会话、通讯录、我的三 Tab），并监听 `feature.unavailable` 事件提示「下期见」。
  - 验证 `hvigorw assembleHap -p module=entry@default` 构建通过。
