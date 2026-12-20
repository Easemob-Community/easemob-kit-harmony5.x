// EmKit SDK 集成层：setup / login / logout + 全套一期数据层 Op 与 SDK 监听器绑定
// 基于 @easemob/chatsdk 5.2.0 API，遵循 ArkTS 严格类型规范。

import {
  ChatClient,
  ConnectionListener,
  ChatMessageListener,
  ConversationListener,
  ContactListener,
  GroupListener,
  ChatMessage,
  TextMessageBody,
  ImageMessageBody,
  VoiceMessageBody,
  VideoMessageBody,
  FileMessageBody,
  LocationMessageBody,
  CustomMessageBody,
  ContentType,
  MessageStatus as SdkMsgStatus,
  MessageDirection as SdkMsgDirection,
  ChatType,
  ConversationType as SdkConvType,
  MessageExtType,
  DataSyncType,
  Conversation as SdkConversation,
  Group as SdkGroup,
  GroupOptions,
  GroupPermissionType,
  GroupMember as SdkGroupMember,
  PushRemindType,
  RecallMessageInfo,
  UserInfo as SdkUserInfo,
} from '@easemob/chatsdk';
import { EmKit, emKit } from './EmKit';
import { KitConfig } from './KitConfig';
import { DataLayer } from '../data/DataLayer';
import { createBuiltinPlugins } from '../plugins/BuiltinPlugins';
import {
  Ops,
  EventNames,
  ConversationType,
  ConnectionState as KitConnState,
  MessageType,
  MessageStatus,
  MessageDirection,
  GroupMemberRole,
  ContactRequestStatus,
  Conversation,
  Message,
  User,
  ContactRequest,
  Group,
  GroupMember,
  Attachment,
  Location,
  UserCard,
  AuthLoginInput,
  ConversationLoadListInput,
  ConversationLoadListOutput,
  ConversationDeleteInput,
  ConversationClearMessagesInput,
  ConversationMarkReadInput,
  ConversationSetPinnedInput,
  ConversationSetMutedInput,
  MessageSendInput,
  MessageSendOutput,
  MessageResendInput,
  MessageResendOutput,
  MessageLoadHistoryInput,
  MessageLoadHistoryOutput,
  MessageRecallInput,
  MessageDeleteInput,
  MessageSendReadAckInput,
  MessageDownloadAttachmentInput,
  MessageDownloadAttachmentOutput,
  ContactLoadListOutput,
  ContactSearchUserInput,
  ContactSearchUserOutput,
  ContactSendRequestInput,
  ContactLoadRequestsOutput,
  ContactAcceptRequestInput,
  ContactDeclineRequestInput,
  ContactRemoveInput,
  GroupLoadJoinedInput,
  GroupLoadJoinedOutput,
  GroupFetchInfoInput,
  GroupFetchInfoOutput,
  GroupCreateInput,
  GroupCreateOutput,
  GroupUpdateInfoInput,
  GroupLoadMembersInput,
  GroupLoadMembersOutput,
  GroupAddMembersInput,
  GroupRemoveMembersInput,
  GroupSetAdminInput,
  GroupLeaveInput,
  GroupDestroyInput,
  GroupTransferOwnerInput,
  ConnectionChangedPayload,
} from '../catalog/Catalog';

// ── 类型映射辅助函数 ──────────────────────────────────────────────────────────

/** 将 Kit 会话类型转换为 SDK 会话类型 */
function kitConvTypeToSdk(t: ConversationType): SdkConvType {
  return t === ConversationType.Group ? SdkConvType.GroupChat : SdkConvType.Chat;
}

/** 将 SDK 会话类型转换为 Kit 会话类型 */
function sdkConvTypeToKit(t: SdkConvType): ConversationType {
  return t === SdkConvType.GroupChat ? ConversationType.Group : ConversationType.Single;
}

/** 将 Kit 会话类型转换为 SDK 聊天类型 */
function kitConvTypeToChatType(t: ConversationType): ChatType {
  return t === ConversationType.Group ? ChatType.GroupChat : ChatType.Chat;
}

/** 将 SDK 消息状态转换为 Kit 消息状态 */
function sdkMsgStatusToKit(s: SdkMsgStatus, dir: SdkMsgDirection): MessageStatus {
  if (dir === SdkMsgDirection.RECEIVE) {
    return MessageStatus.Received;
  }
  if (s === SdkMsgStatus.SUCCESS) {
    return MessageStatus.Sent;
  }
  if (s === SdkMsgStatus.FAIL) {
    return MessageStatus.Failed;
  }
  if (s === SdkMsgStatus.PROGRESSING || s === SdkMsgStatus.CREATE) {
    return MessageStatus.Sending;
  }
  return MessageStatus.Received;
}

/** 将 SDK 群成员角色枚举转换为 Kit 角色枚举 */
function sdkRoleToKit(role: GroupPermissionType): GroupMemberRole {
  if (role === GroupPermissionType.OWNER) {
    return GroupMemberRole.Owner;
  }
  if (role === GroupPermissionType.ADMIN) {
    return GroupMemberRole.Admin;
  }
  return GroupMemberRole.Member;
}

/** 提取 SDK 消息 ext 字典为 Record<string, string> */
function extractExtMap(msg: ChatMessage): Record<string, string> {
  const extMap: Record<string, string> = {};
  const msgExt = msg.ext();
  if (msgExt !== null && msgExt !== undefined) {
    msgExt.forEach((v: MessageExtType, k: string): void => {
      extMap[k] = String(v);
    });
  }
  return extMap;
}

/** 将 Kit 消息 ext 写入 SDK 消息 */
function applyExtMap(sdkMsg: ChatMessage, ext: Record<string, string>): void {
  const keys = Object.keys(ext);
  if (keys.length === 0) {
    return;
  }
  const map: Map<string, MessageExtType> = new Map();
  for (let i = 0; i < keys.length; i++) {
    map.set(keys[i], ext[keys[i]]);
  }
  sdkMsg.setExt(map);
}

