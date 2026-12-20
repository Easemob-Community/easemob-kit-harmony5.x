// EmKit 核心注册中心：操作、意图、流程、会话、插件、事件、中间件与动作扩展点
// 遵循 ArkTS 严格类型规范，不使用 any。

import { Op } from './Op';
import { Intent } from './Intent';
import { EmFlow, FlowCtx, StepDef } from './EmFlow';
import { NavAdapter, PageResult } from './NavAdapter';
import { SessionTable } from './SessionTable';
import { StepResult } from './types';
import {
  EmAction,
  ActionListModifier,
  BeforeSendMiddleware,
  AfterReceiveMiddleware,
  MessageSummaryRenderer,
  KitEventListener,
  EmKitPlugin,
  EmKitPluginApi,
  ChatSlotContext,
  MessageSlotContext,
  ConversationSlotContext,
  ChatSlotRendererEntry,
  MessageSlotRendererEntry,
  ConversationSlotRendererEntry,
  MessageActionContext,
  MessageActionProvider,
  GroupDetailActionContext,
  GroupDetailActionProvider,
  ReactionDetailRequest,
} from './Plugin';
import {
  EventNames,
  ActionListIds,
  FlowCompletedPayload,
  FlowCancelledPayload,
  FlowFailedPayload,
  OpStartedPayload,
  OpFinishedPayload,
  Message,
  QuoteRef,
} from '../catalog/Catalog';

/** 内部泛型函数占位类型（兼容 void 参数/返回值） */
type ErasedOpFn = (input: Object | undefined) => Promise<Object | undefined>;
type ErasedInterceptorFn = (input: Object | undefined, next: ErasedOpFn) => Promise<Object | undefined>;
type ErasedOpListener = (input: Object | undefined, output: Object | undefined) => void;
type ErasedIntentHandler = (payload: Object | undefined) => void;

/** 所有权记录（用于插件冲突检测） */
interface OwnerRecord {
  /** 注册方插件 ID */
  pluginId: string;
  /** 是否属于 kit 内置插件（内置插件可被第三方插件替换，不报冲突） */
  builtin: boolean;
}

/**
 * FlowEvent — 流程结束事件结构（保留向后兼容）
 * kind: 'completed' | 'cancelled' | 'failed'
 */
export interface FlowEvent {
  /** 事件类别：completed / cancelled / failed */
  kind: string;
  /** 流程名称 */
  flowName: string;
  /** 流程会话 ID */
  sessionId: string;
  /** 完成时为流程数据对象，其余为空字符串 */
  output: Object;
  /** 失败时的错误信息，其余为空字符串 */
  error: string;
}

type FlowEventListener = (event: FlowEvent) => void;

/** 比较语义化版本号（返回 -1 / 0 / 1） */
function compareSemver(a: string, b: string): number {
  const pa = a.split('.');
  const pb = b.split('.');
  const len = Math.max(pa.length, pb.length);
  for (let i = 0; i < len; i++) {
    const na = i < pa.length ? Number(pa[i]) : 0;
    const nb = i < pb.length ? Number(pb[i]) : 0;
    if (na < nb) {
      return -1;
    }
    if (na > nb) {
      return 1;
    }
  }
  return 0;
}

/**
 * 插件安装受限 API 代理：每次注册都带插件 ID 做所有权校验
 */
class PluginApiProxy implements EmKitPluginApi {
  private _kit: EmKit;
  private _plugin: EmKitPlugin;

  constructor(kit: EmKit, plugin: EmKitPlugin) {
    this._kit = kit;
    this._plugin = plugin;
  }

  registerOp<I, O>(
    op: Op<I, O>,
    impl: (input: I) => Promise<O>
  ): void {
    this._kit.claimOwnership('op', op.name, this._plugin);
    this._kit.register(op, impl);
  }

  overrideOp<I, O>(
    op: Op<I, O>,
    impl: (input: I) => Promise<O>
  ): void {
    this._kit.claimOwnership('op', op.name, this._plugin);
    this._kit.override(op, impl);
  }

  interceptOp<I, O>(
    op: Op<I, O>,
    fn: (input: I, next: (input: I) => Promise<O>) => Promise<O>
  ): void {
    this._kit.intercept(op, fn);
  }

  registerPage(pageId: string): void {
    this._kit.claimOwnership('page', pageId, this._plugin);
    this._kit.registerPageId(pageId);
  }

  registerPageBuilder(pageId: string, builder: WrappedBuilder<[Object]>): void {
    this._kit.claimOwnership('pageBuilder', pageId, this._plugin);
    this._kit.registerPageBuilder(pageId, builder);
  }

  registerMessageRenderer(messageType: string, renderer: MessageSummaryRenderer): void {
    this._kit.claimOwnership('messageRenderer', messageType, this._plugin);
    this._kit.registerMessageRenderer(messageType, renderer);
  }

  registerMessageBubbleRenderer(messageType: string, builder: WrappedBuilder<[Message]>): void {
    this._kit.claimOwnership('messageBubbleRenderer', messageType, this._plugin);
    this._kit.registerMessageBubbleRenderer(messageType, builder);
  }

  registerChatSlot(
    slotId: string,
    id: string,
    builder: WrappedBuilder<[ChatSlotContext]>,
    order?: number
  ): void {
    this._kit.registerChatSlotRenderer(slotId, {
      id: id,
      pluginId: this._plugin.id,
      order: order !== undefined ? order : 100,
      builder: builder,
    });
  }

