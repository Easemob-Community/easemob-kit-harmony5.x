// 群话题聊天页（PageIds.threadChat，由 @emkit/harmony-thread 插件注册）：
// - 顶部展示源消息预览卡片与话题元信息
// - 支持在话题内发送文本讨论消息并同步更新话题回复计数
// - 标题栏菜单支持修改话题名称（Ops.threadUpdateName）、离开话题（Ops.threadLeave）与解散话题（Ops.threadDestroy）

import {
  emKit,
  emKitSdk,
  EmColors,
  emAvatarColor,
  emAvatarInitial,
  emFormatMessageTime,
  Ops,
  EventNames,
  ConversationType,
  Message,
  MessageType,
  MessageStatus,
  MessageDirection,
  ChatThreadInfo,
  ThreadFetchDetailInput,
  ThreadUpdateNameInput,
  ThreadLeaveInput,
  ThreadDestroyInput,
  ThreadChatPageParam,
  FeedbackPayload,
} from '@emkit/harmony';

/**
 * ThreadChatPage — 群话题聊天页（NavDestination）
 */
@Component
export struct ThreadChatPage {
  @State private _groupId: string = '';
  @State private _threadId: string = '';
  @State private _parentMsgId: string = '';
  @State private _threadName: string = '群话题';
  @State private _parentPreview: string = '';
  @State private _messages: Message[] = [];
  @State private _inputText: string = '';
  @State private _showRenameDialog: boolean = false;
  @State private _renameDraft: string = '';
  private _navStack: NavPathStack | null = null;
  private _unsub: (() => void) | null = null;

  /** 初始化话题详情与话题消息窗口订阅 */
  private _initThread(param: ThreadChatPageParam): void {
    this._groupId = param.groupId;
    this._threadId = param.threadId;
    this._parentMsgId = param.messageId;
    this._threadName = (param.threadName !== undefined && param.threadName.length > 0)
      ? param.threadName
      : '群话题';

    // 查找关联源消息摘要
    if (param.messageId.length > 0) {
      const parentMsg = emKitSdk.dataLayer.findMessageById(param.messageId);
      if (parentMsg !== undefined) {
        this._parentPreview = (parentMsg.from.length > 0 ? (parentMsg.from + '：') : '') + emKit.renderMessageSummary(parentMsg);
      }
    }

    // 订阅当前话题专属消息窗口（使用 threadId 作为窗口 conversationId）
    if (this._unsub !== null) {
      this._unsub();
    }
    this._unsub = emKitSdk.dataLayer.subscribeMessages(
      ConversationType.Group,
      this._threadId,
      (items: Message[]): void => {
        this._messages = items;
      }
    );

    // 拉取最新话题详情
    const detailIn: ThreadFetchDetailInput = { threadId: this._threadId };
    emKit.run(Ops.threadFetchDetail, detailIn)
      .then((res): void => {
        if (res.thread.threadName.length > 0) {
          this._threadName = res.thread.threadName;
        }
      })
      .catch((): void => {});
  }

  aboutToDisappear(): void {
    if (this._unsub !== null) {
      this._unsub();
      this._unsub = null;
    }
  }

  /** 在话题内发送一条回复消息并同步更新话题回复计数 */
  private _sendThreadMessage(): void {
    const content = this._inputText.trim();
    if (content.length === 0 || this._threadId.length === 0) {
      return;
    }
    this._inputText = '';
    const now = Date.now();
    const msgId = 'tmsg_' + String(now);
    const msg: Message = {
      messageId: msgId,
      localId: msgId,
      conversationId: this._threadId,
      conversationType: ConversationType.Group,
      from: emKitSdk.currentUserId,
      to: this._threadId,
      type: MessageType.Text,
      text: content,
      timestamp: now,
      localTimestamp: now,
      status: MessageStatus.Sent,
      direction: MessageDirection.Send,
      ext: {},
    };
    emKitSdk.dataLayer.upsertMessage(ConversationType.Group, msg);

    // 同步更新 DataLayer 中的话题回复数与最近回复预览
    const prev = emKitSdk.dataLayer.getThread(this._threadId);
    const updated: ChatThreadInfo = {
      threadId: this._threadId,
      threadName: this._threadName,
      parentId: this._groupId,
      messageId: this._parentMsgId,
      ownerId: prev !== undefined ? prev.ownerId : emKitSdk.currentUserId,
      messageCount: (prev !== undefined ? prev.messageCount : 0) + 1,
      memberCount: prev !== undefined ? prev.memberCount : 1,
      createdAt: prev !== undefined ? prev.createdAt : now,
      lastMessagePreview: content,
      lastMessageFrom: emKitSdk.currentUserId,
      lastMessageAt: now,
    };
    emKitSdk.dataLayer.upsertThread(updated);
  }

