// EmKit SDK 集成层：setup / login / logout + 数据层绑定
// 使用 @easemob/chatsdk 5.2.0 API

import {
  ChatClient,
  ConnectionListener,
  ChatMessageListener,
  ConversationListener,
  ChatMessage,
  TextMessageBody,
  ContentType,
  MessageStatus as SdkMsgStatus,
  ChatType,
  ConversationType as SdkConvType,
  MessageExtType,
} from '@easemob/chatsdk';
import { ConnectionState as SdkConnState } from '@easemob/chatsdk';
import { DataSyncType } from '@easemob/chatsdk';
import { Conversation as SdkConversation } from '@easemob/chatsdk';
import { EmKit, emKit } from './EmKit';
import { Op } from './Op';
import { KitConfig } from './KitConfig';
import { DataLayer } from '../data/DataLayer';
import {
  Conversation,
  Message,
  ConversationType,
  KitMessageStatus,
} from '../catalog/Models';
import {
  Ops,
  AuthLoginInput,
  ConversationLoadListInput,
  ConversationLoadListOutput,
  ConversationMarkReadInput,
  MessageSendInput,
  MessageSendOutput,
  MessageLoadHistoryInput,
  MessageLoadHistoryOutput,
  ConnectionChangedPayload,
  ConnectionState as KitConnState,
} from '../catalog/Catalog';

// ── 型变换辅助函数 ─────────────────────────────────────────────────────────

/** void 返回值的具名占位类（ArkTS 不允许 {} 字面量作为 Object） */
class EmptyResult {
}

function kitConvTypeToSdk(t: ConversationType): SdkConvType {
  if (t === ConversationType.Group) {
    return SdkConvType.GroupChat;
  }
  return SdkConvType.Chat;
}

function sdkConvTypeToKit(t: SdkConvType): ConversationType {
  if (t === SdkConvType.GroupChat) {
    return ConversationType.Group;
  }
  return ConversationType.Single;
}

function sdkMsgStatusToKit(s: SdkMsgStatus): KitMessageStatus {
  if (s === SdkMsgStatus.SUCCESS) {
    return KitMessageStatus.Sent;
  }
  if (s === SdkMsgStatus.FAIL) {
    return KitMessageStatus.Failed;
  }
  if (s === SdkMsgStatus.PROGRESSING || s === SdkMsgStatus.CREATE) {
    return KitMessageStatus.Sending;
  }
  return KitMessageStatus.Received;
}

function sdkMsgToKit(msg: ChatMessage, convType: ConversationType): Message {
  let text = '';
  if (msg.getType() === ContentType.TXT) {
    const bodyRaw = msg.getBody();
    if (bodyRaw !== null) {
      const textBody = bodyRaw as TextMessageBody;
      text = textBody.getContent();
    }
  }
  const extMap: Record<string, string> = {};
  const msgExt = msg.ext();
  if (msgExt !== null) {
    msgExt.forEach((v: MessageExtType, k: string): void => {
      extMap[k] = String(v);
    });
  }
  const kitMsg: Message = {
    messageId: msg.getMsgId(),
    localId: msg.getMsgId(),
    conversationId: msg.getConversationId(),
    conversationType: convType,
    fromUserId: msg.getFrom(),
    toUserId: msg.getTo(),
    text: text,
    status: sdkMsgStatusToKit(msg.getStatus()),
    serverTimestamp: msg.getServerTimestamp(),
    localTimestamp: msg.getLocalTimestamp(),
    ext: extMap,
  };
  return kitMsg;
}

function sdkConvToKit(sdkConv: SdkConversation): Conversation {
  const kitType = sdkConvTypeToKit(sdkConv.getType());
  const latest = sdkConv.getLatestMessage();
  let lastMsg: Message | null = null;
  if (latest !== undefined) {
    lastMsg = sdkMsgToKit(latest, kitType);
  }
  return {
    conversationId: sdkConv.conversationId(),
    type: kitType,
    unreadCount: sdkConv.getUnreadMsgCount(),
    lastMessage: lastMsg,
    isPinned: sdkConv.isPinned(),
    pinnedTime: sdkConv.getPinnedTime(),
  };
}

