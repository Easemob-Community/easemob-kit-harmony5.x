# 变更日志 (CHANGELOG)

## [0.4.3] - 2026-12-21

- **修改人**：鸿蒙端头像实时渲染与定制化文档工程师（Antigravity）
- **修改时间**：2026-12-21
- **修改版本**：`0.4.3`
- **版本说明**：补齐消息气泡、会话列表与通讯录真实头像（`avatarUrl`）与昵称（`nickname`）按需拉取和实时响应式渲染，新增第 1 档主题 Token 运行时覆写 API，并在鸿蒙模拟器上完成 4 张深度定制效果实拍截图与 `docs/customization.md` 对比文档升级。
- **变更内容**：
  - **统一真实头像组件与第 1 档主题 Token 覆写（`EmAvatar.ets`、`EmTheme.ets`、`Index.ets`）**：
    - 新增可复用 `EmAvatar` 组件，优先加载真实圆角 `Image(avatarUrl)`，通过 `@Watch` 响应 URL 变更，在加载中或加载失败时平滑回退彩色首字占位；
    - `EmTheme.ets` 新增 `EmRadius`、`EmThemeTokens`、`applyEmTheme` 与 `resetEmTheme`，支持宿主一键覆写品牌主色与气泡/头像/卡片/按钮圆角。
  - **数据层与 SDK 批量资料按需拉取与响应式刷新（`DataLayer.ets`、`EmKitSdk.ets`）**：
    - `DataLayer` 新增用户资料缓存版本号 `_userVersion`、订阅接口 `subscribeUsers` 及增量合并逻辑；`upsertUsers` 同步更新联系人与单聊会话的昵称/头像并递增版本号触发界面实时重绘；
    - `EmKitSdk` 新增 `ensureUsersLoaded(userIds)`，带并发去重与重复请求防抖，优先调用宿主 `userInfoProvider`、缺失时自动回退环信 SDK `userInfoManager().fetchUserInfoById`（每批最多 100 个）批量拉取并写回 `DataLayer`。
  - **聊天页 / 会话列表 / 通讯录 / Demo 资料实时渲染（`ChatPage.ets`、`ConversationListPage.ets`、`ContactListPage.ets`、`demoAuthService.ets`、`demo/entry/src/main/ets/pages/Index.ets`）**：
    - `ChatPage` 订阅 `subscribeUsers`，进入会话或消息列表变化时自动批量拉取缺失发送者（含当前登录用户与单聊对端）资料；消息气泡头像、群聊发送者昵称、单聊标题栏、名片气泡与表情回应成员详情全部优先渲染真实头像与中文昵称；
    - `ConversationListPage` 与 `ContactListPage` 同步接入 `EmAvatar` 与 `subscribeUsers` 实时刷新；
    - `demo/` 支持在「我的」页编辑并保存昵称、头像 URL 与签名，登录、刷新资料及保存修改后均立即写回 `emKitSdk.dataLayer.upsertUsers` 驱动聊天页即时刷新。
  - **实拍 4 张深度定制效果截图并更新 `docs/customization.md`**：
    - 在鸿蒙模拟器（`127.0.0.1:5555`）实拍并核验 `docs/images/custom/custom_01_theme_brand.png`（深海蓝 `#2563EB` + 14 圆角）、`custom_02_plus_actions.png`（`modifyActionList` 隐藏音视频并追加业务入口）、`custom_03_slots.png`（`chatBanner` 顶部横幅 + `messageBubbleBottom` 业务标签）及 `custom_04_custom_renderer.png`（收发双方向位置静态地图卡片），并在 `docs/customization.md` 对应章节插入并排对比表格。
  - **版本号迭代与构建验证**：
    - 统一迭代 `emkit`、`emkit_reaction`、`emkit_thread`、`emkit_translate`、`demo` 版本号至 `0.4.3`（`demo/AppScope/app.json5` `versionCode: 10`）；
    - 验证根目录 `hvigorw assembleHar --no-daemon` 与 `demo/` 下 `hvigorw assembleHap --no-daemon` 均零报错通过。

## [0.4.2] - 2026-12-21

