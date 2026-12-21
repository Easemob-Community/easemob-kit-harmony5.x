// 二期 5 个 Kit 内置插件实现（默认随 createBuiltinPlugins 加载，支持宿主 replaces 替换）：
// - builtin.quote：消息引用回复（输入框引用预览条 + beforeSend 写 ext['msgQuote'] + 气泡顶引用块点击回跳原消息）
// - builtin.edit：消息编辑（己方文本消息编辑入口 + 「已编辑」标注）
// - builtin.pin：消息置顶（聊天页顶部置顶横幅 + 置顶/取消置顶动作 + 置顶消息列表页）
// - builtin.forward：消息转发与多选（单条转发 + 多选底部工具栏 + 合并转发卡片渲染器 + 合并详情页 + 转发目标页）
// - builtin.report：消息举报（举报原因选择页 + 提交举报）

import { EmKit, emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import { EmFlow, FlowCtx, StepDef } from '../core/EmFlow';
import {
  EmKitPlugin,
  EmKitPluginApi,
  EmAction,
  ActionStyle,
  ActionPlacement,
  ChatSlotContext,
  MessageSlotContext,
  MessageActionContext,
} from '../core/Plugin';
import { StepResult, okResult, backResult, cancelResult } from '../core/types';
import {
  Ops,
  Intents,
  PageIds,
  SlotIds,
  EventNames,
  MessageTypeIds,
  BuiltinPluginIds,
  FlowNames,
  MessageLongPressActions,
  MessageForwardFlowSteps,
  MessageForwardCombineFlowSteps,
  MessageReportFlowSteps,
  ConversationType,
  Message,
  MessageType,
  MessageDirection,
  QuoteRef,
  PinnedMessageInfo,
  MessagePinInput,
  MessageUnpinInput,
  MessageDeleteInput,
  MessageForwardInput,
  MessageForwardCombineInput,
  MessageReportInput,
  MessageForwardFlowData,
  MessageForwardCombineFlowData,
  MessageReportFlowData,
  MessageQuoteTapPayload,
  MessageCombineTapPayload,
  ChatPinnedBannerTapPayload,
  FeedbackPayload,
} from '../catalog/Catalog';
import {
  PinnedMessagesPageParam,
  CombineDetailPageParam,
  ForwardTargetPageParam,
  ReportMessagePageParam,
} from '../pages/PageParams';
import { EmColors } from '../theme/EmTheme';

/** 通用函数步骤包装类 */
class Phase2FnStep implements StepDef {
  readonly id: string;
  private _fn: (ctx: FlowCtx) => Promise<StepResult<Object>>;

  constructor(id: string, fn: (ctx: FlowCtx) => Promise<StepResult<Object>>) {
    this.id = id;
    this._fn = fn;
  }

  run(ctx: FlowCtx): Promise<StepResult<Object>> {
    return this._fn(ctx);
  }
}

/** 通用页面步骤包装类 */
class Phase2PageStep implements StepDef {
  readonly id: string;
  private _kit: EmKit;
  private _pageId: string;

  constructor(id: string, kit: EmKit, pageId: string) {
    this.id = id;
    this._kit = kit;
    this._pageId = pageId;
  }

  async run(ctx: FlowCtx): Promise<StepResult<Object>> {
    if (this._kit.getAdapter() === null) {
      return okResult(ctx.data);
    }
    const res = await this._kit.pushPage(this._pageId, ctx.sessionId);
    if (res.kind === 'back') {
      return backResult;
    }
    return okResult(ctx.data);
  }
}

/** 构造合并转发的默认摘要（取前 3 条消息拼接） */
function buildCombineSummary(messageIds: string[]): string {
  const lines: string[] = [];
  const limit = Math.min(3, messageIds.length);
  for (let i = 0; i < limit; i++) {
    const m = emKitSdk.dataLayer.findMessageById(messageIds[i]);
    if (m !== undefined) {
      const sender = m.from.length > 0 ? m.from : '用户';
      lines.push(sender + '：' + emKit.renderMessageSummary(m));
    }
  }
  return lines.length > 0 ? lines.join('\n') : ('共 ' + String(messageIds.length) + ' 条聊天记录');
}

// ── 二期插槽组件（严格静态类型 ArkUI @Component + 顶层 @Builder） ──────────────

/** 输入框上方引用预览条组件（builtin.quote → SlotIds.composerTop） */
@Component
struct QuoteComposerBar {
  @Prop conversationId: string = '';
  @State private _quote: QuoteRef | null = null;
  private _unsub: (() => void) | null = null;

  aboutToAppear(): void {
    this._unsub = emKit.subscribeQuoteDraft(this.conversationId, (q: QuoteRef | null): void => {
      this._quote = q;
    });
  }

  aboutToDisappear(): void {
    if (this._unsub !== null) {
      this._unsub();
      this._unsub = null;
    }
  }

  build() {
    if (this._quote !== null) {
      Row({ space: 8 }) {
        Column()
          .width(3)
          .height(28)
          .borderRadius(1.5)
          .backgroundColor(EmColors.brand)

        Column({ space: 2 }) {
          Text('回复 ' + (this._quote.msgSender.length > 0 ? this._quote.msgSender : '消息'))
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(EmColors.brand)
          Text(this._quote.msgPreview)
            .fontSize(12.5)
            .fontColor(EmColors.muted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text('✕')
          .fontSize(14)
          .fontColor(EmColors.muted)
          .padding(6)
          .onClick(() => {
            emKit.setQuoteDraft(this.conversationId, null);
          })
      }
      .width('100%')
      .padding({ left: 12, right: 10, top: 8, bottom: 8 })
      .backgroundColor(EmColors.surface)
      .border({ width: { top: 0.5 }, color: EmColors.line })
    }
  }
}

@Builder
function quoteComposerTopBuilder(ctx: ChatSlotContext) {
  QuoteComposerBar({ conversationId: ctx.conversationId })
}

/** 气泡顶部引用块（builtin.quote → SlotIds.messageBubbleTop） */
@Builder
function quoteBubbleTopBuilder(ctx: MessageSlotContext) {
  if (ctx.message.quote !== undefined) {
    Row({ space: 6 }) {
      Column()
        .width(2.5)
        .height(20)
        .borderRadius(1.5)
        .backgroundColor(EmColors.brand)

      Text(
        (ctx.message.quote.msgSender.length > 0 ? (ctx.message.quote.msgSender + '：') : '') +
        ctx.message.quote.msgPreview
      )
        .fontSize(11.5)
        .fontColor(EmColors.muted)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        // 使用 flexShrink(1) 配合自适应宽度，避免在 maxWidth:'72%' 的父 Column 下触发横向溢出
        .flexShrink(1)
    }
    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
    .backgroundColor('#EEF3F1')
    .borderRadius(8)
    .onClick(() => {
      if (ctx.message.quote !== undefined) {
        const payload: MessageQuoteTapPayload = {
          conversationId: ctx.conversationId,
          messageId: ctx.message.messageId,
          quotedMessageId: ctx.message.quote.msgId,
        };
        emKit.intents.emit(Intents.messageQuoteTap, payload);
      }
    })
  }
}

/** 「已编辑」状态标注（builtin.edit → SlotIds.messageStatus） */
@Builder
function editedStatusBuilder(ctx: MessageSlotContext) {
  if (ctx.message.isEdited === true) {
    Text('已编辑')
      .fontSize(10.5)
      .fontColor(EmColors.muted)
      .padding({ right: 4 })
  }
}

/** 聊天页顶部置顶消息横幅组件（builtin.pin → SlotIds.chatBanner） */
@Component
struct PinnedBannerBar {
  @Prop conversationId: string = '';
  @Prop conversationType: ConversationType = ConversationType.Single;
  @State private _items: PinnedMessageInfo[] = [];
  private _unsub: (() => void) | null = null;

  aboutToAppear(): void {
    this._unsub = emKitSdk.dataLayer.subscribePinnedMessages(
      this.conversationId,
      (list: PinnedMessageInfo[]): void => {
        this._items = list;
      }
    );
  }

  aboutToDisappear(): void {
    if (this._unsub !== null) {
      this._unsub();
      this._unsub = null;
    }
  }

  /** 获取最新置顶消息预览文本 */
  private _latestPreview(): string {
    if (this._items.length === 0) {
      return '';
    }
    const top = this._items[0];
    const msg = emKitSdk.dataLayer.findMessageById(top.messageId);
    if (msg !== undefined) {
      return emKit.renderMessageSummary(msg);
    }
    return '置顶消息';
  }

  build() {
    if (this._items.length > 0) {
      Row({ space: 8 }) {
        Text('📌')
          .fontSize(13)

        Text(this._latestPreview())
          .fontSize(12.5)
          .fontColor(EmColors.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Text(String(this._items.length) + ' 条置顶 ›')
          .fontSize(11.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(EmColors.brand)
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .backgroundColor(EmColors.brandSoft)
      .border({ width: { bottom: 0.5 }, color: EmColors.line })
      .onClick(() => {
        const payload: ChatPinnedBannerTapPayload = {
          conversationId: this.conversationId,
          type: this.conversationType,
        };
        emKit.intents.emit(Intents.chatPinnedBannerTap, payload);
      })
    }
  }
}

@Builder
function pinnedChatBannerBuilder(ctx: ChatSlotContext) {
  PinnedBannerBar({
    conversationId: ctx.conversationId,
    conversationType: ctx.conversationType,
  })
}

/** 合并转发卡片气泡渲染器（builtin.forward → MessageTypeIds.combine） */
@Builder
function combineMessageBubbleBuilder(msg: Message) {
  Column({ space: 0 }) {
    Column({ space: 5 }) {
      Text(
        msg.combine !== undefined && msg.combine.title.length > 0
          ? msg.combine.title
          : '聊天记录'
      )
        .fontSize(14.5)
        .fontWeight(FontWeight.Medium)
        .fontColor(EmColors.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      Text(
        msg.combine !== undefined && msg.combine.summary.length > 0
          ? msg.combine.summary
          : '点击查看合并转发的聊天记录'
      )
        .fontSize(12)
        .lineHeight(17)
        .fontColor(EmColors.muted)
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 8 })
    .alignItems(HorizontalAlign.Start)

    Divider().color(EmColors.line)

    Text('聊天记录')
      .fontSize(11)
      .fontColor(EmColors.muted)
      .width('100%')
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
  }
  .width(232)
  .backgroundColor(EmColors.surface)
  .borderRadius(12)
  .border({ width: 0.8, color: EmColors.line })
  .clip(true)
  .onClick(() => {
    const payload: MessageCombineTapPayload = { messageId: msg.messageId };
    emKit.intents.emit(Intents.messageCombineTap, payload);
  })
}

/** 多选模式底部工具栏组件（builtin.forward → SlotIds.composerBottom） */
@Component
struct MultiSelectToolbar {
  @Prop conversationId: string = '';
  @State private _active: boolean = false;
  @State private _selectedIds: string[] = [];
  private _unsub: (() => void) | null = null;

  aboutToAppear(): void {
    this._unsub = emKit.subscribeMultiSelect((convId: string, ids: string[]): void => {
      this._active = convId.length > 0 && convId === this.conversationId;
      this._selectedIds = ids;
    });
  }

  aboutToDisappear(): void {
    if (this._unsub !== null) {
      this._unsub();
      this._unsub = null;
    }
  }

  /** 执行批量删除选中消息 */
  private async _batchDelete(): Promise<void> {
    const ids = this._selectedIds.slice();
    for (let i = 0; i < ids.length; i++) {
      const delIn: MessageDeleteInput = { messageId: ids[i] };
      try {
        await emKit.run(Ops.messageDelete, delIn);
      } catch (_e) {
        // 单条删除失败继续处理其余消息
      }
    }
    emKit.exitMultiSelect();
    const fb: FeedbackPayload = { kind: 'info', messageKey: 'batch_deleted' };
    emKit.emitEvent(EventNames.feedback, fb as Object);
  }

  build() {
    if (this._active) {
      Row({ space: 8 }) {
        Button('逐条转发')
          .layoutWeight(1)
          .height(38)
          .fontSize(12.5)
          .fontColor(EmColors.brand)
          .backgroundColor(EmColors.brandSoft)
          .borderRadius(10)
          .enabled(this._selectedIds.length > 0)
          .onClick(() => {
            const p: ForwardTargetPageParam = {
              messageIds: this._selectedIds.slice(),
              mode: 'single',
            };
            emKit.pushNavPage(PageIds.forwardTarget, p as Object);
          })

        Button('合并转发')
          .layoutWeight(1)
          .height(38)
          .fontSize(12.5)
          .fontColor(EmColors.surface)
          .backgroundColor(EmColors.brand)
          .borderRadius(10)
          .enabled(this._selectedIds.length > 0)
          .onClick(() => {
            const ids = this._selectedIds.slice();
            const p: ForwardTargetPageParam = {
              messageIds: ids,
              mode: 'combine',
              title: '聊天记录',
              summary: buildCombineSummary(ids),
            };
            emKit.pushNavPage(PageIds.forwardTarget, p as Object);
          })

        Button('删除(' + String(this._selectedIds.length) + ')')
          .height(38)
          .fontSize(12.5)
          .fontColor(EmColors.danger)
          .backgroundColor(EmColors.dangerSoft)
          .borderRadius(10)
          .padding({ left: 10, right: 10 })
          .enabled(this._selectedIds.length > 0)
          .onClick(() => {
            this._batchDelete();
          })

        Button('取消')
          .height(38)
          .fontSize(12.5)
          .fontColor(EmColors.muted)
          .backgroundColor(EmColors.bg)
          .borderRadius(10)
          .padding({ left: 10, right: 10 })
          .onClick(() => {
            emKit.exitMultiSelect();
          })
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 8, bottom: 10 })
      .backgroundColor(EmColors.surface)
      .border({ width: { top: 0.5 }, color: EmColors.line })
    }
  }
}

@Builder
function multiSelectComposerBottomBuilder(ctx: ChatSlotContext) {
  MultiSelectToolbar({ conversationId: ctx.conversationId })
}

// ── 1. 内置引用回复插件 (builtin.quote) ───────────────────────────────────────

export function createBuiltinQuotePlugin(_kit: EmKit): EmKitPlugin {
  const plugin: EmKitPlugin = {
    id: BuiltinPluginIds.quote,
    version: '0.4.2',
    builtin: true,
    install: (api: EmKitPluginApi): void => {
      // 输入框上方引用预览条
      api.registerChatSlot(SlotIds.composerTop, 'builtin.quote.composer', wrapBuilder(quoteComposerTopBuilder), 10);
      // 气泡上方引用块
      api.registerMessageSlot(SlotIds.messageBubbleTop, 'builtin.quote.bubble', wrapBuilder(quoteBubbleTopBuilder), 10);

      // 发消息前自动注入 ext['msgQuote'] 并清空当前会话引用草稿
      api.addBeforeSend(async (msg: Message): Promise<Message | null> => {
        const draft = emKit.getQuoteDraft(msg.conversationId);
        if (draft !== null) {
          msg.quote = draft;
          msg.ext['msgQuote'] = JSON.stringify({
            msgID: draft.msgId,
            msgId: draft.msgId,
            msgSender: draft.msgSender,
            msgType: draft.msgType,
            msgPreview: draft.msgPreview,
          });
          emKit.setQuoteDraft(msg.conversationId, null);
        }
        return msg;
      });

      // 点击气泡内引用块默认滚动定位到原消息
      api.bindIntent(Intents.messageQuoteTap, (payload: MessageQuoteTapPayload): void => {
        emKit.requestScrollToMessage(payload.conversationId, payload.quotedMessageId);
      });

      // 长按菜单注入「引用」动作
      api.registerMessageActionProvider('builtin.quote', (ctx: MessageActionContext): EmAction[] => {
        const replyAction: EmAction = {
          id: MessageLongPressActions.reply,
          label: '引用',
          icon: 'reply',
          style: ActionStyle.Default,
          placement: ActionPlacement.Menu,
          perform: (): void => {
            ctx.closeMenu();
            const q: QuoteRef = {
              msgId: ctx.message.messageId,
              msgSender: ctx.message.from,
              msgType: ctx.message.type,
              msgPreview: emKit.renderMessageSummary(ctx.message),
            };
            emKit.setQuoteDraft(ctx.conversationId, q);
          },
        };
        return [replyAction];
      });
    },
  };
  return plugin;
}

// ── 2. 内置消息编辑插件 (builtin.edit) ────────────────────────────────────────

export function createBuiltinEditPlugin(_kit: EmKit): EmKitPlugin {
  const plugin: EmKitPlugin = {
    id: BuiltinPluginIds.edit,
    version: '0.4.2',
    builtin: true,
    install: (api: EmKitPluginApi): void => {
      // 消息状态区域展示「已编辑」角标
      api.registerMessageSlot(SlotIds.messageStatus, 'builtin.edit.badge', wrapBuilder(editedStatusBuilder), 10);

      // 长按菜单注入「编辑」动作（仅己方文本消息可见）
      api.registerMessageActionProvider('builtin.edit', (ctx: MessageActionContext): EmAction[] => {
        const canEdit = ctx.message.direction === MessageDirection.Send &&
          ctx.message.type === MessageType.Text;
        if (!canEdit) {
          return [];
        }
        const editAction: EmAction = {
          id: MessageLongPressActions.edit,
          label: '编辑',
          icon: 'edit',
          style: ActionStyle.Default,
          placement: ActionPlacement.Menu,
          perform: (): void => {
            ctx.closeMenu();
            emKit.requestEditMessage(ctx.message);
          },
        };
        return [editAction];
      });
    },
  };
  return plugin;
}

// ── 3. 内置消息置顶插件 (builtin.pin) ─────────────────────────────────────────

export function createBuiltinPinPlugin(_kit: EmKit): EmKitPlugin {
  const plugin: EmKitPlugin = {
    id: BuiltinPluginIds.pin,
    version: '0.4.2',
    builtin: true,
    install: (api: EmKitPluginApi): void => {
      api.registerPage(PageIds.pinnedMessages);

      // 聊天页顶部置顶横幅
      api.registerChatSlot(SlotIds.chatBanner, 'builtin.pin.banner', wrapBuilder(pinnedChatBannerBuilder), 10);

      // 默认绑定点击置顶横幅打开置顶消息列表页
      api.bindIntent(Intents.chatPinnedBannerTap, (payload: ChatPinnedBannerTapPayload): void => {
        const param: PinnedMessagesPageParam = {
          conversationId: payload.conversationId,
          type: payload.type,
        };
        emKit.pushNavPage(PageIds.pinnedMessages, param as Object);
      });

      // 长按菜单注入「置顶 / 取消置顶」动作
      api.registerMessageActionProvider('builtin.pin', (ctx: MessageActionContext): EmAction[] => {
        const isPinned = ctx.message.isPinned === true;
        const pinAction: EmAction = {
          id: MessageLongPressActions.pin,
          label: isPinned ? '取消置顶' : '置顶',
          icon: 'pin',
          style: ActionStyle.Default,
          placement: ActionPlacement.Menu,
          perform: (): void => {
            ctx.closeMenu();
            if (isPinned) {
              const unpinIn: MessageUnpinInput = { messageId: ctx.message.messageId };
              api.runOp(Ops.messageUnpin, unpinIn)
                .then((): void => {
                  const fb: FeedbackPayload = { kind: 'info', messageKey: 'unpinned' };
                  api.emitEvent(EventNames.feedback, fb as Object);
                })
                .catch((): void => {
                  const fb: FeedbackPayload = { kind: 'error', messageKey: 'unpin_failed' };
                  api.emitEvent(EventNames.feedback, fb as Object);
                });
            } else {
              const pinIn: MessagePinInput = { messageId: ctx.message.messageId };
              api.runOp(Ops.messagePin, pinIn)
                .then((): void => {
                  const fb: FeedbackPayload = { kind: 'info', messageKey: 'pinned' };
                  api.emitEvent(EventNames.feedback, fb as Object);
                })
                .catch((): void => {
                  const fb: FeedbackPayload = { kind: 'error', messageKey: 'pin_failed' };
                  api.emitEvent(EventNames.feedback, fb as Object);
                });
            }
          },
        };
        return [pinAction];
      });
    },
  };
  return plugin;
}

// ── 4. 内置消息转发与多选插件 (builtin.forward) ───────────────────────────────

export function createBuiltinForwardPlugin(kit: EmKit): EmKitPlugin {
  const plugin: EmKitPlugin = {
    id: BuiltinPluginIds.forward,
    version: '0.4.2',
    builtin: true,
    install: (api: EmKitPluginApi): void => {
      api.registerPage(PageIds.combineDetail);
      api.registerPage(PageIds.forwardTarget);

      // 全局注册 COMBINE 消息摘要（[聊天记录]）与合并转发卡片气泡渲染器
      api.registerMessageRenderer(MessageTypeIds.combine, (_msg: Message): string => '[聊天记录]');
      api.registerMessageBubbleRenderer(MessageTypeIds.combine, wrapBuilder(combineMessageBubbleBuilder));

      // 输入框下方多选操作栏
      api.registerChatSlot(
        SlotIds.composerBottom,
        'builtin.forward.multiSelectBar',
        wrapBuilder(multiSelectComposerBottomBuilder),
        10
      );

      // 默认绑定点击合并转发卡片打开聊天记录详情页
      api.bindIntent(Intents.messageCombineTap, (payload: MessageCombineTapPayload): void => {
        const param: CombineDetailPageParam = { messageId: payload.messageId };
        emKit.pushNavPage(PageIds.combineDetail, param as Object);
      });

      // 注册逐条转发流程 message.forwardFlow
      api.registerFlow(FlowNames.messageForwardFlow, new EmFlow([
        new Phase2PageStep(MessageForwardFlowSteps.selectTarget, kit, PageIds.forwardTarget),
        new Phase2FnStep(MessageForwardFlowSteps.forward, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageForwardFlowData;
          if (d.targets.length === 0) {
            return cancelResult;
          }
          const fwdIn: MessageForwardInput = {
            messageIds: d.messageIds,
            targets: d.targets,
          };
          await api.runOp(Ops.messageForward, fwdIn);
          return okResult(d);
        }),
      ]));

      // 注册合并转发流程 message.forwardCombineFlow
      api.registerFlow(FlowNames.messageForwardCombineFlow, new EmFlow([
        new Phase2PageStep(MessageForwardCombineFlowSteps.selectTarget, kit, PageIds.forwardTarget),
        new Phase2FnStep(MessageForwardCombineFlowSteps.forwardCombine, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageForwardCombineFlowData;
          if (d.targets.length === 0) {
            return cancelResult;
          }
          const combIn: MessageForwardCombineInput = {
            messageIds: d.messageIds,
            targets: d.targets,
            title: d.title,
            summary: d.summary,
            compatibleText: '[聊天记录]',
          };
          await api.runOp(Ops.messageForwardCombine, combIn);
          return okResult(d);
        }),
      ]));

      // 长按菜单注入「转发」与「多选」动作
      api.registerMessageActionProvider('builtin.forward', (ctx: MessageActionContext): EmAction[] => {
        const fwdAction: EmAction = {
          id: MessageLongPressActions.forward,
          label: '转发',
          icon: 'forward',
          style: ActionStyle.Default,
          placement: ActionPlacement.Menu,
          perform: (): void => {
            ctx.closeMenu();
            const param: ForwardTargetPageParam = {
              messageIds: [ctx.message.messageId],
              mode: 'single',
            };
            emKit.pushNavPage(PageIds.forwardTarget, param as Object);
          },
        };
        const multiAction: EmAction = {
          id: MessageLongPressActions.multiSelect,
          label: '多选',
          icon: 'multiSelect',
          style: ActionStyle.Default,
          placement: ActionPlacement.Menu,
          perform: (): void => {
            ctx.closeMenu();
            emKit.enterMultiSelect(ctx.conversationId, ctx.message.messageId);
          },
        };
        return [fwdAction, multiAction];
      });
    },
  };
  return plugin;
}

// ── 5. 内置消息举报插件 (builtin.report) ──────────────────────────────────────

export function createBuiltinReportPlugin(kit: EmKit): EmKitPlugin {
  const plugin: EmKitPlugin = {
    id: BuiltinPluginIds.report,
    version: '0.4.2',
    builtin: true,
    install: (api: EmKitPluginApi): void => {
      api.registerPage(PageIds.reportMessage);

      // 注册消息举报流程 message.reportFlow
      api.registerFlow(FlowNames.messageReportFlow, new EmFlow([
        new Phase2PageStep(MessageReportFlowSteps.fillReason, kit, PageIds.reportMessage),
        new Phase2FnStep(MessageReportFlowSteps.report, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageReportFlowData;
          if (d.tag === undefined || d.tag.length === 0) {
            return cancelResult;
          }
          const repIn: MessageReportInput = {
            messageId: d.messageId,
            tag: d.tag,
            reason: d.reason,
          };
          await api.runOp(Ops.messageReport, repIn);
          return okResult(d);
        }),
      ]));

      // 长按菜单注入「举报」动作
      api.registerMessageActionProvider('builtin.report', (ctx: MessageActionContext): EmAction[] => {
        const reportAction: EmAction = {
          id: MessageLongPressActions.report,
          label: '举报',
          icon: 'report',
          style: ActionStyle.Destructive,
          placement: ActionPlacement.Menu,
          perform: (): void => {
            ctx.closeMenu();
            const param: ReportMessagePageParam = { messageId: ctx.message.messageId };
            emKit.pushNavPage(PageIds.reportMessage, param as Object);
          },
        };
        return [reportAction];
      });
    },
  };
  return plugin;
}

/** 创建全部 5 个二期 Kit 内置插件 */
export function createPhase2BuiltinPlugins(kit: EmKit): EmKitPlugin[] {
  return [
    createBuiltinQuotePlugin(kit),
    createBuiltinEditPlugin(kit),
    createBuiltinPinPlugin(kit),
    createBuiltinForwardPlugin(kit),
    createBuiltinReportPlugin(kit),
  ];
}