/** 通用事件监听器类型 */
type ConnChangedListener = (payload: ConnectionChangedPayload) => void;

// ── EmKitSdk ───────────────────────────────────────────────────────────────

/**
 * EmKitSdk — SDK 接入层，包装 EmKit 实例，负责：
 * - setup：绑定 SDK client + config，注册监听器和 op 实现
 * - login：通过 auth.login op（可拦截）登录
 * - logout：SDK 登出并清空数据层
 * - 数据层（DataLayer）：会话和消息的内存视图
 */
export class EmKitSdk {
  private _kit: EmKit;
  private _client: ChatClient | null = null;
  private _config: KitConfig | null = null;
  private _dataLayer: DataLayer = new DataLayer();
  private _connListener: ConnectionListener | null = null;
  private _msgListener: ChatMessageListener | null = null;
  private _convListener: ConversationListener | null = null;
  private _connChangedListeners: ConnChangedListener[] = [];

  constructor(kit: EmKit) {
    this._kit = kit;
  }

  get dataLayer(): DataLayer {
    return this._dataLayer;
  }

  /** 注册 connection.changed 事件监听 */
  onConnectionChanged(listener: ConnChangedListener): void {
    this._connChangedListeners.push(listener);
  }

  private _emitConnChanged(state: KitConnState): void {
    const payload: ConnectionChangedPayload = { state };
    for (let i = 0; i < this._connChangedListeners.length; i++) {
      this._connChangedListeners[i](payload);
    }
  }

  /**
   * setup：接入已初始化的 SDK，注册监听器和默认 op。
   * 测试代码负责 ChatClient.getInstance().init()；kit 只 attach。
   */
  setup(client: ChatClient, config: KitConfig): void {
    this._client = client;
    this._config = config;
    this._attachSdkListeners(client);
    this._registerOps();
  }

