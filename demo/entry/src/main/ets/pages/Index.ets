// 环信 UIKit 5.x 鸿蒙 Demo 主页面（对齐 design/uikit-design.html 01 & 01b 与 iOS v0.2.0 标准）：
// - 未登录态：翡翠绿品牌标「环」+「登录 | 注册」分段切换 + 用户名/密码显隐 + 保持登录状态 + 注册确认密码/选填昵称一键注册并登录
// - 已登录态：三 Tab 主框架（消息/通讯录/我的，翡翠绿选中态 + 未读红点）
// - 「我的」页：头像/昵称/ID/签名 + 编辑昵称与签名（对接 GET/PATCH /api/me）+ 二次确认退出登录
// - 覆盖 Ops.contactSearchUser 对接 server-demo /api/users/search 真模糊搜索

import { ChatClient } from '@easemob/chatsdk';
import {
  emKit,
  emKitSdk,
  HarmonyNavAdapter,
  EmKitPageBuilder,
  ADD_CONTACT_PAGE_NAME,
  ConversationListPage,
  ContactListPage,
  EmAvatar,
  EmColors,
  emAvatarColor,
  emAvatarInitial,
  Ops,
  PageIds,
  EventNames,
  MessageTypeIds,
  CatalogIntents,
  Conversation,
  ContactRequest,
  ContactRequestStatus,
  ConversationType,
  Message,
  MessageType,
  Location,
  LocationViewInput,
  User,
  ContactSearchUserInput,
  ContactSearchUserOutput,
  MessageReportInput,
  ConversationTapPayload,
  ChatInfoTapPayload,
  GroupDetailMembersTapPayload,
  NewChatContactTapPayload,
  ContactTapPayload,
  FeatureUnavailablePayload,
  FeatureCustomPayload,
  ComposerPlusActions,
  FeedbackPayload,
  ConnectionChangedPayload,
  KitConnectionState,
  ChatPageParam,
  GroupPageParam,
} from '@emkit/harmony';
import { createReactionPlugin } from '@emkit/harmony-reaction';
import { createThreadPlugin } from '@emkit/harmony-thread';
import { createTranslatePlugin } from '@emkit/harmony-translate';
import {
  registerDemoAccount,
  fetchDemoToken,
  fetchMyProfile,
  updateMyProfile,
  searchDemoUsers,
  reportMessage,
} from '../demoAuthService';
import { SERVER_DEMO_BASE } from '../easemobConfig';

/** 构造 server-demo 动态地图 PNG 缩略图地址（供 beforeSend/afterReceive 与自定义位置气泡复用） */
function buildDemoMapThumbUrl(loc: Location): string {
  const name = (loc.name !== undefined && loc.name.length > 0) ? loc.name : '位置';
  return SERVER_DEMO_BASE + '/api/mock-map?lat=' + String(loc.latitude) + '&lng=' + String(loc.longitude) + '&name=' + encodeURIComponent(name);
}

/** 微信风位置消息地图卡片自定义渲染器（发送方与接收方统一渲染 ext.thumbnailUrl 动态地图 PNG） */
@Builder
function DemoLocationBubbleBuilder(msg: Message) {
  Column({ space: 0 }) {
    Column({ space: 2 }) {
      Text(
        msg.location !== undefined && msg.location.name !== undefined && msg.location.name.length > 0
          ? msg.location.name
          : '示例位置'
      )
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(EmColors.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      Text(
        msg.location !== undefined && msg.location.address !== undefined && msg.location.address.length > 0
          ? msg.location.address
          : (msg.location !== undefined
            ? (msg.location.latitude.toFixed(4) + ', ' + msg.location.longitude.toFixed(4))
            : '')
      )
        .fontSize(11.5)
        .fontColor(EmColors.muted)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 8 })
    .alignItems(HorizontalAlign.Start)

    Stack({ alignContent: Alignment.Center }) {
      if (
        (msg.ext['thumbnailUrl'] !== undefined && msg.ext['thumbnailUrl'].length > 0) ||
        msg.location !== undefined
      ) {
        Image(
          (msg.ext['thumbnailUrl'] !== undefined && msg.ext['thumbnailUrl'].length > 0)
            ? msg.ext['thumbnailUrl']
            : buildDemoMapThumbUrl(msg.location!)
        )
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
      } else {
        Text('📍 地图')
          .fontSize(12)
          .fontColor(EmColors.muted)
      }
    }
    .width('100%')
    .height(110)
    .backgroundColor(EmColors.brandSoft)
  }
  .width(230)
  .backgroundColor(EmColors.surface)
  .borderRadius(12)
  .border({ width: 0.8, color: EmColors.line })
  .clip(true)
}

@Entry
@Component
struct Index {
  private _navStack: NavPathStack = new NavPathStack();
  private _passwordCache: string = 'emkit-e2e-pass';
  private _sessionToken: string = '';
  private _unsubConvs: (() => void) | null = null;
  private _unsubReqs: (() => void) | null = null;

