// emkit 数据层：会话列表、消息窗口（内存视图，以 SDK DB 为准）
// 写入规则：按主键幂等 upsert；发送中消息 localId→serverId 替换时不重复。
// 写入必须在主事件循环执行；SDK 回调（worker 线程）要先 switch 到主线程。

import { Conversation, Message, ConversationType, KitMessageStatus } from '../catalog/Models';

/** 会话列表变更回调 */
export type ConversationListListener = (items: Conversation[]) => void;

/** 消息窗口变更回调 */
export type MessageWindowListener = (items: Message[]) => void;

/** 会话主键 */
function convKey(type: ConversationType, conversationId: string): string {
  return type + ':' + conversationId;
}

/** 消息按 serverTimestamp 排序，同时间按 messageId 排序，sending 排最后 */
function sortMessages(msgs: Message[]): Message[] {
  return msgs.slice().sort((a: Message, b: Message): number => {
    const aSending = a.status === KitMessageStatus.Sending ? 1 : 0;
    const bSending = b.status === KitMessageStatus.Sending ? 1 : 0;
    if (aSending !== bSending) {
      return aSending - bSending;
    }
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
}

/** 数据层：持有会话列表、各会话消息窗口、订阅回调 */
export class DataLayer {
  /** 会话存储：key = "type:conversationId" */
  private _conversations: Map<string, Conversation> = new Map();
  /** 消息窗口：key = "type:conversationId" → Message 列表 */
  private _messageWindows: Map<string, Message[]> = new Map();
  /** 发送中消息：localId → 窗口 key（用于 id swap） */
  private _sendingMap: Map<string, string> = new Map();
  /** 会话列表订阅 */
  private _convListeners: ConversationListListener[] = [];
  /** 消息窗口订阅：key → listeners */
  private _msgListeners: Map<string, MessageWindowListener[]> = new Map();

  // ── 会话 ──────────────────────────────────────────────────────────────────

  /** upsert 会话（按 type+conversationId 合并） */
  upsertConversation(conv: Conversation): void {
    const key = convKey(conv.type, conv.conversationId);
    this._conversations.set(key, conv);
    this._notifyConvListeners();
  }

  /** 批量替换会话列表（从 SDK 重新加载后调用） */
  setConversations(convs: Conversation[]): void {
    this._conversations.clear();
    for (let i = 0; i < convs.length; i++) {
      const c = convs[i];
      this._conversations.set(convKey(c.type, c.conversationId), c);
    }
    this._notifyConvListeners();
  }

  /** 获取当前会话列表快照（置顶优先，其次按 pinnedTime/lastMessage.serverTimestamp 倒序） */
  getConversations(): Conversation[] {
    const list: Conversation[] = [];
    this._conversations.forEach((c: Conversation) => {
      list.push(c);
    });
    list.sort((a: Conversation, b: Conversation): number => {
      if (a.isPinned !== b.isPinned) {
        return a.isPinned ? -1 : 1;
      }
      const aTime = a.lastMessage !== null ? a.lastMessage.serverTimestamp : 0;
      const bTime = b.lastMessage !== null ? b.lastMessage.serverTimestamp : 0;
      return bTime - aTime;
    });
    return list;
  }

  /** 更新会话未读数 */
  setConversationUnread(type: ConversationType, conversationId: string, count: number): void {
    const key = convKey(type, conversationId);
    const c = this._conversations.get(key);
    if (c !== undefined) {
      const updated: Conversation = {
        conversationId: c.conversationId,
        type: c.type,
        unreadCount: count,
        lastMessage: c.lastMessage,
        isPinned: c.isPinned,
        pinnedTime: c.pinnedTime,
      };
      this._conversations.set(key, updated);
      this._notifyConvListeners();
    }
  }

  /** 订阅会话列表，立即返回当前快照，变化时回调 */
  subscribeConversations(listener: ConversationListListener): () => void {
    this._convListeners.push(listener);
    listener(this.getConversations());
    const self = this;
    return (): void => {
      const idx = self._convListeners.indexOf(listener);
      if (idx >= 0) {
        self._convListeners.splice(idx, 1);
      }
    };
  }

  private _notifyConvListeners(): void {
    const snapshot = this.getConversations();
    for (let i = 0; i < this._convListeners.length; i++) {
      this._convListeners[i](snapshot);
    }
  }

  // ── 消息窗口 ──────────────────────────────────────────────────────────────

  /** upsert 消息（按 messageId 合并）。发送中消息先按 localId 注册。 */
  upsertMessage(type: ConversationType, msg: Message): void {
    const wkey = convKey(type, msg.conversationId);
    let window = this._messageWindows.get(wkey);
    if (window === undefined) {
      window = [];
      this._messageWindows.set(wkey, window);
    }

    // 找是否已有同 messageId 的消息
    let found = false;
    for (let i = 0; i < window.length; i++) {
      if (window[i].messageId === msg.messageId) {
        window[i] = msg;
        found = true;
        break;
      }
    }
    if (!found) {
      window.push(msg);
    }

    this._messageWindows.set(wkey, sortMessages(window));
    this._notifyMsgListeners(wkey);
  }

  /**
   * 发送完成：将 localId 对应消息替换为 serverId，不产生重复。
   * 若窗口中已有同 serverId 消息，移除 localId 条目后 upsert。
   */
  swapMessageId(type: ConversationType, conversationId: string, localId: string, serverMsg: Message): void {
    const wkey = convKey(type, conversationId);
    let window = this._messageWindows.get(wkey);
    if (window === undefined) {
      window = [];
    }

    // 移除 localId 条目
    const filtered: Message[] = [];
    for (let i = 0; i < window.length; i++) {
      if (window[i].messageId !== localId) {
        filtered.push(window[i]);
      }
    }

    // upsert serverId 条目
    let found = false;
    for (let i = 0; i < filtered.length; i++) {
      if (filtered[i].messageId === serverMsg.messageId) {
        filtered[i] = serverMsg;
        found = true;
        break;
      }
    }
    if (!found) {
      filtered.push(serverMsg);
    }

    this._messageWindows.set(wkey, sortMessages(filtered));
    this._sendingMap.delete(localId);
    this._notifyMsgListeners(wkey);
  }

  /** 批量替换消息窗口（重连后重新拉取时调用），并合并现有条目（upsert by messageId） */
  mergeMessages(type: ConversationType, conversationId: string, incoming: Message[]): void {
    const wkey = convKey(type, conversationId);
    let window = this._messageWindows.get(wkey);
    if (window === undefined) {
      window = [];
    }

    const msgMap: Map<string, Message> = new Map();
    for (let i = 0; i < window.length; i++) {
      msgMap.set(window[i].messageId, window[i]);
    }
    for (let i = 0; i < incoming.length; i++) {
      msgMap.set(incoming[i].messageId, incoming[i]);
    }

    const merged: Message[] = [];
    msgMap.forEach((m: Message) => {
      merged.push(m);
    });
    this._messageWindows.set(wkey, sortMessages(merged));
    this._notifyMsgListeners(wkey);
  }

  /** 获取消息窗口快照 */
  getMessages(type: ConversationType, conversationId: string): Message[] {
    const wkey = convKey(type, conversationId);
    const window = this._messageWindows.get(wkey);
    return window !== undefined ? window.slice() : [];
  }

  /** 订阅消息窗口，立即返回当前快照 */
  subscribeMessages(
    type: ConversationType,
    conversationId: string,
    listener: MessageWindowListener
  ): () => void {
    const wkey = convKey(type, conversationId);
    let ls = this._msgListeners.get(wkey);
    if (ls === undefined) {
      ls = [];
      this._msgListeners.set(wkey, ls);
    }
    ls.push(listener);
    listener(this.getMessages(type, conversationId));
    const self = this;
    return (): void => {
      const ls2 = self._msgListeners.get(wkey);
      if (ls2 !== undefined) {
        const idx = ls2.indexOf(listener);
        if (idx >= 0) {
          ls2.splice(idx, 1);
        }
      }
    };
  }

  private _notifyMsgListeners(wkey: string): void {
    const ls = this._msgListeners.get(wkey);
    if (ls === undefined) {
      return;
    }
    const parts = wkey.split(':');
    const type = parts[0] as ConversationType;
    const convId = parts.slice(1).join(':');
    const snapshot = this.getMessages(type, convId);
    for (let i = 0; i < ls.length; i++) {
      ls[i](snapshot);
    }
  }

  /** 清空所有数据（logout 时） */
  clear(): void {
    this._conversations.clear();
    this._messageWindows.clear();
    this._sendingMap.clear();
    this._convListeners = [];
    this._msgListeners.clear();
  }
}
