// 聊天页（单聊、群聊通用，对齐设计稿翡翠绿主题）：
// - 键盘避让（搭配 EntryAbility KeyboardAvoidMode.RESIZE + 列表自动滚到底部）
// - 左右圆角彩色头像 + 翡翠绿/白底微直角气泡
// - 长按弹消息菜单：复制（写入系统剪贴板）、撤回（仅自己发送）、删除（二次确认）、翻译占位（发出 feature.unavailable）
// - 底部输入栏：语音切换按钮 + 圆角输入框 + 表情面板 + 动态「+」或翡翠绿「发送」按钮
// - 保留全部 6 个 @BuilderParam 扩展插槽

import pasteboard from '@ohos.pasteboard';
import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import {
  Ops,
  Intents,
  FlowNames,
  EventNames,
  FeatureIds,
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
  MessageSendVoiceFlowData,
  MessageRecallInput,
  MessageDeleteInput,
  MessageResendInput,
  FeatureUnavailablePayload,
  FeedbackPayload,
} from '../catalog/Catalog';
import { ChatPageParam } from './PageParams';
import { ComposerPlusPanel } from './ComposerPlusPanel';
import { EmColors, emAvatarColor, emAvatarInitial, emFormatTime } from '../theme/EmTheme';

@Builder
function emptySlotBuilder() {}

@Builder
function emptyMsgSlotBuilder(_msg: Message) {}