  // 登录 / 注册页状态
  @State private _authMode: string = 'login';
  @State private _username: string = 'emkit_harmony_a';
  @State private _password: string = 'emkit-e2e-pass';
  @State private _confirmPassword: string = '';
  @State private _regNickname: string = '';
  @State private _showPassword: boolean = false;
  @State private _showConfirmPassword: boolean = false;
  @State private _keepLoggedIn: boolean = true;
  @State private _loggedIn: boolean = false;
  @State private _loading: boolean = false;

  // 主框架与 Tab 红点状态
  @State private _currentTab: number = 0;
  @State private _totalUnread: number = 0;
  @State private _pendingRequestCount: number = 0;
  @State private _connText: string = '未连接';
  @State private _connOnline: boolean = false;
  @State private _toastText: string = '';

  // 「我的」个人资料与编辑态
  @State private _myNickname: string = '';
  @State private _myAvatarUrl: string = '';
  @State private _mySignature: string = '';
  @State private _editingProfile: boolean = false;
  @State private _draftNickname: string = '';
  @State private _draftAvatarUrl: string = '';
  @State private _draftSignature: string = '';
  @State private _savingProfile: boolean = false;

  aboutToAppear(): void {
    const self = this;
    const navAdapter = new HarmonyNavAdapter(this._navStack);

    // 接入 @emkit/harmony（kit 只和 SDK 打交道，AppServer 能力全部由 Demo 注入）
    emKitSdk.setup(ChatClient.getInstance(), {
      tokenProvider: async (userId: string): Promise<string> => {
        const resp = await fetchDemoToken(userId, self._passwordCache);
        self._sessionToken = resp.sessionToken !== undefined ? resp.sessionToken : '';
        const nick = resp.nickname !== undefined ? resp.nickname : '';
        const avatar = resp.avatarUrl !== undefined ? resp.avatarUrl : '';
        self._myNickname = nick.length > 0 ? nick : userId;
        self._myAvatarUrl = avatar;
        self._mySignature = resp.signature !== undefined ? resp.signature : '';
        // 立即写回 DataLayer 用户缓存，确保聊天页发送方头像与昵称即时生效
        self._syncSelfProfileToDataLayer(userId, self._myNickname, self._myAvatarUrl);
        return resp.token;
      },
      navAdapter: navAdapter,
      // 显式注入 3 个独立外部插件 HAR（表情回应 / 群话题 / 翻译；翻译优先走环信 SDK，未开通时回退示例译文方便演示）
      plugins: [
        createReactionPlugin(),
        createThreadPlugin(),
        createTranslatePlugin({
          targetLanguage: 'zh-Hans',
          fallbackProvider: async (msg: Message, targetLang: string): Promise<string> => {
            const raw = msg.text ?? '';
            return '[示例译文 · ' + targetLang + '] ' + raw;
          },
        }),
      ],
      onSetup: (): void => {
        // 覆盖 contact.searchUser：接入 server-demo /api/users/search 真模糊搜索
        emKit.override(
          Ops.contactSearchUser,
          async (input: ContactSearchUserInput): Promise<ContactSearchUserOutput> => {
            const kw = input.keyword.trim();
            if (kw.length === 0) {
              return { items: [] };
            }
            if (self._sessionToken.length === 0) {
              return { items: [{ userId: kw }] };
            }
            const rows = await searchDemoUsers(self._sessionToken, kw);
            const users: User[] = [];
            for (let i = 0; i < rows.length; i++) {
              const r = rows[i];
              users.push({
                userId: r.easemobUserId,
                nickname: r.nickname,
                avatarUrl: r.avatarUrl,
              });
            }
            emKitSdk.dataLayer.upsertUsers(users);
            return { items: users };
          }
        );

        // 覆盖 message.report：接入 server-demo POST /api/messages/report 持久化业务举报记录
        emKit.override(
          Ops.messageReport,
          async (input: MessageReportInput): Promise<void> => {
            if (self._sessionToken.length === 0) {
              throw new Error('请先登录后再提交举报');
            }
            // 从内存数据层补全消息所属会话 ID 与会话类型
            const targetMsg = emKitSdk.dataLayer.findMessageById(input.messageId);
            const convId = targetMsg !== undefined ? targetMsg.conversationId : '';
            const convType = (targetMsg !== undefined && targetMsg.conversationType === ConversationType.Group)
              ? 'group'
              : 'single';
            await reportMessage(
              self._sessionToken,
              input.messageId,
              input.tag,
              input.reason,
              convId,
              convType
            );
            const fb: FeedbackPayload = { kind: 'info', messageKey: 'report_submitted' };
            emKit.emitEvent(EventNames.feedback, fb as Object);
          }
        );

        // 位置消息扩展点示范：beforeSend 写入 ext['thumbnailUrl']，afterReceive 兜底补齐，注册自定义地图卡片渲染器与 locationView
        emKit.addBeforeSend(async (msg: Message): Promise<Message | null> => {
          if (msg.type === MessageType.Location && msg.location !== undefined) {
            if (msg.ext['thumbnailUrl'] === undefined || msg.ext['thumbnailUrl'].length === 0) {
              msg.ext['thumbnailUrl'] = buildDemoMapThumbUrl(msg.location);
            }
          }
          return msg;
        });
        emKit.addAfterReceive(async (msg: Message): Promise<Message | null> => {
          if (msg.type === MessageType.Location && msg.location !== undefined) {
            if (msg.ext['thumbnailUrl'] === undefined || msg.ext['thumbnailUrl'].length === 0) {
              msg.ext['thumbnailUrl'] = buildDemoMapThumbUrl(msg.location);
            }
          }
          return msg;
        });
        emKit.registerMessageBubbleRenderer(
          MessageTypeIds.location,
          wrapBuilder(DemoLocationBubbleBuilder)
        );
        emKit.override(Ops.locationView, async (input: LocationViewInput): Promise<void> => {
          const loc = input.location;
          const title = (loc.name !== undefined && loc.name.length > 0) ? loc.name : '位置';
          const addr = (loc.address !== undefined && loc.address.length > 0) ? loc.address : '';
          AlertDialog.show({
            title: '位置详情',
            message: title + (addr.length > 0 ? '\n' + addr : '') + '\n(' + String(loc.latitude) + ', ' + String(loc.longitude) + ')',
            autoCancel: true,
            alignment: DialogAlignment.Center,
            confirm: {
              value: '知道了',
              fontColor: EmColors.brand,
              action: (): void => {},
            },
          });
        });

        // 绑定会话点击 → 打开聊天页
        emKit.intents.bind(CatalogIntents.conversationTap, (p: ConversationTapPayload): void => {
          const chatParam: ChatPageParam = {
            conversationId: p.conversationId,
            type: p.type,
          };
          self._navStack.pushPathByName(PageIds.chat, chatParam as Object);
        });

        // 绑定发起聊天 / 联系人点击 → 打开单聊页
        emKit.intents.bind(CatalogIntents.newChatContactTap, (p: NewChatContactTapPayload): void => {
          const chatParam: ChatPageParam = {
            conversationId: p.userId,
            type: ConversationType.Single,
          };
          self._navStack.pushPathByName(PageIds.chat, chatParam as Object);
        });
        emKit.intents.bind(CatalogIntents.contactTap, (p: ContactTapPayload): void => {
          const chatParam: ChatPageParam = {
            conversationId: p.userId,
            type: ConversationType.Single,
          };
          self._navStack.pushPathByName(PageIds.chat, chatParam as Object);
        });

        // 绑定添加好友 → 打开独立真模糊搜索加好友页
        emKit.intents.bind(CatalogIntents.contactsAddTap, (): void => {
          self._navStack.pushPathByName(ADD_CONTACT_PAGE_NAME, '');
        });

        // 绑定新建聊天 / 发起群聊（直达群名 + 多选好友页）
        emKit.intents.bind(CatalogIntents.conversationsNewChatTap, (): void => {
          self._navStack.pushPathByName(PageIds.newChat, '');
        });
        emKit.intents.bind(CatalogIntents.conversationsCreateGroupTap, (): void => {
          self._navStack.pushPathByName(PageIds.groupInfoForm, '');
        });
        emKit.intents.bind(CatalogIntents.newChatCreateGroupTap, (): void => {
          self._navStack.pushPathByName(PageIds.groupInfoForm, '');
        });

        // 绑定新的朋友 / 我的群聊 / 群详情 / 群成员入口
        emKit.intents.bind(CatalogIntents.contactListRequestsTap, (): void => {
          self._navStack.pushPathByName(PageIds.contactRequestList, '');
        });
        emKit.intents.bind(CatalogIntents.contactListGroupsTap, (): void => {
          self._navStack.pushPathByName(PageIds.groupList, '');
        });
        emKit.intents.bind(CatalogIntents.chatInfoTap, (p: ChatInfoTapPayload): void => {
          if (p.type === ConversationType.Group) {
            const gp: GroupPageParam = { groupId: p.conversationId };
            self._navStack.pushPathByName(PageIds.groupDetail, gp as Object);
          } else {
            // 单聊点击右上角「详情」展示单聊对象信息，避免点击无反应
            const cachedUser = emKitSdk.dataLayer.getUser(p.conversationId);
            const displayName = (cachedUser !== undefined && cachedUser.nickname !== undefined && cachedUser.nickname.length > 0)
              ? cachedUser.nickname
              : p.conversationId;
            AlertDialog.show({
              title: '聊天详情',
              message: '单聊对象：' + displayName + '\n用户 ID：' + p.conversationId,
              autoCancel: true,
              alignment: DialogAlignment.Center,
              confirm: {
                value: '知道了',
                fontColor: EmColors.brand,
                action: (): void => {},
              },
            });
          }
        });
        emKit.intents.bind(CatalogIntents.groupDetailMembersTap, (p: GroupDetailMembersTapPayload): void => {
          const gp: GroupPageParam = { groupId: p.groupId };
          self._navStack.pushPathByName(PageIds.groupMemberList, gp as Object);
        });
      },
    });

    // 订阅总未读数与待处理好友申请数，驱动底部 Tab 红点
    this._unsubConvs = emKitSdk.dataLayer.subscribeConversations((items: Conversation[]): void => {
      let unread = 0;
      for (let i = 0; i < items.length; i++) {
        if (!items[i].isMuted) {
          unread += items[i].unreadCount;
        }
      }
      self._totalUnread = unread;
    });
    this._unsubReqs = emKitSdk.dataLayer.subscribeContactRequests((reqs: ContactRequest[]): void => {
      let pending = 0;
      for (let i = 0; i < reqs.length; i++) {
        if (reqs[i].status === ContactRequestStatus.Pending) {
          pending++;
        }
      }
      self._pendingRequestCount = pending;
    });

    // 监听连接状态
    emKitSdk.onConnectionChanged((p: ConnectionChangedPayload): void => {
      if (p.state === KitConnectionState.Connected) {
        self._connText = '在线';
        self._connOnline = true;
      } else if (p.state === KitConnectionState.Connecting) {
        self._connText = '连接中…';
        self._connOnline = false;
      } else {
        self._connText = '未连接';
        self._connOnline = false;
      }
    });

    // 监听后续期功能入口点击事件：Demo 统一提示「下期见」
    emKit.onEvent(EventNames.featureUnavailable, (payload: Object): void => {
      const p = payload as FeatureUnavailablePayload;
      self._showHint('下期见（' + p.feature + '）');
    });

    // 监听未接入原生选择器/录音器的占位动作事件，确保每个加号面板与语音按钮都有清晰反馈
    emKit.onEvent(EventNames.featureCustom, (payload: Object): void => {
      const p = payload as FeatureCustomPayload;
      if (p.actionId === ComposerPlusActions.image) {
        self._showHint('相册：请接入媒体选择插件（override Ops.mediaPickImage）');
      } else if (p.actionId === ComposerPlusActions.camera) {
        self._showHint('拍摄：请接入相机拍摄插件（override Ops.mediaCapture）');
      } else if (p.actionId === ComposerPlusActions.video) {
        self._showHint('视频：请接入视频选择插件（override Ops.mediaPickVideo）');
      } else if (p.actionId === ComposerPlusActions.file) {
        self._showHint('文件：请接入文件选择插件（override Ops.filePick）');
      } else if (p.actionId === ComposerPlusActions.card) {
        self._showHint('名片：请接入联系人选择插件（override Ops.contactPick）');
      } else if (p.actionId === 'voice.record') {
        self._showHint('语音：请接入麦克风录音插件（override Ops.voiceRecord）');
      } else {
        self._showHint('自定义扩展入口：' + p.actionId);
      }
    });

    // 监听 kit 反馈事件（如复制成功、撤回失败、置顶/编辑/转发/举报/翻译提示等）
    emKit.onEvent(EventNames.feedback, (payload: Object): void => {
      const p = payload as FeedbackPayload;
      if (p.kind === 'copied') {
        self._showHint('已复制到剪贴板');
      } else if (p.messageKey === 'pinned') {
        self._showHint('消息已置顶');
      } else if (p.messageKey === 'unpinned') {
        self._showHint('已取消置顶');
      } else if (p.messageKey === 'message_edited') {
        self._showHint('消息已编辑');
      } else if (p.messageKey === 'forward_success') {
        self._showHint('消息转发成功');
      } else if (p.messageKey === 'report_submitted') {
        self._showHint('举报已提交，感谢反馈');
      } else if (p.messageKey === 'report_override_required') {
        self._showHint('消息举报需宿主通过 emKit.override(Ops.messageReport) 对接业务 AppServer');
      } else if (p.messageKey === 'batch_deleted') {
        self._showHint('已批量删除选中消息');
      } else if (p.messageKey === 'thread_left') {
        self._showHint('已退出该话题');
      } else if (p.messageKey === 'translate_unavailable') {
        self._showHint('当前应用未开通翻译服务，可配置 translateProvider 接入自定义翻译');
      } else if (p.messageKey === 'message_not_in_window') {
        self._showHint('原消息不在当前已加载窗口中');
      } else if (p.kind === 'error') {
        if (p.messageKey === 'recall_failed') {
          self._showHint('撤回失败（可能已超过可撤回时限）');
        } else if (p.messageKey === 'report_failed') {
          self._showHint('举报提交失败，请检查网络或重新登录后重试');
        } else {
          self._showHint('操作失败');
        }
      } else if (p.kind === 'voice') {
        self._showHint('语音：请接入麦克风录音插件');
      }
    });
  }