/** 将 SDK ChatMessage 转换为 Kit 统一 Message 模型（支持 7 种一期消息类型） */
function sdkMsgToKit(msg: ChatMessage, convType: ConversationType): Message {
  const contentType = msg.getType();
  const bodyRaw = msg.getBody();
  let msgType: MessageType = MessageType.Text;
  let text: string | undefined = undefined;
  let attachment: Attachment | undefined = undefined;
  let location: Location | undefined = undefined;
  let card: UserCard | undefined = undefined;

  if (contentType === ContentType.TXT && bodyRaw !== null) {
    msgType = MessageType.Text;
    const tb = bodyRaw as TextMessageBody;
    text = tb.getContent();
  } else if (contentType === ContentType.IMAGE && bodyRaw !== null) {
    msgType = MessageType.Image;
    const ib = bodyRaw as ImageMessageBody;
    attachment = {
      remoteUrl: ib.getRemoteUrl(),
      localPath: ib.getLocalPath(),
      thumbnailUrl: ib.getThumbnailRemoteUrl(),
      fileName: ib.getFileName(),
      sizeBytes: ib.getFileLength(),
      width: ib.getWidth(),
      height: ib.getHeight(),
    };
  } else if (contentType === ContentType.VOICE && bodyRaw !== null) {
    msgType = MessageType.Voice;
    const vb = bodyRaw as VoiceMessageBody;
    attachment = {
      remoteUrl: vb.getRemoteUrl(),
      localPath: vb.getLocalPath(),
      fileName: vb.getFileName(),
      sizeBytes: vb.getFileLength(),
      durationMs: vb.getDuration() * 1000,
    };
  } else if (contentType === ContentType.VIDEO && bodyRaw !== null) {
    msgType = MessageType.Video;
    const vdb = bodyRaw as VideoMessageBody;
    const remoteThumb = vdb.getThumbnailRemoteUrl();
    const localThumb = vdb.getThumbnailLocalPath();
    attachment = {
      remoteUrl: vdb.getRemoteUrl(),
      localPath: vdb.getLocalPath(),
      thumbnailUrl: remoteThumb.length > 0 ? remoteThumb : localThumb,
      fileName: vdb.getFileName(),
      sizeBytes: vdb.getFileLength(),
      width: vdb.getThumbnailWidth(),
      height: vdb.getThumbnailHeight(),
      durationMs: vdb.getDuration() * 1000,
    };
  } else if (contentType === ContentType.FILE && bodyRaw !== null) {
    msgType = MessageType.File;
    const fb = bodyRaw as FileMessageBody;
    attachment = {
      remoteUrl: fb.getRemoteUrl(),
      localPath: fb.getLocalPath(),
      fileName: fb.getFileName(),
      sizeBytes: fb.getFileLength(),
    };
  } else if (contentType === ContentType.LOCATION && bodyRaw !== null) {
    msgType = MessageType.Location;
    const lb = bodyRaw as LocationMessageBody;
    location = {
      latitude: lb.getLatitude(),
      longitude: lb.getLongitude(),
      name: lb.getBuildingName(),
      address: lb.getAddress(),
    };
  } else if (contentType === ContentType.CUSTOM && bodyRaw !== null) {
    const cb = bodyRaw as CustomMessageBody;
    if (cb.event() === 'userCard') {
      msgType = MessageType.UserCard;
      const params = cb.getParams();
      const uid = params.get('uid') ?? params.get('userId') ?? '';
      const nick = params.get('nickname') ?? '';
      const avatar = params.get('avatar') ?? params.get('avatarUrl') ?? '';
      card = {
        userId: uid,
        nickname: nick.length > 0 ? nick : undefined,
        avatarUrl: avatar.length > 0 ? avatar : undefined,
      };
    } else {
      msgType = MessageType.Text;
      text = '[' + cb.event() + ']';
    }
  }

  const sdkDir = msg.getDirection();
  const kitDir: MessageDirection = sdkDir === SdkMsgDirection.SEND
    ? MessageDirection.Send
    : MessageDirection.Receive;

  const kitMsg: Message = {
    messageId: msg.getMsgId(),
    localId: msg.getMsgId(),
    conversationId: msg.getConversationId(),
    conversationType: convType,
    from: msg.getFrom(),
    to: msg.getTo(),
    type: msgType,
    text: text,
    attachment: attachment,
    location: location,
    card: card,
    timestamp: msg.getServerTimestamp(),
    localTimestamp: msg.getLocalTimestamp(),
    status: sdkMsgStatusToKit(msg.getStatus(), sdkDir),
    direction: kitDir,
    ext: extractExtMap(msg),
  };
  return kitMsg;
}

/** 将 Kit 待发送 Message 构造为 SDK ChatMessage（支持 7 种一期消息类型） */
function kitMsgToSdkSend(inputMsg: Message): ChatMessage {
  const to = inputMsg.to.length > 0 ? inputMsg.to : inputMsg.conversationId;
  const chatType = kitConvTypeToChatType(inputMsg.conversationType);
  let sdkMsg: ChatMessage | undefined = undefined;

  if (inputMsg.type === MessageType.Text) {
    sdkMsg = ChatMessage.createTextSendMessage(to, inputMsg.text ?? '');
  } else if (inputMsg.type === MessageType.Image) {
    const path = inputMsg.attachment?.localPath ?? '';
    sdkMsg = ChatMessage.createImageSendMessage(to, path, false);
  } else if (inputMsg.type === MessageType.Voice) {
    const path = inputMsg.attachment?.localPath ?? '';
    const durSec = Math.max(1, Math.round((inputMsg.attachment?.durationMs ?? 1000) / 1000));
    sdkMsg = ChatMessage.createVoiceSendMessage(to, path, durSec);
  } else if (inputMsg.type === MessageType.Video) {
    const path = inputMsg.attachment?.localPath ?? '';
    const durSec = Math.max(1, Math.round((inputMsg.attachment?.durationMs ?? 1000) / 1000));
    sdkMsg = ChatMessage.createVideoSendMessage(to, path, durSec, inputMsg.attachment?.thumbnailUrl);
  } else if (inputMsg.type === MessageType.File) {
    const path = inputMsg.attachment?.localPath ?? '';
    sdkMsg = ChatMessage.createFileSendMessage(to, path);
  } else if (inputMsg.type === MessageType.Location) {
    const loc = inputMsg.location;
    if (loc === undefined) {
      throw new Error('emkit: location payload is required for location message');
    }
    sdkMsg = ChatMessage.createLocationSendMessage(
      to,
      loc.latitude,
      loc.longitude,
      loc.address ?? '',
      loc.name ?? ''
    );
  } else if (inputMsg.type === MessageType.UserCard) {
    const card = inputMsg.card;
    if (card === undefined) {
      throw new Error('emkit: card payload is required for userCard message');
    }
    const body = new CustomMessageBody('userCard');
    const params: Map<string, string> = new Map();
    params.set('uid', card.userId);
    params.set('userId', card.userId);
    if (card.nickname !== undefined) {
      params.set('nickname', card.nickname);
    }
    if (card.avatarUrl !== undefined) {
      params.set('avatar', card.avatarUrl);
    }
    body.setParams(params);
    sdkMsg = ChatMessage.createSendMessage(to, body, chatType);
  }

  if (sdkMsg === undefined) {
    throw new Error('emkit: failed to create SDK message for type ' + inputMsg.type);
  }

  sdkMsg.setChatType(chatType);

  // 合并 ext（位置消息补充 coordType = gcj02）
  const extCopy: Record<string, string> = {};
  const keys = Object.keys(inputMsg.ext);
  for (let i = 0; i < keys.length; i++) {
    extCopy[keys[i]] = inputMsg.ext[keys[i]];
  }
  if (inputMsg.type === MessageType.Location && extCopy['coordType'] === undefined) {
    extCopy['coordType'] = 'gcj02';
  }
  applyExtMap(sdkMsg, extCopy);

  return sdkMsg;
}

