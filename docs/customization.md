# `@emkit/harmony` 深度自定义与扩展开发指南

本文档系统介绍环信 UIKit 5.x 鸿蒙端（`@emkit/harmony` `0.4.3`）的全部扩展机制。所有代码示例均严格遵循 ArkTS 静态类型规范（不使用 `any`），可直接参考落地。

> **v0.4.0 扩展点升级说明**：
> - 所有 `SlotIds`（`chat.banner` / `composer.top` / `composer.bottom` / `message.bubbleTop` / `message.bubbleBottom` / `message.status` / `conversation.itemTrailing`）均已支持通过 `registerChatSlot` / `registerMessageSlot` / `registerConversationSlot` 注册**多个有序 `@Builder` 渲染器叠加渲染**，同一插槽上多个插件（如表情回应 + 群话题 + 译文卡片）按 `order` 升序共同展示、互不覆盖。
> - 外部插件 HAR 可通过 `api.registerPageBuilder(pageId, wrapBuilder(...))` 动态向 `EmKitPageBuilder` 注册 `NavDestination` 页面，无需让 `emkit` 反向依赖插件。
> - 可通过 `registerMessageActionProvider` / `registerGroupDetailActionProvider` / `registerQuickReactionBar` 注入上下文相关的动态长按动作、群详情入口与快捷表情栏。

---

## 目录