  aboutToDisappear(): void {
    if (this._unsubConvs !== null) {
      this._unsubConvs();
      this._unsubConvs = null;
    }
    if (this._unsubReqs !== null) {
      this._unsubReqs();
      this._unsubReqs = null;
    }
  }

  /** 展示底部胶囊提示条 */
  private _showHint(msg: string): void {
    this._toastText = msg;
    setTimeout((): void => {
      if (this._toastText === msg) {
        this._toastText = '';
      }
    }, 2400);
  }

  /** 将当前用户最新昵称与头像立即写回 DataLayer，触发聊天页/会话列表/通讯录实时刷新 */
  private _syncSelfProfileToDataLayer(userId: string, nickname: string, avatarUrl: string): void {
    const uid = userId.trim();
    if (uid.length === 0) {
      return;
    }
    const selfUser: User = {
      userId: uid,
      nickname: nickname.length > 0 ? nickname : undefined,
      avatarUrl: avatarUrl.length > 0 ? avatarUrl : undefined,
    };
    emKitSdk.dataLayer.upsertUsers([selfUser]);
  }

  /** 从 server-demo 拉取最新个人资料（GET /api/me）并同步写回 DataLayer */
  private async _refreshMyProfile(): Promise<void> {
    if (this._sessionToken.length === 0) {
      return;
    }
    try {
      const me = await fetchMyProfile(this._sessionToken);
      this._myNickname = me.nickname.length > 0 ? me.nickname : me.easemobUserId;
      this._myAvatarUrl = me.avatarUrl !== undefined ? me.avatarUrl : '';
      this._mySignature = me.signature;
      this._syncSelfProfileToDataLayer(me.easemobUserId, this._myNickname, this._myAvatarUrl);
    } catch (_e) {
      // 忽略资料拉取失败
    }
  }