/** 将 SDK Conversation 转换为 Kit Conversation */
function sdkConvToKit(sdkConv: SdkConversation, prevMuted: boolean): Conversation {
  const kitType = sdkConvTypeToKit(sdkConv.getType());
  const latest = sdkConv.getLatestMessage();
  let lastMsg: Message | undefined = undefined;
  let lastAt = 0;
  if (latest !== undefined) {
    lastMsg = sdkMsgToKit(latest, kitType);
    lastAt = lastMsg.timestamp > 0 ? lastMsg.timestamp : lastMsg.localTimestamp;
  }
  const convName = sdkConv.getConversationName();
  const convAvatar = sdkConv.getConversationAvatar();
  return {
    conversationId: sdkConv.conversationId(),
    type: kitType,
    unreadCount: sdkConv.getUnreadMsgCount(),
    lastMessage: lastMsg,
    lastMessageAt: lastAt,
    isPinned: sdkConv.isPinned(),
    isMuted: prevMuted,
    name: convName.length > 0 ? convName : undefined,
    avatarUrl: convAvatar.length > 0 ? convAvatar : undefined,
  };
}

/** 将 SDK Group 转换为 Kit Group */
function sdkGroupToKit(g: SdkGroup): Group {
  const name = g.groupName();
  const desc = g.description();
  const ann = g.announcement();
  const owner = g.owner();
  return {
    groupId: g.groupId(),
    name: name.length > 0 ? name : undefined,
    description: desc.length > 0 ? desc : undefined,
    announcement: ann.length > 0 ? ann : undefined,
    ownerId: owner.length > 0 ? owner : undefined,
    memberCount: g.membersCount(),
  };
}

/** 连接状态监听器类型 */
type ConnChangedListener = (payload: ConnectionChangedPayload) => void;

/** 附件上传进度监听器类型（key 为 messageId/localId，value 为 0–100 整数进度） */
type UploadProgressListener = (progressMap: Record<string, number>) => void;

/** 判断消息类型是否携带可上传附件 */
function isAttachmentMessageType(t: MessageType): boolean {
  return (
    t === MessageType.Image ||
    t === MessageType.Video ||
    t === MessageType.File ||
    t === MessageType.Voice
  );
}

/** 无负载事件占位 */
class EmptyEventPayload {}

// ── EmKitSdk ───────────────────────────────────────────────────────────────────

/**
 * EmKitSdk — SDK 接入层，包装 EmKit 单例，负责：
 * - setup：接入已初始化的 ChatClient 与 KitConfig，安装内置与宿主插件，挂载监听器与全套数据层 Op
 * - login / logout：通过 auth.login / auth.logout Op 执行，处理 token 续期与切账号清库
 * - DataLayer：维护会话、消息、联系人、好友申请、群组、群成员内存视图
 */
export class EmKitSdk {
  private _kit: EmKit;
  private _client: ChatClient | null = null;
  private _config: KitConfig | null = null;
  private _dataLayer: DataLayer = new DataLayer();
  private _mutedMap: Map<string, boolean> = new Map();

  private _connListener: ConnectionListener | null = null;
  private _msgListener: ChatMessageListener | null = null;
  private _convListener: ConversationListener | null = null;
  private _contactListener: ContactListener | null = null;
  private _groupListener: GroupListener | null = null;
  private _connChangedListeners: ConnChangedListener[] = [];
  // 正在上传中的附件实时进度表（key 为 localId/messageId，value 为 0–100）
  private _uploadProgress: Map<string, number> = new Map();
  // 附件上传进度订阅者列表（登出时不强制清空，由页面自行取消订阅）
  private _uploadProgressListeners: UploadProgressListener[] = [];

  constructor(kit: EmKit) {
    this._kit = kit;
  }

  /** 获取数据层实例 */
  get dataLayer(): DataLayer {
    return this._dataLayer;
  }

  /** 获取底层 EmKit 注册表 */
  get kit(): EmKit {
    return this._kit;
  }

  /** 获取当前登录用户 ID */
  get currentUserId(): string {
    return this._client !== null ? this._client.getCurrentUser() : '';
  }

  /** 注册 connection.changed 事件监听（登出时不清空） */
  onConnectionChanged(listener: ConnChangedListener): void {
    this._connChangedListeners.push(listener);
  }

  /** 订阅全附件发送上传实时进度变更，返回取消订阅函数 */
  subscribeUploadProgress(listener: UploadProgressListener): () => void {
    this._uploadProgressListeners.push(listener);
    // 订阅时立即同步一份当前进度快照，保证进入页面即可看到进行中的上传
    listener(this._buildUploadProgressSnapshot());
    return (): void => {
      const idx = this._uploadProgressListeners.indexOf(listener);
      if (idx >= 0) {
        this._uploadProgressListeners.splice(idx, 1);
      }
    };
  }

  /** 构建只读快照 Record，供 ArkUI @State 响应式更新 */
  private _buildUploadProgressSnapshot(): Record<string, number> {
    const snapshot: Record<string, number> = {};
    this._uploadProgress.forEach((pct: number, key: string): void => {
      snapshot[key] = pct;
    });
    return snapshot;
  }

  /** 更新或清理单条附件消息的上传进度，并广播给全部订阅者 */
  private _updateUploadProgress(key: string, percent: number | undefined): void {
    if (percent !== undefined) {
      const clamped = Math.max(0, Math.min(100, Math.round(percent)));
      this._uploadProgress.set(key, clamped);
    } else {
      this._uploadProgress.delete(key);
    }
    const snapshot = this._buildUploadProgressSnapshot();
    for (let i = 0; i < this._uploadProgressListeners.length; i++) {
      this._uploadProgressListeners[i](snapshot);
    }
  }

  /** 清空全部上传进度记录并广播空快照 */
  private _clearUploadProgress(): void {
    if (this._uploadProgress.size === 0) {
      return;
    }
    this._uploadProgress.clear();
    const emptySnapshot: Record<string, number> = {};
    for (let i = 0; i < this._uploadProgressListeners.length; i++) {
      this._uploadProgressListeners[i](emptySnapshot);
    }
  }

  private _emitConnChanged(state: KitConnState): void {
    const payload: ConnectionChangedPayload = { state: state };
    for (let i = 0; i < this._connChangedListeners.length; i++) {
      this._connChangedListeners[i](payload);
    }
    this._kit.emitEvent(EventNames.connectionChanged, payload);
  }

  /**
   * setup：接入已初始化的 SDK，注册全套数据层 Op、SDK 监听器，
   * 并按「内置插件 → 宿主插件 → 宿主 onSetup 配置」顺序初始化。
   */
  setup(client: ChatClient, config: KitConfig): void {
    // 若重复 setup 先卸掉旧 SDK 监听
    this._removeSdkListeners();
    this._client = client;
    this._config = config;

    if (config.navAdapter !== undefined) {
      this._kit.setAdapter(config.navAdapter);
    }

    // 1. 注册全部 SDK 数据层 Op
    this._registerOps();

    // 2. 安装内置插件（默认开启）
    if (config.enableBuiltinPlugins !== false) {
      this._kit.installPlugins(createBuiltinPlugins(this._kit));
    }

    // 3. 安装宿主显式传入的插件
    if (config.plugins !== undefined && config.plugins.length > 0) {
      this._kit.installPlugins(config.plugins);
    }

    // 4. 执行宿主最终配置（优先级最高）
    if (config.onSetup !== undefined) {
      config.onSetup(this._kit);
    }

    // 5. 挂载 SDK 回调监听器（若宿主绕过 kit 直接用 SDK 登录也能自动同步）
    this._attachSdkListeners(client);
  }