  /** 保存重命名后的话题名称 */
  private _confirmRename(): void {
    const nextName = this._renameDraft.trim();
    if (nextName.length === 0) {
      return;
    }
    const updIn: ThreadUpdateNameInput = {
      threadId: this._threadId,
      name: nextName,
    };
    emKit.run(Ops.threadUpdateName, updIn)
      .then((): void => {
        this._threadName = nextName;
        this._showRenameDialog = false;
      })
      .catch((): void => {});
  }

  /** 离开当前话题 */
  private _leaveThread(): void {
    const leaveIn: ThreadLeaveInput = { threadId: this._threadId };
    emKit.run(Ops.threadLeave, leaveIn)
      .then((): void => {
        const fb: FeedbackPayload = { kind: 'info', messageKey: 'thread_left' };
        emKit.emitEvent(EventNames.feedback, fb as Object);
        if (this._navStack !== null) {
          this._navStack.pop();
        }
      })
      .catch((): void => {});
  }

  /** 二次确认后解散当前话题 */
  private _confirmDestroyThread(): void {
    AlertDialog.show({
      title: '解散话题',
      message: '确认解散话题「' + this._threadName + '」吗？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        fontColor: EmColors.muted,
        action: (): void => {},
      },
      secondaryButton: {
        value: '确认解散',
        fontColor: EmColors.danger,
        action: (): void => {
          const desIn: ThreadDestroyInput = { threadId: this._threadId };
          emKit.run(Ops.threadDestroy, desIn)
            .then((): void => {
              if (this._navStack !== null) {
                this._navStack.pop();
              }
            })
            .catch((): void => {});
        },
      },
    });
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Center }) {
        Column() {
          // 源消息上下文卡片
          if (this._parentPreview.length > 0) {
            Row({ space: 8 }) {
              Column()
                .width(3)
                .height(24)
                .borderRadius(1.5)
                .backgroundColor(EmColors.brand)
              Text('源消息：' + this._parentPreview)
                .fontSize(12.5)
                .fontColor(EmColors.muted)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .backgroundColor(EmColors.surface)
            .border({ width: { bottom: 0.5 }, color: EmColors.line })
          }

          // 话题消息列表
          if (this._messages.length === 0) {
            Column() {
              Text('在下方输入内容开始话题讨论')
                .fontSize(13.5)
                .fontColor(EmColors.muted)
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
          } else {
            List({ space: 10 }) {
              ForEach(this._messages, (msg: Message) => {
                ListItem() {
                  Row({ space: 8 }) {
                    Stack({ alignContent: Alignment.Center }) {
                      Text(emAvatarInitial(msg.from.length > 0 ? msg.from : '我'))
                        .fontSize(13)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(EmColors.surface)
                    }
                    .width(34)
                    .height(34)
                    .borderRadius(9)
                    .backgroundColor(emAvatarColor(msg.from.length > 0 ? msg.from : 'me'))

                    Column({ space: 3 }) {
                      Row({ space: 6 }) {
                        Text(msg.from.length > 0 ? msg.from : '我')
                          .fontSize(12)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(EmColors.muted)
                        Text(msg.timestamp > 0 ? emFormatMessageTime(msg.timestamp) : '')
                          .fontSize(11)
                          .fontColor(EmColors.muted)
                      }
                      Text(msg.text ?? emKit.renderMessageSummary(msg))
                        .fontSize(14.5)
                        .lineHeight(20)
                        .fontColor(EmColors.ink)
                        .padding({ left: 11, right: 11, top: 7, bottom: 7 })
                        .backgroundColor(EmColors.surface)
                        .borderRadius(12)
                        .border({ width: 0.5, color: EmColors.line })
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Top)
                  .padding({ left: 12, right: 12 })
                }
              }, (msg: Message): string => msg.messageId)
            }
            .width('100%')
            .layoutWeight(1)
            .padding({ top: 12, bottom: 12 })
          }

          Divider().color(EmColors.line)

          // 话题底部回复输入栏
          Row({ space: 8 }) {
            TextInput({ placeholder: '在话题中回复…', text: this._inputText })
              .layoutWeight(1)
              .height(38)
              .fontSize(14.5)
              .fontColor(EmColors.ink)
              .backgroundColor(EmColors.bg)
              .borderRadius(10)
              .onChange((v: string) => {
                this._inputText = v;
              })
              .onSubmit(() => {
                this._sendThreadMessage();
              })

            Button('发送')
              .height(38)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.surface)
              .backgroundColor(EmColors.brand)
              .borderRadius(19)
              .padding({ left: 16, right: 16 })
              .enabled(this._inputText.trim().length > 0)
              .onClick(() => {
                this._sendThreadMessage();
              })
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 8, bottom: 10 })
          .backgroundColor(EmColors.surface)
        }
        .width('100%')
        .height('100%')
        .backgroundColor(EmColors.bg)

        // 重命名话题弹窗
        if (this._showRenameDialog) {
          Stack({ alignContent: Alignment.Center }) {
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor('#55000000')
              .onClick(() => {
                this._showRenameDialog = false;
              })

            Column({ space: 12 }) {
              Text('修改话题名称')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(EmColors.ink)
                .width('100%')

              TextInput({ placeholder: '输入新话题名称', text: this._renameDraft })
                .width('100%')
                .height(42)
                .fontSize(14.5)
                .backgroundColor(EmColors.bg)
                .borderRadius(10)
                .onChange((v: string) => {
                  this._renameDraft = v;
                })

              Row({ space: 10 }) {
                Button('取消')
                  .layoutWeight(1)
                  .height(40)
                  .fontSize(14)
                  .fontColor(EmColors.muted)
                  .backgroundColor(EmColors.bg)
                  .borderRadius(10)
                  .onClick(() => {
                    this._showRenameDialog = false;
                  })
                Button('确定')
                  .layoutWeight(1)
                  .height(40)
                  .fontSize(14)
                  .fontColor(EmColors.surface)
                  .backgroundColor(EmColors.brand)
                  .borderRadius(10)
                  .onClick(() => {
                    this._confirmRename();
                  })
              }
              .width('100%')
            }
            .width('82%')
            .padding(18)
            .backgroundColor(EmColors.surface)
            .borderRadius(16)
          }
          .width('100%')
          .height('100%')
        }
      }
      .width('100%')
      .height('100%')
    }
    .title('# ' + this._threadName)
    .backgroundColor(EmColors.bg)
    .menus([
      {
        value: '改名',
        action: (): void => {
          this._renameDraft = this._threadName;
          this._showRenameDialog = true;
        },
      },
      {
        value: '离开',
        action: (): void => {
          this._leaveThread();
        },
      },
      {
        value: '解散',
        action: (): void => {
          this._confirmDestroyThread();
        },
      },
    ])
    .onReady((ctx: NavDestinationContext) => {
      this._navStack = ctx.pathStack;
      const p = ctx.pathInfo.param as ThreadChatPageParam;
      if (p !== undefined && p !== null) {
        this._initThread(p);
      }
    })
  }
}

/** 群话题聊天页构建器 */
@Builder
export function ThreadChatPageBuilder(_param: Object) {
  ThreadChatPage()
}