  registerMessageSlot(
    slotId: string,
    id: string,
    builder: WrappedBuilder<[MessageSlotContext]>,
    order?: number
  ): void {
    this._kit.registerMessageSlotRenderer(slotId, {
      id: id,
      pluginId: this._plugin.id,
      order: order !== undefined ? order : 100,
      builder: builder,
    });
  }

  registerConversationSlot(
    slotId: string,
    id: string,
    builder: WrappedBuilder<[ConversationSlotContext]>,
    order?: number
  ): void {
    this._kit.registerConversationSlotRenderer(slotId, {
      id: id,
      pluginId: this._plugin.id,
      order: order !== undefined ? order : 100,
      builder: builder,
    });
  }

  registerAction(listId: string, action: EmAction): void {
    this._kit.claimOwnership('action', listId + ':' + action.id, this._plugin);
    this._kit.registerAction(listId, action);
  }

  registerMessageActionProvider(id: string, provider: MessageActionProvider): void {
    this._kit.registerMessageActionProvider(id, provider);
  }

  registerGroupDetailActionProvider(id: string, provider: GroupDetailActionProvider): void {
    this._kit.registerGroupDetailActionProvider(id, provider);
  }

  registerQuickReactionBar(builder: WrappedBuilder<[MessageSlotContext]>): void {
    this._kit.registerQuickReactionBar(builder);
  }

  registerFlow(flowId: string, flow: EmFlow): void {
    this._kit.registerFlow(flowId, flow);
  }

  bindIntent<P>(intent: Intent<P>, handler: (payload: P) => void): void {
    this._kit.intents.bind(intent, handler);
  }

  addBeforeSend(middleware: BeforeSendMiddleware): void {
    this._kit.addBeforeSend(middleware);
  }

  addAfterReceive(middleware: AfterReceiveMiddleware): void {
    this._kit.addAfterReceive(middleware);
  }

  emitEvent(eventName: string, payload: Object): void {
    this._kit.emitEvent(eventName, payload);
  }

  runOp<I, O>(op: Op<I, O>, input: I): Promise<O> {
    return this._kit.run(op, input);
  }

  runFlow(flowId: string, data: Object): Promise<void> {
    return this._kit.runFlow(flowId, data);
  }
}

/**
 * EmKit — 中央注册表与运行时引擎
 *
 * - 操作注册与洋葱拦截：register / run / intercept / override / on
 * - 意图分发：intents.bind / intents.emit
 * - 可编辑流程：registerFlow / flows.get / runFlow
 * - 流程会话表：sessions
 * - 插件机制：installPlugins（含所有权冲突检测、依赖校验、生命周期）
 * - 消息中间件：addBeforeSend / addAfterReceive
 * - 全局消息渲染器与动作列表扩展点
 * - 通用事件总线：onEvent / emitEvent
 */
export class EmKit {
  /** 当前 Kit 版本号（SemVer） */
  static readonly VERSION: string = '0.4.1';

  private _impls: Map<string, ErasedOpFn> = new Map();
  private _overrides: Map<string, ErasedOpFn> = new Map();
  private _interceptors: Map<string, ErasedInterceptorFn[]> = new Map();
  private _listeners: Map<string, ErasedOpListener[]> = new Map();
  private _intentHandlers: Map<string, ErasedIntentHandler> = new Map();
  private _flowTemplates: Map<string, EmFlow> = new Map();
  private _flowListeners: FlowEventListener[] = [];
  private _eventListeners: Map<string, KitEventListener[]> = new Map();
  private _adapter: NavAdapter | null = null;
  private _navStack: NavPathStack | null = null;

  // 插件与扩展点状态
  private _installedPlugins: EmKitPlugin[] = [];
  private _installedPluginIds: Set<string> = new Set();
  private _ownership: Map<string, OwnerRecord> = new Map();
  private _registeredPages: Set<string> = new Set();
  private _pageBuilders: Map<string, WrappedBuilder<[Object]>> = new Map();
  private _messageRenderers: Map<string, MessageSummaryRenderer> = new Map();
  private _messageBubbleRenderers: Map<string, WrappedBuilder<[Message]>> = new Map();
  private _chatSlots: Map<string, ChatSlotRendererEntry[]> = new Map();
  private _messageSlots: Map<string, MessageSlotRendererEntry[]> = new Map();
  private _conversationSlots: Map<string, ConversationSlotRendererEntry[]> = new Map();
  private _beforeSendMiddlewares: BeforeSendMiddleware[] = [];
  private _afterReceiveMiddlewares: AfterReceiveMiddleware[] = [];
  private _actionLists: Map<string, EmAction[]> = new Map();
  private _actionModifiers: Map<string, ActionListModifier[]> = new Map();
  private _messageActionProviders: Map<string, MessageActionProvider> = new Map();
  private _groupDetailActionProviders: Map<string, GroupDetailActionProvider> = new Map();
  private _quickReactionBar: WrappedBuilder<[MessageSlotContext]> | null = null;