  // ── 挂载 SDK 监听器 ────────────────────────────────────────────────────────

  private _attachSdkListeners(client: ChatClient): void {
    const self = this;

    // 1) 连接与数据同步监听
    const connListener: ConnectionListener = {
      onConnected: (): void => {
        self._emitConnChanged(KitConnState.Connected);
        self._refreshConversations(client);
      },
      onDisconnected: (_code: number): void => {
        self._emitConnChanged(KitConnState.Disconnected);
      },
      onDataSyncFinish: (type: DataSyncType, errorCode: number): void => {
        if (errorCode === 0 && type === DataSyncType.CONVERSATIONS) {
          self._refreshConversations(client);
        }
      },
      onOfflineMessageSyncFinish: (): void => {
        self._refreshConversations(client);
      },
      onTokenWillExpire: (): void => {
        self._handleTokenRenewal(false);
      },
      onTokenExpired: (): void => {
        self._handleTokenRenewal(true);
      },
    };
    this._connListener = connListener;
    client.addConnectionListener(connListener);

    // 2) 消息与会话监听
    const cm = client.chatManager();
    if (cm !== undefined) {
      const msgListener: ChatMessageListener = {
        onMessageReceived: (messages: ChatMessage[]): void => {
          self._handleIncomingMessages(client, messages);
        },
        onMessageRecalled: (recallInfos: RecallMessageInfo[]): void => {
          for (let i = 0; i < recallInfos.length; i++) {
            const rid = recallInfos[i].getRecallMessageId();
            if (rid.length > 0) {
              self._dataLayer.removeMessageById(rid);
            }
          }
          self._refreshConversations(client);
        },
      };
      this._msgListener = msgListener;
      cm.addMessageListener(msgListener);

      const convListener: ConversationListener = {
        onConversationUpdate: (): void => {
          self._refreshConversations(client);
        },
      };
      this._convListener = convListener;
      cm.addConversationListener(convListener);
    }

    // 3) 联系人与好友申请监听
    const ctm = client.contactManager();
    if (ctm !== undefined) {
      const contactListener: ContactListener = {
        onContactAdded: (userId: string): void => {
          const u: User = { userId: userId };
          self._dataLayer.upsertContact(u);
          self._dataLayer.updateContactRequestStatus(userId, ContactRequestStatus.Accepted);
        },
        onContactDeleted: (userId: string): void => {
          self._dataLayer.removeContact(userId);
        },
        onContactInvited: (userId: string, reason: string): void => {
          const req: ContactRequest = {
            userId: userId,
            reason: reason.length > 0 ? reason : undefined,
            timestamp: Date.now(),
            status: ContactRequestStatus.Pending,
          };
          self._dataLayer.upsertContactRequest(req);
        },
        onFriendRequestAccepted: (userId: string): void => {
          const u: User = { userId: userId };
          self._dataLayer.upsertContact(u);
          self._dataLayer.updateContactRequestStatus(userId, ContactRequestStatus.Accepted);
        },
        onFriendRequestDeclined: (userId: string): void => {
          self._dataLayer.updateContactRequestStatus(userId, ContactRequestStatus.Declined);
        },
      };
      this._contactListener = contactListener;
      ctm.addContactListener(contactListener);
    }

    // 4) 群组变更监听
    const gm = client.groupManager();
    if (gm !== undefined) {
      const groupListener: GroupListener = {
        onUserRemoved: (groupId: string, _groupName: string): void => {
          self._dataLayer.removeGroup(groupId);
        },
        onGroupDestroyed: (groupId: string, _groupName: string): void => {
          self._dataLayer.removeGroup(groupId);
        },
        onMembersJoined: (groupId: string, members: string[]): void => {
          const items: GroupMember[] = [];
          for (let i = 0; i < members.length; i++) {
            items.push({ groupId: groupId, userId: members[i], role: GroupMemberRole.Member });
          }
          self._dataLayer.upsertGroupMembers(groupId, items);
        },
        onMembersExited: (groupId: string, members: string[]): void => {
          self._dataLayer.removeGroupMembers(groupId, members);
        },
        onAdminAdded: (groupId: string, administrator: string): void => {
          const gmItem: GroupMember = { groupId: groupId, userId: administrator, role: GroupMemberRole.Admin };
          self._dataLayer.upsertGroupMembers(groupId, [gmItem]);
        },
        onAdminRemoved: (groupId: string, administrator: string): void => {
          const gmItem: GroupMember = { groupId: groupId, userId: administrator, role: GroupMemberRole.Member };
          self._dataLayer.upsertGroupMembers(groupId, [gmItem]);
        },
        onOwnerChanged: (groupId: string, newOwner: string, oldOwner: string): void => {
          self._dataLayer.upsertGroupMembers(groupId, [
            { groupId: groupId, userId: newOwner, role: GroupMemberRole.Owner },
            { groupId: groupId, userId: oldOwner, role: GroupMemberRole.Member },
          ]);
        },
      };
      this._groupListener = groupListener;
      gm.addListener(groupListener);
    }
  }

  /** 处理收到的新消息（经过 afterReceive 中间件管道） */
  private _handleIncomingMessages(client: ChatClient, messages: ChatMessage[]): void {
    const processOne = async (msg: ChatMessage): Promise<void> => {
      const convType = msg.getChatType() === ChatType.GroupChat
        ? ConversationType.Group
        : ConversationType.Single;
      const kitMsg = sdkMsgToKit(msg, convType);
      kitMsg.status = MessageStatus.Received;
      const filtered = await this._kit.runAfterReceive(kitMsg);
      if (filtered === null) {
        return;
      }
      this._dataLayer.upsertMessage(convType, filtered);
      this._refreshOneConv(client, filtered.conversationId, convType);
    };

    for (let i = 0; i < messages.length; i++) {
      processOne(messages[i]);
    }
  }

  /** 处理 token 即将过期 / 已过期：先通过 tokenProvider 尝试续期，再发出对应事件 */
  private _handleTokenRenewal(expired: boolean): void {
    const client = this._client;
    const config = this._config;
    const eventName = expired ? EventNames.authTokenExpired : EventNames.authTokenWillExpire;
    const tryRenew = async (): Promise<void> => {
      if (client !== null && config !== null) {
        const uid = client.getCurrentUser();
        if (uid.length > 0) {
          try {
            const newToken = await config.tokenProvider(uid);
            await client.renewToken(newToken);
            return;
          } catch (_e) {
            // 续期失败时交由宿主事件处理
          }
        }
      }
      this._kit.emitEvent(eventName, new EmptyEventPayload());
    };
    tryRenew();
  }

  // ── 注册全部一期数据层 Op ──────────────────────────────────────────────────

