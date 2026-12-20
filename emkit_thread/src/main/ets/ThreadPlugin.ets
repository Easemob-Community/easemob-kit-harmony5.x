// @emkit/harmony-thread 群话题外部插件核心实现（id: 'plugin.thread'）：
// - 注册 PageIds.threadList（ThreadListPage）与 PageIds.threadChat（ThreadChatPage）页面构建器
// - 注册 SlotIds.messageBubbleBottom 群消息话题入口条（order = 20，与表情回应/译文卡片有序叠加）
// - 注册群消息长按动作「创建话题 / 进入话题」
// - 注册群详情页「群话题」入口
// - 注册 FlowNames.threadCreateFlow 与默认意图路由

import {
  emKit,
  EmFlow,
  FlowCtx,
  StepDef,
  StepResult,
  okResult,
  EmColors,
  EmKitPlugin,
  EmKitPluginApi,
  EmAction,
  ActionStyle,
  ActionPlacement,
  MessageSlotContext,
  MessageActionContext,
  GroupDetailActionContext,
  Ops,
  CatalogIntents,
  PageIds,
  SlotIds,
  FlowNames,
  ThreadCreateFlowSteps,
  MessageLongPressActions,
  GroupDetailActionsActions,
  ConversationType,
  ThreadCreateInput,
  ThreadCreateFlowData,
  MessageThreadTapPayload,
  GroupDetailThreadsTapPayload,
  ThreadListPageParam,
  ThreadChatPageParam,
} from '@emkit/harmony';
import { ThreadListPageBuilder } from './ThreadListPage';
import { ThreadChatPageBuilder } from './ThreadChatPage';

