// 会话列表页（对齐设计稿翡翠绿主题）：
// - 顶部搜索框实时过滤会话
// - 圆角彩色头像、未读红点、置顶浅绿底、时间格式化
// - 长按弹操作菜单，删除会话带二次确认弹窗
// - 保留 @BuilderParam 右侧插槽（SlotIds.conversationItemTrailing）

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
import { EmAvatar } from '../components/EmAvatar';
import { EmColors, EmRadius, emFormatTime } from '../theme/EmTheme';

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
  @State private _searchKeyword: string = '';
  @State private _activeActionConv: Conversation | null = null;
  /** 用户资料缓存版本号（资料更新时驱动会话头像与昵称即时刷新） */
  @State private _profileVersion: number = 0;
  private _unsub: (() => void) | null = null;
  private _unsubUsers: (() => void) | null = null;

  aboutToAppear(): void {
    this._unsubUsers = emKitSdk.dataLayer.subscribeUsers((ver: number): void => {
      this._profileVersion = ver;
    });
    this._unsub = emKitSdk.dataLayer.subscribeConversations((items: Conversation[]): void => {
      this._conversations = items;
      // 批量触发单聊会话对象的缺失资料拉取
      const singleIds: string[] = [];
      for (let i = 0; i < items.length; i++) {
        if (items[i].type === ConversationType.Single && items[i].conversationId.length > 0) {
          singleIds.push(items[i].conversationId);
        }
      }
      if (singleIds.length > 0) {
        emKitSdk.ensureUsersLoaded(singleIds).catch((): void => {});
      }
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
    if (this._unsubUsers !== null) {
      this._unsubUsers();
      this._unsubUsers = null;
    }
  }

  /** 获取会话展示标题（单聊优先读取用户缓存昵称，其次会话名称，最后回退 conversationId） */
  private _displayName(conv: Conversation): string {
    if (conv.type === ConversationType.Single) {
      const u = emKitSdk.dataLayer.getUser(conv.conversationId);
      if (u !== undefined && u.nickname !== undefined && u.nickname.length > 0) {
        return u.nickname;
      }
    }
    if (conv.name !== undefined && conv.name.length > 0) {
      return conv.name;
    }
    return conv.conversationId;
  }

  /** 获取会话头像 URL（单聊优先读取用户缓存 avatarUrl，其次会话 avatarUrl） */
  private _avatarUrl(conv: Conversation): string {
    if (conv.type === ConversationType.Single) {
      const u = emKitSdk.dataLayer.getUser(conv.conversationId);
      if (u !== undefined && u.avatarUrl !== undefined && u.avatarUrl.length > 0) {
        return u.avatarUrl;
      }
    }
    return conv.avatarUrl !== undefined ? conv.avatarUrl : '';
  }

  /** 获取最新消息预览文案 */
  private _previewText(conv: Conversation): string {
    if (conv.lastMessage === undefined) {
      return '暂无消息';
    }
    return emKit.renderMessageSummary(conv.lastMessage);
  }

  /** 根据搜索关键字过滤会话列表 */
  private _filteredConversations(): Conversation[] {
    const kw = this._searchKeyword.trim().toLowerCase();
    if (kw.length === 0) {
      return this._conversations;
    }
    const result: Conversation[] = [];
    for (let i = 0; i < this._conversations.length; i++) {
      const c = this._conversations[i];
      const name = this._displayName(c).toLowerCase();
      const id = c.conversationId.toLowerCase();
      const preview = this._previewText(c).toLowerCase();
      if (name.indexOf(kw) >= 0 || id.indexOf(kw) >= 0 || preview.indexOf(kw) >= 0) {
        result.push(c);
      }
    }
    return result;
  }

  /** 弹出删除会话二次确认弹窗 */
  private _confirmDeleteConversation(target: Conversation): void {
    const title = this._displayName(target);
    AlertDialog.show({
      title: '删除会话',
      message: '确认删除与「' + title + '」的会话并清空本地消息记录？',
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
          const delIn: ConversationDeleteInput = {
            conversationId: target.conversationId,
            type: target.type,
            deleteMessages: true,
          };
          emKit.run(Ops.conversationDelete, delIn).catch((): void => {});
        },
      },
    });
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        // 顶部标题栏
        Row({ space: 8 }) {
          Text('消息')
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor(EmColors.ink)
          Blank()
          Button('发起聊天')
            .fontSize(12)
            .fontColor(EmColors.brand)
            .backgroundColor(EmColors.brandSoft)
            .height(32)
            .borderRadius(16)
            .padding({ left: 12, right: 12 })
            .onClick(() => {
              emKit.intents.emit(Intents.conversationsNewChatTap, undefined);
              if (this.onNewChatTap !== undefined) {
                this.onNewChatTap();
              }
            })
          Button('建群')
            .fontSize(12)
            .fontColor(EmColors.surface)
            .backgroundColor(EmColors.brand)
            .height(32)
            .borderRadius(16)
            .padding({ left: 12, right: 12 })
            .onClick(() => {
              emKit.intents.emit(Intents.conversationsCreateGroupTap, undefined);
              if (this.onCreateGroupTap !== undefined) {
                this.onCreateGroupTap();
              }
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 10 })
        .backgroundColor(EmColors.surface)

        // 顶部圆角搜索框
        Row({ space: 8 }) {
          Text('🔍')
            .fontSize(13)
            .fontColor(EmColors.muted)
          TextInput({ placeholder: '搜索会话或消息', text: this._searchKeyword })
            .layoutWeight(1)
            .height(36)
            .fontSize(14)
            .fontColor(EmColors.ink)
            .placeholderColor(EmColors.muted)
            .backgroundColor(Color.Transparent)
            .padding({ left: 0, right: 0 })
            .onChange((v: string) => {
              this._searchKeyword = v;
            })
          if (this._searchKeyword.length > 0) {
            Text('✕')
              .fontSize(13)
              .fontColor(EmColors.muted)
              .padding({ left: 6, right: 4 })
              .onClick(() => {
                this._searchKeyword = '';
              })
          }
        }
        .width('100%')
        .padding({ left: 12, right: 12 })
        .height(38)
        .backgroundColor(EmColors.bg)
        .borderRadius(10)
        .margin({ left: 16, right: 16, bottom: 10 })

        Divider().color(EmColors.line)

        // 会话列表主体
        if (this._filteredConversations().length === 0) {
          Column({ space: 8 }) {
            Text(this._searchKeyword.trim().length > 0 ? '未找到匹配会话' : '暂无会话')
              .fontSize(15)
              .fontColor(EmColors.muted)
            if (this._searchKeyword.trim().length === 0) {
              Text('点击右上角「发起聊天」或「建群」开始沟通')
                .fontSize(12)
                .fontColor(EmColors.muted)
            }
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(EmColors.bg)
        } else {
          List() {
            ForEach(this._filteredConversations(), (conv: Conversation) => {
              ListItem() {
                Row({ space: 12 }) {
                  // 圆角头像（优先展示真实 avatarUrl，失败回退彩色首字占位）+ 未读红点角标
                  Stack({ alignContent: Alignment.TopEnd }) {
                    EmAvatar({
                      userId: conv.conversationId,
                      displayName: this._displayName(conv),
                      avatarUrl: this._avatarUrl(conv),
                      avatarSize: 46,
                      radius: EmRadius.convAvatar,
                      initialFontSize: 17,
                      fallbackText: conv.type === ConversationType.Group ? '群' : '',
                    })

                    if (conv.unreadCount > 0) {
                      Text(conv.unreadCount > 99 ? '99+' : String(conv.unreadCount))
                        .fontSize(10)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(EmColors.surface)
                        .backgroundColor(conv.isMuted ? EmColors.muted : EmColors.danger)
                        .constraintSize({ minWidth: 18 })
                        .height(18)
                        .textAlign(TextAlign.Center)
                        .padding({ left: 5, right: 5 })
                        .borderRadius(9)
                        .border({ width: 1.5, color: conv.isPinned ? EmColors.brandSoft : EmColors.surface })
                        .offset({ x: 4, y: -4 })
                    }
                  }
                  .width(46)
                  .height(46)

                  // 标题、徽标、时间与消息摘要
                  Column({ space: 5 }) {
                    Row({ space: 6 }) {
                      Text(this._displayName(conv))
                        .fontSize(16)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(EmColors.ink)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1)

                      if (conv.isPinned) {
                        Text('置顶')
                          .fontSize(10)
                          .fontColor(EmColors.brand)
                          .backgroundColor(EmColors.brandTint)
                          .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                          .borderRadius(4)
                      }
                      if (conv.isMuted) {
                        Text('免打扰')
                          .fontSize(10)
                          .fontColor(EmColors.muted)
                          .backgroundColor(EmColors.bg)
                          .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                          .borderRadius(4)
                      }
                      Text(emFormatTime(conv.lastMessageAt))
                        .fontSize(11)
                        .fontColor(EmColors.muted)
                    }
                    .width('100%')

                    Text(this._previewText(conv))
                      .fontSize(13)
                      .fontColor(EmColors.muted)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  // 开放右侧插槽（SlotIds.conversationItemTrailing）
                  this.itemTrailingSlot(conv)
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 12, bottom: 12 })
                .backgroundColor(conv.isPinned ? EmColors.brandSoft : EmColors.surface)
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
            }, (conv: Conversation): string => conv.type + ':' + conv.conversationId + '_p' + String(this._profileVersion))
          }
          .divider({ strokeWidth: 0.5, color: EmColors.line, startMargin: 74, endMargin: 16 })
          .width('100%')
          .layoutWeight(1)
          .backgroundColor(EmColors.bg)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(EmColors.surface)

      // 长按会话底部操作弹窗
      if (this._activeActionConv !== null) {
        Column() {
          // 半透明遮罩
          Blank()
            .width('100%')
            .layoutWeight(1)
            .backgroundColor('#55000000')
            .onClick(() => {
              this._activeActionConv = null;
            })

          Column({ space: 2 }) {
            Text(this._displayName(this._activeActionConv))
              .fontSize(13)
              .fontColor(EmColors.muted)
              .padding({ top: 14, bottom: 10 })

            Divider().color(EmColors.line)

            Button(this._activeActionConv.isPinned ? '取消置顶' : '置顶会话')
              .width('100%')
              .height(48)
              .fontSize(16)
              .fontColor(EmColors.ink)
              .backgroundColor(EmColors.surface)
              .onClick(() => {
                const target = this._activeActionConv;
                this._activeActionConv = null;
                if (target !== null) {
                  const pinIn: ConversationSetPinnedInput = {
                    conversationId: target.conversationId,
                    type: target.type,
                    pinned: !target.isPinned,
                  };
                  emKit.run(Ops.conversationSetPinned, pinIn).catch((): void => {});
                }
              })

            Divider().color(EmColors.line)

            Button(this._activeActionConv.isMuted ? '取消免打扰' : '消息免打扰')
              .width('100%')
              .height(48)
              .fontSize(16)
              .fontColor(EmColors.ink)
              .backgroundColor(EmColors.surface)
              .onClick(() => {
                const target = this._activeActionConv;
                this._activeActionConv = null;
                if (target !== null) {
                  const muteIn: ConversationSetMutedInput = {
                    conversationId: target.conversationId,
                    type: target.type,
                    muted: !target.isMuted,
                  };
                  emKit.run(Ops.conversationSetMuted, muteIn).catch((): void => {});
                }
              })

            Divider().color(EmColors.line)

            Button('删除会话')
              .width('100%')
              .height(48)
              .fontSize(16)
              .fontColor(EmColors.danger)
              .backgroundColor(EmColors.surface)
              .onClick(() => {
                const target = this._activeActionConv;
                this._activeActionConv = null;
                if (target !== null) {
                  this._confirmDeleteConversation(target);
                }
              })

            Divider().strokeWidth(8).color(EmColors.bg)

            Button('取消')
              .width('100%')
              .height(48)
              .fontSize(16)
              .fontColor(EmColors.muted)
              .backgroundColor(EmColors.surface)
              .onClick(() => {
                this._activeActionConv = null;
              })
          }
          .width('100%')
          .backgroundColor(EmColors.surface)
          .borderRadius({ topLeft: 16, topRight: 16 })
          .padding({ bottom: 12 })
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
  }
}