  private _registerOps(): void {
    const kit = this._kit;
    const self = this;

    // ── 1. Auth ─────────────────────────────────────────────────────────────

    kit.register(Ops.authLogin, async (input: AuthLoginInput): Promise<void> => {
      const config = self._config;
      const client = self._client;
      if (config === null || client === null) {
        throw new Error('emkit: not setup');
      }
      // 切换用户时先清空上一个用户的数据层
      const prevUser = client.getCurrentUser();
      if (prevUser.length > 0 && prevUser !== input.userId) {
        self._dataLayer.clear();
        self._mutedMap.clear();
        self._clearUploadProgress();
      }
      const token = await config.tokenProvider(input.userId);
      await client.loginWithToken(input.userId, token);
      self._kit.notifyPluginsLogin(input.userId);
    });

    kit.register(Ops.authLogout, async (_input: void): Promise<void> => {
      const client = self._client;
      if (client !== null) {
        await client.logout(false);
      }
      self._dataLayer.clear();
      self._mutedMap.clear();
      self._clearUploadProgress();
      self._kit.notifyPluginsLogout();
    });

    // ── 2. Conversation ─────────────────────────────────────────────────────

    kit.register(
      Ops.conversationLoadList,
      async (_input: ConversationLoadListInput): Promise<ConversationLoadListOutput> => {
        const client = self._client;
        const cm = client !== null ? client.chatManager() : undefined;
        if (cm === undefined) {
          const emptyOut: ConversationLoadListOutput = { items: [] };
          return emptyOut;
        }
        const sdkConvs = cm.getAllConversationsBySort();
        const items: Conversation[] = [];
        for (let i = 0; i < sdkConvs.length; i++) {
          const cid = sdkConvs[i].conversationId();
          const muted = self._mutedMap.get(cid) === true;
          items.push(sdkConvToKit(sdkConvs[i], muted));
        }
        self._dataLayer.setConversations(items);
        const out: ConversationLoadListOutput = { items: items };
        return out;
      }
    );

    kit.register(Ops.conversationDelete, async (input: ConversationDeleteInput): Promise<void> => {
      const client = self._client;
      const cm = client !== null ? client.chatManager() : undefined;
      if (cm !== undefined) {
        cm.deleteConversation(input.conversationId, input.deleteMessages);
        try {
          await cm.deleteConversationFromServer(
            input.conversationId,
            kitConvTypeToSdk(input.type),
            input.deleteMessages
          );
        } catch (_e) {
          // 离线或服务端未同步会话时保留本地删除结果
        }
      }
      self._dataLayer.removeConversation(input.type, input.conversationId, input.deleteMessages);
    });

    kit.register(Ops.conversationClearMessages, async (input: ConversationClearMessagesInput): Promise<void> => {
      const client = self._client;
      const cm = client !== null ? client.chatManager() : undefined;
      if (cm !== undefined) {
        const conv = cm.getConversation(input.conversationId, kitConvTypeToSdk(input.type), false);
        if (conv !== undefined) {
          conv.clearAllMessages();
        }
      }
      self._dataLayer.clearConversationMessages(input.type, input.conversationId);
    });

    kit.register(Ops.conversationMarkRead, async (input: ConversationMarkReadInput): Promise<void> => {
      const client = self._client;
      const cm = client !== null ? client.chatManager() : undefined;
      if (cm !== undefined) {
        await cm.clearConversationUnreadMessageCount(input.conversationId);
        self._dataLayer.setConversationUnread(input.type, input.conversationId, 0);
      }
    });

    kit.register(Ops.conversationSetPinned, async (input: ConversationSetPinnedInput): Promise<void> => {
      const client = self._client;
      const cm = client !== null ? client.chatManager() : undefined;
      if (cm !== undefined) {
        await cm.pinConversation(input.conversationId, input.pinned);
      }
      self._dataLayer.setConversationPinned(input.type, input.conversationId, input.pinned);
    });

    kit.register(Ops.conversationSetMuted, async (input: ConversationSetMutedInput): Promise<void> => {
      const client = self._client;
      const pm = client !== null ? client.pushManager() : undefined;
      if (pm !== undefined) {
        const remind = input.muted ? PushRemindType.NONE : PushRemindType.ALL;
        await pm.setSilentModeForConversation(
          input.conversationId,
          kitConvTypeToSdk(input.type),
          remind
        );
      }
      self._mutedMap.set(input.conversationId, input.muted);
      self._dataLayer.setConversationMuted(input.type, input.conversationId, input.muted);
    });

    // ── 3. Message ──────────────────────────────────────────────────────────

    kit.register(
      Ops.messageSend,
      async (input: MessageSendInput): Promise<MessageSendOutput> => {
        const client = self._client;
        if (client === null) {
          throw new Error('emkit: not setup');
        }
        const cm = client.chatManager();
        if (cm === undefined) {
          throw new Error('emkit: chatManager not available');
        }

        // 执行 beforeSend 中间件管道
        const processed = await self._kit.runBeforeSend(input.message);
        if (processed === null) {
          throw new Error('emkit: message cancelled by beforeSend middleware');
        }

        const sdkMsg = kitMsgToSdkSend(processed);
        const localId = sdkMsg.getMsgId();
        const convType = processed.conversationType;
        const currentUser = client.getCurrentUser();
        const targetId = processed.to.length > 0 ? processed.to : processed.conversationId;

        const sendingMsg: Message = {
          messageId: localId,
          localId: localId,
          conversationId: targetId,
          conversationType: convType,
          from: currentUser,
          to: targetId,
          type: processed.type,
          text: processed.text,
          attachment: processed.attachment,
          location: processed.location,
          card: processed.card,
          timestamp: Date.now(),
          localTimestamp: Date.now(),
          status: MessageStatus.Sending,
          direction: MessageDirection.Send,
          ext: processed.ext,
        };
        self._dataLayer.upsertMessage(convType, sendingMsg);

        // 附件类消息（图片、视频、文件、语音）在发送开始时初始化 0% 上传进度
        const hasAttachment = isAttachmentMessageType(processed.type);
        if (hasAttachment) {
          self._updateUploadProgress(localId, 0);
        }

        return new Promise<MessageSendOutput>((resolve, reject): void => {
          sdkMsg.setMessageStatusCallback({
            onProgress: (progress: number): void => {
              // 接入环信 SDK 实时上传进度回调并广播给订阅方（如 ChatPage）
              if (hasAttachment) {
                self._updateUploadProgress(localId, progress);
              }
            },
            onSuccess: (): void => {
              // 发送成功后移除上传进度条目，切换为已上传/已发送态
              if (hasAttachment) {
                self._updateUploadProgress(localId, undefined);
              }
              const sentMsg = sdkMsgToKit(sdkMsg, convType);
              sentMsg.localId = localId;
              sentMsg.status = MessageStatus.Sent;
              sentMsg.direction = MessageDirection.Send;
              self._dataLayer.swapMessageId(convType, sentMsg.conversationId, localId, sentMsg);
              self._refreshOneConv(client, sentMsg.conversationId, convType);
              const out: MessageSendOutput = { message: sentMsg };
              resolve(out);
            },
            onError: (code: number, error: string): void => {
              // 发送失败后同样清理上传进度条目，恢复失败重发态
              if (hasAttachment) {
                self._updateUploadProgress(localId, undefined);
              }
              const failedMsg: Message = {
                messageId: localId,
                localId: localId,
                conversationId: sendingMsg.conversationId,
                conversationType: convType,
                from: sendingMsg.from,
                to: sendingMsg.to,
                type: sendingMsg.type,
                text: sendingMsg.text,
                attachment: sendingMsg.attachment,
                location: sendingMsg.location,
                card: sendingMsg.card,
                timestamp: sendingMsg.timestamp,
                localTimestamp: sendingMsg.localTimestamp,
                status: MessageStatus.Failed,
                direction: MessageDirection.Send,
                ext: sendingMsg.ext,
              };
              self._dataLayer.upsertMessage(convType, failedMsg);
              reject(new Error('send failed code=' + String(code) + ' ' + error));
            },
          });
          cm.sendMessage(sdkMsg);
        });
      }
    );

    kit.register(
      Ops.messageResend,
      async (input: MessageResendInput): Promise<MessageResendOutput> => {
        const existing = self._dataLayer.findMessageById(input.messageId);
        if (existing === undefined) {
          throw new Error('emkit: message not found for resend: ' + input.messageId);
        }
        const sendInput: MessageSendInput = { message: existing };
        const out = await self._kit.run(Ops.messageSend, sendInput);
        const resendOut: MessageResendOutput = { message: out.message };
        return resendOut;
      }
    );

    kit.register(
      Ops.messageLoadHistory,
      async (input: MessageLoadHistoryInput): Promise<MessageLoadHistoryOutput> => {
        const client = self._client;
        const cm = client !== null ? client.chatManager() : undefined;
        if (cm === undefined) {
          const emptyOut: MessageLoadHistoryOutput = { items: [] };
          return emptyOut;
        }
        const sdkType = kitConvTypeToSdk(input.type);
        const result = await cm.fetchHistoryMessages(
          input.conversationId,
          sdkType,
          input.limit,
          input.beforeMessageId ?? ''
        );
        const sdkMsgs = result.getResult();
        const items: Message[] = [];
        for (let i = 0; i < sdkMsgs.length; i++) {
          items.push(sdkMsgToKit(sdkMsgs[i], input.type));
        }
        items.sort((a: Message, b: Message): number => {
          if (a.timestamp !== b.timestamp) {
            return a.timestamp - b.timestamp;
          }
          return a.messageId < b.messageId ? -1 : (a.messageId > b.messageId ? 1 : 0);
        });
        self._dataLayer.mergeMessages(input.type, input.conversationId, items);
        const out: MessageLoadHistoryOutput = { items: items };
        return out;
      }
    );

    kit.register(Ops.messageRecall, async (input: MessageRecallInput): Promise<void> => {
      const client = self._client;
      const cm = client !== null ? client.chatManager() : undefined;
      if (cm === undefined) {
        throw new Error('emkit: chatManager not available');
      }
      const sdkMsg = cm.getMessage(input.messageId);
      if (sdkMsg === undefined) {
        throw new Error('emkit: message not found in SDK DB: ' + input.messageId);
      }
      await cm.recallMessage(sdkMsg);
      self._dataLayer.removeMessageById(input.messageId);
      self._refreshConversations(client!);
    });

    kit.register(Ops.messageDelete, async (input: MessageDeleteInput): Promise<void> => {
      const client = self._client;
      const cm = client !== null ? client.chatManager() : undefined;
      if (cm !== undefined) {
        const sdkMsg = cm.getMessage(input.messageId);
        if (sdkMsg !== undefined) {
          const conv = cm.getConversation(sdkMsg.getConversationId(), undefined, false);
          if (conv !== undefined) {
            conv.removeMessage(input.messageId);
          }
        }
      }
      self._dataLayer.removeMessageById(input.messageId);
      if (client !== null) {
        self._refreshConversations(client);
      }
    });

    kit.register(Ops.messageSendReadAck, async (input: MessageSendReadAckInput): Promise<void> => {
      const client = self._client;
      const cm = client !== null ? client.chatManager() : undefined;
      if (cm === undefined) {
        return;
      }
      const sdkMsg = cm.getMessage(input.messageId);
      if (sdkMsg !== undefined) {
        await cm.sendMessageReadReceipts(sdkMsg);
      }
    });

    kit.register(
      Ops.messageDownloadAttachment,
      async (input: MessageDownloadAttachmentInput): Promise<MessageDownloadAttachmentOutput> => {
        const localPath = await self.downloadAttachmentWithProgress(input.messageId);
        const out: MessageDownloadAttachmentOutput = { localPath: localPath };
        return out;
      }
    );

    // ── 4. Contact & Friend Request ─────────────────────────────────────────

    kit.register(Ops.contactLoadList, async (_input: void): Promise<ContactLoadListOutput> => {
      const client = self._client;
      const ctm = client !== null ? client.contactManager() : undefined;
      if (ctm === undefined) {
        const emptyOut: ContactLoadListOutput = { items: [] };
        return emptyOut;
      }
      const ids = await ctm.allContacts();
      let items: User[] = [];
      // 优先使用宿主注入的 userInfoProvider 批量拉取联系人资料
      if (self._config?.userInfoProvider !== undefined && ids.length > 0) {
        try {
          items = await self._config.userInfoProvider(ids);
        } catch (_e) {
          items = [];
        }
      }
      // 宿主未提供 userInfoProvider 时，回退通过环信 SDK UserInfoManager 批量拉取昵称与头像
      if (items.length === 0 && ids.length > 0) {
        const sdkInfoMap: Map<string, SdkUserInfo> = new Map<string, SdkUserInfo>();
        const uim = client !== null ? client.userInfoManager() : undefined;
        if (uim !== undefined) {
          // 环信 fetchUserInfoById 单次最多 100 个 userId，按批次安全拉取
          const batchSize = 100;
          for (let offset = 0; offset < ids.length; offset += batchSize) {
            const batch = ids.slice(offset, offset + batchSize);
            try {
              const fetched = await uim.fetchUserInfoById(batch);
              fetched.forEach((info: SdkUserInfo, uid: string): void => {
                sdkInfoMap.set(uid, info);
              });
            } catch (_e) {
              // 忽略单批用户属性拉取失败，继续回退本地缓存或 userId
            }
          }
        }
        // 将环信用户属性与本地数据层缓存合并为联系人列表
        for (let i = 0; i < ids.length; i++) {
          const uid = ids[i];
          const cached = self._dataLayer.getUser(uid);
          const remote = sdkInfoMap.get(uid);
          const nickname = (remote !== undefined && remote.nickname !== undefined && remote.nickname.length > 0)
            ? remote.nickname
            : (cached !== undefined ? cached.nickname : undefined);
          const avatarUrl = (remote !== undefined && remote.avatarUrl !== undefined && remote.avatarUrl.length > 0)
            ? remote.avatarUrl
            : (cached !== undefined ? cached.avatarUrl : undefined);
          items.push({
            userId: uid,
            nickname: nickname,
            avatarUrl: avatarUrl,
          });
        }
      }
      // 同步写入用户表与联系人表，确保通讯录与会话页都能复用最新昵称与头像
      self._dataLayer.upsertUsers(items);
      self._dataLayer.setContacts(items);
      const out: ContactLoadListOutput = { items: items };
      return out;
    });

    kit.register(
      Ops.contactSearchUser,
      async (input: ContactSearchUserInput): Promise<ContactSearchUserOutput> => {
        const kw = input.keyword.trim();
        if (kw.length === 0) {
          return { items: [] };
        }
        if (self._config?.userInfoProvider !== undefined) {
          try {
            const users = await self._config.userInfoProvider([kw]);
            if (users.length > 0) {
              self._dataLayer.upsertUsers(users);
              return { items: users };
            }
          } catch (_e) {
            // 忽略资料查询失败，回退精确 ID 匹配
          }
        }
        const exact: User = { userId: kw };
        return { items: [exact] };
      }
    );

    kit.register(Ops.contactSendRequest, async (input: ContactSendRequestInput): Promise<void> => {
      const client = self._client;
      const ctm = client !== null ? client.contactManager() : undefined;
      if (ctm === undefined) {
        throw new Error('emkit: contactManager not available');
      }
      await ctm.addContact(input.userId, input.reason ?? '');
    });

    kit.register(Ops.contactLoadRequests, async (_input: void): Promise<ContactLoadRequestsOutput> => {
      const out: ContactLoadRequestsOutput = { items: self._dataLayer.getContactRequests() };
      return out;
    });

    kit.register(Ops.contactAcceptRequest, async (input: ContactAcceptRequestInput): Promise<void> => {
      const client = self._client;
      const ctm = client !== null ? client.contactManager() : undefined;
      if (ctm === undefined) {
        throw new Error('emkit: contactManager not available');
      }
      await ctm.acceptInvitation(input.userId);
      self._dataLayer.updateContactRequestStatus(input.userId, ContactRequestStatus.Accepted);
      self._dataLayer.upsertContact({ userId: input.userId });
    });

    kit.register(Ops.contactDeclineRequest, async (input: ContactDeclineRequestInput): Promise<void> => {
      const client = self._client;
      const ctm = client !== null ? client.contactManager() : undefined;
      if (ctm === undefined) {
        throw new Error('emkit: contactManager not available');
      }
      await ctm.declineInvitation(input.userId);
      self._dataLayer.updateContactRequestStatus(input.userId, ContactRequestStatus.Declined);
    });

    kit.register(Ops.contactRemove, async (input: ContactRemoveInput): Promise<void> => {
      const client = self._client;
      const ctm = client !== null ? client.contactManager() : undefined;
      if (ctm === undefined) {
        throw new Error('emkit: contactManager not available');
      }
      await ctm.deleteContact(input.userId, false);
      self._dataLayer.removeContact(input.userId);
    });

    // ── 5. Group ────────────────────────────────────────────────────────────

    kit.register(
      Ops.groupLoadJoined,
      async (_input: GroupLoadJoinedInput): Promise<GroupLoadJoinedOutput> => {
        const client = self._client;
        const gm = client !== null ? client.groupManager() : undefined;
        if (gm === undefined) {
          return { items: [] };
        }
        const sdkGroups = await gm.getAllGroups();
        const items: Group[] = [];
        for (let i = 0; i < sdkGroups.length; i++) {
          items.push(sdkGroupToKit(sdkGroups[i]));
        }
        self._dataLayer.setGroups(items);
        return { items: items };
      }
    );

    kit.register(
      Ops.groupFetchInfo,
      async (input: GroupFetchInfoInput): Promise<GroupFetchInfoOutput> => {
        const client = self._client;
        const gm = client !== null ? client.groupManager() : undefined;
        if (gm === undefined) {
          throw new Error('emkit: groupManager not available');
        }
        const sdkGroup = await gm.fetchGroupFromServer(input.groupId);
        const group = sdkGroupToKit(sdkGroup);
        self._dataLayer.upsertGroup(group);
        return { group: group };
      }
    );

    kit.register(
      Ops.groupCreate,
      async (input: GroupCreateInput): Promise<GroupCreateOutput> => {
        const client = self._client;
        const gm = client !== null ? client.groupManager() : undefined;
        if (gm === undefined) {
          throw new Error('emkit: groupManager not available');
        }
        const opts = new GroupOptions();
        opts.groupName = input.name;
        opts.desc = input.description ?? '';
        opts.members = input.memberIds.slice();
        opts.allowInvites = input.allowMemberInvite;
        opts.isPublic = false;
        opts.inviteNeedConfirm = false;
        const sdkGroup = await gm.createGroup(opts);
        const group = sdkGroupToKit(sdkGroup);
        self._dataLayer.upsertGroup(group);
        return { groupId: group.groupId };
      }
    );

    kit.register(Ops.groupUpdateInfo, async (input: GroupUpdateInfoInput): Promise<void> => {
      const client = self._client;
      const gm = client !== null ? client.groupManager() : undefined;
      if (gm === undefined) {
        throw new Error('emkit: groupManager not available');
      }
      let latest: SdkGroup | undefined = undefined;
      if (input.name !== undefined) {
        latest = await gm.changeGroupName(input.groupId, input.name);
      }
      if (input.description !== undefined) {
        latest = await gm.changeGroupDescription(input.groupId, input.description);
      }
      if (input.announcement !== undefined) {
        latest = await gm.updateGroupAnnouncement(input.groupId, input.announcement);
      }
      if (latest !== undefined) {
        self._dataLayer.upsertGroup(sdkGroupToKit(latest));
      }
    });

    kit.register(
      Ops.groupLoadMembers,
      async (input: GroupLoadMembersInput): Promise<GroupLoadMembersOutput> => {
        const client = self._client;
        const gm = client !== null ? client.groupManager() : undefined;
        if (gm === undefined) {
          return { items: [] };
        }
        const items: GroupMember[] = [];
        let nextCursor: string | undefined = undefined;
        try {
          const res = await gm.fetchGroupMemberDetails(input.groupId, 50, input.cursor ?? '');
          const list: SdkGroupMember[] = res.getResult();
          for (let i = 0; i < list.length; i++) {
            items.push({
              groupId: input.groupId,
              userId: list[i].memberId,
              role: sdkRoleToKit(list[i].role),
            });
          }
          const c: string = res.getNextCursor();
          nextCursor = c.length > 0 ? c : undefined;
        } catch (_e) {
          // 降级到 fetchGroupMembers（返回纯 userId 列表）
          const res = await gm.fetchGroupMembers(input.groupId, 50, input.cursor ?? '');
          const ids = res.getResult();
          const g = gm.getGroup(input.groupId);
          const ownerId = g !== undefined ? g.owner() : '';
          const admins = g !== undefined ? g.adminList() : [];
          if (ownerId.length > 0 && (input.cursor === undefined || input.cursor.length === 0)) {
            items.push({ groupId: input.groupId, userId: ownerId, role: GroupMemberRole.Owner });
          }
          for (let i = 0; i < ids.length; i++) {
            const uid = ids[i];
            if (uid === ownerId) {
              continue;
            }
            const role = admins.indexOf(uid) >= 0 ? GroupMemberRole.Admin : GroupMemberRole.Member;
            items.push({ groupId: input.groupId, userId: uid, role: role });
          }
          const c: string = res.getNextCursor();
          nextCursor = c.length > 0 ? c : undefined;
        }
        self._dataLayer.upsertGroupMembers(input.groupId, items);
        return { items: items, nextCursor: nextCursor };
      }
    );

    kit.register(Ops.groupAddMembers, async (input: GroupAddMembersInput): Promise<void> => {
      const client = self._client;
      const gm = client !== null ? client.groupManager() : undefined;
      if (gm === undefined) {
        throw new Error('emkit: groupManager not available');
      }
      const updated = await gm.addUsersToGroup(input.groupId, input.userIds);
      self._dataLayer.upsertGroup(sdkGroupToKit(updated));
      const added: GroupMember[] = [];
      for (let i = 0; i < input.userIds.length; i++) {
        added.push({ groupId: input.groupId, userId: input.userIds[i], role: GroupMemberRole.Member });
      }
      self._dataLayer.upsertGroupMembers(input.groupId, added);
    });

    kit.register(Ops.groupRemoveMembers, async (input: GroupRemoveMembersInput): Promise<void> => {
      const client = self._client;
      const gm = client !== null ? client.groupManager() : undefined;
      if (gm === undefined) {
        throw new Error('emkit: groupManager not available');
      }
      const updated = await gm.removeUsersFromGroup(input.groupId, input.userIds);
      self._dataLayer.upsertGroup(sdkGroupToKit(updated));
      self._dataLayer.removeGroupMembers(input.groupId, input.userIds);
    });

    kit.register(Ops.groupSetAdmin, async (input: GroupSetAdminInput): Promise<void> => {
      const client = self._client;
      const gm = client !== null ? client.groupManager() : undefined;
      if (gm === undefined) {
        throw new Error('emkit: groupManager not available');
      }
      const updated = input.admin
        ? await gm.addGroupAdmin(input.groupId, input.userId)
        : await gm.removeGroupAdmin(input.groupId, input.userId);
      self._dataLayer.upsertGroup(sdkGroupToKit(updated));
      self._dataLayer.upsertGroupMembers(input.groupId, [{
        groupId: input.groupId,
        userId: input.userId,
        role: input.admin ? GroupMemberRole.Admin : GroupMemberRole.Member,
      }]);
    });

    kit.register(Ops.groupLeave, async (input: GroupLeaveInput): Promise<void> => {
      const client = self._client;
      const gm = client !== null ? client.groupManager() : undefined;
      if (gm === undefined) {
        throw new Error('emkit: groupManager not available');
      }
      await gm.leaveGroup(input.groupId);
      self._dataLayer.removeGroup(input.groupId);
    });

    kit.register(Ops.groupDestroy, async (input: GroupDestroyInput): Promise<void> => {
      const client = self._client;
      const gm = client !== null ? client.groupManager() : undefined;
      if (gm === undefined) {
        throw new Error('emkit: groupManager not available');
      }
      await gm.destroyGroup(input.groupId);
      self._dataLayer.removeGroup(input.groupId);
    });

    kit.register(Ops.groupTransferOwner, async (input: GroupTransferOwnerInput): Promise<void> => {
      const client = self._client;
      const gm = client !== null ? client.groupManager() : undefined;
      if (gm === undefined) {
        throw new Error('emkit: groupManager not available');
      }
      const updated = await gm.changeOwner(input.groupId, input.newOwnerId);
      self._dataLayer.upsertGroup(sdkGroupToKit(updated));
    });
  }