/** 话题流程函数步骤包装类 */
class ThreadFnStep implements StepDef {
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

/** 气泡下方群话题入口条构建器（SlotIds.messageBubbleBottom，order = 20） */
@Builder
function threadEntryBottomBuilder(ctx: MessageSlotContext) {
  if (ctx.message.threadInfo !== undefined) {
    Row({ space: 6 }) {
      Text('# ' + ctx.message.threadInfo.threadName)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(EmColors.brand)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        // 使用 flexShrink(1) 配合自适应宽度，避免在父 Column maxWidth:'72%' 下撑破气泡宽度
        .flexShrink(1)

      Text(String(ctx.message.threadInfo.messageCount) + ' 条回复 ›')
        .fontSize(11.5)
        .fontColor(EmColors.muted)
    }
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .backgroundColor(EmColors.surface)
    .borderRadius(10)
    .border({ width: 0.6, color: EmColors.line })
    .onClick(() => {
      if (ctx.message.threadInfo !== undefined) {
        const payload: MessageThreadTapPayload = {
          groupId: ctx.conversationId,
          threadId: ctx.message.threadInfo.threadId,
          messageId: ctx.message.messageId,
        };
        emKit.intents.emit(CatalogIntents.messageThreadTap, payload);
      }
    })
  }
}

/** 创建群话题独立外部插件（id: 'plugin.thread'） */
export function createThreadPlugin(): EmKitPlugin {
  const plugin: EmKitPlugin = {
    id: 'plugin.thread',
    version: '0.4.1',
    requiresKitVersion: '0.4.0',
    install: (api: EmKitPluginApi): void => {
      // 1. 动态注册两个话题页面构建器（宿主 EmKitPageBuilder 自动分发，无需反向依赖）
      api.registerPageBuilder(PageIds.threadList, wrapBuilder(ThreadListPageBuilder));
      api.registerPageBuilder(PageIds.threadChat, wrapBuilder(ThreadChatPageBuilder));

      // 2. 注册气泡下方话题入口条（order = 20）
      api.registerMessageSlot(
        SlotIds.messageBubbleBottom,
        'plugin.thread.entry',
        wrapBuilder(threadEntryBottomBuilder),
        20
      );

      // 3. 绑定意图：打开群话题列表页 / 进入话题聊天页
      api.bindIntent(CatalogIntents.groupDetailThreadsTap, (payload: GroupDetailThreadsTapPayload): void => {
        const param: ThreadListPageParam = { groupId: payload.groupId };
        emKit.pushNavPage(PageIds.threadList, param as Object);
      });

      api.bindIntent(CatalogIntents.messageThreadTap, (payload: MessageThreadTapPayload): void => {
        const param: ThreadChatPageParam = {
          groupId: payload.groupId,
          threadId: payload.threadId,
          messageId: payload.messageId,
        };
        emKit.pushNavPage(PageIds.threadChat, param as Object);
      });

      // 4. 注册创建话题流程 FlowNames.threadCreateFlow
      api.registerFlow(FlowNames.threadCreateFlow, new EmFlow([
        new ThreadFnStep(ThreadCreateFlowSteps.create, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as ThreadCreateFlowData;
          const createIn: ThreadCreateInput = {
            groupId: d.groupId,
            messageId: d.messageId,
            name: d.name !== undefined && d.name.length > 0 ? d.name : '新话题',
          };
          const out = await api.runOp(Ops.threadCreate, createIn);
          d.threadId = out.thread.threadId;
          return okResult(d);
        }),
        new ThreadFnStep(ThreadCreateFlowSteps.openThread, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as ThreadCreateFlowData;
          if (d.threadId !== undefined && d.threadId.length > 0) {
            const param: ThreadChatPageParam = {
              groupId: d.groupId,
              threadId: d.threadId,
              messageId: d.messageId,
              threadName: d.name,
            };
            emKit.pushNavPage(PageIds.threadChat, param as Object);
          }
          return okResult(d);
        }),
      ]));

      // 5. 注册群消息长按动作「创建话题 / 进入话题」（仅群聊消息可见）
      api.registerMessageActionProvider('plugin.thread', (ctx: MessageActionContext): EmAction[] => {
        if (ctx.conversationType !== ConversationType.Group) {
          return [];
        }
        const existingThread = ctx.message.threadInfo;
        const threadAction: EmAction = {
          id: MessageLongPressActions.thread,
          label: existingThread !== undefined ? '进入话题' : '话题',
          icon: 'thread',
          style: ActionStyle.Default,
          placement: ActionPlacement.Menu,
          perform: (): void => {
            ctx.closeMenu();
            if (existingThread !== undefined) {
              const payload: MessageThreadTapPayload = {
                groupId: ctx.conversationId,
                threadId: existingThread.threadId,
                messageId: ctx.message.messageId,
              };
              emKit.intents.emit(CatalogIntents.messageThreadTap, payload);
            } else {
              const summary = emKit.renderMessageSummary(ctx.message);
              const title = summary.length > 14 ? (summary.slice(0, 14) + '…') : (summary.length > 0 ? summary : '新话题');
              const createIn: ThreadCreateInput = {
                groupId: ctx.conversationId,
                messageId: ctx.message.messageId,
                name: title,
              };
              api.runOp(Ops.threadCreate, createIn)
                .then((res): void => {
                  const param: ThreadChatPageParam = {
                    groupId: ctx.conversationId,
                    threadId: res.thread.threadId,
                    messageId: ctx.message.messageId,
                    threadName: res.thread.threadName,
                  };
                  emKit.pushNavPage(PageIds.threadChat, param as Object);
                })
                .catch((): void => {});
            }
          },
        };
        return [threadAction];
      });

      // 6. 注册群详情页「群话题」入口
      api.registerGroupDetailActionProvider('plugin.thread', (ctx: GroupDetailActionContext): EmAction[] => {
        const entry: EmAction = {
          id: GroupDetailActionsActions.thread,
          label: '群话题',
          icon: 'thread',
          style: ActionStyle.Default,
          subtitle: '查看子区讨论',
          perform: (): void => {
            const payload: GroupDetailThreadsTapPayload = { groupId: ctx.groupId };
            emKit.intents.emit(CatalogIntents.groupDetailThreadsTap, payload);
          },
        };
        return [entry];
      });
    },
  };
  return plugin;
}