  // 二期聊天页运行时 UI 协作状态（引用草稿、多选模式、编辑请求、滚动定位、回应详情）
  private _quoteDrafts: Map<string, QuoteRef> = new Map();
  private _quoteListeners: Map<string, ((quote: QuoteRef | null) => void)[]> = new Map();
  private _multiSelectConvId: string = '';
  private _selectedMessageIds: Set<string> = new Set();
  private _multiSelectListeners: ((convId: string, selectedIds: string[]) => void)[] = [];
  private _scrollListeners: Map<string, ((messageId: string) => void)[]> = new Map();
  private _editListeners: ((msg: Message) => void)[] = [];
  private _reactionDetailListeners: ((req: ReactionDetailRequest) => void)[] = [];

  /** 流程会话表（仅进程内存存活期间有效） */
  readonly sessions: SessionTable = new SessionTable();

  /** 意图注册中心 */
  readonly intents: IntentRegistry = new IntentRegistry(this._intentHandlers);

  // ── 重置（供测试使用） ────────────────────────────────────────────────────

  /** 清空全部注册与会话状态 */
  reset(): void {
    this._impls.clear();
    this._overrides.clear();
    this._interceptors.clear();
    this._listeners.clear();
    this._intentHandlers.clear();
    this._flowTemplates.clear();
    this._flowListeners = [];
    this._eventListeners.clear();
    this._adapter = null;
    this._navStack = null;
    this._installedPlugins = [];
    this._installedPluginIds.clear();
    this._ownership.clear();
    this._registeredPages.clear();
    this._pageBuilders.clear();
    this._messageRenderers.clear();
    this._messageBubbleRenderers.clear();
    this._chatSlots.clear();
    this._messageSlots.clear();
    this._conversationSlots.clear();
    this._beforeSendMiddlewares = [];
    this._afterReceiveMiddlewares = [];
    this._actionLists.clear();
    this._actionModifiers.clear();
    this._messageActionProviders.clear();
    this._groupDetailActionProviders.clear();
    this._quickReactionBar = null;
    this._quoteDrafts.clear();
    this._quoteListeners.clear();
    this._multiSelectConvId = '';
    this._selectedMessageIds.clear();
    this._multiSelectListeners = [];
    this._scrollListeners.clear();
    this._editListeners = [];
    this._reactionDetailListeners = [];
    this.sessions.clear();
  }

  // ── 导航适配层 ────────────────────────────────────────────────────────────

  /** 绑定平台导航适配层 */
  setAdapter(adapter: NavAdapter): void {
    this._adapter = adapter;
  }

  /** 获取当前导航适配层 */
  getAdapter(): NavAdapter | null {
    return this._adapter;
  }

  /** 绑定 NavPathStack，供插件与默认意图直接推入页面 */
  setNavStack(navStack: NavPathStack | null): void {
    this._navStack = navStack;
  }

  /** 获取已绑定的 NavPathStack */
  getNavStack(): NavPathStack | null {
    return this._navStack;
  }

  /** 直接推入指定名称的页面（返回是否成功推入） */
  pushNavPage(pageName: string, param: Object): boolean {
    if (this._navStack !== null) {
      this._navStack.pushPathByName(pageName, param);
      return true;
    }
    return false;
  }

  /** 推入页面并等待页面结果（ok 或 back） */
  async pushPage(pageName: string, sessionId: string): Promise<PageResult> {
    if (this._adapter === null) {
      throw new Error('emkit: nav adapter not set for page: ' + pageName);
    }
    return this._adapter.push(pageName, sessionId);
  }

  // ── 操作注册表（Op） ──────────────────────────────────────────────────────

  /** 注册操作默认实现 */
  register<I, O>(
    op: Op<I, O>,
    impl: (input: I) => Promise<O>
  ): void {
    const wrapped: ErasedOpFn = async (input: Object | undefined): Promise<Object | undefined> => {
      const res: O = await impl(input as I);
      return res as Object | undefined;
    };
    this._impls.set(op.name, wrapped);
  }

  /** 检查指定操作是否已注册 */
  hasOp(opName: string): boolean {
    return this._overrides.has(opName) || this._impls.has(opName);
  }

  /** 执行带类型命名操作（经过洋葱拦截链，并发出 op.started / op.finished 事件） */
  async run<I, O>(op: Op<I, O>, input: I): Promise<O> {
    const name = op.name;
    const base: ErasedOpFn | undefined = this._overrides.get(name) ?? this._impls.get(name);
    if (base === undefined) {
      throw new Error('emkit: no implementation for op: ' + name);
    }

    const startPayload: OpStartedPayload = { op: name };
    this.emitEvent(EventNames.opStarted, startPayload);

    const ics = this._interceptors.get(name) ?? [];
    let chain: ErasedOpFn = base;
    for (let i = 0; i < ics.length; i++) {
      const ic = ics[i];
      const inner = chain;
      chain = (inp: Object | undefined): Promise<Object | undefined> => ic(inp, inner);
    }

    try {
      const output = await chain(input as Object | undefined);
      const ls = this._listeners.get(name) ?? [];
      for (let i = 0; i < ls.length; i++) {
        ls[i](input as Object | undefined, output);
      }
      const finOk: OpFinishedPayload = { op: name };
      this.emitEvent(EventNames.opFinished, finOk);
      return output as O;
    } catch (e) {
      const code = (e instanceof Error) ? e.message : 'unknown_error';
      const finErr: OpFinishedPayload = { op: name, errorCode: code };
      this.emitEvent(EventNames.opFinished, finErr);
      if (e instanceof Error) {
        throw e;
      }
      throw new Error(code);
    }
  }