  // ── 内部刷新辅助 ──────────────────────────────────────────────────────────

  private _refreshConversations(client: ChatClient): void {
    const cm = client.chatManager();
    if (cm === undefined) {
      return;
    }
    const sdkConvs = cm.getAllConversationsBySort();
    const items: Conversation[] = [];
    for (let i = 0; i < sdkConvs.length; i++) {
      const cid = sdkConvs[i].conversationId();
      const muted = this._mutedMap.get(cid) === true;
      items.push(sdkConvToKit(sdkConvs[i], muted));
    }
    this._dataLayer.setConversations(items);
  }

  private _refreshOneConv(client: ChatClient, conversationId: string, type: ConversationType): void {
    const cm = client.chatManager();
    if (cm === undefined) {
      return;
    }
    const sdkConv = cm.getConversation(conversationId, kitConvTypeToSdk(type), false);
    if (sdkConv !== undefined) {
      const muted = this._mutedMap.get(conversationId) === true;
      this._dataLayer.upsertConversation(sdkConvToKit(sdkConv, muted));
    }
  }

  // ── 登录 / 登出 / 卸载 ────────────────────────────────────────────────────

  /** 登录（走 auth.login Op，支持宿主 intercept/override） */
  async login(userId: string): Promise<void> {
    const input: AuthLoginInput = { userId: userId };
    await this._kit.run(Ops.authLogin, input);
  }

