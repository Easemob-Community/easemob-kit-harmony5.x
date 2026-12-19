# 变更日志 (CHANGELOG)

## [0.2.0] - 2026-12-20

- **修改人**：鸿蒙端主程（Antigravity）
- **版本说明**：推进 `@emkit/harmony` 至一期正式版，对齐定稿 Catalog 并完成全套数据层 Op、插件机制、ArkUI 核心页面与真实 SDK 5.2.0 端到端验证。
- **变更内容**：
  - **Catalog 对齐**：同步 `spec/generated/arkts/Catalog.ets`（v0.1.0），统一消息、会话、用户、好友申请、群组、群成员、位置、名片与附件实体字段（ArkTS 严格类型，无 `any`）。
  - **核心框架与插件机制**：
    - `EmKit` 支持插件显式安装（内置插件 → 宿主插件 → 宿主 `onSetup`）、扩展点所有权冲突检测与 `replaces` 替换声明、版本与依赖校验、登录/登出生命周期回调。
    - 新增通用事件总线（`onEvent` / `emitEvent`）、消息收发中间件管道（`beforeSend` / `afterReceive`）、全局消息摘要渲染器（`registerMessageRenderer`）与动作列表扩展点（`registerAction` / `modifyActionList` / `getActions`）。
    - 新增一期内置插件：`builtin.core`、`builtin.location`、`builtin.card`、`builtin.file`、`builtin.media`、`builtin.voice`，注册全部 17 个一期默认流程与默认动作列表（含后续期入口并统一发出 `feature.unavailable` 事件）。
  - **数据层与 SDK 5.2.0 集成**：
    - `DataLayer` 扩展至会话、消息窗口、联系人、好友申请、群组、群成员与用户资料缓存全实体内存视图及订阅能力。
    - `EmKitSdk` 补齐 32 个一期数据层 Op（登录/登出与 token 自动续期、会话加载/删除/清空/已读/置顶/免打扰、7 种消息类型发送/重发/历史/撤回/删除/已读回执/附件下载、联系人与好友申请全套、群组与成员管理全套）及 5 大 SDK 监听器。
  - **一期 ArkUI 核心页面与插槽**：
    - 新增 `ConversationListPage`、`ChatPage`、`ComposerPlusPanel`（4×2 分页网格）、`ContactListPage`、`ContactRequestListPage`、`GroupListPage`、`GroupDetailPage`、`GroupMemberListPage`、`GroupInfoFormPage`、`NewChatPage` 与统一路由构建器 `EmKitPageBuilder`，开放 `@BuilderParam` 扩展插槽。
  - **构建与测试验证**：
    - `emkit` HAR 包构建成功；
    - 鸿蒙模拟器（`127.0.0.1:5555`）运行 `EmKitTest`（T1–T14）与 `EmKitRealTest`（E1–E12，真实 `@easemob/chatsdk` 5.2.0）共 25 项测试 100% 通过。
