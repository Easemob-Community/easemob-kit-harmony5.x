// 聊天页（单聊、群聊通用）：消息列表、7 种一期消息气泡、文本/加号输入栏与 @Builder 插槽

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import {
  Ops,
  Intents,
  ConversationType,
  Message,
  MessageType,
  MessageStatus,
  MessageDirection,
  ChatInfoTapPayload,
  MessageLongPressPayload,
  MessageLoadHistoryInput,
  ConversationMarkReadInput,
  MessageSendInput,
  MessageRecallInput,
  MessageDeleteInput,
  MessageResendInput,
} from '../catalog/Catalog';
import { ChatPageParam } from './PageParams';
import { ComposerPlusPanel } from './ComposerPlusPanel';

@Builder
function emptySlotBuilder() {}

@Builder
function emptyMsgSlotBuilder(_msg: Message) {}

/**
 * ChatPage — 聊天页（NavDestination，支持 6 个扩展插槽）
 */
@Component
export struct ChatPage {
  /** 聊天页顶部横幅插槽（SlotIds.chatBanner） */
  @BuilderParam bannerSlot: () => void = emptySlotBuilder;
  /** 输入框上方插槽（SlotIds.composerTop） */
  @BuilderParam composerTopSlot: () => void = emptySlotBuilder;
  /** 输入框下方插槽（SlotIds.composerBottom） */
  @BuilderParam composerBottomSlot: () => void = emptySlotBuilder;
  /** 消息气泡上方插槽（SlotIds.messageBubbleTop） */
  @BuilderParam bubbleTopSlot: (msg: Message) => void = emptyMsgSlotBuilder;
  /** 消息气泡下方插槽（SlotIds.messageBubbleBottom） */
  @BuilderParam bubbleBottomSlot: (msg: Message) => void = emptyMsgSlotBuilder;
  /** 消息状态区域插槽（SlotIds.messageStatus） */
  @BuilderParam messageStatusSlot: (msg: Message) => void = emptyMsgSlotBuilder;

  @State private _conversationId: string = '';
  @State private _convType: ConversationType = ConversationType.Single;
  @State private _title: string = '聊天';
  @State private _messages: Message[] = [];
  @State private _inputText: string = '';
  @State private _showPlusPanel: boolean = false;
  @State private _selectedMsg: Message | null = null;

  private _unsub: (() => void) | null = null;

  private _initChat(param: ChatPageParam): void {
    this._conversationId = param.conversationId;
    this._convType = param.type;
    this._title = (param.title !== undefined && param.title.length > 0) ? param.title : param.conversationId;

    if (this._unsub !== null) {
      this._unsub();
    }
    this._unsub = emKitSdk.dataLayer.subscribeMessages(
      this._convType,
      this._conversationId,
      (items: Message[]): void => {
        this._messages = items;
      }
    );

    // 拉取历史消息并清除未读数
    const histIn: MessageLoadHistoryInput = {
      conversationId: this._conversationId,
      type: this._convType,
      limit: 20,
    };
    emKit.run(Ops.messageLoadHistory, histIn).catch((): void => {});

    const readIn: ConversationMarkReadInput = {
      conversationId: this._conversationId,
      type: this._convType,
    };
    emKit.run(Ops.conversationMarkRead, readIn).catch((): void => {});
  }

  aboutToDisappear(): void {
    if (this._unsub !== null) {
      this._unsub();
      this._unsub = null;
    }
  }

  private _sendText(): void {
    const content = this._inputText.trim();
    if (content.length === 0 || this._conversationId.length === 0) {
      return;
    }
    this._inputText = '';
    const now = Date.now();
    const ext: Record<string, string> = {};
    const msg: Message = {
      messageId: '',
      localId: 'local_' + String(now),
      conversationId: this._conversationId,
      conversationType: this._convType,
      from: emKitSdk.currentUserId,
      to: this._conversationId,
      type: MessageType.Text,
      text: content,
      timestamp: now,
      localTimestamp: now,
      status: MessageStatus.Sending,
      direction: MessageDirection.Send,
      ext: ext,
    };
    const sendIn: MessageSendInput = { message: msg };
    emKit.run(Ops.messageSend, sendIn).catch((): void => {});
  }

  private _statusLabel(status: MessageStatus): string {
    if (status === MessageStatus.Sending) {
      return '发送中';
    }
    if (status === MessageStatus.Failed) {
      return '失败(点重发)';
    }
    return '';
  }