- [自定义能力速查表](#自定义能力速查表)
- [第 1–2 档：主题 Token 与内置交互配置](#第-12-档主题-token-与内置交互配置)
- [第 3–4 档：菜单动作定制与自定义呈现器](#第-34-档菜单动作定制与自定义呈现器)
- [第 5 档：ArkUI `@BuilderParam` 局部渲染插槽与整页替换](#第-5-档arkui-builderparam-局部渲染插槽与整页替换)
- [消息管道中间件与全局渲染器（完整位置地图卡片案例）](#消息管道中间件与全局渲染器完整位置地图卡片案例)
- [Op 四档介入、意图改绑、流程编排与数据层写入](#op-四档介入意图改绑流程编排与数据层写入)
- [插件开发与冲突治理（`EmKitPlugin`）](#插件开发与冲突治理emkitplugin)

---

## 自定义能力速查表

`@emkit/harmony` 将界面定制划分为由浅入深的 **五档 UI 定制**，并将业务逻辑定制划分为 **四档行为介入**：

### 五档 UI 定制

| 档位 | 定制维度 | 核心 API | 典型场景 |
| :---: | :--- | :--- | :--- |
| **第 1 档** | 主题色板、圆角与视觉工具 | `EmColors`、`EmRadius`、`applyEmTheme`、`resetEmTheme`、`EmAvatar`、`emAvatarColor`、`emAvatarInitial`、`emFormatTime`、`emFormatMessageTime` | 一键覆写品牌主色与气泡/头像圆角、复用真实头像回退组件，保证宿主与 UIKit 视觉统一 |
| **第 2 档** | 集中配置与内置开关 | `emKitSdk.setup(client, config)`（`KitConfig`） | 开关内置插件（`enableBuiltinPlugins`）、注入 `userInfoProvider` / `plugins` / `navAdapter` |
| **第 3 档** | 菜单与面板动作定制 | `emKit.registerAction`、`emKit.modifyActionList`、`emKit.getActions` | 在加号面板、消息长按菜单、会话长按菜单中增删改排序动作项 |
| **第 4 档** | 自定义动作呈现器 | `emKit.getActions(ActionListIds.*)` + 宿主自绘 ArkUI 容器 + `action.perform()` | 将加号面板、长按菜单替换为宿主自定义样式弹窗，业务逻辑仍由 UIKit 执行 |
| **第 5 档** | 局部插槽与整页替换 | `@BuilderParam` 插槽、`registerMessageBubbleRenderer`、`EmKitPageBuilder` / `intents.bind` | 在聊天页顶部插横幅、定制单类消息气泡，或用宿主页面替换整页 |

### 四档行为介入（`Op`）

| 档位 | 介入方式 | 核心 API | 典型场景 |
| :---: | :--- | :--- | :--- |
| **默认** | 不做任何配置 | — | 直接使用 UIKit 内置的 `@easemob/chatsdk` 实现 |
| **观察** | 事后监听输入与输出 | `emKit.on(op, (input, output) => ...)` | 埋点统计、日志审计、触发业务旁路逻辑 |
| **拦截** | 洋葱式前后拦截 | `emKit.intercept(op, async (input, next) => ...)` | 建群前校验权限、发消息前改写参数、操作后同步业务服务器 |
| **覆盖** | 完全替换底层实现 | `emKit.override(op, async (input) => ...)` | 用自有 AppServer 实现 `Ops.contactSearchUser` 模糊搜索、接入系统相册/地图选择器 |

---

## 第 1–2 档：主题 Token 与内置交互配置

### 1. 统一主题色板（`EmColors`）

`@emkit/harmony` 导出与设计稿一致的翡翠绿视觉体系常量，宿主可在登录页、个人中心页或自定义插槽中直接复用，保证整体视觉统一：

| Token | 色值 | 用途说明 |
| :--- | :--- | :--- |
| `EmColors.brand` | `#0E8A78` | 品牌翡翠绿主色（主按钮、发送方气泡、选中态、`AlphabetIndexer` 选中背景） |
| `EmColors.brandSoft` | `#EDF3F1` | 品牌浅绿柔底（置顶会话底色、弱高亮标签） |
| `EmColors.brandTint` | `#D9ECE8` | 品牌浅翡翠绿标签底色 |
| `EmColors.bg` | `#F2F5F4` | 全局浅灰绿页面背景 |
| `EmColors.surface` | `#FFFFFF` | 纯白卡片、顶栏、底栏与接收方气泡背景 |
| `EmColors.ink` | `#16201E` | 深绿黑主正文色 |
| `EmColors.muted` | `#7E8C88` | 次级辅助文字灰绿 |
| `EmColors.line` | `#E4E9E7` | 分割线与细边框色 |
| `EmColors.danger` | `#E5484D` | 未读红点角标与危险操作红（退出/解散/删除） |
| `EmColors.dangerSoft` | `#FDECEC` | 危险按钮浅红边框/底色 |
| `EmColors.amber` / `indigo` / `rose` | `#C97A16` / `#4A5BB5` / `#C2486A` | 入口图标与彩色头像辅助色 |

此外，还可直接使用以下工具函数与第 1 档运行时主题覆写 API：
- `applyEmTheme(tokens: EmThemeTokens): void`：在应用启动或 `setup` 阶段一键覆写品牌主色（`brand` / `brandSoft` / `brandTint`）与圆角 Token（`bubbleRadius` / `avatarRadius` / `cardRadius` / `buttonRadius`）；
- `resetEmTheme(): void`：恢复默认翡翠绿 `#0E8A78` 视觉体系；
- `EmAvatar`：统一圆角头像组件，优先加载真实 `avatarUrl` 图片，加载中或加载失败时平滑回退彩色首字占位；
- `emAvatarColor(seed: string): string`：按用户 ID / 群 ID 计算跨页一致的头像底色；
- `emAvatarInitial(name: string): string`：提取昵称首字符（英文自动转大写）；
- `emFormatTime(timestamp: number): string`：会话列表时间格式化（`HH:mm` / `昨天` / `MM/dd`）；
- `emFormatMessageTime(timestamp: number): string`：聊天页居中时间分组条格式化（`HH:mm` / `昨天 HH:mm` / `星期X HH:mm` / `M月d日 HH:mm`）。

```ts
import { applyEmTheme } from '@emkit/harmony';

// 第 1 档主题 Token 覆写：切换为品牌深海蓝 #2563EB 与 14vp 圆角
applyEmTheme({
  brand: '#2563EB',
  brandSoft: '#EFF6FF',
  brandTint: '#DBEAFE',
  bubbleRadius: 14,
  avatarRadius: 14,
});
```

| 默认翡翠绿主题（`#0E8A78`） | 第 1 档主题 Token 覆写（深海蓝 `#2563EB` + 14vp 圆角） |
| :---: | :---: |
| <img src="./images/06_chat.png" width="260" alt="默认翡翠绿主题聊天页" /> | <img src="./images/custom/custom_01_theme_brand.png" width="260" alt="深海蓝品牌主题与 14 圆角聊天页" /> |

### 2. 集中式配置注入（`KitConfig`）

所有核心配置在 `emKitSdk.setup(client, config)` 时一次性注入，不散落在全局静态变量中。加载顺序严格固定为：**内置插件 → `config.plugins`（按数组顺序）→ `config.onSetup(kit)`（宿主最终配置，优先级最高）**。

```ts
import { ChatClient } from '@easemob/chatsdk';
import { emKitSdk, EmKit, HarmonyNavAdapter, User } from '@emkit/harmony';

emKitSdk.setup(ChatClient.getInstance(), {
  tokenProvider: async (userId: string): Promise<string> => {
    return await fetchToken(userId);
  },
  userInfoProvider: async (userIds: string[]): Promise<User[]> => {
    return await fetchUsers(userIds);
  },
  navAdapter: new HarmonyNavAdapter(navStack),
  enableBuiltinPlugins: true,
  plugins: [/* 宿主自定义插件列表 */],
  onSetup: (kit: EmKit): void => {
    // 宿主最终覆写：总是在所有插件之后生效
  },
});
```

---

## 第 3–4 档：菜单动作定制与自定义呈现器

`@emkit/harmony` 将交互拆分为 **动作（`EmAction`）** 与 **呈现器** 两部分，动作列表 ID 统一定义在 `ActionListIds`：
- `ActionListIds.composerPlus`（聊天加号扩展面板）
- `ActionListIds.messageLongPress`（消息长按菜单）
- `ActionListIds.conversationLongPress`（会话长按菜单）
- `ActionListIds.conversationSwipe`（会话侧滑菜单）
- `ActionListIds.chatHeaderActions` / `userProfileActions` / `groupDetailActions` / `groupMemberActions`

### 1. 第 3 档：使用 `modifyActionList` 调整动作列表

宿主可以在 `onSetup` 中对任意动作列表进行过滤、隐藏、重排或追加自定义动作：

```ts
import {
  emKit,
  EmAction,
  ActionListIds,
  ActionStyle,
  ActionPlacement,
  ComposerPlusActions,
} from '@emkit/harmony';

// 在加号面板中隐藏「名片」，并追加一个业务动作「发送订单」
emKit.modifyActionList(ActionListIds.composerPlus, (defaults: EmAction[]): EmAction[] => {
  const next: EmAction[] = [];
  for (let i = 0; i < defaults.length; i++) {
    const item = defaults[i];
    if (item.id === ComposerPlusActions.card) {
      continue;
    }
    next.push(item);
  }
  const orderAction: EmAction = {
    id: 'biz.sendOrder',
    label: '订单',
    icon: 'file',
    style: ActionStyle.Primary,
    placement: ActionPlacement.Menu,
    visible: true,
    perform: (): void => {
      // 触发宿主业务选单逻辑
    },
  };
  next.push(orderAction);
  return next;
});
```

| 默认加号扩展面板 | 第 3 档定制加号面板（隐藏音视频 + 追加业务入口） |
| :---: | :---: |
| <img src="./images/08_chat_plus.png" width="260" alt="默认加号面板" /> | <img src="./images/custom/custom_02_plus_actions.png" width="260" alt="定制加号面板" /> |

### 2. 第 4 档：自绘动作呈现器（保留 UIKit 业务逻辑）

如果宿主希望使用自定义视觉样式（如底部网格弹窗、气泡浮层）替代默认呈现方式，只需调用 `emKit.getActions(listId)` 获取已过滤 `visible === false` 且经过全部修改器加工的动作列表，自绘 ArkUI 界面并在点击时调用 `action.perform()`：

```ts
import { emKit, EmAction, ActionListIds, ActionStyle, EmColors } from '@emkit/harmony';

@Component
struct CustomActionSheet {
  @Prop listId: string = ActionListIds.conversationLongPress;
  onClose: () => void = (): void => {};

  build() {
    Column({ space: 8 }) {
      ForEach(emKit.getActions(this.listId), (action: EmAction) => {
        Button(action.label)
          .width('100%')
          .height(44)
          .fontColor(action.style === ActionStyle.Destructive ? EmColors.danger : EmColors.ink)
          .backgroundColor(EmColors.surface)
          .onClick(() => {
            action.perform();
            this.onClose();
          })
      }, (action: EmAction): string => action.id)
    }
    .padding(16)
    .backgroundColor(EmColors.bg)
  }
}
```

---

## 第 5 档：ArkUI `@BuilderParam` 局部渲染插槽与整页替换

### 1. 内置页面 `@BuilderParam` 插槽清单

| 页面组件 | `@BuilderParam` 属性名 | 对应 `SlotIds` | 参数签名 | 说明 |
| :--- | :--- | :--- | :--- | :--- |
| `ConversationListPage` | `itemTrailingSlot` | `SlotIds.conversationItemTrailing` | `(conv: Conversation) => void` | 会话列表项右侧扩展区（如业务标签、VIP 徽章） |
| `ChatPage` | `bannerSlot` | `SlotIds.chatBanner` | `() => void` | 聊天页顶部横幅区（如群公告条、客服提示条） |
| `ChatPage` | `composerTopSlot` | `SlotIds.composerTop` | `() => void` | 输入栏上方区域（如快捷回复胶囊、引用预览条） |
| `ChatPage` | `composerBottomSlot` | `SlotIds.composerBottom` | `() => void` | 输入栏下方扩展区 |
| `ChatPage` | `bubbleTopSlot` | `SlotIds.messageBubbleTop` | `(msg: Message) => void` | 单条消息气泡上方插槽 |
| `ChatPage` | `bubbleBottomSlot` | `SlotIds.messageBubbleBottom` | `(msg: Message) => void` | 单条消息气泡下方插槽（如翻译结果、表情回应栏） |
| `ChatPage` | `messageStatusSlot` | `SlotIds.messageStatus` | `(msg: Message) => void` | 消息状态区插槽（如自定义已读回执标识） |

### 2. 使用 `@BuilderParam` 注入局部插槽示例

```ts
import { ConversationListPage, ChatPage, Conversation, Message, EmColors } from '@emkit/harmony';

@Component
struct HostConversationTab {
  @Builder
  private _buildVipTag(conv: Conversation) {
    if (conv.isPinned) {
      Text('置顶')
        .fontSize(10)
        .fontColor(EmColors.brand)
        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
        .backgroundColor(EmColors.brandSoft)
        .borderRadius(6)
    }
  }

  build() {
    ConversationListPage({
      itemTrailingSlot: (conv: Conversation): void => {
        this._buildVipTag(conv);
      },
    })
  }
}

@Component
struct HostCustomChatPage {
  @Builder
  private _buildSafetyBanner() {
    Text('安全提示：请勿轻信陌生人转账要求')
      .fontSize(12)
      .fontColor(EmColors.amber)
      .width('100%')
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .backgroundColor('#FFF8EC')
  }

  @Builder
  private _buildBubbleFooter(msg: Message) {
    if (msg.ext['translatedText'] !== undefined && msg.ext['translatedText'].length > 0) {
      Text(msg.ext['translatedText'])
        .fontSize(12)
        .fontColor(EmColors.muted)
        .margin({ top: 4 })
    }
  }

  build() {
    ChatPage({
      bannerSlot: (): void => {
        this._buildSafetyBanner();
      },
      bubbleBottomSlot: (msg: Message): void => {
        this._buildBubbleFooter(msg);
      },
    })
  }
}
```

| 默认聊天页 | 第 5 档局部插槽（顶部业务横幅 + 气泡下方业务标签） |
| :---: | :---: |
| <img src="./images/06_chat.png" width="260" alt="默认聊天页" /> | <img src="./images/custom/custom_03_slots.png" width="260" alt="聊天页局部插槽实拍" /> |

### 3. 整页替换（包装 `EmKitPageBuilder`）

如需将某个内置页面（例如聊天页或群详情页）替换为宿主自建页面或带插槽的包装页，只需编写一个宿主 `@Builder` 传给 `Navigation.navDestination(...)`，对其余页面兜底转交 `EmKitPageBuilder`：

```ts
import { EmKitPageBuilder, PageIds } from '@emkit/harmony';

@Builder
function HostPageBuilder(name: string, param: Object) {
  if (name === PageIds.chat) {
    HostCustomChatPage()
  } else {
    EmKitPageBuilder(name, param)
  }
}
```

---

## 消息管道中间件与全局渲染器（完整位置地图卡片案例）

`@emkit/harmony` 提供四项与消息相关的全局扩展点：
1. `emKit.addBeforeSend(middleware)`：发消息前中间件，可修改消息内容/扩展字段 `ext`，返回 `null` 则取消发送；
2. `emKit.addAfterReceive(middleware)`：收消息后中间件，可补齐字段或过滤消息（返回 `null` 丢弃）；
3. `emKit.registerMessageRenderer(messageType, renderer)`：注册全局消息摘要文本渲染器（在会话列表预览等位置统一生效）；
4. `emKit.registerMessageBubbleRenderer(messageType, wrapBuilder(BuilderFn))`：注册全局自定义 ArkUI 消息气泡渲染器（通过鸿蒙标准 `wrapBuilder` 注入）。

### 端到端完整案例：位置静态/动态地图卡片（收发双方向渲染）

以下示例完整展示如何结合 `addBeforeSend`、`addAfterReceive`、`registerMessageRenderer`、`registerMessageBubbleRenderer` 与 `override(Ops.locationView)`，实现**发送方与接收方统一展示真实地图缩略图卡片，且点击后查看位置详情**：

```ts
import {
  emKit,
  EmColors,
  Ops,
  Message,
  MessageType,
  MessageTypeIds,
  Location,
  LocationViewInput,
} from '@emkit/harmony';

const MAP_SERVICE_BASE: string = 'https://your-map-server.example.com';

/** 1. 根据经纬度与地名构造地图缩略图 URL */
function buildMapThumbUrl(loc: Location): string {
  const name = (loc.name !== undefined && loc.name.length > 0) ? loc.name : '位置';
  return MAP_SERVICE_BASE
    + '/api/static-map?lat=' + String(loc.latitude)
    + '&lng=' + String(loc.longitude)
    + '&name=' + encodeURIComponent(name);
}

/** 2. 定义顶层 @Builder 位置地图卡片气泡（严格 ArkTS 类型，供 wrapBuilder 包装） */
@Builder
function LocationMapBubbleBuilder(msg: Message) {
  Column({ space: 0 }) {
    // 顶部地点名称与详细地址
    Column({ space: 2 }) {
      Text(
        msg.location !== undefined && msg.location.name !== undefined && msg.location.name.length > 0
          ? msg.location.name
          : '位置信息'
      )
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(EmColors.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      Text(
        msg.location !== undefined && msg.location.address !== undefined && msg.location.address.length > 0
          ? msg.location.address
          : (msg.location !== undefined
            ? (msg.location.latitude.toFixed(4) + ', ' + msg.location.longitude.toFixed(4))
            : '')
      )
        .fontSize(11.5)
        .fontColor(EmColors.muted)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 8 })
    .alignItems(HorizontalAlign.Start)

    // 下方地图缩略图区：优先读取 ext['thumbnailUrl']，缺失时按经纬度兜底生成
    Stack({ alignContent: Alignment.Center }) {
      if (
        (msg.ext['thumbnailUrl'] !== undefined && msg.ext['thumbnailUrl'].length > 0) ||
        msg.location !== undefined
      ) {
        Image(
          (msg.ext['thumbnailUrl'] !== undefined && msg.ext['thumbnailUrl'].length > 0)
            ? msg.ext['thumbnailUrl']
            : buildMapThumbUrl(msg.location!)
        )
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
      } else {
        Text('地图加载中')
          .fontSize(12)
          .fontColor(EmColors.muted)
      }
    }
    .width('100%')
    .height(110)
    .backgroundColor(EmColors.brandSoft)
  }
  .width(230)
  .backgroundColor(EmColors.surface)
  .borderRadius(12)
  .border({ width: 0.8, color: EmColors.line })
  .clip(true)
}

/** 3. 在 emKitSdk.setup(..., { onSetup }) 中注册中间件、全局渲染器与点击查看操作 */
export function setupLocationMapCard(): void {
  // 发送方向：自动将地图缩略图 URL 写入消息 ext['thumbnailUrl']，随消息发送给对端
  emKit.addBeforeSend(async (msg: Message): Promise<Message | null> => {
    if (msg.type === MessageType.Location && msg.location !== undefined) {
      if (msg.ext['thumbnailUrl'] === undefined || msg.ext['thumbnailUrl'].length === 0) {
        msg.ext['thumbnailUrl'] = buildMapThumbUrl(msg.location);
      }
    }
    return msg;
  });

  // 接收方向：如果对端未携带 thumbnailUrl（如旧版本客户端发出），本地兜底补齐
  emKit.addAfterReceive(async (msg: Message): Promise<Message | null> => {
    if (msg.type === MessageType.Location && msg.location !== undefined) {
      if (msg.ext['thumbnailUrl'] === undefined || msg.ext['thumbnailUrl'].length === 0) {
        msg.ext['thumbnailUrl'] = buildMapThumbUrl(msg.location);
      }
    }
    return msg;
  });

  // 会话列表摘要预览渲染器
  emKit.registerMessageRenderer(MessageTypeIds.location, (msg: Message): string => {
    const name = msg.location !== undefined && msg.location.name !== undefined ? msg.location.name : '';
    return name.length > 0 ? ('[位置] ' + name) : '[位置]';
  });

  // 聊天页自定义气泡渲染器（收发双方统一生效）
  emKit.registerMessageBubbleRenderer(
    MessageTypeIds.location,
    wrapBuilder(LocationMapBubbleBuilder)
  );

  // 点击位置气泡时的查看行为（可接入高德/华为地图大屏页）
  emKit.override(Ops.locationView, async (input: LocationViewInput): Promise<void> => {
    const loc = input.location;
    const title = (loc.name !== undefined && loc.name.length > 0) ? loc.name : '位置详情';
    const addr = (loc.address !== undefined && loc.address.length > 0) ? loc.address : '';
    AlertDialog.show({
      title: title,
      message: addr + '\n(' + String(loc.latitude) + ', ' + String(loc.longitude) + ')',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      confirm: {
        value: '知道了',
        fontColor: EmColors.brand,
        action: (): void => {},
      },
    });
  });
}
```

| 默认聊天页 | 消息管道 + 全局自定义渲染器（收发双方向位置地图卡片） |
| :---: | :---: |
| <img src="./images/06_chat.png" width="260" alt="默认聊天页" /> | <img src="./images/custom/custom_04_custom_renderer.png" width="260" alt="自定义位置地图卡片实拍" /> |

---

## Op 四档介入、意图改绑、流程编排与数据层写入

### 1. Op 观察、洋葱拦截与覆盖

```ts
import {
  emKit,
  emKitSdk,
  Ops,
  User,
  GroupCreateInput,
  GroupCreateOutput,
  ContactSearchUserInput,
  ContactSearchUserOutput,
} from '@emkit/harmony';

// ① 观察（on）：建群成功后上报业务埋点
emKit.on(Ops.groupCreate, (input: GroupCreateInput, output: GroupCreateOutput): void => {
  console.info('已创建群聊:', input.name, output.group.groupId);
});

// ② 洋葱拦截（intercept）：建群前校验名称，建群后同步业务侧
emKit.intercept(
  Ops.groupCreate,
  async (
    input: GroupCreateInput,
    next: (inp: GroupCreateInput) => Promise<GroupCreateOutput>
  ): Promise<GroupCreateOutput> => {
    const trimmed = input.name.trim();
    if (trimmed.length === 0) {
      throw new Error('群名称不能为空');
    }
    const output = await next({
      name: trimmed,
      description: input.description,
      memberIds: input.memberIds,
    });
    // 可在此处异步通知自有业务服务器
    return output;
  }
);

// ③ 覆盖（override）：将联系人搜索切换为自有 AppServer 模糊搜索，并顺便写回数据层
emKit.override(
  Ops.contactSearchUser,
  async (input: ContactSearchUserInput): Promise<ContactSearchUserOutput> => {
    const kw = input.keyword.trim();
    if (kw.length === 0) {
      return { items: [] };
    }
    const users: User[] = await searchUsersFromAppServer(kw);
    // 主动将最新昵称/头像写入 UIKit 数据层，驱动会话与通讯录立即刷新
    emKitSdk.dataLayer.upsertUsers(users);
    return { items: users };
  }
);

async function searchUsersFromAppServer(_kw: string): Promise<User[]> {
  return [];
}
```

### 2. 意图改绑（`emKit.intents.bind`）

页面交互只发出命名意图（`CatalogIntents.*`），不写死跳转。宿主可随时改绑任意意图，接入自有页面或业务弹窗：

```ts
import { emKit, CatalogIntents, GroupMemberTapPayload } from '@emkit/harmony';

emKit.intents.bind(CatalogIntents.groupMemberTap, (payload: GroupMemberTapPayload): void => {
  // 改由宿主路由打开自定义员工名片页
  console.info('点击群成员:', payload.groupId, payload.userId);
});
```

### 3. 流程步骤编排（`insertBefore` / `insertAfter` / `replace` / `remove`）

一期内置的 17 个多步骤流程（常量定义在 `FlowNames`，步骤 ID 常量定义在 `*FlowSteps`）均可通过 `emKit.flows.get(flowId)` 编辑步骤列表。若传入不存在的 `stepId`，UIKit 会直接抛出错误，避免静默失效。

```ts
import {
  emKit,
  FlowNames,
  ContactAddFlowSteps,
  ContactAddFlowData,
  FlowCtx,
  StepDef,
  StepResult,
  okResult,
  cancelResult,
} from '@emkit/harmony';

// 在「添加好友」流程的提交步骤前插入一道业务风控校验步骤
const riskCheckStep: StepDef = {
  id: 'biz.riskCheck',
  run: async (ctx: FlowCtx): Promise<StepResult<Object>> => {
    const data = ctx.data as ContactAddFlowData;
    const allowed = data.userId.length > 0;
    if (!allowed) {
      return cancelResult();
    }
    return okResult('');
  },
};

const addFlow = emKit.flows.get(FlowNames.contactAdd);
addFlow.insertBefore(ContactAddFlowSteps.submit, riskCheckStep);
// 同样支持：
// addFlow.insertAfter(ContactAddFlowSteps.profile, customStep);
// addFlow.replace(ContactAddFlowSteps.compose, customComposeStep);
// addFlow.remove(ContactAddFlowSteps.compose);
```

### 4. 在流程中推入自定义页面并等待结果（`presentForResult` 语义：`emKit.pushPage` + `NavHandle`）

在鸿蒙端，跨端规范中的 `presentForResult` 语义由 `emKit.pushPage(pageName, ctx.sessionId)`（底层调用 `HarmonyNavAdapter.push`）与 `NavPageParam` / `NavHandle` 承接：

1. **在自定义 `StepDef.run(ctx)` 中推入页面并等待 `PageResult`**：

```ts
import { emKit, FlowCtx, StepDef, StepResult, okResult, backResult } from '@emkit/harmony';

const customVerifyStep: StepDef = {
  id: 'biz.verifyPage',
  run: async (ctx: FlowCtx): Promise<StepResult<Object>> => {
    const res = await emKit.pushPage('HostVerifyPage', ctx.sessionId);
    if (res.kind === 'back') {
      return backResult();
    }
    return okResult(res.value);
  },
};
```

2. **在宿主 `NavDestination` 页面中接收 `NavPageParam`，并在完成或返回时上报结果**：

```ts
import { NavHandle, NavPageParam, emKit } from '@emkit/harmony';

@Component
struct HostVerifyPage {
  private _handle: NavHandle = new NavHandle();

  build() {
    NavDestination() {
      Button('验证通过，继续下一步')
        .onClick(() => {
          // 显式以 ok 包装正常完成结果
          this._handle.report({ kind: 'ok', value: 'verified' });
        })
    }
    .title('身份验证')
    .onReady((ctx: NavDestinationContext): void => {
      const p = ctx.pathInfo.param as NavPageParam;
      this._handle = p.handle;
      // 可通过 emKit.sessions.get(p.sessionId) 读写流程共享的强类型 ctx.data
      const session = emKit.sessions.get(p.sessionId);
      if (session === null) {
        // 会话丢失时安全退出，不崩溃不白屏
        ctx.pathStack.pop();
      }
    })
    .onBackPressed((): boolean => {
      // 返回检测单一入口：上报 back 让流程执行器退回上一步（或第一步取消流程）
      this._handle.report({ kind: 'back', value: '' });
      return false;
    })
  }
}
```

### 5. 主动向数据层写入资料（`upsertUsers`）

除了通过 `userInfoProvider` 按需拉取，宿主在登录、搜索或业务接口返回用户资料后，随时可以调用 `emKitSdk.dataLayer.upsertUsers(users)` 幂等写入缓存，会话列表、通讯录与聊天页会自动同步最新昵称与头像：

```ts
import { emKitSdk, User } from '@emkit/harmony';

const updatedUsers: User[] = [
  { userId: 'alice', nickname: '林知夏', avatarUrl: 'https://cdn.example.com/alice.png' },
  { userId: 'bob', nickname: '陈小明' },
];
emKitSdk.dataLayer.upsertUsers(updatedUsers);
```

---

## 插件开发与冲突治理（`EmKitPlugin`）

新业务能力（如高德/华为地图、原生相册/文件选择器、语音录制、自定义消息类型等）推荐封装为独立的 `EmKitPlugin`，通过 `emKitSdk.setup(client, { plugins: [...] })` 显式注入，不修改 UIKit 核心源码。

### 1. 插件接口与内置插件清单

`@emkit/harmony` 默认安装 6 个一期内置插件（ID 定义在 `BuiltinPluginIds`）：
- `BuiltinPluginIds.core`（`builtin.core`）
- `BuiltinPluginIds.location`（`builtin.location`）
- `BuiltinPluginIds.card`（`builtin.card`）
- `BuiltinPluginIds.file`（`builtin.file`）
- `BuiltinPluginIds.media`（`builtin.media`）
- `BuiltinPluginIds.voice`（`builtin.voice`）

### 2. 编写自定义插件与 `replaces` 冲突治理

- **所有权与冲突规则**：每个 `Op`、`pageId`、`messageRenderer`、`action` 仅允许一个所有者。
  - 第三方插件覆盖 kit 内置插件（`builtin: true`）属于正常扩展，**不报错**；
  - 若两个第三方插件注册或覆盖了同一项扩展点，且后加载插件未声明 `replaces: ['被替换插件ID']`，`setup` 阶段将**立即抛出明确冲突错误**，指出冲突双方。
- **版本与依赖校验**：通过 `requiresKitVersion` 与 `requires` 声明所需的 kit 最低版本与前置插件，不满足时在 `setup` 阶段即报错，避免推迟到运行时才暴露问题。

```ts
import {
  EmKitPlugin,
  EmKitPluginApi,
  BuiltinPluginIds,
  Ops,
  LocationPickOutput,
  LocationViewInput,
} from '@emkit/harmony';

export interface MapPluginOptions {
  apiKey: string;
}

/** 工厂函数：创建自定义地图插件并替换内置 builtin.location */
export function createCustomMapPlugin(options: MapPluginOptions): EmKitPlugin {
  return {
    id: 'com.example.map',
    version: '1.0.0',
    requiresKitVersion: '0.3.0',
    requires: [BuiltinPluginIds.core],
    replaces: [BuiltinPluginIds.location],

    install: (api: EmKitPluginApi): void => {
      // 覆盖选点操作（计入所有权）
      api.overrideOp(Ops.locationPick, async (): Promise<LocationPickOutput> => {
        // 使用 options.apiKey 调起地图选点页并返回坐标
        return {
          location: {
            latitude: 39.9087,
            longitude: 116.3975,
            name: '天安门广场',
            address: '北京市东城区东长安街',
          },
        };
      });

      // 覆盖查看位置操作
      api.overrideOp(Ops.locationView, async (input: LocationViewInput): Promise<void> => {
        console.info('打开地图查看:', options.apiKey, input.location.name);
      });
    },

    onLogin: (userId: string): void => {
      console.info('地图插件登录回调:', userId);
    },

    onLogout: (): void => {
      // 登出时清理插件内部缓存
    },
  };
}
```

在宿主 `setup` 时显式注入即可生效：

```ts
emKitSdk.setup(ChatClient.getInstance(), {
  tokenProvider: fetchToken,
  navAdapter: new HarmonyNavAdapter(navStack),
  plugins: [
    createCustomMapPlugin({ apiKey: 'your-map-sdk-key' }),
  ],
});
```