  /** 执行登录或注册并登录闭环 */
  private async _submitAuth(): Promise<void> {
    const uid = this._username.trim().toLowerCase();
    const pwd = this._password;
    if (uid.length === 0) {
      this._showHint('请输入用户名');
      return;
    }
    if (pwd.length < 6) {
      this._showHint('密码长度至少 6 位');
      return;
    }
    if (this._authMode === 'register' && pwd !== this._confirmPassword) {
      this._showHint('两次输入的密码不一致');
      return;
    }

    this._passwordCache = pwd;
    this._loading = true;
    try {
      if (this._authMode === 'register') {
        await registerDemoAccount(uid, pwd);
      }
      await emKitSdk.login(uid);
      // 若注册模式填写了选填昵称，自动同步到 PATCH /api/me
      const nick = this._regNickname.trim();
      if (this._authMode === 'register' && nick.length > 0 && this._sessionToken.length > 0) {
        try {
          const updated = await updateMyProfile(this._sessionToken, nick, this._mySignature);
          this._myNickname = updated.nickname;
          this._myAvatarUrl = updated.avatarUrl !== undefined ? updated.avatarUrl : this._myAvatarUrl;
          this._syncSelfProfileToDataLayer(uid, this._myNickname, this._myAvatarUrl);
        } catch (_e) {
          // 昵称同步失败不阻断登录成功
        }
      } else {
        await this._refreshMyProfile();
      }
      this._loggedIn = true;
      this._currentTab = 0;
      this._showHint(this._authMode === 'register' ? '注册并登录成功' : '登录成功');
    } catch (e) {
      const msg = (e instanceof Error) ? e.message : (this._authMode === 'register' ? '注册失败' : '登录失败');
      this._showHint(msg);
    } finally {
      this._loading = false;
    }
  }

