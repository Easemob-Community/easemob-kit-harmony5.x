// emkit 插件机制、统一动作结构、中间件与渲染扩展点定义
// 遵循 ArkTS 严格类型规范，不使用 any 或动态对象字面量。

import { Op } from './Op';
import { Intent } from './Intent';
import { EmFlow } from './EmFlow';
import { Conversation, ConversationType, Message } from '../catalog/Catalog';

/** 动作视觉样式（六端统一） */
export enum ActionStyle {
  /** 默认样式 */
  Default = 'default',
  /** 危险操作（如删除、解散、退出） */
  Destructive = 'destructive',
  /** 主要操作 */
  Primary = 'primary',
  /** 禁用状态 */
  Disabled = 'disabled',
}

/** 动作呈现位置（六端统一） */
export enum ActionPlacement {
  /** 菜单或面板 */
  Menu = 'menu',
  /** 前滑操作 */
  LeadingSwipe = 'leadingSwipe',
  /** 后滑操作 */
  TrailingSwipe = 'trailingSwipe',
  /** 标题栏 */
  Header = 'header',
}

/**
 * 统一动作模型（六端统一）
 * 包含动作标识、展示文本、图标名、样式、角标、可见性与执行函数。
 */
export interface EmAction {
  /** 动作唯一 ID（来自 Catalog 动作常量） */
  id: string;
  /** 展示标签 */
  label: string;
  /** 图标名称或符号 */
  icon: string;
  /** 样式类型 */
  style: ActionStyle;
  /** 副标题（可选） */
  subtitle?: string;
  /** 角标文本（可选） */
  badge?: string;
  /** 呈现位置（可选） */
  placement?: ActionPlacement;
  /** 是否可见（默认 true） */
  visible?: boolean;
  /** 点击执行回调 */
  perform: () => void | Promise<void>;
}

/** 动作列表修改器：传入默认列表，返回定制后的动作列表 */
export type ActionListModifier = (defaults: EmAction[]) => EmAction[];

/** 发消息前中间件：返回修改后的消息，返回 null 表示取消发送 */
export type BeforeSendMiddleware = (message: Message) => Promise<Message | null>;

/** 收消息后中间件：返回修改后的消息，返回 null 表示过滤该消息 */
export type AfterReceiveMiddleware = (message: Message) => Promise<Message | null>;

/** 消息摘要/自定义渲染器：返回消息气泡或会话预览的展示文本 */
export type MessageSummaryRenderer = (message: Message) => string;

/** 通用事件监听器 */
export type KitEventListener = (payload: Object) => void;

/** 聊天页级插槽上下文（用于 chat.banner / composer.top / composer.bottom） */
export interface ChatSlotContext {
  /** 当前会话 ID */
  conversationId: string;
  /** 当前会话类型 */
  conversationType: ConversationType;
}

/** 消息级插槽上下文（用于 message.bubbleTop / message.bubbleBottom / message.status） */
export interface MessageSlotContext {
  /** 所属会话 ID */
  conversationId: string;
  /** 所属会话类型 */
  conversationType: ConversationType;
  /** 当前消息实体 */
  message: Message;
}

/** 会话列表项插槽上下文（用于 conversation.itemTrailing） */
export interface ConversationSlotContext {
  /** 当前会话实体 */
  conversation: Conversation;
}

/** 聊天页插槽渲染项（支持同一 SlotIds 多插件有序叠加） */
export interface ChatSlotRendererEntry {
  /** 渲染项唯一标识（同 ID 再次注册可覆盖） */
  id: string;
  /** 所属插件 ID */
  pluginId: string;
  /** 排序权重（越小越靠前） */
  order: number;
  /** ArkUI 包装构建器 */
  builder: WrappedBuilder<[ChatSlotContext]>;
}

/** 消息插槽渲染项（支持同一 SlotIds 多插件有序叠加） */
export interface MessageSlotRendererEntry {
  /** 渲染项唯一标识（同 ID 再次注册可覆盖） */
  id: string;
  /** 所属插件 ID */
  pluginId: string;
  /** 排序权重（越小越靠前） */
  order: number;
  /** ArkUI 包装构建器 */
  builder: WrappedBuilder<[MessageSlotContext]>;
}

/** 会话列表插槽渲染项（支持同一 SlotIds 多插件有序叠加） */
export interface ConversationSlotRendererEntry {
  /** 渲染项唯一标识（同 ID 再次注册可覆盖） */
  id: string;
  /** 所属插件 ID */
  pluginId: string;
  /** 排序权重（越小越靠前） */
  order: number;
  /** ArkUI 包装构建器 */
  builder: WrappedBuilder<[ConversationSlotContext]>;
}

/** 消息长按上下文（用于动态生成上下文相关的消息长按动作） */
export interface MessageActionContext {
  /** 当前被长按的消息 */
  message: Message;
  /** 所属会话 ID */
  conversationId: string;
  /** 所属会话类型 */
  conversationType: ConversationType;
  /** 关闭长按菜单回调 */
  closeMenu: () => void;
}

/** 消息长按动作提供者函数 */
export type MessageActionProvider = (ctx: MessageActionContext) => EmAction[];

