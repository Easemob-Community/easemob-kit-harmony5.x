// @emkit/harmony-reaction 表情回应插件核心实现（id: 'plugin.reaction'）：
// - 长按菜单顶部快捷表情栏（一键添加/取消常用表情回应）
// - 气泡下方回应胶囊（计数、己方高亮、点击切换、长按查看回应成员详情弹窗）
// - 消息长按动作「表情回应」

import {
  emKit,
  EmColors,
  EmKitPlugin,
  EmKitPluginApi,
  EmAction,
  ActionStyle,
  ActionPlacement,
  MessageSlotContext,
  MessageActionContext,
  ReactionDetailRequest,
  Ops,
  SlotIds,
  EventNames,
  MessageLongPressActions,
  Message,
  MessageDirection,
  ReactionItem,
  MessageReactionAddInput,
  MessageReactionRemoveInput,
  FeedbackPayload,
} from '@emkit/harmony';

/** 默认快捷表情回应列表 */
export const DEFAULT_REACTION_EMOJIS: string[] = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

/** 表情回应插件可选配置 */
export interface ReactionPluginOptions {
  /** 自定义快捷表情列表（默认 6 个常用表情） */
  emojis?: string[];
}

/** 供顶层 @Builder 读取的当前快捷表情列表 */
let activeQuickEmojis: string[] = DEFAULT_REACTION_EMOJIS.slice();

/** 切换某条消息的指定表情回应（已添加则移除，未添加则添加） */
function toggleMessageReaction(msg: Message, emoji: string): void {
  let alreadyAdded = false;
  if (msg.reactions !== undefined) {
    for (let i = 0; i < msg.reactions.length; i++) {
      if (msg.reactions[i].reaction === emoji && msg.reactions[i].isAddedBySelf) {
        alreadyAdded = true;
        break;
      }
    }
  }
  if (alreadyAdded) {
    const remIn: MessageReactionRemoveInput = {
      messageId: msg.messageId,
      reaction: emoji,
    };
    emKit.run(Ops.messageReactionRemove, remIn).catch((): void => {
      const fb: FeedbackPayload = { kind: 'error', messageKey: 'reaction_failed' };
      emKit.emitEvent(EventNames.feedback, fb as Object);
    });
  } else {
    const addIn: MessageReactionAddInput = {
      messageId: msg.messageId,
      reaction: emoji,
    };
    emKit.run(Ops.messageReactionAdd, addIn).catch((): void => {
      const fb: FeedbackPayload = { kind: 'error', messageKey: 'reaction_failed' };
      emKit.emitEvent(EventNames.feedback, fb as Object);
    });
  }
}

/** 判断当前用户是否已对某条消息添加了指定表情 */
function isSelfReacted(msg: Message, emoji: string): boolean {
  if (msg.reactions === undefined) {
    return false;
  }
  for (let i = 0; i < msg.reactions.length; i++) {
    if (msg.reactions[i].reaction === emoji && msg.reactions[i].isAddedBySelf) {
      return true;
    }
  }
  return false;
}

/** 长按菜单顶部快捷表情栏构建器 */
@Builder
function quickReactionBarBuilder(ctx: MessageSlotContext) {
  Row({ space: 6 }) {
    ForEach(activeQuickEmojis, (emoji: string) => {
      Stack({ alignContent: Alignment.Center }) {
        Text(emoji)
          .fontSize(20)
      }
      .layoutWeight(1)
      .height(36)
      .borderRadius(18)
      .backgroundColor(isSelfReacted(ctx.message, emoji) ? EmColors.brandSoft : EmColors.bg)
      .border({
        width: isSelfReacted(ctx.message, emoji) ? 1 : 0,
        color: EmColors.brand,
      })
      .onClick(() => {
        toggleMessageReaction(ctx.message, emoji);
      })
    }, (emoji: string): string => emoji)
  }
  .width('100%')
}