  /** 保存个人昵称、头像与签名（PATCH /api/me）并立即写回 DataLayer 触发聊天页即时刷新 */
  private async _saveProfile(): Promise<void> {
    if (this._sessionToken.length === 0) {
      this._showHint('当前未获取到会话凭证，请重新登录');
      return;
    }
    this._savingProfile = true;
    try {
      const nextNick = this._draftNickname.trim();
      const nextAvatar = this._draftAvatarUrl.trim();
      const nextSig = this._draftSignature.trim();
      const updated = await updateMyProfile(
        this._sessionToken,
        nextNick,
        nextSig,
        nextAvatar
      );
      this._myNickname = updated.nickname.length > 0 ? updated.nickname : this._username;
      this._myAvatarUrl = updated.avatarUrl !== undefined ? updated.avatarUrl : nextAvatar;
      this._mySignature = updated.signature;
      // 立即同步写回 DataLayer 用户缓存，确保聊天页气泡头像与昵称即时刷新
      const uid = emKitSdk.currentUserId.length > 0 ? emKitSdk.currentUserId : this._username;
      this._syncSelfProfileToDataLayer(uid, this._myNickname, this._myAvatarUrl);
      this._editingProfile = false;
      this._showHint('个人资料已更新');
    } catch (e) {
      const msg = (e instanceof Error) ? e.message : '保存失败';
      this._showHint(msg);
    } finally {
      this._savingProfile = false;
    }
  }