  /** 登出（走 auth.logout Op，清空数据层但不清空宿主监听） */
  async logout(): Promise<void> {
    await this._kit.run(Ops.authLogout, undefined);
  }

  /**
   * 下载消息附件（支持 0–100 实时进度回调，下载完成后自动回写 DataLayer 刷新气泡状态）
   */
  async downloadAttachmentWithProgress(
    messageId: string,
    onProgress?: (progress: number) => void
  ): Promise<string> {
    const client = this._client;
    const cm = client !== null ? client.chatManager() : undefined;
    if (cm === undefined) {
      throw new Error('emkit: chatManager not available');
    }
    const sdkMsg = cm.getMessage(messageId);
    if (sdkMsg === undefined) {
      throw new Error('emkit: message not found: ' + messageId);
    }
    await cm.downloadAttachment(sdkMsg, (progress: number): void => {
      if (onProgress !== undefined) {
        const clamped = Math.max(0, Math.min(100, Math.round(progress)));
        onProgress(clamped);
      }
    });
    // 下载完成后同步刷新内存消息窗口，驱动视频/文件气泡自动切换为已下载播放态
    const convType = sdkMsg.getChatType() === ChatType.GroupChat
      ? ConversationType.Group
      : ConversationType.Single;
    const updated = sdkMsgToKit(sdkMsg, convType);
    this._dataLayer.upsertMessage(convType, updated);

    const body = sdkMsg.getBody();
    let localPath = '';
    if (body !== null && body instanceof FileMessageBody) {
      localPath = body.getLocalPath();
    }
    return localPath;
  }