  build() {
    NavDestination() {
      Column() {
        // 顶部横幅插槽
        this.bannerSlot()

        // 选中消息快捷操作栏（撤回 / 删除）
        if (this._selectedMsg !== null) {
          Row({ space: 8 }) {
            Text('消息操作')
              .fontSize(12)
              .fontColor('#4B5563')
              .layoutWeight(1)
            if (this._selectedMsg.direction === MessageDirection.Send) {
              Button('撤回')
                .fontSize(12)
                .height(28)
                .onClick(() => {
                  const m = this._selectedMsg;
                  if (m !== null) {
                    const recallIn: MessageRecallInput = { messageId: m.messageId };
                    emKit.run(Ops.messageRecall, recallIn).catch((): void => {});
                  }
                  this._selectedMsg = null;
                })
            }
            Button('删除')
              .fontSize(12)
              .height(28)
              .backgroundColor('#EF4444')
              .onClick(() => {
                const m = this._selectedMsg;
                if (m !== null) {
                  const delIn: MessageDeleteInput = { messageId: m.messageId };
                  emKit.run(Ops.messageDelete, delIn).catch((): void => {});
                }
                this._selectedMsg = null;
              })
            Button('关闭')
              .fontSize(12)
              .height(28)
              .backgroundColor('#9CA3AF')
              .onClick(() => {
                this._selectedMsg = null;
              })
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor('#F3F4F6')
        }

        // 消息列表区域
        List({ space: 10 }) {
          ForEach(this._messages, (msg: Message) => {
            ListItem() {
              Column({ space: 4 }) {
                this.bubbleTopSlot(msg)

                Row({ space: 8 }) {
                  if (msg.direction === MessageDirection.Send) {
                    Blank()
                    // 状态指示（支持点击失败重发）
                    if (this._statusLabel(msg.status).length > 0) {
                      Text(this._statusLabel(msg.status))
                        .fontSize(11)
                        .fontColor(msg.status === MessageStatus.Failed ? '#EF4444' : '#9CA3AF')
                        .onClick(() => {
                          if (msg.status === MessageStatus.Failed) {
                            const resendIn: MessageResendInput = { messageId: msg.messageId };
                            emKit.run(Ops.messageResend, resendIn).catch((): void => {});
                          }
                        })
                    }
                    this.messageStatusSlot(msg)
                  }

                  // 消息气泡内容
                  Column({ space: 2 }) {
                    if (msg.direction === MessageDirection.Receive && this._convType === ConversationType.Group) {
                      Text(msg.from)
                        .fontSize(11)
                        .fontColor('#6B7280')
                    }
                    Text(emKit.renderMessageSummary(msg))
                      .fontSize(15)
                      .fontColor(msg.direction === MessageDirection.Send ? '#FFFFFF' : '#111827')
                  }
                  .alignItems(HorizontalAlign.Start)
                  .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                  .borderRadius(12)
                  .backgroundColor(msg.direction === MessageDirection.Send ? '#2563EB' : '#FFFFFF')
                  .constraintSize({ maxWidth: '75%' })
                  .gesture(
                    LongPressGesture({ repeat: false })
                      .onAction(() => {
                        this._selectedMsg = msg;
                        const payload: MessageLongPressPayload = { messageId: msg.messageId };
                        emKit.intents.emit(Intents.messageLongPress, payload);
                      })
                  )

                  if (msg.direction === MessageDirection.Receive) {
                    Blank()
                  }
                }
                .width('100%')

                this.bubbleBottomSlot(msg)
              }
              .width('100%')
              .padding({ left: 12, right: 12 })
            }
          }, (msg: Message): string => msg.messageId.length > 0 ? msg.messageId : msg.localId)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ top: 12, bottom: 12 })
        .backgroundColor('#F3F4F6')

        // 输入框上方插槽
        this.composerTopSlot()

        // 底部输入栏
        Row({ space: 8 }) {
          Button('+')
            .width(36)
            .height(36)
            .fontSize(18)
            .backgroundColor('#E5E7EB')
            .fontColor('#111827')
            .onClick(() => {
              this._showPlusPanel = !this._showPlusPanel;
            })

          TextInput({ placeholder: '输入消息…', text: this._inputText })
            .layoutWeight(1)
            .height(38)
            .backgroundColor('#F3F4F6')
            .borderRadius(8)
            .onChange((v: string) => {
              this._inputText = v;
            })
            .onSubmit(() => {
              this._sendText();
            })

          Button('发送')
            .height(36)
            .fontSize(14)
            .onClick(() => {
              this._sendText();
            })
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .backgroundColor('#FFFFFF')

        // 输入框下方插槽
        this.composerBottomSlot()

        // 加号分页网格面板
        if (this._showPlusPanel) {
          ComposerPlusPanel({
            conversationId: this._conversationId,
            conversationType: this._convType,
            onActionTriggered: (): void => {
              this._showPlusPanel = false;
            },
          })
        }
      }
      .width('100%')
      .height('100%')
    }
    .title(this._title)
    .menus([
      {
        value: '详情',
        action: (): void => {
          const payload: ChatInfoTapPayload = {
            conversationId: this._conversationId,
            type: this._convType,
          };
          emKit.intents.emit(Intents.chatInfoTap, payload);
        },
      },
    ])
    .onReady((ctx: NavDestinationContext) => {
      const p = ctx.pathInfo.param as ChatPageParam;
      if (p !== undefined && p !== null) {
        this._initChat(p);
      }
    })
  }
}

@Builder
export function ChatPageBuilder() {
  ChatPage()
}