  /** 洋葱式拦截操作（后注册的在洋葱外层） */
  intercept<I, O>(
    op: Op<I, O>,
    fn: (input: I, next: (input: I) => Promise<O>) => Promise<O>
  ): void {
    const name = op.name;
    if (!this._interceptors.has(name)) {
      this._interceptors.set(name, []);
    }
    const wrapped: ErasedInterceptorFn = async (
      input: Object | undefined,
      next: ErasedOpFn
    ): Promise<Object | undefined> => {
      const typedNext = async (nextIn: I): Promise<O> => {
        const out = await next(nextIn as Object | undefined);
        return out as O;
      };
      const res: O = await fn(input as I, typedNext);
      return res as Object | undefined;
    };
    this._interceptors.get(name)!.push(wrapped);
  }

  /** 覆盖操作实现（不调用 next 的 intercept 简写） */
  override<I, O>(
    op: Op<I, O>,
    impl: (input: I) => Promise<O>
  ): void {
    const wrapped: ErasedOpFn = async (input: Object | undefined): Promise<Object | undefined> => {
      const res: O = await impl(input as I);
      return res as Object | undefined;
    };
    this._overrides.set(op.name, wrapped);
  }

  /** 观察操作执行结果（不改变输入输出） */
  on<I, O>(
    op: Op<I, O>,
    listener: (input: I, output: O) => void
  ): void {
    const name = op.name;
    if (!this._listeners.has(name)) {
      this._listeners.set(name, []);
    }
    const wrapped: ErasedOpListener = (input: Object | undefined, output: Object | undefined): void => {
      listener(input as I, output as O);
    };
    this._listeners.get(name)!.push(wrapped);
  }

  // ── 插件安装与冲突检测 ────────────────────────────────────────────────────

  /**
   * 声明某项扩展点的所有权，检测插件间冲突：
   * - 替换 kit 内置插件属于正常情况，不报错
   * - 两个非内置插件注册同一项且未声明 replaces 时，立即抛出明确冲突错误
   */
  claimOwnership(kind: string, key: string, plugin: EmKitPlugin): void {
    const fullKey = kind + ':' + key;
    const existing = this._ownership.get(fullKey);
    if (existing !== undefined && existing.pluginId !== plugin.id) {
      const isReplacingBuiltin = existing.builtin;
      const explicitReplace = plugin.replaces !== undefined && plugin.replaces.indexOf(existing.pluginId) >= 0;
      if (!isReplacingBuiltin && !explicitReplace) {
        throw new Error(
          'emkit: plugin conflict on ' + fullKey + ' between "' + existing.pluginId + '" and "' + plugin.id + '"'
        );
      }
    }
    this._ownership.set(fullKey, {
      pluginId: plugin.id,
      builtin: plugin.builtin === true,
    });
  }

  /**
   * 批量安装插件（内置插件在前，宿主插件在后）：
   * 校验 kit 最低版本与插件依赖关系，执行 install 钩子。
   */
  installPlugins(plugins: EmKitPlugin[]): void {
    for (let i = 0; i < plugins.length; i++) {
      const plugin = plugins[i];
      if (this._installedPluginIds.has(plugin.id)) {
        continue;
      }
      // 校验 kit 版本要求
      if (plugin.requiresKitVersion !== undefined && plugin.requiresKitVersion.length > 0) {
        if (compareSemver(EmKit.VERSION, plugin.requiresKitVersion) < 0) {
          throw new Error(
            'emkit: plugin "' + plugin.id + '" requires kit >= ' + plugin.requiresKitVersion + ', current is ' + EmKit.VERSION
          );
        }
      }
      // 校验依赖插件是否已加载
      if (plugin.requires !== undefined) {
        for (let j = 0; j < plugin.requires.length; j++) {
          const depId = plugin.requires[j];
          if (!this._installedPluginIds.has(depId)) {
            throw new Error(
              'emkit: plugin "' + plugin.id + '" requires missing plugin "' + depId + '"'
            );
          }
        }
      }
      const api = new PluginApiProxy(this, plugin);
      plugin.install(api);
      this._installedPlugins.push(plugin);
      this._installedPluginIds.add(plugin.id);
    }
  }

  /** 检查某插件是否已安装 */
  hasPlugin(pluginId: string): boolean {
    return this._installedPluginIds.has(pluginId);
  }

  /** 通知全部已安装插件：用户登录成功 */
  notifyPluginsLogin(userId: string): void {
    for (let i = 0; i < this._installedPlugins.length; i++) {
      const p = this._installedPlugins[i];
      if (p.onLogin !== undefined) {
        p.onLogin(userId);
      }
    }
  }

  /** 通知全部已安装插件：用户已登出（不清空宿主事件监听） */
  notifyPluginsLogout(): void {
    for (let i = 0; i < this._installedPlugins.length; i++) {
      const p = this._installedPlugins[i];
      if (p.onLogout !== undefined) {
        p.onLogout();
      }
    }
  }

  // ── 页面标识、消息渲染器、中间件与动作扩展点 ────────────────────────────────

  /** 记录已注册的页面 ID */
  registerPageId(pageId: string): void {
    this._registeredPages.add(pageId);
  }

  /** 检查页面 ID 是否已注册 */
  hasPageId(pageId: string): boolean {
    return this._registeredPages.has(pageId);
  }