- **修改人**：鸿蒙端分层边界调整工程师（Antigravity）
- **修改时间**：2026-12-21
- **修改版本**：`0.4.2`
- **版本说明**：明确消息举报（`Ops.messageReport`）的 Kit / Demo / AppServer 分层边界——环信 5.x 已明确不再支持客户端消息举报，Kit 层仅保留标准宿主扩展点，Demo 层通过 `emKit.override(Ops.messageReport)` 真实对接 `server-demo` 的 `POST /api/messages/report`。
- **变更内容**：
  - **Kit 层消息举报扩展点边界收敛（`emkit/src/main/ets/core/EmKitSdk.ets`）**：
    - 清理 `Ops.messageReport` 中关于环信 SDK 举报接口的注释与占位描述，明确其为纯宿主扩展点；
    - 默认实现校验 `messageId` 后派发 `EventNames.feedback`（`{ kind: 'info', messageKey: 'report_override_required' }`），提示宿主通过 `emKit.override(Ops.messageReport)` 对接业务 AppServer。
  - **Demo 层对接 `server-demo` 消息举报接口（`demo/entry/src/main/ets/demoAuthService.ets`、`demo/entry/src/main/ets/pages/Index.ets`）**：
    - 在 `demoAuthService.ets` 新增 `DemoReportMessageResponse` 与 `reportMessage(...)`，携带 `Authorization: Bearer <sessionToken>` 真实调用 `POST /api/messages/report` 持久化业务举报记录（严格 ArkTS 类型、零 `any`）；
    - 在 `Index.ets` 的 `emKitSdk.setup(..., onSetup)` 中通过 `emKit.override(Ops.messageReport)` 接管消息举报，自动从 `emKitSdk.dataLayer.findMessageById` 补全 `conversationId` / `conversationType` 后调用 `reportMessage(...)`，成功后派发 `EventNames.feedback`（`report_submitted`），并在 `feedback` 监听中补充 `report_override_required` 与 `report_failed` 提示文案。
  - **版本号迭代与构建验证**：
    - 统一迭代 `emkit`、`emkit_reaction`、`emkit_thread`、`emkit_translate`、`demo` 版本号至 `0.4.2`（`demo/AppScope/app.json5` `versionCode: 9`）；
    - 使用 `DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk` 验证根目录 `hvigorw assembleHar --no-daemon` 与 `demo/` 下 `hvigorw assembleHap --no-daemon` 均零报错通过。

## [0.4.1] - 2026-12-20

- **修改人**：鸿蒙端二期验收与修复工程师（Antigravity）
- **修改时间**：2026-12-20
- **修改版本**：`0.4.1`
- **版本说明**：修复二期气泡上下插槽在 `ChatPage` `Column.constraintSize({ maxWidth: '72%' })` 下的横向溢出问题，并在真实鸿蒙模拟器（`127.0.0.1:5555`）+ 真实环信 5.2.0 服务端完成二期 8 项能力全量联网 E2E 验收与实拍截图更新。
- **变更内容**：
  - **二期气泡插槽零溢出修复**：
    - `emkit/src/main/ets/plugins/Phase2BuiltinPlugins.ets`：`quoteBubbleTopBuilder` 去掉根容器 `.width('100%')`，文本由 `.layoutWeight(1)` 改为 `.flexShrink(1)`，使气泡顶部引用块严格贴合气泡最大宽度并优雅省略号截断，零横向溢出；
    - `emkit_translate/src/main/ets/TranslatePlugin.ets`：`translationCardBottomBuilder` 去掉根容器、标题行与译文 `Text` 上的 `.width('100%')` 及 `Blank()`，改为自适应宽度与固定间距 `Row({ space: 12 })`，使译文卡片严格贴合气泡最大宽度，零横向溢出；
    - `emkit_thread/src/main/ets/ThreadPlugin.ets`：`threadEntryBottomBuilder` 去掉根容器 `.width('100%')`，话题名由 `.layoutWeight(1)` 改为 `.flexShrink(1)`，避免群话题入口条横向溢出；
    - `emkit_reaction/src/main/ets/ReactionPlugin.ets`：`reactionPillsBottomBuilder` 去掉 `Flex` 上的 `.width('100%')` 并按 `MessageDirection` 设置右/左对齐，修复己方发出气泡下表情回应胶囊向左溢出的问题。
  - **真机/模拟器联网 E2E 全量验收与截图更新**：
    - 在真实鸿蒙模拟器 `127.0.0.1:5555`（反向端口转发 `tcp:3000` 对接 `server-demo`）使用真实账号 `emkit_harmony_a` 登录真实环信 5.2.0 服务端，逐项通过二期全部 8 项能力验收（引用回复、消息编辑含服务端未开通优雅提示、消息置顶/横幅/置顶列表/取消置顶、多选合并转发与 `CombineDetailPage`、消息举报优雅反馈、表情回应添加/取消、消息翻译与收起、群话题降级与列表页）；
    - 重拍并核验 `docs/images/10_phase2_chat.png` 与 `docs/images/11_phase2_multiselect.png`，确认引用块、译文卡片与表情回应胶囊均零横向溢出；
    - 统一迭代 `emkit`、`emkit_reaction`、`emkit_thread`、`emkit_translate`、`demo` 版本号至 `0.4.1`。