/** 内置常用表情快捷列表 */
const QUICK_EMOJIS: string[] = [
  '😀', '😁', '😂', '🤣', '😊', '😍', '🥰', '😎',
  '🤔', '😮', '😢', '😡', '👍', '👏', '🙏', '🎉',
  '❤️', '🔥', '✅', '👌', '🤝', '💪', '🌟', '☕',
];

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
  @State private _voiceMode: boolean = false;
  @State private _showEmojiPanel: boolean = false;
  @State private _showPlusPanel: boolean = false;
  @State private _selectedMsg: Message | null = null;

  private _listScroller: Scroller = new Scroller();
  private _unsub: (() => void) | null = null;

  /** 初始化聊天会话并拉取历史消息、清除未读数 */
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
        if (items.length > 0) {
          setTimeout((): void => {
            this._listScroller.scrollToIndex(items.length - 1);
          }, 50);
        }
      }
    );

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

  /** 发送文本消息 */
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

  /** 复制消息文本到系统剪贴板并发出 feedback 事件 */
  private _copyMessage(msg: Message): void {
    const text = msg.text !== undefined && msg.text.length > 0 ? msg.text : emKit.renderMessageSummary(msg);
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setData(data).catch((): void => {});
    } catch (_e) {
      // 模拟器无剪贴板服务时静默降级
    }
    const fb: FeedbackPayload = { kind: 'copied', messageKey: 'copied' };
    emKit.emitEvent(EventNames.feedback, fb as Object);
  }

  /** 二次确认后撤回消息 */
  private _confirmRecallMessage(msg: Message): void {
    AlertDialog.show({
      title: '撤回消息',
      message: '确认撤回这条消息吗？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        fontColor: EmColors.muted,
        action: (): void => {},
      },
      secondaryButton: {
        value: '确认撤回',
        fontColor: EmColors.danger,
        action: (): void => {
          const recallIn: MessageRecallInput = { messageId: msg.messageId };
          emKit.run(Ops.messageRecall, recallIn).catch((): void => {
            const fb: FeedbackPayload = { kind: 'error', messageKey: 'recall_failed' };
            emKit.emitEvent(EventNames.feedback, fb as Object);
          });
        },
      },
    });
  }

  /** 二次确认后删除消息 */
  private _confirmDeleteMessage(msg: Message): void {
    AlertDialog.show({
      title: '删除消息',
      message: '确认删除这条消息吗？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        fontColor: EmColors.muted,
        action: (): void => {},
      },
      secondaryButton: {
        value: '确认删除',
        fontColor: EmColors.danger,
        action: (): void => {
          const delIn: MessageDeleteInput = { messageId: msg.messageId };
          emKit.run(Ops.messageDelete, delIn).catch((): void => {});
        },
      },
    });
  }

  /** 触发后续期翻译占位事件 */
  private _triggerTranslateUnavailable(): void {
    const payload: FeatureUnavailablePayload = { feature: FeatureIds.messageTranslate };
    emKit.emitEvent(EventNames.featureUnavailable, payload as Object);
  }

  /** 获取消息状态文案 */
  private _statusLabel(status: MessageStatus): string {
    if (status === MessageStatus.Sending) {
      return '发送中';
    }
    if (status === MessageStatus.Failed) {
      return '重发';
    }
    return '';
  }

  /** 判断是否需要展示时间分割条（与上一条消息间隔超过 5 分钟） */
  private _shouldShowTime(idx: number): boolean {
    if (idx === 0) {
      return true;
    }
    const prev = this._messages[idx - 1];
    const curr = this._messages[idx];
    return (curr.timestamp - prev.timestamp) > 5 * 60 * 1000;
  }

  /** 获取头像标识 ID */
  private _avatarUserId(msg: Message): string {
    if (msg.direction === MessageDirection.Send) {
      return emKitSdk.currentUserId.length > 0 ? emKitSdk.currentUserId : '我';
    }
    return msg.from.length > 0 ? msg.from : this._conversationId;
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Center }) {
        Column() {
          // 顶部横幅插槽
          this.bannerSlot()

          // 消息列表区域
          List({ space: 12, scroller: this._listScroller }) {
            ForEach(this._messages, (msg: Message, idx: number) => {
              ListItem() {
                Column({ space: 6 }) {
                  // 时间分隔标签
                  if (this._shouldShowTime(idx) && msg.timestamp > 0) {
                    Text(emFormatTime(msg.timestamp))
                      .fontSize(11)
                      .fontColor(EmColors.muted)
                      .backgroundColor('#E7ECEA')
                      .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                      .borderRadius(8)
                      .margin({ top: 4, bottom: 2 })
                  }

                  this.bubbleTopSlot(msg)

                  Row({ space: 8 }) {
                    // 接收方：左侧彩色圆角头像
                    if (msg.direction === MessageDirection.Receive) {
                      Stack() {
                        Text(emAvatarInitial(this._avatarUserId(msg)))
                          .fontSize(14)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(EmColors.surface)
                      }
                      .width(38)
                      .height(38)
                      .borderRadius(10)
                      .backgroundColor(emAvatarColor(this._avatarUserId(msg)))
                    }

                    // 发送方：左侧占位 + 状态指示
                    if (msg.direction === MessageDirection.Send) {
                      Blank()
                      if (this._statusLabel(msg.status).length > 0) {
                        Text(this._statusLabel(msg.status))
                          .fontSize(11)
                          .fontColor(msg.status === MessageStatus.Failed ? EmColors.danger : EmColors.muted)
                          .padding({ right: 2 })
                          .onClick(() => {
                            if (msg.status === MessageStatus.Failed) {
                              const resendIn: MessageResendInput = { messageId: msg.messageId };
                              emKit.run(Ops.messageResend, resendIn).catch((): void => {});
                            }
                          })
                      }
                      this.messageStatusSlot(msg)
                    }

                    // 消息内容区（群聊接收方显示发送者昵称/ID + 微直角气泡）
                    Column({ space: 3 }) {
                      if (msg.direction === MessageDirection.Receive && this._convType === ConversationType.Group) {
                        Text(msg.from)
                          .fontSize(11)
                          .fontColor(EmColors.muted)
                          .padding({ left: 2 })
                      }

                      Column() {
                        Text(emKit.renderMessageSummary(msg))
                          .fontSize(15)
                          .lineHeight(21)
                          .fontColor(msg.direction === MessageDirection.Send ? EmColors.surface : EmColors.ink)
                      }
                      .alignItems(HorizontalAlign.Start)
                      .padding({ left: 13, right: 13, top: 9, bottom: 9 })
                      .borderRadius(
                        msg.direction === MessageDirection.Send
                          ? { topLeft: 14, topRight: 4, bottomLeft: 14, bottomRight: 14 }
                          : { topLeft: 4, topRight: 14, bottomLeft: 14, bottomRight: 14 }
                      )
                      .backgroundColor(msg.direction === MessageDirection.Send ? EmColors.brand : EmColors.surface)
                      .border(
                        msg.direction === MessageDirection.Receive
                          ? { width: 0.5, color: EmColors.line }
                          : { width: 0, color: Color.Transparent }
                      )
                      .gesture(
                        LongPressGesture({ repeat: false })
                          .onAction(() => {
                            this._selectedMsg = msg;
                            const payload: MessageLongPressPayload = { messageId: msg.messageId };
                            emKit.intents.emit(Intents.messageLongPress, payload);
                          })
                      )
                    }
                    .alignItems(
                      msg.direction === MessageDirection.Send ? HorizontalAlign.End : HorizontalAlign.Start
                    )
                    .constraintSize({ maxWidth: '72%' })

                    // 发送方：右侧自己头像
                    if (msg.direction === MessageDirection.Send) {
                      Stack() {
                        Text(emAvatarInitial(this._avatarUserId(msg)))
                          .fontSize(14)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(EmColors.surface)
                      }
                      .width(38)
                      .height(38)
                      .borderRadius(10)
                      .backgroundColor(EmColors.brand)
                    }

                    // 接收方：右侧占位
                    if (msg.direction === MessageDirection.Receive) {
                      Blank()
                    }
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Top)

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
          .backgroundColor(EmColors.bg)
          .onClick(() => {
            this._showPlusPanel = false;
            this._showEmojiPanel = false;
          })

          // 输入框上方插槽
          this.composerTopSlot()

          Divider().color(EmColors.line)

          // 底部输入栏：语音 | 输入框/按住说话 | 表情 | + 或 发送
          Row({ space: 8 }) {
            // 左侧语音切换按钮
            Button(this._voiceMode ? '键' : '语')
              .width(36)
              .height(36)
              .fontSize(14)
              .fontColor(this._voiceMode ? EmColors.brand : EmColors.ink)
              .backgroundColor(this._voiceMode ? EmColors.brandSoft : EmColors.bg)
              .borderRadius(18)
              .padding(0)
              .onClick(() => {
                this._voiceMode = !this._voiceMode;
                this._showEmojiPanel = false;
                this._showPlusPanel = false;
              })

            if (this._voiceMode) {
              // 按住说话条（触发标准语音发送流程 message.sendVoiceFlow）
              Button('按住 说话')
                .layoutWeight(1)
                .height(38)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(EmColors.ink)
                .backgroundColor(EmColors.bg)
                .borderRadius(10)
                .onClick(() => {
                  const voiceData: MessageSendVoiceFlowData = {
                    conversationId: this._conversationId,
                    type: this._convType,
                  };
                  emKit.runFlow(FlowNames.messageSendVoiceFlow, voiceData).catch((): void => {});
                })
            } else {
              // 文本输入框
              TextInput({ placeholder: '输入消息…', text: this._inputText })
                .layoutWeight(1)
                .height(38)
                .fontSize(15)
                .fontColor(EmColors.ink)
                .placeholderColor(EmColors.muted)
                .backgroundColor(EmColors.bg)
                .borderRadius(10)
                .onChange((v: string) => {
                  this._inputText = v;
                })
                .onFocus(() => {
                  this._showEmojiPanel = false;
                  this._showPlusPanel = false;
                })
                .onSubmit(() => {
                  this._sendText();
                })
            }

            // 表情切换按钮
            Button('☺')
              .width(36)
              .height(36)
              .fontSize(18)
              .fontColor(this._showEmojiPanel ? EmColors.brand : EmColors.ink)
              .backgroundColor(this._showEmojiPanel ? EmColors.brandSoft : EmColors.bg)
              .borderRadius(18)
              .padding(0)
              .onClick(() => {
                this._voiceMode = false;
                this._showPlusPanel = false;
                this._showEmojiPanel = !this._showEmojiPanel;
              })

            // 动态右侧按钮：有输入内容显示翡翠绿「发送」，无内容显示「+」
            if (this._inputText.trim().length > 0) {
              Button('发送')
                .height(36)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(EmColors.surface)
                .backgroundColor(EmColors.brand)
                .borderRadius(18)
                .padding({ left: 14, right: 14 })
                .onClick(() => {
                  this._sendText();
                })
            } else {
              Button('+')
                .width(36)
                .height(36)
                .fontSize(20)
                .fontColor(this._showPlusPanel ? EmColors.surface : EmColors.ink)
                .backgroundColor(this._showPlusPanel ? EmColors.brand : EmColors.bg)
                .borderRadius(18)
                .padding(0)
                .onClick(() => {
                  this._voiceMode = false;
                  this._showEmojiPanel = false;
                  this._showPlusPanel = !this._showPlusPanel;
                })
            }
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .backgroundColor(EmColors.surface)

          // 输入框下方插槽
          this.composerBottomSlot()

          // 快捷表情面板
          if (this._showEmojiPanel) {
            Grid() {
              ForEach(QUICK_EMOJIS, (emoji: string) => {
                GridItem() {
                  Text(emoji)
                    .fontSize(24)
                    .textAlign(TextAlign.Center)
                    .width('100%')
                    .height(44)
                    .onClick(() => {
                      this._inputText = this._inputText + emoji;
                    })
                }
              }, (item: string): string => item)
            }
            .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr 1fr')
            .rowsGap(4)
            .width('100%')
            .height(156)
            .padding({ left: 10, right: 10, top: 8, bottom: 10 })
            .backgroundColor(EmColors.bg)
          }

          // 4x2 白底图标卡片加号面板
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

        // 长按消息弹出的操作菜单弹窗（复制 / 撤回 / 删除 / 翻译）
        if (this._selectedMsg !== null) {
          Stack({ alignContent: Alignment.Center }) {
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor('#55000000')
              .onClick(() => {
                this._selectedMsg = null;
              })

            Column({ space: 0 }) {
              Text('消息操作')
                .fontSize(13)
                .fontColor(EmColors.muted)
                .padding({ top: 12, bottom: 10 })

              Divider().color(EmColors.line)

              Button('复制')
                .width('100%')
                .height(46)
                .fontSize(15)
                .fontColor(EmColors.ink)
                .backgroundColor(EmColors.surface)
                .onClick(() => {
                  const m = this._selectedMsg;
                  this._selectedMsg = null;
                  if (m !== null) {
                    this._copyMessage(m);
                  }
                })

              if (this._selectedMsg.direction === MessageDirection.Send) {
                Divider().color(EmColors.line)
                Button('撤回')
                  .width('100%')
                  .height(46)
                  .fontSize(15)
                  .fontColor(EmColors.ink)
                  .backgroundColor(EmColors.surface)
                  .onClick(() => {
                    const m = this._selectedMsg;
                    this._selectedMsg = null;
                    if (m !== null) {
                      this._confirmRecallMessage(m);
                    }
                  })
              }

              Divider().color(EmColors.line)

              Button('翻译')
                .width('100%')
                .height(46)
                .fontSize(15)
                .fontColor(EmColors.brand)
                .backgroundColor(EmColors.surface)
                .onClick(() => {
                  this._selectedMsg = null;
                  this._triggerTranslateUnavailable();
                })

              Divider().color(EmColors.line)

              Button('删除')
                .width('100%')
                .height(46)
                .fontSize(15)
                .fontColor(EmColors.danger)
                .backgroundColor(EmColors.surface)
                .onClick(() => {
                  const m = this._selectedMsg;
                  this._selectedMsg = null;
                  if (m !== null) {
                    this._confirmDeleteMessage(m);
                  }
                })

              Divider().strokeWidth(6).color(EmColors.bg)

              Button('取消')
                .width('100%')
                .height(44)
                .fontSize(15)
                .fontColor(EmColors.muted)
                .backgroundColor(EmColors.surface)
                .onClick(() => {
                  this._selectedMsg = null;
                })
            }
            .width('78%')
            .backgroundColor(EmColors.surface)
            .borderRadius(16)
            .clip(true)
          }
          .width('100%')
          .height('100%')
        }
      }
      .width('100%')
      .height('100%')
    }
    .title(this._title)
    .backgroundColor(EmColors.bg)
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