  /** 注册页面 ArkUI 构建器（用于插件动态扩展 NavDestination） */
  registerPageBuilder(pageId: string, builder: WrappedBuilder<[Object]>): void {
    this._registeredPages.add(pageId);
    this._pageBuilders.set(pageId, builder);
  }

  /** 获取动态注册的页面 ArkUI 构建器 */
  getPageBuilder(pageId: string): WrappedBuilder<[Object]> | undefined {
    return this._pageBuilders.get(pageId);
  }

  // ── 多渲染器插槽（同一 SlotIds 支持多插件有序叠加，不互相覆盖） ────────────

  /** 注册聊天页级插槽渲染器（同 id 替换，不同 id 按 order 升序叠加） */
  registerChatSlotRenderer(slotId: string, entry: ChatSlotRendererEntry): void {
    let list = this._chatSlots.get(slotId);
    if (list === undefined) {
      list = [];
      this._chatSlots.set(slotId, list);
    }
    let replaced = false;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === entry.id) {
        list[i] = entry;
        replaced = true;
        break;
      }
    }
    if (!replaced) {
      list.push(entry);
    }
    list.sort((a: ChatSlotRendererEntry, b: ChatSlotRendererEntry): number => a.order - b.order);
  }

  /** 获取指定聊天页插槽的全部有序渲染器 */
  getChatSlotRenderers(slotId: string): ChatSlotRendererEntry[] {
    const list = this._chatSlots.get(slotId);
    return list !== undefined ? list.slice() : [];
  }

  /** 注册消息级插槽渲染器（同 id 替换，不同 id 按 order 升序叠加） */
  registerMessageSlotRenderer(slotId: string, entry: MessageSlotRendererEntry): void {
    let list = this._messageSlots.get(slotId);
    if (list === undefined) {
      list = [];
      this._messageSlots.set(slotId, list);
    }
    let replaced = false;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === entry.id) {
        list[i] = entry;
        replaced = true;
        break;
      }
    }
    if (!replaced) {
      list.push(entry);
    }
    list.sort((a: MessageSlotRendererEntry, b: MessageSlotRendererEntry): number => a.order - b.order);
  }

  /** 获取指定消息插槽的全部有序渲染器 */
  getMessageSlotRenderers(slotId: string): MessageSlotRendererEntry[] {
    const list = this._messageSlots.get(slotId);
    return list !== undefined ? list.slice() : [];
  }

  /** 注册会话列表项插槽渲染器（同 id 替换，不同 id 按 order 升序叠加） */
  registerConversationSlotRenderer(slotId: string, entry: ConversationSlotRendererEntry): void {
    let list = this._conversationSlots.get(slotId);
    if (list === undefined) {
      list = [];
      this._conversationSlots.set(slotId, list);
    }
    let replaced = false;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === entry.id) {
        list[i] = entry;
        replaced = true;
        break;
      }
    }
    if (!replaced) {
      list.push(entry);
    }
    list.sort((a: ConversationSlotRendererEntry, b: ConversationSlotRendererEntry): number => a.order - b.order);
  }

  /** 获取指定会话列表项插槽的全部有序渲染器 */
  getConversationSlotRenderers(slotId: string): ConversationSlotRendererEntry[] {
    const list = this._conversationSlots.get(slotId);
    return list !== undefined ? list.slice() : [];
  }

  /** 注册消息长按上下文动作提供者 */
  registerMessageActionProvider(id: string, provider: MessageActionProvider): void {
    this._messageActionProviders.set(id, provider);
  }

  /** 汇总指定消息的全部长按动作（含插件提供者与宿主修改器，自动按 id 去重并过滤不可见项） */
  getMessageActions(ctx: MessageActionContext): EmAction[] {
    const merged: EmAction[] = [];
    this._messageActionProviders.forEach((provider: MessageActionProvider): void => {
      const produced = provider(ctx);
      for (let i = 0; i < produced.length; i++) {
        const act = produced[i];
        let found = false;
        for (let j = 0; j < merged.length; j++) {
          if (merged[j].id === act.id) {
            merged[j] = act;
            found = true;
            break;
          }
        }
        if (!found) {
          merged.push(act);
        }
      }
    });
    let current: EmAction[] = merged;
    const mods = this._actionModifiers.get(ActionListIds.messageLongPress);
    if (mods !== undefined) {
      for (let i = 0; i < mods.length; i++) {
        current = mods[i](current);
      }
    }
    const visibleList: EmAction[] = [];
    for (let i = 0; i < current.length; i++) {
      if (current[i].visible !== false) {
        visibleList.push(current[i]);
      }
    }
    return visibleList;
  }

  /** 注册群详情页扩展动作提供者 */
  registerGroupDetailActionProvider(id: string, provider: GroupDetailActionProvider): void {
    this._groupDetailActionProviders.set(id, provider);
  }

  /** 获取群详情页扩展动作列表 */
  getGroupDetailActions(ctx: GroupDetailActionContext): EmAction[] {
    const merged: EmAction[] = [];
    this._groupDetailActionProviders.forEach((provider: GroupDetailActionProvider): void => {
      const produced = provider(ctx);
      for (let i = 0; i < produced.length; i++) {
        if (produced[i].visible !== false) {
          merged.push(produced[i]);
        }
      }
    });
    return merged;
  }

  /** 注册长按菜单顶部快捷表情栏渲染器 */
  registerQuickReactionBar(builder: WrappedBuilder<[MessageSlotContext]>): void {
    this._quickReactionBar = builder;
  }

  /** 获取长按菜单顶部快捷表情栏渲染器 */
  getQuickReactionBar(): WrappedBuilder<[MessageSlotContext]> | null {
    return this._quickReactionBar;
  }

  // ── 二期聊天页运行时 UI 协作总线 ────────────────────────────────────────────

  /** 设置或清空指定会话的引用回复草稿 */
  setQuoteDraft(conversationId: string, quote: QuoteRef | null): void {
    if (quote === null) {
      this._quoteDrafts.delete(conversationId);
    } else {
      this._quoteDrafts.set(conversationId, quote);
    }
    const ls = this._quoteListeners.get(conversationId);
    if (ls !== undefined) {
      const snapshot = ls.slice();
      for (let i = 0; i < snapshot.length; i++) {
        snapshot[i](quote);
      }
    }
  }

  /** 读取指定会话的当前引用回复草稿 */
  getQuoteDraft(conversationId: string): QuoteRef | null {
    const q = this._quoteDrafts.get(conversationId);
    return q !== undefined ? q : null;
  }

  /** 订阅指定会话的引用回复草稿变更 */
  subscribeQuoteDraft(conversationId: string, listener: (quote: QuoteRef | null) => void): () => void {
    let ls = this._quoteListeners.get(conversationId);
    if (ls === undefined) {
      ls = [];
      this._quoteListeners.set(conversationId, ls);
    }
    ls.push(listener);
    listener(this.getQuoteDraft(conversationId));
    const self = this;
    return (): void => {
      const arr = self._quoteListeners.get(conversationId);
      if (arr !== undefined) {
        const idx = arr.indexOf(listener);
        if (idx >= 0) {
          arr.splice(idx, 1);
        }
      }
    };
  }

  /** 进入消息多选模式（可选初始选中一条消息） */
  enterMultiSelect(conversationId: string, initialMsgId?: string): void {
    this._multiSelectConvId = conversationId;
    this._selectedMessageIds.clear();
    if (initialMsgId !== undefined && initialMsgId.length > 0) {
      this._selectedMessageIds.add(initialMsgId);
    }
    this._notifyMultiSelectListeners();
  }

  /** 退出消息多选模式 */
  exitMultiSelect(): void {
    this._multiSelectConvId = '';
    this._selectedMessageIds.clear();
    this._notifyMultiSelectListeners();
  }

  /** 切换某条消息的多选状态 */
  toggleSelectMessage(conversationId: string, messageId: string): void {
    if (this._multiSelectConvId !== conversationId) {
      this._multiSelectConvId = conversationId;
      this._selectedMessageIds.clear();
    }
    if (this._selectedMessageIds.has(messageId)) {
      this._selectedMessageIds.delete(messageId);
    } else {
      this._selectedMessageIds.add(messageId);
    }
    this._notifyMultiSelectListeners();
  }

  /** 判断指定会话是否处于多选模式 */
  isMultiSelectMode(conversationId: string): boolean {
    return this._multiSelectConvId.length > 0 && this._multiSelectConvId === conversationId;
  }

  /** 获取当前多选已选中的消息 ID 列表 */
  getSelectedMessageIds(): string[] {
    const res: string[] = [];
    this._selectedMessageIds.forEach((id: string): void => {
      res.push(id);
    });
    return res;
  }

  /** 订阅消息多选模式与选中列表变化 */
  subscribeMultiSelect(listener: (convId: string, selectedIds: string[]) => void): () => void {
    this._multiSelectListeners.push(listener);
    listener(this._multiSelectConvId, this.getSelectedMessageIds());
    const self = this;
    return (): void => {
      const idx = self._multiSelectListeners.indexOf(listener);
      if (idx >= 0) {
        self._multiSelectListeners.splice(idx, 1);
      }
    };
  }

  private _notifyMultiSelectListeners(): void {
    const ids = this.getSelectedMessageIds();
    const snapshot = this._multiSelectListeners.slice();
    for (let i = 0; i < snapshot.length; i++) {
      snapshot[i](this._multiSelectConvId, ids);
    }
  }

  /** 请求聊天页滚动定位并高亮指定消息（用于引用点击与置顶消息回跳） */
  requestScrollToMessage(conversationId: string, messageId: string): void {
    const ls = this._scrollListeners.get(conversationId);
    if (ls !== undefined) {
      const snapshot = ls.slice();
      for (let i = 0; i < snapshot.length; i++) {
        snapshot[i](messageId);
      }
    }
  }

  /** 订阅指定会话的滚动定位消息请求 */
  subscribeScrollToMessage(conversationId: string, listener: (messageId: string) => void): () => void {
    let ls = this._scrollListeners.get(conversationId);
    if (ls === undefined) {
      ls = [];
      this._scrollListeners.set(conversationId, ls);
    }
    ls.push(listener);
    const self = this;
    return (): void => {
      const arr = self._scrollListeners.get(conversationId);
      if (arr !== undefined) {
        const idx = arr.indexOf(listener);
        if (idx >= 0) {
          arr.splice(idx, 1);
        }
      }
    };
  }

  /** 请求聊天页弹出消息编辑弹窗 */
  requestEditMessage(msg: Message): void {
    const snapshot = this._editListeners.slice();
    for (let i = 0; i < snapshot.length; i++) {
      snapshot[i](msg);
    }
  }

  /** 订阅编辑消息弹窗请求 */
  subscribeEditMessageRequest(listener: (msg: Message) => void): () => void {
    this._editListeners.push(listener);
    const self = this;
    return (): void => {
      const idx = self._editListeners.indexOf(listener);
      if (idx >= 0) {
        self._editListeners.splice(idx, 1);
      }
    };
  }

  /** 请求展示表情回应成员详情弹窗 */
  requestReactionDetail(req: ReactionDetailRequest): void {
    const snapshot = this._reactionDetailListeners.slice();
    for (let i = 0; i < snapshot.length; i++) {
      snapshot[i](req);
    }
  }

  /** 订阅表情回应成员详情弹窗请求 */
  subscribeReactionDetail(listener: (req: ReactionDetailRequest) => void): () => void {
    this._reactionDetailListeners.push(listener);
    const self = this;
    return (): void => {
      const idx = self._reactionDetailListeners.indexOf(listener);
      if (idx >= 0) {
        self._reactionDetailListeners.splice(idx, 1);
      }
    };
  }

  /** 全局注册消息类型的摘要/自定义渲染器 */
  registerMessageRenderer(messageType: string, renderer: MessageSummaryRenderer): void {
    this._messageRenderers.set(messageType, renderer);
  }

  /** 全局注册消息类型的自定义 ArkUI 气泡渲染器（通过 wrapBuilder 注入） */
  registerMessageBubbleRenderer(messageType: string, builder: WrappedBuilder<[Message]>): void {
    this._messageBubbleRenderers.set(messageType, builder);
  }

  /** 获取已注册的自定义消息气泡渲染器 */
  getMessageBubbleRenderer(messageType: string): WrappedBuilder<[Message]> | undefined {
    return this._messageBubbleRenderers.get(messageType);
  }

  /** 获取消息摘要文本（优先走全局注册的渲染器） */
  renderMessageSummary(message: Message): string {
    const custom = this._messageRenderers.get(message.type);
    if (custom !== undefined) {
      return custom(message);
    }
    if (message.text !== undefined && message.text.length > 0) {
      return message.text;
    }
    return '[' + message.type + ']';
  }

  /** 添加发消息前中间件 */
  addBeforeSend(middleware: BeforeSendMiddleware): void {
    this._beforeSendMiddlewares.push(middleware);
  }

  /** 添加收消息后中间件 */
  addAfterReceive(middleware: AfterReceiveMiddleware): void {
    this._afterReceiveMiddlewares.push(middleware);
  }

  /** 依次执行发消息前中间件，任意返回 null 则取消发送 */
  async runBeforeSend(message: Message): Promise<Message | null> {
    let current: Message | null = message;
    for (let i = 0; i < this._beforeSendMiddlewares.length; i++) {
      if (current === null) {
        return null;
      }
      current = await this._beforeSendMiddlewares[i](current);
    }
    return current;
  }

  /** 依次执行收消息后中间件，任意返回 null 则过滤该消息 */
  async runAfterReceive(message: Message): Promise<Message | null> {
    let current: Message | null = message;
    for (let i = 0; i < this._afterReceiveMiddlewares.length; i++) {
      if (current === null) {
        return null;
      }
      current = await this._afterReceiveMiddlewares[i](current);
    }
    return current;
  }

  /** 向指定动作列表追加或替换同 ID 动作 */
  registerAction(listId: string, action: EmAction): void {
    let list = this._actionLists.get(listId);
    if (list === undefined) {
      list = [];
      this._actionLists.set(listId, list);
    }
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === action.id) {
        list[i] = action;
        return;
      }
    }
    list.push(action);
  }

  /** 宿主注册动作列表修改器（菜单类扩展点） */
  modifyActionList(listId: string, modifier: ActionListModifier): void {
    let mods = this._actionModifiers.get(listId);
    if (mods === undefined) {
      mods = [];
      this._actionModifiers.set(listId, mods);
    }
    mods.push(modifier);
  }

  /** 获取经过修改器加工后的最终动作列表（过滤 visible === false） */
  getActions(listId: string): EmAction[] {
    const base = this._actionLists.get(listId);
    let current: EmAction[] = base !== undefined ? base.slice() : [];
    const mods = this._actionModifiers.get(listId);
    if (mods !== undefined) {
      for (let i = 0; i < mods.length; i++) {
        current = mods[i](current);
      }
    }
    const visibleList: EmAction[] = [];
    for (let i = 0; i < current.length; i++) {
      if (current[i].visible !== false) {
        visibleList.push(current[i]);
      }
    }
    return visibleList;
  }

  // ── 通用事件总线 ──────────────────────────────────────────────────────────

  /** 订阅 kit 公开事件（返回取消订阅函数；登出时不自动清空） */
  onEvent(eventName: string, listener: KitEventListener): () => void {
    let list = this._eventListeners.get(eventName);
    if (list === undefined) {
      list = [];
      this._eventListeners.set(eventName, list);
    }
    list.push(listener);
    const self = this;
    return (): void => {
      const ls = self._eventListeners.get(eventName);
      if (ls !== undefined) {
        const idx = ls.indexOf(listener);
        if (idx >= 0) {
          ls.splice(idx, 1);
        }
      }
    };
  }

  /** 发出 kit 公开事件 */
  emitEvent(eventName: string, payload: Object): void {
    const list = this._eventListeners.get(eventName);
    if (list === undefined) {
      return;
    }
    const snapshot = list.slice();
    for (let i = 0; i < snapshot.length; i++) {
      snapshot[i](payload);
    }
  }

  // ── 流程注册表（Flow） ────────────────────────────────────────────────────

  /** 注册流程模板 */
  registerFlow(id: string, flow: EmFlow): void {
    this._flowTemplates.set(id, flow);
  }

  /** 获取流程模板代理（用于 insertBefore / insertAfter / replace / remove） */
  get flows(): FlowProxy {
    return new FlowProxy(this._flowTemplates);
  }

  // ── 流程事件监听（向后兼容） ──────────────────────────────────────────────

  /** 注册流程结束事件监听 */
  onFlowEvent(listener: FlowEventListener): void {
    this._flowListeners.push(listener);
  }

  private _emitFlowEvent(event: FlowEvent): void {
    for (let i = 0; i < this._flowListeners.length; i++) {
      this._flowListeners[i](event);
    }
    if (event.kind === 'completed') {
      const p: FlowCompletedPayload = { flow: event.flowName, sessionId: event.sessionId };
      this.emitEvent(EventNames.flowCompleted, p);
    } else if (event.kind === 'cancelled') {
      const p: FlowCancelledPayload = { flow: event.flowName, sessionId: event.sessionId };
      this.emitEvent(EventNames.flowCancelled, p);
    } else if (event.kind === 'failed') {
      const p: FlowFailedPayload = {
        flow: event.flowName,
        sessionId: event.sessionId,
        errorCode: 'FLOW_FAILED',
        errorMessage: event.error,
      };
      this.emitEvent(EventNames.flowFailed, p);
    }
  }

  // ── 流程执行器 ────────────────────────────────────────────────────────────

  /**
   * 运行指定流程：
   * 创建会话 → 顺序执行步骤（支持 back 回退上一步，第一步 back 视作 cancel）→
   * 发出 completed/cancelled/failed 事件 → 删除会话并退回发起页。
   */
  async runFlow(flowId: string, data: Object): Promise<void> {
    const tmpl = this._flowTemplates.get(flowId);
    if (tmpl === undefined) {
      throw new Error('emkit: flow not found: ' + flowId);
    }

    const sessionId = this.sessions.create(flowId, data);
    const session = this.sessions.get(sessionId)!;
    const ctx: FlowCtx = { sessionId: sessionId, data: data };
    const flow = tmpl.clone();
    const steps = flow.getSteps();
    let idx = 0;

    try {
      while (idx >= 0 && idx < steps.length) {
        session.stepIdx = idx;
        const step: StepDef = steps[idx];
        const result: StepResult<Object> = await step.run(ctx);

        if (result.kind === 'ok') {
          idx++;
        } else if (result.kind === 'back') {
          if (idx === 0) {
            this._emitFlowEvent({
              kind: 'cancelled',
              flowName: flowId,
              sessionId: sessionId,
              output: '',
              error: '',
            });
            return;
          }
          idx--;
        } else {
          this._emitFlowEvent({
            kind: 'cancelled',
            flowName: flowId,
            sessionId: sessionId,
            output: '',
            error: '',
          });
          return;
        }
      }

      this._emitFlowEvent({
        kind: 'completed',
        flowName: flowId,
        sessionId: sessionId,
        output: data,
        error: '',
      });
    } catch (e) {
      const msg = (e instanceof Error) ? e.message : 'unknown error';
      this._emitFlowEvent({
        kind: 'failed',
        flowName: flowId,
        sessionId: sessionId,
        output: '',
        error: msg,
      });
      if (e instanceof Error) {
        throw e;
      }
      throw new Error(msg);
    } finally {
      this.sessions.delete(sessionId);
      if (this._adapter !== null) {
        this._adapter.popToRoot();
      }
    }
  }
}

