// 会话列表页：订阅 DataLayer 会话列表，支持置顶/免打扰标识、未读数、长按菜单与 @Builder 插槽

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import {
  Ops,
  Intents,
  Conversation,
  ConversationType,
  ConversationTapPayload,
  ConversationLongPressPayload,
  ConversationLoadListInput,
  ConversationSetPinnedInput,
  ConversationSetMutedInput,
  ConversationDeleteInput,
} from '../catalog/Catalog';

/** 默认空插槽构建器 */
@Builder
function emptyTrailingBuilder(_conv: Conversation) {}

/**
 * ConversationListPage — 会话列表组件（可嵌入宿主 Tab，也可作为 NavDestination 使用）
 */
@Component
export struct ConversationListPage {
  /** 会话项右侧扩展插槽（对应 SlotIds.conversationItemTrailing） */
  @BuilderParam itemTrailingSlot: (conv: Conversation) => void = emptyTrailingBuilder;
  /** 点击某条会话的直接回调（若宿主未绑定 Intents.conversationTap 时触发） */
  onSelectConversation?: (conv: Conversation) => void = undefined;
  /** 点击新建聊天入口回调 */
  onNewChatTap?: () => void = undefined;
  /** 点击新建群聊入口回调 */
  onCreateGroupTap?: () => void = undefined;

  @State private _conversations: Conversation[] = [];
  @State private _activeActionConv: Conversation | null = null;
  private _unsub: (() => void) | null = null;

  aboutToAppear(): void {
    this._unsub = emKitSdk.dataLayer.subscribeConversations((items: Conversation[]): void => {
      this._conversations = items;
    });
    // 尝试拉取最新会话列表
    const loadInput: ConversationLoadListInput = {};
    emKit.run(Ops.conversationLoadList, loadInput).catch((): void => {});
  }

  aboutToDisappear(): void {
    if (this._unsub !== null) {
      this._unsub();
      this._unsub = null;
    }
  }

  private _previewText(conv: Conversation): string {
    if (conv.lastMessage === undefined) {
      return '暂无消息';
    }
    return emKit.renderMessageSummary(conv.lastMessage);
  }

  private _displayName(conv: Conversation): string {
    if (conv.name !== undefined && conv.name.length > 0) {
      return conv.name;
    }
    return conv.conversationId;
  }