## [0.4.0] - 2026-12-20

- **修改人**：鸿蒙端二期全量实现工程师（Antigravity）
- **修改时间**：2026-12-20
- **修改版本**：`0.4.0`
- **版本说明**：完成环信 UIKit 5.x 鸿蒙端第二阶段全量实现（对齐 `Catalog.ets` `v0.2.0` 契约与 Web 标杆端架构，严格遵循 ArkTS 静态类型无 `any`），包含 18 个二期 Op、多插件有序叠加 `SlotIds` 引擎、5 个 Kit 内置插件、4 个内置二期页面、3 个独立外部插件 HAR 模块及 Demo 完整接入。
- **变更内容**：
  - **核心层与插件扩展点升级（`Plugin.ets`、`EmKit.ets`、`HarmonyNavAdapter.ets`、`EmKitPageBuilder.ets`、`DataLayer.ets`）**：
    - `EmKit` 升级 `VERSION` 至 `0.4.0`，新增多渲染器插槽注册表（`registerChatSlotRenderer` / `registerMessageSlotRenderer` / `registerConversationSlotRenderer`），确保同一 `SlotIds` 上多插件 `@Builder` 按 `order` 升序有序叠加渲染不互相覆盖；
    - 新增 `registerPageBuilder` / `getPageBuilder` 动态页面构建器注册表，支持独立外部插件 HAR 无反向依赖接入 `EmKitPageBuilder`；
    - 新增 `registerMessageActionProvider`、`registerGroupDetailActionProvider`、`registerQuickReactionBar` 与聊天页二期 UI 协作总线（引用草稿、多选模式、编辑请求、滚动定位原消息、回应成员详情弹窗）；
    - `DataLayer` 新增置顶消息表、译文缓存、群话题表及编辑/回应幂等更新方法，并在局部更新时保留已缓存二期字段。
  - **SDK 5.2.0 适配与 18 个二期默认 Op（`EmKitSdk.ets`）**：
    - `sdkMsgToKit` / `kitMsgToSdkSend` 支持 `ContentType.COMBINE`（`MessageType.Combine`）、`ext['msgQuote']` 解析、`operationCount`/`operationTime` 编辑态、`getPinnedInfo()` 置顶态、`getReactions()` 回应列表及 `TextMessageBody.getTranslations()` 译文；
    - 挂载 `onMessageContentChanged`、`onMessagePinChanged`、`onReactionChanged` 回调幂等更新 `DataLayer` 并派发 `EventNames.messageEdited` / `messagePinnedChanged` / `messageReactionChanged`；
    - 注册并实现全部 18 个二期默认 Op：`message.edit`、`message.pin`/`unpin`/`loadPinned`、`message.forward`/`forwardCombine`/`downloadCombine`、`message.report`（SDK 5.2.0 缺失，提供优雅降级与宿主 `override` 支持）、`message.reactionAdd`/`reactionRemove`/`reactionList`/`reactionDetail`、`message.translate`、`thread.create`/`loadList`/`fetchDetail`/`updateName`/`leave`/`destroy`（SDK 5.2.0 缺失 `ChatThreadManager`，基于 `DataLayer` 提供优雅降级并支持宿主 `override`）。
  - **5 个 Kit 内置插件与 4 个内置二期页面（`Phase2BuiltinPlugins.ets`、`PinnedMessagesPage.ets`、`CombineDetailPage.ets`、`ForwardTargetPage.ets`、`ReportMessagePage.ets`、`ChatPage.ets`、`GroupDetailPage.ets`）**：
    - 默认加载 `builtin.quote`、`builtin.edit`、`builtin.pin`、`builtin.forward`、`builtin.report`（均支持宿主 `replaces` 替换）；
    - `ChatPage` 全面升级支持 6 个 `SlotIds` 多插件有序叠加、多选复选框与底部工具栏、引用点击/置顶回跳高亮定位、编辑弹窗、表情回应成员详情弹窗与长按 3 列动态动作菜单；
    - `GroupDetailPage` 支持插件注入扩展入口（如「群话题」）。
  - **3 个独立外部插件 HAR 模块（仅依赖 `@emkit/harmony`）**：
    - `emkit_reaction/`（`@emkit/harmony-reaction`，`id: 'plugin.reaction'`）：长按菜单快捷表情栏 + 气泡下方回应胶囊（计数/高亮/点击切换）+ 回应成员详情弹窗；
    - `emkit_thread/`（`@emkit/harmony-thread`，`id: 'plugin.thread'`）：群消息话题入口条 + 群详情「群话题」入口 + `ThreadListPage` + `ThreadChatPage`；
    - `emkit_translate/`（`@emkit/harmony-translate`，`id: 'plugin.translate'`）：支持 `translateProvider` 与 `fallbackProvider`（默认走环信 SDK，未开通时优雅提示）+ 气泡下方译文卡片（含收起按钮）。
  - **Demo 完整接入与构建验证**：
    - `demo/` 接入并显式注入 3 个外部插件 HAR（翻译插件优先走 SDK，未开通时回退示例译文方便演示）；
    - 根目录 `hvigorw assembleHar --no-daemon`（产出 `emkit` 与 3 个插件 HAR）以及 `demo/` 下 `ohpm install --all && hvigorw assembleHap --no-daemon` 均零报错通过。