  /** 带二次确认弹窗的退出登录 */
  private _confirmLogout(): void {
    AlertDialog.show({
      title: '退出登录',
      message: '确定要退出当前账号吗？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        fontColor: EmColors.muted,
        action: (): void => {},
      },
      secondaryButton: {
        value: '退出登录',
        fontColor: EmColors.danger,
        action: (): void => {
          this._doLogout();
        },
      },
    });
  }

  /** 执行登出并清理状态 */
  private async _doLogout(): Promise<void> {
    try {
      await emKitSdk.logout();
    } catch (_e) {
      // 忽略登出异常
    }
    this._navStack.clear();
    this._loggedIn = false;
    this._sessionToken = '';
    this._editingProfile = false;
    this._connText = '未连接';
    this._connOnline = false;
  }

  /** 自定义底部 Tab 项（翡翠绿选中态 + 未读红点） */
  @Builder
  private _buildTabBar(index: number, icon: string, label: string, badgeCount: number) {
    Column({ space: 3 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Text(icon)
          .fontSize(18)
          .fontWeight(this._currentTab === index ? FontWeight.Bold : FontWeight.Normal)
          .fontColor(this._currentTab === index ? EmColors.brand : EmColors.muted)
          .padding({ left: 8, right: 8, top: 2 })

        if (badgeCount > 0) {
          Text(badgeCount > 99 ? '99+' : String(badgeCount))
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .fontColor(EmColors.surface)
            .backgroundColor(EmColors.danger)
            .constraintSize({ minWidth: 16 })
            .height(16)
            .textAlign(TextAlign.Center)
            .padding({ left: 4, right: 4 })
            .borderRadius(8)
        }
      }
      .height(24)

      Text(label)
        .fontSize(11)
        .fontWeight(this._currentTab === index ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this._currentTab === index ? EmColors.brand : EmColors.muted)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(EmColors.surface)
  }

  /** 标准登录 / 注册页（对齐设计稿 01 & 01b） */
  @Builder
  private _buildAuthPage() {
    Scroll() {
      Column({ space: 20 }) {
        // 顶部品牌区：翡翠绿圆角方块标「环」
        Column({ space: 10 }) {
          Stack() {
            Text('环')
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .fontColor(EmColors.surface)
          }
          .width(64)
          .height(64)
          .borderRadius(18)
          .backgroundColor(EmColors.brand)

          Text('环信 IM')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor(EmColors.ink)

          Text(this._authMode === 'login' ? '使用账号登录，体验 5.x 全新翡翠绿 UIKit' : '创建新账号并立即登录体验')
            .fontSize(13)
            .fontColor(EmColors.muted)
        }
        .width('100%')
        .margin({ top: 36, bottom: 4 })

        // 纯白登录/注册表单卡片
        Column({ space: 14 }) {
          // 「登录 | 注册」分段切换胶囊
          Row() {
            Text('登录')
              .layoutWeight(1)
              .height(36)
              .fontSize(14)
              .fontWeight(this._authMode === 'login' ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(this._authMode === 'login' ? EmColors.brand : EmColors.muted)
              .textAlign(TextAlign.Center)
              .backgroundColor(this._authMode === 'login' ? EmColors.surface : Color.Transparent)
              .borderRadius(9)
              .onClick(() => {
                this._authMode = 'login';
              })

            Text('注册')
              .layoutWeight(1)
              .height(36)
              .fontSize(14)
              .fontWeight(this._authMode === 'register' ? FontWeight.Bold : FontWeight.Normal)
              .fontColor(this._authMode === 'register' ? EmColors.brand : EmColors.muted)
              .textAlign(TextAlign.Center)
              .backgroundColor(this._authMode === 'register' ? EmColors.surface : Color.Transparent)
              .borderRadius(9)
              .onClick(() => {
                this._authMode = 'register';
              })
          }
          .width('100%')
          .padding(4)
          .backgroundColor(EmColors.bg)
          .borderRadius(12)

          // 用户名输入框
          Column({ space: 6 }) {
            Text('用户名')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.ink)
              .alignSelf(ItemAlign.Start)
            TextInput({ placeholder: '字母、数字、下划线或点号', text: this._username })
              .width('100%')
              .height(44)
              .fontSize(15)
              .fontColor(EmColors.ink)
              .placeholderColor(EmColors.muted)
              .backgroundColor(EmColors.bg)
              .borderRadius(10)
              .onChange((v: string) => {
                this._username = v;
              })
          }
          .width('100%')

          // 密码输入框（带显隐切换）
          Column({ space: 6 }) {
            Text('密码')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.ink)
              .alignSelf(ItemAlign.Start)
            Row({ space: 8 }) {
              TextInput({ placeholder: '请输入至少 6 位密码', text: this._password })
                .type(this._showPassword ? InputType.Normal : InputType.Password)
                .showPasswordIcon(false)
                .layoutWeight(1)
                .height(44)
                .fontSize(15)
                .fontColor(EmColors.ink)
                .placeholderColor(EmColors.muted)
                .backgroundColor(Color.Transparent)
                .onChange((v: string) => {
                  this._password = v;
                })
              Text(this._showPassword ? '隐藏' : '显示')
                .fontSize(13)
                .fontColor(EmColors.brand)
                .padding({ left: 8, right: 12 })
                .onClick(() => {
                  this._showPassword = !this._showPassword;
                })
            }
            .width('100%')
            .backgroundColor(EmColors.bg)
            .borderRadius(10)
          }
          .width('100%')

          // 登录模式：保持登录状态
          if (this._authMode === 'login') {
            Row({ space: 8 }) {
              Checkbox()
                .select(this._keepLoggedIn)
                .selectedColor(EmColors.brand)
                .width(18)
                .height(18)
                .onChange((checked: boolean) => {
                  this._keepLoggedIn = checked;
                })
              Text('保持登录状态')
                .fontSize(13)
                .fontColor(EmColors.muted)
                .onClick(() => {
                  this._keepLoggedIn = !this._keepLoggedIn;
                })
              Blank()
            }
            .width('100%')
            .padding({ top: 2 })
          }

          // 注册模式：确认密码（带显隐）+ 选填昵称
          if (this._authMode === 'register') {
            Column({ space: 6 }) {
              Text('确认密码')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(EmColors.ink)
                .alignSelf(ItemAlign.Start)
              Row({ space: 8 }) {
                TextInput({ placeholder: '再次输入密码', text: this._confirmPassword })
                  .type(this._showConfirmPassword ? InputType.Normal : InputType.Password)
                  .showPasswordIcon(false)
                  .layoutWeight(1)
                  .height(44)
                  .fontSize(15)
                  .fontColor(EmColors.ink)
                  .placeholderColor(EmColors.muted)
                  .backgroundColor(Color.Transparent)
                  .onChange((v: string) => {
                    this._confirmPassword = v;
                  })
                Text(this._showConfirmPassword ? '隐藏' : '显示')
                  .fontSize(13)
                  .fontColor(EmColors.brand)
                  .padding({ left: 8, right: 12 })
                  .onClick(() => {
                    this._showConfirmPassword = !this._showConfirmPassword;
                  })
              }
              .width('100%')
              .backgroundColor(EmColors.bg)
              .borderRadius(10)
            }
            .width('100%')

            Column({ space: 6 }) {
              Text('昵称（选填）')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(EmColors.ink)
                .alignSelf(ItemAlign.Start)
              TextInput({ placeholder: '留空将默认使用用户名', text: this._regNickname })
                .width('100%')
                .height(44)
                .fontSize(15)
                .fontColor(EmColors.ink)
                .placeholderColor(EmColors.muted)
                .backgroundColor(EmColors.bg)
                .borderRadius(10)
                .onChange((v: string) => {
                  this._regNickname = v;
                })
            }
            .width('100%')
          }

          // 主操作按钮
          Button(
            this._loading
              ? (this._authMode === 'register' ? '注册登录中…' : '登录中…')
              : (this._authMode === 'register' ? '注册并登录' : '登录')
          )
            .width('100%')
            .height(46)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(EmColors.surface)
            .backgroundColor(EmColors.brand)
            .borderRadius(12)
            .margin({ top: 6 })
            .enabled(!this._loading)
            .onClick(() => {
              this._submitAuth();
            })
        }
        .width('100%')
        .padding(20)
        .backgroundColor(EmColors.surface)
        .borderRadius(18)
        .border({ width: 0.5, color: EmColors.line })
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 32 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(EmColors.bg)
  }

  /** 「我的」Tab 页面（资料卡片 + 编辑昵称签名 + 二次确认退出登录） */
  @Builder
  private _buildMeTab() {
    Column() {
      // 顶部标题栏
      Row() {
        Text('我的')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(EmColors.ink)
        Blank()
        Row({ space: 6 }) {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this._connOnline ? EmColors.brand : EmColors.muted)
          Text(this._connText)
            .fontSize(12)
            .fontColor(this._connOnline ? EmColors.brand : EmColors.muted)
        }
        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
        .backgroundColor(this._connOnline ? EmColors.brandSoft : EmColors.bg)
        .borderRadius(12)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 12 })
      .backgroundColor(EmColors.surface)

      Divider().color(EmColors.line)

      Scroll() {
        Column({ space: 14 }) {
          // 个人资料白底卡片
          Column({ space: 14 }) {
            Row({ space: 14 }) {
              EmAvatar({
                userId: this._username,
                displayName: this._myNickname.length > 0 ? this._myNickname : this._username,
                avatarUrl: this._myAvatarUrl,
                avatarSize: 60,
                radius: 15,
                fallbackBg: emAvatarColor(this._username),
                initialFontSize: 24,
              })

              Column({ space: 4 }) {
                Text(this._myNickname.length > 0 ? this._myNickname : this._username)
                  .fontSize(19)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(EmColors.ink)
                Text('ID：' + this._username)
                  .fontSize(13)
                  .fontColor(EmColors.muted)
                Text(this._mySignature.length > 0 ? this._mySignature : '这个人很懒，还没有填写个人签名')
                  .fontSize(13)
                  .fontColor(EmColors.muted)
                  .margin({ top: 2 })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')

            Button(this._editingProfile ? '收起编辑' : '编辑个人资料')
              .width('100%')
              .height(40)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.brand)
              .backgroundColor(EmColors.brandSoft)
              .borderRadius(10)
              .onClick(() => {
                if (!this._editingProfile) {
                  this._draftNickname = this._myNickname.length > 0 ? this._myNickname : this._username;
                  this._draftAvatarUrl = this._myAvatarUrl;
                  this._draftSignature = this._mySignature;
                }
                this._editingProfile = !this._editingProfile;
              })
          }
          .width('100%')
          .padding(18)
          .backgroundColor(EmColors.surface)
          .borderRadius(14)

          // 编辑昵称与个人签名表单卡片（对接 PATCH /api/me）
          if (this._editingProfile) {
            Column({ space: 12 }) {
              Text('修改个人资料')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(EmColors.ink)
                .alignSelf(ItemAlign.Start)

              Column({ space: 6 }) {
                Text('昵称')
                  .fontSize(13)
                  .fontColor(EmColors.muted)
                  .alignSelf(ItemAlign.Start)
                TextInput({ placeholder: '输入新昵称', text: this._draftNickname })
                  .width('100%')
                  .height(42)
                  .fontSize(15)
                  .fontColor(EmColors.ink)
                  .backgroundColor(EmColors.bg)
                  .borderRadius(10)
                  .onChange((v: string) => {
                    this._draftNickname = v;
                  })
              }
              .width('100%')

              Column({ space: 6 }) {
                Text('头像 URL（选填）')
                  .fontSize(13)
                  .fontColor(EmColors.muted)
                  .alignSelf(ItemAlign.Start)
                TextInput({ placeholder: '输入头像图片地址（http/https）', text: this._draftAvatarUrl })
                  .width('100%')
                  .height(42)
                  .fontSize(14)
                  .fontColor(EmColors.ink)
                  .backgroundColor(EmColors.bg)
                  .borderRadius(10)
                  .onChange((v: string) => {
                    this._draftAvatarUrl = v;
                  })
              }
              .width('100%')

              Column({ space: 6 }) {
                Text('个人签名')
                  .fontSize(13)
                  .fontColor(EmColors.muted)
                  .alignSelf(ItemAlign.Start)
                TextInput({ placeholder: '写一句个性签名…', text: this._draftSignature })
                  .width('100%')
                  .height(42)
                  .fontSize(15)
                  .fontColor(EmColors.ink)
                  .backgroundColor(EmColors.bg)
                  .borderRadius(10)
                  .onChange((v: string) => {
                    this._draftSignature = v;
                  })
              }
              .width('100%')

              Row({ space: 10 }) {
                Button('取消')
                  .layoutWeight(1)
                  .height(42)
                  .fontSize(14)
                  .fontColor(EmColors.muted)
                  .backgroundColor(EmColors.bg)
                  .borderRadius(10)
                  .onClick(() => {
                    this._editingProfile = false;
                  })
                Button(this._savingProfile ? '保存中…' : '保存修改')
                  .layoutWeight(1)
                  .height(42)
                  .fontSize(14)
                  .fontColor(EmColors.surface)
                  .backgroundColor(EmColors.brand)
                  .borderRadius(10)
                  .enabled(!this._savingProfile)
                  .onClick(() => {
                    this._saveProfile();
                  })
              }
              .width('100%')
              .margin({ top: 4 })
            }
            .width('100%')
            .padding(16)
            .backgroundColor(EmColors.surface)
            .borderRadius(14)
          }

          // 退出登录按钮（带二次确认弹窗）
          Button('退出登录')
            .width('100%')
            .height(46)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(EmColors.danger)
            .backgroundColor(EmColors.surface)
            .borderRadius(12)
            .border({ width: 1, color: EmColors.dangerSoft })
            .margin({ top: 8 })
            .onClick(() => {
              this._confirmLogout();
            })
        }
        .width('100%')
        .padding(16)
      }
      .width('100%')
      .layoutWeight(1)
      .backgroundColor(EmColors.bg)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(EmColors.surface)
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (!this._loggedIn) {
        this._buildAuthPage()
      } else {
        // 已登录主界面：Navigation 托管全部内置页面，首页为三 Tab 框架
        Navigation(this._navStack) {
          Tabs({ barPosition: BarPosition.End, index: this._currentTab }) {
            TabContent() {
              ConversationListPage()
            }
            .tabBar(this._buildTabBar(0, '💬', '消息', this._totalUnread))

            TabContent() {
              ContactListPage()
            }
            .tabBar(this._buildTabBar(1, '👥', '通讯录', this._pendingRequestCount))

            TabContent() {
              this._buildMeTab()
            }
            .tabBar(this._buildTabBar(2, '👤', '我的', 0))
          }
          .barHeight(56)
          .barBackgroundColor(EmColors.surface)
          .onChange((idx: number) => {
            this._currentTab = idx;
            if (idx === 2) {
              this._refreshMyProfile();
            }
          })
          .width('100%')
          .height('100%')
        }
        .navDestination(EmKitPageBuilder)
        .mode(NavigationMode.Stack)
        .hideTitleBar(true)
      }

      // 宿主统一反馈提示条
      if (this._toastText.length > 0) {
        Text(this._toastText)
          .fontSize(13)
          .fontColor(EmColors.surface)
          .backgroundColor('#E616201E')
          .padding({ left: 16, right: 16, top: 9, bottom: 9 })
          .borderRadius(20)
          .margin({ bottom: 72 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(EmColors.bg)
  }
}