// ── 意图注册表助手 ────────────────────────────────────────────────────────────

class IntentRegistry {
  private _handlers: Map<string, ErasedIntentHandler>;

  constructor(handlers: Map<string, ErasedIntentHandler>) {
    this._handlers = handlers;
  }

  /** 绑定意图处理器（宿主可覆盖 kit 默认绑定） */
  bind<P>(intent: Intent<P>, handler: (payload: P) => void): void {
    const wrapped: ErasedIntentHandler = (payload: Object | undefined): void => {
      handler(payload as P);
    };
    this._handlers.set(intent.name, wrapped);
  }

  /** 发出命名意图 */
  async emit<P>(intent: Intent<P>, payload: P): Promise<void> {
    const h = this._handlers.get(intent.name);
    if (h !== undefined) {
      h(payload as Object | undefined);
    }
  }
}

// ── 流程模板代理 ──────────────────────────────────────────────────────────────

class FlowProxy {
  private _templates: Map<string, EmFlow>;

  constructor(templates: Map<string, EmFlow>) {
    this._templates = templates;
  }

  /** 按流程名获取可编辑流程定义 */
  get(id: string): EmFlow {
    const f = this._templates.get(id);
    if (f === undefined) {
      throw new Error('emkit: flow not found: ' + id);
    }
    return f;
  }
}

// ── 全局唯一单例 ──────────────────────────────────────────────────────────────

/** emKit — 全局唯一 kit 单例，测试前调用 emKit.reset() 清空 */
export const emKit: EmKit = new EmKit();