/** 群详情操作上下文（用于群详情页扩展入口，如群话题） */
export interface GroupDetailActionContext {
  /** 当前群组 ID */
  groupId: string;
}

/** 群详情动作提供者函数 */
export type GroupDetailActionProvider = (ctx: GroupDetailActionContext) => EmAction[];

/** 表情回应成员详情弹窗请求载荷 */
export interface ReactionDetailRequest {
  /** 目标消息 ID */
  messageId: string;
  /** 表情符号 */
  reaction: string;
}

/**
 * 插件安装时拿到的受限 API（与宿主公开扩展点一致，但不暴露内部会话表）
 * kit 会自动记录每项注册的所有者插件 ID，用于所有权冲突检测。
 */
export interface EmKitPluginApi {
  /** 注册带类型的命名操作（计入所有权） */
  registerOp<I, O>(
    op: Op<I, O>,
    impl: (input: I) => Promise<O>
  ): void;

  /** 覆盖已有命名操作（计入所有权） */
  overrideOp<I, O>(
    op: Op<I, O>,
    impl: (input: I) => Promise<O>
  ): void;

  /** 洋葱式拦截命名操作 */
  interceptOp<I, O>(
    op: Op<I, O>,
    fn: (input: I, next: (input: I) => Promise<O>) => Promise<O>
  ): void;

  /** 注册页面标识（计入所有权） */
  registerPage(pageId: string): void;

  /** 注册页面 ArkUI 构建器（用于外部插件 HAR 注册 NavDestination 页面） */
  registerPageBuilder(pageId: string, builder: WrappedBuilder<[Object]>): void;

  /** 注册消息类型摘要/渲染器（计入所有权） */
  registerMessageRenderer(messageType: string, renderer: MessageSummaryRenderer): void;

  /** 注册消息类型自定义 ArkUI 气泡渲染器（计入所有权） */
  registerMessageBubbleRenderer(messageType: string, builder: WrappedBuilder<[Message]>): void;

  /** 注册聊天页插槽渲染器（同 SlotIds 支持多插件有序叠加） */
  registerChatSlot(
    slotId: string,
    id: string,
    builder: WrappedBuilder<[ChatSlotContext]>,
    order?: number
  ): void;

  /** 注册消息插槽渲染器（同 SlotIds 支持多插件有序叠加） */
  registerMessageSlot(
    slotId: string,
    id: string,
    builder: WrappedBuilder<[MessageSlotContext]>,
    order?: number
  ): void;

  /** 注册会话列表项插槽渲染器（同 SlotIds 支持多插件有序叠加） */
  registerConversationSlot(
    slotId: string,
    id: string,
    builder: WrappedBuilder<[ConversationSlotContext]>,
    order?: number
  ): void;

  /** 注册动作项到指定动作列表（计入所有权） */
  registerAction(listId: string, action: EmAction): void;

  /** 注册消息长按上下文动作提供者（支持按消息类型/方向动态生成菜单项） */
  registerMessageActionProvider(id: string, provider: MessageActionProvider): void;

  /** 注册群详情页扩展动作提供者 */
  registerGroupDetailActionProvider(id: string, provider: GroupDetailActionProvider): void;

  /** 注册长按菜单顶部快捷表情栏渲染器 */
  registerQuickReactionBar(builder: WrappedBuilder<[MessageSlotContext]>): void;

  /** 注册默认流程模板 */
  registerFlow(flowId: string, flow: EmFlow): void;

  /** 绑定默认意图处理器 */
  bindIntent<P>(intent: Intent<P>, handler: (payload: P) => void): void;

  /** 添加发消息前中间件 */
  addBeforeSend(middleware: BeforeSendMiddleware): void;

  /** 添加收消息后中间件 */
  addAfterReceive(middleware: AfterReceiveMiddleware): void;

  /** 发出 kit 公开事件 */
  emitEvent(eventName: string, payload: Object): void;

  /** 执行其他操作（供插件内部组合能力使用） */
  runOp<I, O>(op: Op<I, O>, input: I): Promise<O>;

  /** 触发流程 */
  runFlow(flowId: string, data: Object): Promise<void>;
}

/**
 * 插件定义接口（六端统一）
 * 通过 setup(client, { plugins: [...] }) 显式注入，不做自动发现。
 */
export interface EmKitPlugin {
  /** 插件唯一 ID，如 builtin.location / amap */
  readonly id: string;
  /** 插件语义化版本 */
  readonly version: string;
  /** 是否为 kit 内置插件（内置插件可被第三方插件正常替换） */
  readonly builtin?: boolean;
  /** 依赖的 kit 最低版本（如 "0.1.0"） */
  readonly requiresKitVersion?: string;
  /** 依赖的其他插件 ID 列表 */
  readonly requires?: string[];
  /** 声明替换的其他插件 ID 列表（用于显式解决插件间冲突） */
  readonly replaces?: string[];
  /** 安装钩子：使用公开扩展点完成注册 */
  install: (api: EmKitPluginApi) => void;
  /** 登录成功生命周期回调 */
  onLogin?: (userId: string) => void;
  /** 登出生命周期回调 */
  onLogout?: () => void;
}
