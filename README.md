# 环信 UIKit 5.x 鸿蒙端（`@emkit/harmony`）

面向 HarmonyOS（ArkTS + ArkUI）开发者的环信 IM UI 组件库。基于环信官方 5.x 鸿蒙 SDK（`@easemob/chatsdk`）全新自研，提供开箱即用的会话列表、单聊、群聊、通讯录、好友申请与群组管理界面，并围绕 **Op 操作 / Intent 意图 / EmFlow 流程 / Plugin 插件 / `@BuilderParam` 插槽** 构建完整的可扩展体系。

- **当前版本**：`0.4.0`
- **包名**：`@emkit/harmony`（核心 HAR）及 3 个可选独立外部插件 HAR（`@emkit/harmony-reaction`、`@emkit/harmony-thread`、`@emkit/harmony-translate`）
- **底座 SDK**：`@easemob/chatsdk`（5.2.0 本地 HAR）
- **设计风格**：翡翠绿主题（主色 `#0E8A78`），严格遵循 ArkTS 静态类型规范（零 `any`）

---

## 目录

- [分层边界与架构定位](#分层边界与架构定位)
- [一期能力清单](#一期能力清单)
- [界面样式实拍展示](#界面样式实拍展示)
- [环境与依赖要求](#环境与依赖要求)
- [安装与集成方式](#安装与集成方式)
- [运行本仓库 Demo 与配套 AppServer](#运行本仓库-demo-与配套-appserver)
- [5 分钟快速上手](#5-分钟快速上手)
- [导航与页面嵌入说明](#导航与页面嵌入说明)
- [事件监听与宿主反馈](#事件监听与宿主反馈)
- [常见问题排障](#常见问题排障)
- [文档导航](#文档导航)

---

## 分层边界与架构定位

`@emkit/harmony` 严格遵循单向依赖边界：`@easemob/chatsdk` → `@emkit/harmony` → 宿主应用（App）。

| 层级 | 职责边界 |
| :--- | :--- |
| **环信 SDK（`@easemob/chatsdk`）** | 负责长连接、消息收发、会话同步、好友与群组底层能力。SDK 初始化（`ChatClient.getInstance().init(...)`）与推送/私有化配置由宿主直接完成，UIKit 不做中转。 |
| **UIKit（`@emkit/harmony`）** | 只与环信 SDK 打交道，不发起任何 AppServer 网络请求。统一维护内存数据层（`DataLayer`）、SDK 事件监听、内置插件与 ArkUI 页面；所有 SDK 调用封装为可观察、可拦截、可覆盖的命名 `Op`。 |
| **宿主应用（App）** | 负责业务账号登录、通过 `tokenProvider` 向自有 AppServer 获取/续期环信 Token、通过 `userInfoProvider` 异步补充用户资料，以及按需覆盖 `Op`（如接入业务用户模糊搜索）和响应 UIKit 发出的反馈事件。 |

---

## 一期能力清单

- **会话列表（`ConversationListPage`）**：顶部实时搜索过滤、彩色圆角头像（按 ID 稳定哈希配色）、未读红点角标、置顶浅绿底色、智能时间格式化、全局消息摘要预览、长按菜单（置顶/免打扰/删除二次确认）。
- **单聊与群聊（`ChatPage` + `ComposerPlusPanel`）**：
  - 居中时间分组条（相邻消息间隔 > 5 分钟，按 `HH:mm` / `昨天 HH:mm` / `星期X HH:mm` / `M月d日 HH:mm` 展示）；
  - **7 种常用消息类型**：文字、图片、语音、视频、文件、位置、名片；
  - **微信风富媒体气泡与上传/下载双进度**：纯净圆角图片（点击全屏预览）、视频三态气泡（封面 + 时长 + 播放/下载/环形进度条）、文件卡片（后缀着色图标 + 收发方区分文案 + 线性进度条）、语音条（弹性宽度 + 三道声波 1→2→3 逐级律动动画 + 双进度）、位置卡片（支持静态/动态地图缩略图与自定义气泡渲染器）；
  - 统一尺寸底部输入栏（语音/表情/加号三按钮 `36×36vp`）+ 自动增高多行 `TextArea` 底对齐 + 4×2 分页加号面板；
  - 消息长按菜单（复制、撤回二次确认、删除二次确认，以及后续期能力占位入口）。
- **通讯录与好友申请（`ContactListPage`、`AddContactPage`、`ContactRequestListPage`）**：
  - 内置覆盖 **3801 简体汉字**（含《百家姓》常见多音姓氏校正）的中文拼音首字母分桶表，好友列表自动按 **A–Z 与 `#`** 吸顶分组；
  - 右侧叠加鸿蒙原生 **`AlphabetIndexer`** 侧滑快速索引（支持悬浮字母气泡与列表滚动双向联动）；
  - 支持宿主未注入 `userInfoProvider` 时自动回退调用 `@easemob/chatsdk` `userInfoManager().fetchUserInfoById` 拉取昵称与头像；
  - 支持用户搜索、附言发起好友申请、申请列表同意/拒绝、长按删除好友二次确认。
- **群组管理（`GroupListPage`、`GroupInfoFormPage`、`GroupDetailPage`、`GroupMemberListPage`）**：
  - 一站式群名称/简介与多选好友建群、我的群聊列表、群详情与群成员查看、退出/解散群聊二次确认。
- **后续期预留入口**：快捷回复、音视频通话等未开放能力保留 UI 入口，点击时发出 `EventNames.featureUnavailable` 事件，由宿主统一提示。

## 二期能力与独立插件矩阵（`0.4.0` 新增）

### 1. 5 个 Kit 内置插件（默认加载，支持宿主 `replaces` 替换）

- **`builtin.quote`（引用回复）**：输入框上方引用预览条、`beforeSend` 自动序列化写入 `ext['msgQuote']`、气泡顶引用块点击滚动定位并高亮原消息。
- **`builtin.edit`（消息编辑）**：己方文本消息长按弹出编辑弹窗（`Ops.messageEdit`）与「已编辑」状态标注。
- **`builtin.pin`（消息置顶）**：长按置顶/取消置顶（`Ops.messagePin` / `unpin`）、聊天页顶部置顶横幅（`SlotIds.chatBanner`）与 `PinnedMessagesPage` 置顶消息列表页。
- **`builtin.forward`（转发与多选）**：单条转发、多选模式复选框与底部工具栏（逐条转发/合并转发/批量删除）、`COMBINE` 合并转发卡片渲染器（`[聊天记录]`）、`CombineDetailPage` 与 `ForwardTargetPage`。
- **`builtin.report`（消息举报）**：`ReportMessagePage` 举报原因分类选择与说明提交（`Ops.messageReport`）。

### 2. 3 个独立外部插件 HAR 模块（仅依赖 `@emkit/harmony`，宿主按需通过 `plugins: [...]` 显式注入）

| 模块目录 | 包名 | 插件 ID | 核心能力 |
| :--- | :--- | :--- | :--- |
| `emkit_reaction/` | `@emkit/harmony-reaction` | `plugin.reaction` | 长按菜单顶部快捷表情栏 + 气泡下方回应胶囊（计数/己方高亮/点击切换）+ 回应成员详情弹窗 |
| `emkit_thread/` | `@emkit/harmony-thread` | `plugin.thread` | 群消息气泡下方话题入口条 + 群详情「群话题」入口 + `ThreadListPage` + `ThreadChatPage` |
| `emkit_translate/` | `@emkit/harmony-translate` | `plugin.translate` | 文本消息翻译（默认走环信 SDK，支持 `translateProvider` 自定义接管与 `fallbackProvider` 降级）+ 气泡下方译文卡片（含收起按钮） |

---

## 界面样式实拍展示

以下为 `@emkit/harmony` `0.3.5` 在 HarmonyOS 真机/模拟器环境下的实际运行截图：

| 登录 / 注册页 | 添加好友页 | 通讯录（A–Z 分组与侧滑索引） |
| :---: | :---: | :---: |
| <img src="./docs/images/01_login.png" width="220" alt="登录与注册页" /> | <img src="./docs/images/02_add_contact.png" width="220" alt="添加好友页" /> | <img src="./docs/images/03_contacts.png" width="220" alt="通讯录 A-Z 分组与 AlphabetIndexer" /> |
| 翡翠绿品牌标「环」、「登录 \| 注册」分段切换、密码显隐与保持登录状态（宿主侧示例） | 接入 `Ops.contactSearchUser` 实现用户搜索与附言发起好友申请 | 「新的朋友」红点、「我的群聊」入口、3801 汉字 A–Z 吸顶分组与原生 `AlphabetIndexer` |

| 我的群聊列表 | 会话列表 | 聊天页（单聊 / 群聊） |
| :---: | :---: | :---: |
| <img src="./docs/images/04_groups.png" width="220" alt="我的群聊列表" /> | <img src="./docs/images/05_conversations.png" width="220" alt="会话列表" /> | <img src="./docs/images/06_chat.png" width="220" alt="聊天页" /> |
| 展示已加入群组列表，点击快速进入对应群聊会话 | 顶部实时搜索、置顶浅绿底、未读红点角标、消息摘要与时间格式化 | 居中时间分组条、翡翠绿/纯白气泡、统一图标底对齐多行输入栏 |

| 群聊详情页 | 加号扩展面板（4×2 网格） | 富媒体消息与位置地图卡片 |
| :---: | :---: | :---: |
| <img src="./docs/images/07_group_detail.png" width="220" alt="群聊详情页" /> | <img src="./docs/images/08_chat_plus.png" width="220" alt="聊天加号扩展面板" /> | <img src="./docs/images/09_rich_messages.png" width="220" alt="富媒体消息展示" /> |
| 群资料展示、群成员入口以及退出/解散群聊二次确认弹窗 | 4×2 白底圆角图标卡片网格，展示相册/拍摄/视频/文件/位置/名片及后续期预留入口 | 纯净圆角图片、微信风视频三态气泡、文件卡片、声波语音条与自定义位置地图卡片 |

| [二期] 高阶消息综合态 | [二期] 多选与批量转发 | [二期] 合并转发详情页 |
| :---: | :---: | :---: |
| <img src="./docs/images/10_phase2_chat.png" width="220" alt="二期高阶消息综合态" /> | <img src="./docs/images/11_phase2_multiselect.png" width="220" alt="二期多选模式" /> | <img src="./docs/images/12_phase2_combine_detail.png" width="220" alt="二期合并转发详情页" /> |
| 置顶横幅、引用回复、已编辑标注、表情回应胶囊、译文卡片与合并转发卡片 | 左侧复选框勾选态与底部逐条转发 / 合并转发 / 批量删除工具栏 | `CombineDetailPage` 完整展示合并转发聊天记录子消息 |

---

## 环境与依赖要求

| 项目 | 要求 |
| :--- | :--- |
| **IDE** | DevEco Studio（支持 `modelVersion: "6.0.0"` 与 Hvigor 构建） |
| **HarmonyOS SDK** | `compatibleSdkVersion: "5.0.2(14)"` 及以上 |
| **编译选项** | `buildOption.strictMode.useNormalizedOHMUrl: true` |
| **开发语言** | ArkTS（严格静态类型，不使用 `any`） |
| **环信 SDK** | `@easemob/chatsdk` `5.2.0`（通过本地 `.har` 文件引入） |

---

## 安装与集成方式

`@emkit/harmony` **不发布到 OHPM 公共仓库**，仅支持以下两种集成方式：

### 方式一：GitHub Release HAR 包集成（推荐用于独立宿主工程）

1. 前往本仓库 GitHub Releases 页面，下载对应版本（如 `0.3.5`）的 `emkit.har`，同时准备好环信官方 `@easemob/chatsdk` 5.2.0 的 `chatsdk-5.2.0.har`，放入宿主工程的 `libs/` 目录。
2. 在宿主模块（如 `entry/oh-package.json5`）中声明本地 HAR 依赖：

```json5
{
  "name": "entry",
  "version": "1.0.0",
  "dependencies": {
    "@easemob/chatsdk": "file:../libs/chatsdk-5.2.0.har",
    "@emkit/harmony": "file:../libs/emkit.har"
  }
}
```

3. 在 DevEco Studio 中执行 `ohpm install` 或 Sync Project 即可生效。

### 方式二：本地源码模块依赖（推荐用于联调或二次开发）

1. 将本仓库作为子模块或兄弟目录拉取到本地。
2. 在宿主模块 `entry/oh-package.json5` 中直接指向 `emkit` 源码目录与 `chatsdk` HAR：

```json5
{
  "name": "entry",
  "version": "1.0.0",
  "dependencies": {
    "@easemob/chatsdk": "file:../../easemob-uikit-harmony5.x/libs/chatsdk-5.2.0.har",
    "@emkit/harmony": "file:../../easemob-uikit-harmony5.x/emkit"
  }
}
```

> **提示**：如需自行构建发布用 HAR，可在仓库根目录执行 `hvigorw assembleHar`，产物位于 `emkit/build/default/outputs/default/emkit.har`。

---

## 运行本仓库 Demo 与配套 AppServer

本仓库的 [`demo/`](./demo) 目录内置了完整的 HarmonyOS Stage 模型示例工程（包名 `io.emkit.harmony.demo`），直接通过本地相对路径依赖仓库内的 `../emkit` 源码模块与 `../libs/chatsdk-5.2.0.har`，完整演示了登录/注册、会话列表、单聊/群聊、富媒体收发双进度、通讯录 A–Z 分组、用户模糊搜索与自定义位置地图卡片等一期能力。

### 1. 配套 AppServer（`server-demo`）说明与 3 步启动

按照「UIKit 只与环信 SDK 通信，业务接口全部放在宿主层」的分层边界，`demo/` 中的登录鉴权、Token 签发与业务用户检索依赖配套服务端仓库：**[https://github.com/Easemob-Community/server-demo](https://github.com/Easemob-Community/server-demo)**。

`server-demo` 提供的核心能力包括：
- **账号注册与登录（`POST /api/register`、`POST /api/login`）**：校验业务账号密码并调用环信 REST API 签发/续期环信用户 Token 与业务会话 Token；
- **个人资料管理（`GET/PATCH /api/me`）**：读取与修改当前登录用户的昵称与头像资料；
- **用户模糊搜索（`GET /api/users/search`）**：供 Demo 覆盖 `Ops.contactSearchUser`，实现添加好友时的真模糊搜索；
- **动态地图缩略图**：为位置消息提供静态/动态地图 PNG 预览图。

**3 步本地启动 `server-demo`（需 Node.js >= 20）：**

```bash
# 第 1 步：克隆配套服务端仓库并安装依赖
git clone https://github.com/Easemob-Community/server-demo.git
cd server-demo
npm install

# 第 2 步：复制环境变量模板并填入环信应用凭证
# （填写 EASEMOB_APP_KEY、EASEMOB_CLIENT_ID、EASEMOB_CLIENT_SECRET 与对应区域的 EASEMOB_REST_BASE）
cp .env.example .env

# 第 3 步：启动本地 AppServer（默认监听 http://127.0.0.1:3000）
npm run dev
```

### 2. 编译 `demo/` 并安装到鸿蒙模拟器

`demo/` 默认通过 `demo/entry/src/main/ets/easemobConfig.ets` 中的 `APP_KEY` 与 `SERVER_DEMO_BASE`（默认 `http://127.0.0.1:3000`）连接环信与本地 AppServer，如需对接自有应用请先按需修改 `APP_KEY`。

#### 命令行编译（Hvigor + OHPM）

```bash
# 配置 DevEco Studio 命令行工具路径（macOS 默认路径示例）
export DEVECO_SDK_HOME="/Applications/DevEco-Studio.app/Contents/sdk"
export PATH="/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin:/Applications/DevEco-Studio.app/Contents/tools/ohpm/bin:/Applications/DevEco-Studio.app/Contents/tools/node/bin:$PATH"

# 进入 demo 目录安装依赖并构建 HAP
cd demo
ohpm install --all
hvigorw assembleHap --no-daemon
```

> **说明**：命令行默认产出未签名包 `demo/entry/build/default/outputs/default/entry-default-unsigned.hap`。如需真机或模拟器安装运行，推荐使用 **DevEco Studio** 直接打开 `demo/` 目录，在 `File > Project Structure > Signing Configs` 中勾选 **Automatically generate signature** 完成自动签名后点击 **Run**，或在完成签名配置后通过命令行安装：

```bash
# 将本地 3000 端口反向转发至鸿蒙模拟器/设备，使设备内的 127.0.0.1:3000 指向宿主机 server-demo
hdc rport tcp:3000 tcp:3000

# 安装已签名的 HAP 包并启动 Demo
hdc install demo/entry/build/default/outputs/default/entry-default-signed.hap
hdc shell aa start -a EntryAbility -b io.emkit.harmony.demo
```

---

## 5 分钟快速上手

下面以一个完整的最小宿主工程为例，演示从初始化 SDK 到渲染会话列表、通讯录与聊天页面的全流程。

### 第 1 步：在 `EntryAbility` 中初始化环信 SDK 并配置键盘避让

SDK 初始化由宿主直接完成，UIKit 不做中转。同时建议为窗口启用 `KeyboardAvoidMode.RESIZE`，确保聊天页软键盘弹起时输入栏与消息列表不被遮挡。

```ts
// entry/src/main/ets/entryability/EntryAbility.ets
import { UIAbility, AbilityConstant, Want } from '@kit.AbilityKit';
import { window, KeyboardAvoidMode } from '@kit.ArkUI';
import { ChatClient, ChatOptions, AppParam } from '@easemob/chatsdk';

const APP_KEY: string = 'your-org#your-app';

export default class EntryAbility extends UIAbility {
  onCreate(_want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    const param: AppParam = { appKey: APP_KEY };
    const options = new ChatOptions(param);
    ChatClient.getInstance().init(this.context, options);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err): void => {
      if (err !== undefined && err !== null && err.code !== 0) {
        return;
      }
      try {
        windowStage.getMainWindowSync().getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
      } catch (_e) {
        // 忽略低版本或模拟器不支持异常
      }
    });
  }
}
```

### 第 2 步：在主页面接入 `emKitSdk.setup(...)`、`Navigation` 与登录

```ts
// entry/src/main/ets/pages/Index.ets
import { ChatClient } from '@easemob/chatsdk';
import {
  emKit,
  emKitSdk,
  HarmonyNavAdapter,
  EmKitPageBuilder,
  ADD_CONTACT_PAGE_NAME,
  ConversationListPage,
  ContactListPage,
  PageIds,
  EventNames,
  CatalogIntents,
  ConversationType,
  User,
  ConversationTapPayload,
  ContactTapPayload,
  ChatInfoTapPayload,
  GroupDetailMembersTapPayload,
  NewChatContactTapPayload,
  FeatureUnavailablePayload,
  ChatPageParam,
  GroupPageParam,
} from '@emkit/harmony';

@Entry
@Component
struct Index {
  private _navStack: NavPathStack = new NavPathStack();
  @State private _loggedIn: boolean = false;
  @State private _hint: string = '';

  aboutToAppear(): void {
    const self = this;
    const navAdapter = new HarmonyNavAdapter(this._navStack);

    // 1. 接入 @emkit/harmony（集中注入配置、导航适配层与业务回调）
    emKitSdk.setup(ChatClient.getInstance(), {
      tokenProvider: async (userId: string): Promise<string> => {
        // 调用自有 AppServer 接口换取当前 userId 的环信 Token
        return await fetchTokenFromAppServer(userId);
      },
      userInfoProvider: async (userIds: string[]): Promise<User[]> => {
        // 可选：按需批量返回用户昵称与头像；不传时通讯录将自动回退调用 SDK UserInfoManager
        return await fetchUsersFromAppServer(userIds);
      },
      navAdapter: navAdapter,
      onSetup: (): void => {
        // 绑定会话点击 → 打开聊天页
        emKit.intents.bind(CatalogIntents.conversationTap, (p: ConversationTapPayload): void => {
          const param: ChatPageParam = {
            conversationId: p.conversationId,
            type: p.type,
          };
          self._navStack.pushPathByName(PageIds.chat, param as Object);
        });

        // 绑定通讯录联系人 / 新建聊天联系人点击 → 打开单聊页
        emKit.intents.bind(CatalogIntents.contactTap, (p: ContactTapPayload): void => {
          const param: ChatPageParam = {
            conversationId: p.userId,
            type: ConversationType.Single,
          };
          self._navStack.pushPathByName(PageIds.chat, param as Object);
        });
        emKit.intents.bind(CatalogIntents.newChatContactTap, (p: NewChatContactTapPayload): void => {
          const param: ChatPageParam = {
            conversationId: p.userId,
            type: ConversationType.Single,
          };
          self._navStack.pushPathByName(PageIds.chat, param as Object);
        });

        // 绑定通讯录与会话列表顶部入口
        emKit.intents.bind(CatalogIntents.contactsAddTap, (): void => {
          self._navStack.pushPathByName(ADD_CONTACT_PAGE_NAME, '');
        });
        emKit.intents.bind(CatalogIntents.conversationsNewChatTap, (): void => {
          self._navStack.pushPathByName(PageIds.newChat, '');
        });
        emKit.intents.bind(CatalogIntents.conversationsCreateGroupTap, (): void => {
          self._navStack.pushPathByName(PageIds.groupInfoForm, '');
        });
        emKit.intents.bind(CatalogIntents.newChatCreateGroupTap, (): void => {
          self._navStack.pushPathByName(PageIds.groupInfoForm, '');
        });
        emKit.intents.bind(CatalogIntents.contactListRequestsTap, (): void => {
          self._navStack.pushPathByName(PageIds.contactRequestList, '');
        });
        emKit.intents.bind(CatalogIntents.contactListGroupsTap, (): void => {
          self._navStack.pushPathByName(PageIds.groupList, '');
        });

        // 绑定聊天页右上角详情与群成员入口
        emKit.intents.bind(CatalogIntents.chatInfoTap, (p: ChatInfoTapPayload): void => {
          if (p.type === ConversationType.Group) {
            const gp: GroupPageParam = { groupId: p.conversationId };
            self._navStack.pushPathByName(PageIds.groupDetail, gp as Object);
          }
        });
        emKit.intents.bind(CatalogIntents.groupDetailMembersTap, (p: GroupDetailMembersTapPayload): void => {
          const gp: GroupPageParam = { groupId: p.groupId };
          self._navStack.pushPathByName(PageIds.groupMemberList, gp as Object);
        });
      },
    });

    // 2. 监听后续期功能入口点击
    emKit.onEvent(EventNames.featureUnavailable, (payload: Object): void => {
      const p = payload as FeatureUnavailablePayload;
      self._hint = '功能暂未开放：' + p.feature;
    });
  }

  private async _doLogin(userId: string): Promise<void> {
    // 3. 登录（内部自动调用 tokenProvider 获取 Token 并同步会话与联系人）
    await emKitSdk.login(userId);
    this._loggedIn = true;
  }

  build() {
    if (!this._loggedIn) {
      Column({ space: 16 }) {
        Button('登录示例账号')
          .onClick(() => {
            this._doLogin('alice');
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    } else {
      // 4. 使用 Navigation + NavPathStack 托管全部内置页面，一行注册 EmKitPageBuilder
      Navigation(this._navStack) {
        Tabs({ barPosition: BarPosition.End }) {
          TabContent() {
            ConversationListPage()
          }
          .tabBar('消息')

          TabContent() {
            ContactListPage()
          }
          .tabBar('通讯录')
        }
        .width('100%')
        .height('100%')
      }
      .navDestination(EmKitPageBuilder)
      .mode(NavigationMode.Stack)
      .hideTitleBar(true)
    }
  }
}

// 占位示例函数：请替换为真实 AppServer 请求
async function fetchTokenFromAppServer(_userId: string): Promise<string> {
  return 'your-easemob-token';
}

async function fetchUsersFromAppServer(_userIds: string[]): Promise<User[]> {
  return [];
}
```

> **注意**：若宿主已绕过 `emKitSdk.login(...)` 直接调用 `ChatClient.getInstance().loginWithToken(...)`，只要在登录前完成了 `emKitSdk.setup(...)`，UIKit 仍会通过 SDK 的连接与数据同步监听自动开始拉取会话并正常工作。切换账号或登出时请调用 `await emKitSdk.logout()`，UIKit 会自动清空数据层缓存，但保留宿主注册的事件监听。

---

## 导航与页面嵌入说明

`@emkit/harmony` 采用 HarmonyOS 官方推荐的 **`Navigation` + `NavPathStack` + `NavDestination`** 架构：

1. **一行注册全部内置子页**：宿主在根容器 `Navigation(this._navStack)` 上配置 `.navDestination(EmKitPageBuilder)`，即可自动路由 `PageIds.chat`、`PageIds.contactRequestList`、`ADD_CONTACT_PAGE_NAME`、`PageIds.userProfile`、`PageIds.requestCompose`、`PageIds.groupList`、`PageIds.groupDetail`、`PageIds.groupMemberList`、`PageIds.groupInfoForm`、`PageIds.newChat` 等全部内置页面。
2. **宿主页面与内置页面共存**：如果宿主有自己的 `NavDestination` 页面，可编写包装 `@Builder` 先分发宿主页面，再兜底调用 `EmKitPageBuilder(name, param)`。
3. **首页 Tab 直接嵌入**：`ConversationListPage` 与 `ContactListPage` 是标准 `@Component`，可直接嵌入宿主的 `Tabs` / `TabContent` 或任意布局容器中。
4. **流程导航与系统返回检测（`HarmonyNavAdapter` + `onBackPressed`）**：
   - 将 `new HarmonyNavAdapter(this._navStack)` 传入 `emKitSdk.setup(..., { navAdapter })` 后，多步骤流程（`EmFlow`）会自动通过 `NavPathStack.pushPathByName` 推入步骤页，并携带 `NavPageParam`（含 `sessionId` 与 `handle: NavHandle`）。
   - 系统返回键、侧滑手势与导航栏返回统一在 `NavDestination.onBackPressed()` 单一入口转换为 `handle.report({ kind: 'back', value: '' })`，步骤正常完成则调用 `handle.report({ kind: 'ok', value: '' })`，不叠加重复检测。
   - 若用户返回上一步后再次进入同一步骤，`HarmonyNavAdapter` 会自动检测栈顶页面复用已有 `NavHandle`，避免重复压栈；流程结束后调用 `popToRoot()` 安全退回发起页。

---

## 事件监听与宿主反馈

UIKit 不直接弹出系统 Toast，而是将所有需要告知用户的状态、反馈与扩展点事件通过 `emKit.onEvent(...)` 和 `emKitSdk` 订阅接口抛给宿主统一处理（登出时不会清空宿主注册的监听）：

### 1. 通用事件总线（`emKit.onEvent`）

| 事件常量（`EventNames`） | Payload 类型 | 说明 |
| :--- | :--- | :--- |
| `EventNames.featureUnavailable` | `FeatureUnavailablePayload` | 点击后续期预留入口（如翻译、音视频通话）时触发，宿主可提示「功能暂未开放 / 下期见」 |
| `EventNames.featureCustom` | `FeatureCustomPayload` | 点击未覆盖原生实现的占位入口（如相册、相机、文件、名片、录音）时触发 |
| `EventNames.feedback` | `FeedbackPayload` | 通用操作反馈，如 `kind === 'copied'`（复制成功）、`kind === 'error'`（撤回失败等） |
| `EventNames.flowCompleted` | `FlowCompletedPayload` | 多步骤流程正常完成（含 `flow`、`sessionId`） |
| `EventNames.flowCancelled` | `FlowCancelledPayload` | 多步骤流程被用户取消或第一步返回 |
| `EventNames.flowFailed` | `FlowFailedPayload` | 多步骤流程异常失败（含 `errorCode`、`errorMessage`） |
| `EventNames.opStarted` / `EventNames.opFinished` | `OpStartedPayload` / `OpFinishedPayload` | 任意命名 `Op` 开始执行与结束（含可选 `errorCode`） |
| `EventNames.connectionChanged` | `ConnectionChangedPayload` | 环信长连接状态变更（也可通过 `emKitSdk.onConnectionChanged` 订阅） |

```ts
import {
  emKit,
  EventNames,
  FeatureUnavailablePayload,
  FlowCompletedPayload,
  FlowFailedPayload,
  FeedbackPayload,
} from '@emkit/harmony';

// 监听后续期功能点击
const unsubUnavailable = emKit.onEvent(EventNames.featureUnavailable, (payload: Object): void => {
  const p = payload as FeatureUnavailablePayload;
  // 在宿主 UI 中展示提示
});

// 监听流程结束与失败
emKit.onEvent(EventNames.flowCompleted, (payload: Object): void => {
  const p = payload as FlowCompletedPayload;
  console.info('流程完成:', p.flow, p.sessionId);
});

emKit.onEvent(EventNames.flowFailed, (payload: Object): void => {
  const p = payload as FlowFailedPayload;
  console.error('流程失败:', p.flow, p.errorMessage);
});

// 监听通用反馈（如复制成功、撤回失败）
emKit.onEvent(EventNames.feedback, (payload: Object): void => {
  const p = payload as FeedbackPayload;
  if (p.kind === 'copied') {
    // 提示「已复制到剪贴板」
  }
});
```

### 2. 附件上传与下载实时进度

`ChatPage` 已内置图片、视频、文件、语音全附件的上传与下载双进度渲染。如果宿主希望在自定义气泡或外部状态栏同步进度，可直接订阅 `emKitSdk` 提供的进度接口：

```ts
import { emKitSdk } from '@emkit/harmony';

// 1. 订阅所有发送中附件的实时上传进度快照（key 为 messageId/localId，value 为 0–100）
const unsubUpload = emKitSdk.subscribeUploadProgress((progressMap: Record<string, number>): void => {
  const keys = Object.keys(progressMap);
  for (let i = 0; i < keys.length; i++) {
    const msgKey = keys[i];
    const percent = progressMap[msgKey];
    console.info('上传进度:', msgKey, percent + '%');
  }
});

// 2. 主动触发附件下载并接收 0–100 实时进度（下载完成后自动回写 DataLayer）
const localPath: string = await emKitSdk.downloadAttachmentWithProgress(
  'server_msg_id_123',
  (progress: number): void => {
    console.info('下载进度:', progress + '%');
  }
);
```

---

## 常见问题排障

| 现象 | 排查要点与解决方案 |
| :--- | :--- |
| **点击会话或联系人没有跳转页面** | 确认在 `emKitSdk.setup(..., { onSetup })` 中已绑定 `CatalogIntents.conversationTap`、`CatalogIntents.contactTap` 等意图，且 `Navigation(this._navStack)` 已配置 `.navDestination(EmKitPageBuilder)`。 |
| **运行多步骤流程报错 `nav adapter not set`** | 确认已在 `emKitSdk.setup` 的 `KitConfig` 中传入 `navAdapter: new HarmonyNavAdapter(this._navStack)`。 |
| **编译报 `useNormalizedOHMUrl` 或 HAR 模块解析失败** | 检查宿主工程 `build-profile.json5` 中 `buildOption.strictMode.useNormalizedOHMUrl` 是否为 `true`，以及 `oh-package.json5` 中 `@easemob/chatsdk` 与 `@emkit/harmony` 的路径是否有效。 |
| **通讯录只显示 userId 不显示中文昵称** | 默认情况下，若宿主未传入 `userInfoProvider`，`Ops.contactLoadList` 会自动调用环信 SDK `userInfoManager().fetchUserInfoById` 拉取昵称。请确认目标用户已在环信服务端设置过用户属性昵称，或由宿主通过 `userInfoProvider` / `emKitSdk.dataLayer.upsertUsers(...)` 注入昵称。 |
| **聊天页弹起软键盘时输入栏被遮挡** | 确认在 `EntryAbility.onWindowStageCreate` 中调用了 `windowStage.getMainWindowSync().getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)`。 |
| **点击加号面板「相册/拍摄/文件/名片」或语音按钮提示需接入插件** | 一期内置插件默认保留所有入口，未覆盖原生媒体/文件选择器时会发出 `EventNames.featureCustom`。请通过 `emKit.override(Ops.mediaPickImage, ...)` 等覆盖对应 `Op` 或安装自定义插件接入鸿蒙系统选择器（详见自定义指南）。 |

---

## 文档导航

- **[深度自定义与扩展开发指南](./docs/customization.md)**：五档 UI 定制（主题色板、动作菜单、`@BuilderParam` 插槽、自定义气泡与整页替换）、消息收发管道中间件（含完整位置地图卡片双方向渲染案例）、`Op` 四档介入、流程编排与 `EmKitPlugin` 插件开发。
- **[变更日志（CHANGELOG）](./CHANGELOG.md)**：查看各版本功能演进、API 变更与修复记录。