  private _removeSdkListeners(): void {
    const client = this._client;
    if (client === null) {
      return;
    }
    if (this._connListener !== null) {
      client.removeConnectionListener(this._connListener);
      this._connListener = null;
    }
    const cm = client.chatManager();
    if (cm !== undefined) {
      if (this._msgListener !== null) {
        cm.removeMessageListener(this._msgListener);
        this._msgListener = null;
      }
      if (this._convListener !== null) {
        cm.removeConversationListener(this._convListener);
        this._convListener = null;
      }
    }
    const ctm = client.contactManager();
    if (ctm !== undefined && this._contactListener !== null) {
      ctm.removeContactListener(this._contactListener);
      this._contactListener = null;
    }
    const gm = client.groupManager();
    if (gm !== undefined && this._groupListener !== null) {
      gm.removeListener(this._groupListener);
      this._groupListener = null;
    }
  }

  /** 卸载全部 SDK 监听与状态（供测试重置用） */
  detach(): void {
    this._removeSdkListeners();
    this._client = null;
    this._config = null;
    this._connChangedListeners = [];
    this._uploadProgress.clear();
    this._uploadProgressListeners = [];
    this._mutedMap.clear();
    this._dataLayer.clear();
  }
}

/** 全局唯一 EmKitSdk 单例 */
export const emKitSdk: EmKitSdk = new EmKitSdk(emKit);