## [0.3.5] - 2026-12-20

- **修改人**：鸿蒙端截图核验工程师（Antigravity）
- **修改时间**：2026-12-20
- **修改版本**：`0.3.5`
- **版本说明**：修复 `Ops.contactLoadList` 在宿主未注入 `userInfoProvider` 时未拉取环信用户昵称与头像的问题，确保通讯录默认展示真实昵称并正确按中文拼音首字母 A–Z 分组。
- **变更内容**：
  - **联系人资料回退拉取（`EmKitSdk.ets`）**：
    - `Ops.contactLoadList` 在宿主未提供 `userInfoProvider` 或返回空时，自动通过 `@easemob/chatsdk` 的 `client.userInfoManager().fetchUserInfoById` 按每批 100 个分批拉取好友 `nickname` 与 `avatarUrl`；
    - 与本地 `DataLayer` 缓存合并后同步调用 `upsertUsers` 与 `setContacts`，确保通讯录页与会话列表共用最新昵称与头像。
  - **构建与真机验证**：`harmony-demo` `hvigorw assembleHap` 编译零报错，鸿蒙模拟器真机实测 `emkit_harmony_a` 通讯录成功加载中文昵称（阿花、测试甲、陈小明、杜杰等）并正确呈现 A–Z 分组头与右侧 `AlphabetIndexer`。
  - **开发者文档补全（纯文档，不变更版本号与业务源码）**：
    - 补全自包含中文 [README.md](./README.md)：涵盖分层边界、一期能力清单（含 3801 汉字通讯录 A–Z 分组与原生 `AlphabetIndexer`、微信风富媒体双进度）、9 张真机/模拟器实拍界面展示、环境与依赖要求、本地模块与 GitHub Release HAR 集成指南、5 分钟 ArkTS 快速上手、`Navigation` + `NavPathStack` 导航嵌入、事件监听与进度订阅及常见问题排障；
    - 新增自包含中文深度自定义指南 [docs/customization.md](./docs/customization.md)：涵盖五档 UI + 四档行为速查表、翡翠绿 `#0E8A78` 主题 Token、动作列表与自定义呈现器、`@BuilderParam` 局部插槽与整页替换、收发双方向位置地图卡片完整中间件与渲染器案例、`Op` 介入/意图改绑/流程编排/`pushPage` + `NavHandle`/`upsertUsers` 与 `EmKitPlugin` 插件开发及冲突治理。
  - **内置 Demo 工程迁移与文档完善（纯工程整合，不变更 `@emkit/harmony` HAR 版本号 `0.3.5`）**：
    - 将鸿蒙端完整示例工程迁移合并至仓库内 [`demo/`](./demo) 目录（排除 `.git`、`oh_modules`、`.hvigor`、`build`、`.env` 等构建与本地环境产物）；
    - 调整 `demo/entry/oh-package.json5` 与 `demo/build-profile.json5` 中的本地依赖路径，指向仓库内 `../../emkit`（`../emkit`）与 `../../libs/chatsdk-5.2.0.har`；
    - 更新根 `.gitignore`，补充忽略 `demo/oh_modules/`、`demo/entry/oh_modules/`、`demo/.hvigor/`、`demo/build/`、`demo/entry/build/`、`.env` 与 `.DS_Store`；
    - 在 [README.md](./README.md) 中新增「运行本仓库 Demo 与配套 AppServer」章节，补充 `demo/` 构建、模拟器安装、`hdc rport tcp:3000 tcp:3000` 端口转发及配套服务端 [`server-demo`](https://github.com/Easemob-Community/server-demo) 的 3 步本地启动说明；
    - **构建验证**：根仓库 `hvigorw assembleHar --no-daemon`（产出 `emkit.har`，确认不含 `demo` 文件）与 `demo/` 下 `ohpm install --all` + `hvigorw assembleHap --no-daemon` 均 `BUILD SUCCESSFUL`。

## [0.3.4] - 2026-12-20

- **修改人**：鸿蒙端通讯录索引升级工程师（Antigravity）
- **修改时间**：2026-12-20
- **修改版本**：`0.3.4`
- **版本说明**：为通讯录页新增中文拼音首字母 A–Z 分组与鸿蒙原生右侧 `AlphabetIndexer` 侧滑快速索引能力（纯 ArkTS 严格类型，不使用 `any`）。
- **变更内容**：
  - **中文拼音首字母分组工具（`ContactIndex.ets`、`Index.ets`）**：
    - 新增 `ContactIndex.ets` 并由 `Index.ets` 公开导出 `CONTACT_INDEX_LETTERS`、`ContactLetterGroup`、`contactDisplayName`、`contactIndexLetter`、`groupContactsByLetter`；
    - 内置覆盖 3800+ 常见简体汉字及《百家姓》多音姓氏的首字母映射表，确保「阿花→A」「陈小明→C」「杜杰→D」「林知夏→L」「苏婉清→S」「王芳→W」「张伟→Z」「赵敏→Z」等映射 100% 准确；英文字母自动转大写 `A`–`Z`，其余归入 `#`；优先按 `nickname` 排序，无昵称自动回退 `userId`。
  - **通讯录页面升级（`ContactListPage.ets`）**：
    - 保留顶部标题栏、实时搜索框、「新的朋友」与「我的群聊」固定入口及长按删除好友二次确认；
    - 下方好友列表升级为 `List` + `ListItemGroup`（带浅灰底色吸顶字母分组头 `A`、`C`、`D`...），搜索过滤时自动重建分组；
    - 右侧叠加鸿蒙原生 `AlphabetIndexer` 组件（绑定 `A–Z #` 数组、启用 `usingPopup(true)` 悬浮字母气泡、`selectedBackgroundColor('#0E8A78')`、`selectedColor(Color.White)`），支持点击/上下滑动调用 `ListScroller.scrollToIndex` 平滑跳转至对应字母分组，并与列表滚动双向同步高亮。
  - **构建验证**：`harmony-demo` `hvigorw assembleHap` 与 `easemob-uikit-harmony5.x` `hvigorw assembleHar` 均零报错通过。

## [0.3.3] - 2026-12-20

- **修改人**：鸿蒙端精细打磨工程师（Antigravity）
- **修改时间**：2026-12-20
- **修改版本**：`0.3.3`
- **版本说明**：参照 iOS 端 `v0.2.3` 标准，统一底部输入栏图标尺寸与多行底对齐、区分文件卡片收发方文案，并补齐全附件消息发送上传与接收下载双进度（严格 ArkTS 类型，无 `any`）。
- **变更内容**：
  - **底部输入栏统一与多行底对齐（`ChatPage.ets`）**：统一语音（`🎙`/`⌨`）、表情（`☺`）、加号（`+`）三个按钮为 `36×36vp` 尺寸与 `18vp` 统一图标字号；将单行 `TextInput` 升级为可自动增高至约 4 行（`minHeight: 38`、`maxHeight: 112`）的多行 `TextArea`，输入栏 `Row` 使用 `VerticalAlign.Bottom` 对齐，多行输入增高时所有按钮稳稳底对齐。
  - **文件卡片区分收发方文案（`ChatPage.ets`）**：发送方展示「`大小 · 上传中 xx%`（含线性进度条） / `大小 · 已上传`」，接收方展示「`大小 · 点击下载` / `大小 · 下载中 xx%`（含线性进度条） / `大小 · 已下载`」。
  - **全附件消息上传与下载双进度（`EmKitSdk.ets`、`ChatPage.ets`）**：
    - 在 `EmKitSdk` 发送图片、视频、文件、语音消息时接入 `ChatCallback.onProgress` 实时上传进度回调，新增 `subscribeUploadProgress` 订阅广播给 `ChatPage`（发送完成/失败或登出切号自动清理）；
    - 在图片气泡（半透明遮罩 + 环形进度条 + `上传中/下载中 xx%`）、视频气泡（中央环形进度条 + `xx%`）、文件卡片（线性进度条 + 收发方文案）、语音条（`上传中 xx%` / `下载中 xx%` + 自动扩展防截断宽度）中均渲染实时上传与下载双进度。

## [0.3.2] - 2026-12-20

- **修改人**：鸿蒙端富媒体气泡同步工程师（Antigravity）
- **版本说明**：参照 iOS 端 `v0.2.2` 标准，全面升级聊天页富媒体气泡、居中时间分组条、带进度附件下载与自定义气泡渲染扩展点（ArkTS 严格类型，无 `any`）。
- **变更内容**：
  - **居中时间分组条（`EmTheme.ets`、`ChatPage.ets`）**：新增 `emFormatMessageTime`（`HH:mm` / `昨天 HH:mm` / `星期X HH:mm` / `M月d日 HH:mm`），相邻消息间隔 > 5 分钟居中展示，无气泡下重复时间戳。
  - **微信风视频三态气泡（`ChatPage.ets`、`EmKitSdk.ets`）**：圆角封面图 + 底部渐变暗角 + 右下角 `M:SS` 时长；发送方/已下载展示中央播放按钮（点击弹窗播放视频），接收方未下载展示中央下载按钮，点击触发 `emKitSdk.downloadAttachmentWithProgress` 实时展示环形进度条与百分比，下载完成后自动回写 `DataLayer` 切换为播放按钮；视频消息同步支持 `thumbnailLocalPath` 兜底。
  - **微信风文件卡片（`ChatPage.ets`）**：纯白圆角卡片，左侧 2 行文件名 + 格式化大小（`B/KB/M`）+ 下载状态/线性进度条，右侧按后缀着色的文档图标（PDF/DOC/XLS/PPT/ZIP/TXT 等），接收方未下载点击触发带进度下载。
  - **纯净圆角图片气泡（`ChatPage.ets`）**：移除多余绿/白对话气泡外框，按原图宽高比干净圆角展示，支持点击全屏大图预览。
  - **微信风语音条与声波律动动画（`ChatPage.ets`）**：弹性宽度 + 三道声波指示（点击播放触发 `setInterval` 1→2→3 逐级律动动画，播完或再点停止，页面销毁自动清理定时器）+ 秒数 `3"`。
  - **自定义气泡渲染器扩展点（`EmKit.ets`、`ChatPage.ets`）**：新增 `registerMessageBubbleRenderer` / `getMessageBubbleRenderer` 支持宿主通过 `wrapBuilder` 注入自定义 ArkUI 气泡组件；内置位置地图卡片默认支持 `ext['thumbnailUrl']` 地图渲染与 `Ops.locationView` 联动。

## [0.3.1] - 2026-12-20

- **修改人**：鸿蒙端全量交互测试工程师（Antigravity）
- **版本说明**：修复全量点击交互审查中发现的加号面板占位静默取消、拍摄流程未走 `Ops.mediaCapture`、语音按钮误导提示与消息撤回缺少二次确认弹窗问题。
- **变更内容**：
  - **`BuiltinPlugins.ets`**：
    - 为 `Ops.mediaPickImage`、`Ops.mediaPickVideo`、`Ops.filePick`、`Ops.mediaCapture`、`Ops.contactPick`、`Ops.voiceRecord` 的默认占位实现补发 `EventNames.featureCustom` 事件，避免宿主未覆盖原生选择器时点击加号面板或语音按钮静默无反馈；
    - 修复 `FlowNames.messageSendCaptureFlow` 直接跳过 `Ops.mediaCapture` 的问题，改为调用 `Ops.mediaCapture` 以便宿主通过 `override` 接入真实相机。
  - **`ChatPage.ets`**：
    - 消息长按菜单「撤回」补充二次确认弹窗（`_confirmRecallMessage`），并在撤回失败时发出 `EventNames.feedback`（`kind: 'error'`）提示；
    - 语音模式「按住 说话」改为触发标准 `FlowNames.messageSendVoiceFlow` 流程，不再给出误导性的加号面板提示。

## [0.3.0] - 2026-12-20

- **修改人**：鸿蒙端同步工程师（Antigravity）
- **版本说明**：严格对齐父仓库设计稿 `design/uikit-design.html` 与 iOS 端 `v0.2.0` 验收标准，全面升级 `@emkit/harmony` 视觉主题与核心交互（ArkTS 严格类型，无 `any`）。
- **变更内容**：
  - **翡翠绿主题体系（`EmTheme.ets`）**：统一翡翠绿主色 `#0E8A78`、浅绿柔底 `#EDF3F1`、浅灰绿背景 `#F2F5F4`、纯白卡片 `#FFFFFF`、深绿黑正文 `#16201E`、辅助灰 `#7E8C88`、分割线 `#E4E9E7`、未读红/危险红 `#E5484D`，提供彩色圆角头像哈希配色与时间格式化工具。
  - **会话列表与通讯录升级**：
    - `ConversationListPage`：新增顶部圆角搜索框、圆角彩色头像、未读红点角标、置顶浅绿底、时间格式化、底部长按操作菜单及删除会话二次确认弹窗。
    - `ContactListPage`：新增顶部搜索框、「新的朋友」（琥珀橙图标 + 红点）与「我的群聊」（翡翠绿图标）入口、长按删除好友二次确认弹窗。
    - 新增 `AddContactPage`（并在 `EmKitPageBuilder` 注册 `ADD_CONTACT_PAGE_NAME`）：对接 `Ops.contactSearchUser` 真模糊搜索与附言发送好友申请。
    - `ContactRequestListPage`：纯白卡片展示完整验证附言与直接「同意 / 拒绝」按钮。
  - **多选建群与危险操作二次确认**：
    - `GroupInfoFormPage`：升级为「群名称 + 群简介 + 勾选好友多选列表」一站式发起群聊页，兼容流程模式与直达模式。
    - `GroupDetailPage`：退出群聊、解散群聊均补充二次确认弹窗。
  - **聊天页与加号面板升级**：
    - `ChatPage`：左右圆角彩色头像、翡翠绿/白底微直角气泡、消息列表自动滚底、长按弹消息操作菜单（复制至剪贴板/撤回/删除二次确认/翻译占位触发 `feature.unavailable`）、底部语音/输入框/表情快捷面板/动态 `+` 或发送按钮。
    - `ComposerPlusPanel`：升级为 4×2 白底圆角图标卡片网格与翡翠绿指示器。
  - **构建验证**：`hvigorw assembleHar`（`emkit` HAR）及 `entry`、`emkit_runner` HAP 均 0 错误构建通过。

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