  build() {
    Column() {
      // 顶部标题栏
      Row() {
        Text('会话')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
        Blank()
        Button('新建聊天')
          .fontSize(13)
          .height(32)
          .margin({ right: 8 })
          .onClick(() => {
            emKit.intents.emit(Intents.conversationsNewChatTap, undefined);
            if (this.onNewChatTap !== undefined) {
              this.onNewChatTap();
            }
          })
        Button('建群')
          .fontSize(13)
          .height(32)
          .onClick(() => {
            emKit.intents.emit(Intents.conversationsCreateGroupTap, undefined);
            if (this.onCreateGroupTap !== undefined) {
              this.onCreateGroupTap();
            }
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .backgroundColor('#FFFFFF')

      Divider().color('#E5E7EB')

      // 会话操作条（长按某条会话时展示快捷操作）
      if (this._activeActionConv !== null) {
        Row({ space: 8 }) {
          Text('操作: ' + this._displayName(this._activeActionConv))
            .fontSize(12)
            .fontColor('#4B5563')
            .maxLines(1)
            .layoutWeight(1)
          Button(this._activeActionConv.isPinned ? '取消置顶' : '置顶')
            .fontSize(12)
            .height(28)
            .onClick(() => {
              const target = this._activeActionConv;
              if (target !== null) {
                const pinIn: ConversationSetPinnedInput = {
                  conversationId: target.conversationId,
                  type: target.type,
                  pinned: !target.isPinned,
                };
                emKit.run(Ops.conversationSetPinned, pinIn).catch((): void => {});
              }
              this._activeActionConv = null;
            })
          Button(this._activeActionConv.isMuted ? '取消免打扰' : '免打扰')
            .fontSize(12)
            .height(28)
            .onClick(() => {
              const target = this._activeActionConv;
              if (target !== null) {
                const muteIn: ConversationSetMutedInput = {
                  conversationId: target.conversationId,
                  type: target.type,
                  muted: !target.isMuted,
                };
                emKit.run(Ops.conversationSetMuted, muteIn).catch((): void => {});
              }
              this._activeActionConv = null;
            })
          Button('删除')
            .fontSize(12)
            .height(28)
            .backgroundColor('#EF4444')
            .onClick(() => {
              const target = this._activeActionConv;
              if (target !== null) {
                const delIn: ConversationDeleteInput = {
                  conversationId: target.conversationId,
                  type: target.type,
                  deleteMessages: true,
                };
                emKit.run(Ops.conversationDelete, delIn).catch((): void => {});
              }
              this._activeActionConv = null;
            })
          Button('关闭')
            .fontSize(12)
            .height(28)
            .backgroundColor('#9CA3AF')
            .onClick(() => {
              this._activeActionConv = null;
            })
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .backgroundColor('#F3F4F6')
      }

      if (this._conversations.length === 0) {
        Column() {
          Text('暂无会话')
            .fontSize(15)
            .fontColor('#9CA3AF')
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this._conversations, (conv: Conversation) => {
            ListItem() {
              Row({ space: 12 }) {
                // 头像占位
                Stack() {
                  Text(conv.type === ConversationType.Group ? '群' : '聊')
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#FFFFFF')
                }
                .width(44)
                .height(44)
                .borderRadius(22)
                .backgroundColor(conv.type === ConversationType.Group ? '#10B981' : '#2563EB')

                // 标题与最新消息摘要
                Column({ space: 4 }) {
                  Row({ space: 6 }) {
                    Text(this._displayName(conv))
                      .fontSize(16)
                      .fontWeight(FontWeight.Medium)
                      .fontColor('#111827')
                      .maxLines(1)
                    if (conv.isPinned) {
                      Text('置顶')
                        .fontSize(10)
                        .fontColor('#2563EB')
                        .backgroundColor('#DBEAFE')
                        .padding({ left: 4, right: 4, top: 2, bottom: 2 })
                        .borderRadius(4)
                    }
                    if (conv.isMuted) {
                      Text('免打扰')
                        .fontSize(10)
                        .fontColor('#6B7280')
                        .backgroundColor('#E5E7EB')
                        .padding({ left: 4, right: 4, top: 2, bottom: 2 })
                        .borderRadius(4)
                    }
                  }
                  Text(this._previewText(conv))
                    .fontSize(13)
                    .fontColor('#6B7280')
                    .maxLines(1)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                // 未读红点
                if (conv.unreadCount > 0) {
                  Text(conv.unreadCount > 99 ? '99+' : String(conv.unreadCount))
                    .fontSize(11)
                    .fontColor('#FFFFFF')
                    .backgroundColor(conv.isMuted ? '#9CA3AF' : '#EF4444')
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .borderRadius(10)
                }

                // 开放右侧插槽（SlotIds.conversationItemTrailing）
                this.itemTrailingSlot(conv)
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 12, bottom: 12 })
              .backgroundColor(conv.isPinned ? '#F9FAFB' : '#FFFFFF')
              .onClick(() => {
                const payload: ConversationTapPayload = {
                  conversationId: conv.conversationId,
                  type: conv.type,
                };
                emKit.intents.emit(Intents.conversationTap, payload);
                if (this.onSelectConversation !== undefined) {
                  this.onSelectConversation(conv);
                }
              })
              .gesture(
                LongPressGesture({ repeat: false })
                  .onAction(() => {
                    this._activeActionConv = conv;
                    const payload: ConversationLongPressPayload = {
                      conversationId: conv.conversationId,
                      type: conv.type,
                    };
                    emKit.intents.emit(Intents.conversationLongPress, payload);
                  })
              )
            }
          }, (conv: Conversation): string => conv.type + ':' + conv.conversationId)
        }
        .divider({ strokeWidth: 0.5, color: '#F3F4F6', startMargin: 72, endMargin: 16 })
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }
}