  private _attachSdkListeners(client: ChatClient): void {
    const self = this;

    const connListener: ConnectionListener = {
      onConnected: (): void => {
        self._emitConnChanged(KitConnState.Connected);
        self._refreshConversations(client);
      },
      onDisconnected: (_code: number): void => {
        self._emitConnChanged(KitConnState.Disconnected);
      },
      onDataSyncFinish: (type: DataSyncType, errorCode: number): void => {
        // SDK auto-syncs the conversation list after login (default dataSyncType).
        if (errorCode === 0 && type === DataSyncType.CONVERSATIONS) {
          self._refreshConversations(client);
        }
      },
      onOfflineMessageSyncFinish: (): void => {
        self._refreshConversations(client);
      },
    };
    this._connListener = connListener;
    client.addConnectionListener(connListener);

    const cm = client.chatManager();
    if (cm !== undefined) {
      const msgListener: ChatMessageListener = {
        onMessageReceived: (messages: ChatMessage[]): void => {
          for (let i = 0; i < messages.length; i++) {
            const msg = messages[i];
            const convType = msg.getChatType() === ChatType.GroupChat
              ? ConversationType.Group : ConversationType.Single;
            const kitMsg = sdkMsgToKit(msg, convType);
            kitMsg.status = KitMessageStatus.Received;
            self._dataLayer.upsertMessage(convType, kitMsg);
            self._refreshOneConv(client, msg.getConversationId(), convType);
          }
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
  }

  private _registerOps(): void {
    const kit = this._kit;
    const self = this;

    // auth.login (可被宿主 intercept)
    kit.register(
      Ops.authLogin as Op<AuthLoginInput, Object>,
      async (input: AuthLoginInput): Promise<Object> => {
        const config = self._config;
        const client = self._client;
        if (config === null || client === null) {
          throw new Error('emkit: not setup');
        }
        const token = await config.tokenProvider(input.userId);
        await client.loginWithToken(input.userId, token);
        const voidResult: Object = new EmptyResult();
        return voidResult;
      }
    );

    // conversation.loadList
    kit.register(
      Ops.conversationLoadList,
      async (_input: ConversationLoadListInput): Promise<ConversationLoadListOutput> => {
        const client = self._client;
        if (client === null) {
          const emptyOut: ConversationLoadListOutput = { items: [] };
          return emptyOut;
        }
        const cm = client.chatManager();
        if (cm === undefined) {
          const emptyOut: ConversationLoadListOutput = { items: [] };
          return emptyOut;
        }
        const sdkConvs = cm.getAllConversationsBySort();
        const items: Conversation[] = [];
        for (let i = 0; i < sdkConvs.length; i++) {
          items.push(sdkConvToKit(sdkConvs[i]));
        }
        self._dataLayer.setConversations(items);
        const out: ConversationLoadListOutput = { items };
        return out;
      }
    );

    // conversation.markRead
    kit.register(
      Ops.conversationMarkRead as Op<ConversationMarkReadInput, Object>,
      async (input: ConversationMarkReadInput): Promise<Object> => {
        const client = self._client;
        if (client === null) {
          return new EmptyResult();
        }
        const cm = client.chatManager();
        if (cm !== undefined) {
          await cm.clearConversationUnreadMessageCount(input.conversationId);
          self._dataLayer.setConversationUnread(input.type, input.conversationId, 0);
        }
        const voidResult: Object = new EmptyResult();
        return voidResult;
      }
    );

    // message.send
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

        const inputMsg = input.message;
        const to = inputMsg.toUserId;
        const sdkMsg = ChatMessage.createTextSendMessage(to, inputMsg.text);
        if (sdkMsg === undefined) {
          throw new Error('emkit: failed to create SDK message');
        }

        // 应用 ext
        const extKeys = Object.keys(inputMsg.ext);
        if (extKeys.length > 0) {
          const extMap: Map<string, MessageExtType> = new Map();
          for (let i = 0; i < extKeys.length; i++) {
            extMap.set(extKeys[i], inputMsg.ext[extKeys[i]]);
          }
          sdkMsg.setExt(extMap);
        }

        const localId = sdkMsg.getMsgId();
        const convType = inputMsg.conversationType;
        const currentUser = client.getCurrentUser();

        // 插入 sending 状态占位消息
        const sendingMsg: Message = {
          messageId: localId,
          localId: localId,
          conversationId: to,
          conversationType: convType,
          fromUserId: currentUser,
          toUserId: to,
          text: inputMsg.text,
          status: KitMessageStatus.Sending,
          serverTimestamp: Date.now(),
          localTimestamp: Date.now(),
          ext: inputMsg.ext,
        };
        self._dataLayer.upsertMessage(convType, sendingMsg);

        return new Promise<MessageSendOutput>((resolve, reject): void => {
          sdkMsg.setMessageStatusCallback({
            onSuccess: (): void => {
              const serverId = sdkMsg.getMsgId();
              const extFinal: Record<string, string> = {};
              const sdkExt = sdkMsg.ext();
              if (sdkExt !== null) {
                sdkExt.forEach((v: MessageExtType, k: string): void => {
                  extFinal[k] = String(v);
                });
              }
              const sentMsg: Message = {
                messageId: serverId,
                localId: localId,
                conversationId: sdkMsg.getConversationId(),
                conversationType: convType,
                fromUserId: sdkMsg.getFrom(),
                toUserId: sdkMsg.getTo(),
                text: inputMsg.text,
                status: KitMessageStatus.Sent,
                serverTimestamp: sdkMsg.getServerTimestamp(),
                localTimestamp: sdkMsg.getLocalTimestamp(),
                ext: extFinal,
              };
              self._dataLayer.swapMessageId(convType, sentMsg.conversationId, localId, sentMsg);
              self._refreshOneConv(client, sentMsg.conversationId, convType);
              resolve({ message: sentMsg });
            },
            onError: (code: number, error: string): void => {
              const failedMsg: Message = {
                messageId: localId,
                localId: localId,
                conversationId: sendingMsg.conversationId,
                conversationType: convType,
                fromUserId: sendingMsg.fromUserId,
                toUserId: sendingMsg.toUserId,
                text: inputMsg.text,
                status: KitMessageStatus.Failed,
                serverTimestamp: sendingMsg.serverTimestamp,
                localTimestamp: sendingMsg.localTimestamp,
                ext: inputMsg.ext,
              };
              self._dataLayer.upsertMessage(convType, failedMsg);
              reject(new Error('send failed code=' + String(code) + ' ' + error));
            },
          });
          cm.sendMessage(sdkMsg);
        });
      }
    );

    // message.loadHistory
    kit.register(
      Ops.messageLoadHistory,
      async (input: MessageLoadHistoryInput): Promise<MessageLoadHistoryOutput> => {
        const client = self._client;
        if (client === null) {
          const emptyItems: Message[] = [];
          const emptyOut: MessageLoadHistoryOutput = { items: emptyItems };
          return emptyOut;
        }
        const cm = client.chatManager();
        if (cm === undefined) {
          const emptyItems: Message[] = [];
          const emptyOut: MessageLoadHistoryOutput = { items: emptyItems };
          return emptyOut;
        }
        const sdkType = kitConvTypeToSdk(input.type);
        const result = await cm.fetchHistoryMessages(
          input.conversationId,
          sdkType,
          input.limit,
          input.beforeMessageId,
        );
        const sdkMsgs = result.getResult();
        const kitType = input.type;
        const items: Message[] = [];
        for (let i = 0; i < sdkMsgs.length; i++) {
          const km = sdkMsgToKit(sdkMsgs[i], kitType);
          km.status = KitMessageStatus.Received;
          items.push(km);
        }
        // SDK 返回的历史消息顺序不保证，按 docs/data-layer.md §4 排序：serverTimestamp 升序，同时间按 messageId 升序
        items.sort((a: Message, b: Message): number => {
          if (a.serverTimestamp !== b.serverTimestamp) {
            return a.serverTimestamp - b.serverTimestamp;
          }
          if (a.messageId < b.messageId) {
            return -1;
          }
          if (a.messageId > b.messageId) {
            return 1;
          }
          return 0;
        });
        self._dataLayer.mergeMessages(kitType, input.conversationId, items);
        return { items };
      }
    );
  }

  private _refreshConversations(client: ChatClient): void {
    const cm = client.chatManager();
    if (cm === undefined) {
      return;
    }
    const sdkConvs = cm.getAllConversationsBySort();
    const items: Conversation[] = [];
    for (let i = 0; i < sdkConvs.length; i++) {
      items.push(sdkConvToKit(sdkConvs[i]));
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
      this._dataLayer.upsertConversation(sdkConvToKit(sdkConv));
    }
  }

  /** kit.login: 经 auth.login op 登录（可被 intercept） */
  async login(userId: string): Promise<void> {
    const input: AuthLoginInput = { userId };
    await this._kit.run(Ops.authLogin, input);
  }

  /** kit.logout: SDK 登出并清空数据层 */
  async logout(): Promise<void> {
    const client = this._client;
    if (client !== null) {
      await client.logout(false);
    }
    this._dataLayer.clear();
  }

  /** 移除所有 SDK 监听器并清空状态（reset 时调用） */
  detach(): void {
    const client = this._client;
    if (client !== null) {
      if (this._connListener !== null) {
        client.removeConnectionListener(this._connListener);
      }
      const cm = client.chatManager();
      if (cm !== undefined) {
        if (this._msgListener !== null) {
          cm.removeMessageListener(this._msgListener);
        }
        if (this._convListener !== null) {
          cm.removeConversationListener(this._convListener);
        }
      }
    }
    this._client = null;
    this._config = null;
    this._connListener = null;
    this._msgListener = null;
    this._convListener = null;
    this._connChangedListeners = [];
    this._dataLayer.clear();
  }
}

/** emKitSdk — global singleton */
export const emKitSdk: EmKitSdk = new EmKitSdk(emKit);