/** 气泡下方表情回应胶囊栏构建器（支持点击切换 + 长按查看回应成员详情弹窗） */
@Builder
function reactionPillsBottomBuilder(ctx: MessageSlotContext) {
  if (ctx.message.reactions !== undefined && ctx.message.reactions.length > 0) {
    // 去掉 .width('100%') 并按收发方向对齐，避免在父 Column maxWidth:'72%' 下撑破气泡横向溢出
    Flex({
      wrap: FlexWrap.Wrap,
      justifyContent: ctx.message.direction === MessageDirection.Send ? FlexAlign.End : FlexAlign.Start,
    }) {
      ForEach(ctx.message.reactions, (item: ReactionItem) => {
        Row({ space: 4 }) {
          Text(item.reaction)
            .fontSize(13)
          Text(String(item.count))
            .fontSize(11.5)
            .fontWeight(item.isAddedBySelf ? FontWeight.Bold : FontWeight.Normal)
            .fontColor(item.isAddedBySelf ? EmColors.brand : EmColors.muted)
        }
        .padding({ left: 8, right: 8, top: 3, bottom: 3 })
        .margin({ right: 6, top: 2 })
        .backgroundColor(item.isAddedBySelf ? EmColors.brandSoft : EmColors.surface)
        .borderRadius(12)
        .border({
          width: 0.8,
          color: item.isAddedBySelf ? EmColors.brand : EmColors.line,
        })
        .onClick(() => {
          toggleMessageReaction(ctx.message, item.reaction);
        })
        .gesture(
          LongPressGesture({ repeat: false })
            .onAction(() => {
              const req: ReactionDetailRequest = {
                messageId: ctx.message.messageId,
                reaction: item.reaction,
              };
              emKit.requestReactionDetail(req);
            })
        )
      }, (item: ReactionItem): string => item.reaction + '_' + String(item.count) + '_' + String(item.isAddedBySelf))

      // 快捷「详情」胶囊按钮：点击直接查看首个表情回应的成员列表
      Text('详情')
        .fontSize(11)
        .fontColor(EmColors.muted)
        .padding({ left: 7, right: 7, top: 4, bottom: 4 })
        .margin({ top: 2 })
        .backgroundColor(EmColors.surface)
        .borderRadius(12)
        .border({ width: 0.6, color: EmColors.line })
        .onClick(() => {
          if (ctx.message.reactions !== undefined && ctx.message.reactions.length > 0) {
            const req: ReactionDetailRequest = {
              messageId: ctx.message.messageId,
              reaction: ctx.message.reactions[0].reaction,
            };
            emKit.requestReactionDetail(req);
          }
        })
    }
  }
}

/** 创建表情回应外部插件（id: 'plugin.reaction'） */
export function createReactionPlugin(options?: ReactionPluginOptions): EmKitPlugin {
  if (options !== undefined && options.emojis !== undefined && options.emojis.length > 0) {
    activeQuickEmojis = options.emojis.slice();
  } else {
    activeQuickEmojis = DEFAULT_REACTION_EMOJIS.slice();
  }

  const plugin: EmKitPlugin = {
    id: 'plugin.reaction',
    version: '0.4.3',
    requiresKitVersion: '0.4.0',
    install: (api: EmKitPluginApi): void => {
      // 1. 注册长按菜单顶部快捷表情栏
      api.registerQuickReactionBar(wrapBuilder(quickReactionBarBuilder));

      // 2. 注册气泡下方表情回应胶囊（order = 10，与话题/译文卡片有序叠加不覆盖）
      api.registerMessageSlot(
        SlotIds.messageBubbleBottom,
        'plugin.reaction.pills',
        wrapBuilder(reactionPillsBottomBuilder),
        10
      );

      // 3. 注册长按菜单「回应 👍」快捷动作
      api.registerMessageActionProvider('plugin.reaction', (ctx: MessageActionContext): EmAction[] => {
        const defaultEmoji = activeQuickEmojis.length > 0 ? activeQuickEmojis[0] : '👍';
        const reactAction: EmAction = {
          id: MessageLongPressActions.reaction,
          label: '回应 ' + defaultEmoji,
          icon: 'reaction',
          style: ActionStyle.Primary,
          placement: ActionPlacement.Menu,
          perform: (): void => {
            ctx.closeMenu();
            toggleMessageReaction(ctx.message, defaultEmoji);
          },
        };
        return [reactAction];
      });
    },
  };
  return plugin;
}
