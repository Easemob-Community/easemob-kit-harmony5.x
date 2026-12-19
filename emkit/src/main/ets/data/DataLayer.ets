// emkit 数据层：会话、消息窗口、联系人、好友申请、群组、群成员、用户资料缓存
// 写入规则：按主键幂等 upsert；发送中消息 localId→serverId 替换时不重复。
// 对齐 spec/generated/arkts/Catalog.ets 0.1.0 实体定义。

import {
  Conversation,
  Message,
  User,
  ContactRequest,
  ContactRequestStatus,
  Group,
  GroupMember,
  ConversationType,
  MessageStatus,
} from '../catalog/Catalog';

/** 会话列表变更回调 */
export type ConversationListListener = (items: Conversation[]) => void;

/** 消息窗口变更回调 */
export type MessageWindowListener = (items: Message[]) => void;

/** 联系人列表变更回调 */
export type ContactListListener = (items: User[]) => void;

/** 好友申请列表变更回调 */
export type ContactRequestListListener = (items: ContactRequest[]) => void;

/** 群组列表变更回调 */
export type GroupListListener = (items: Group[]) => void;

/** 群成员列表变更回调 */
export type GroupMemberListListener = (items: GroupMember[]) => void;

/** 生成会话复合主键 */
function convKey(type: ConversationType, conversationId: string): string {
  return type + ':' + conversationId;
}

/** 消息按 timestamp 升序排序，同时间按 messageId 升序，sending 排在末尾 */
function sortMessages(msgs: Message[]): Message[] {
  return msgs.slice().sort((a: Message, b: Message): number => {
    const aSending = a.status === MessageStatus.Sending ? 1 : 0;
    const bSending = b.status === MessageStatus.Sending ? 1 : 0;
    if (aSending !== bSending) {
      return aSending - bSending;
    }
    if (a.timestamp !== b.timestamp) {
      return a.timestamp - b.timestamp;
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

/** 数据层：持有会话、消息、联系人、好友申请、群组、群成员、用户资料内存视图与订阅回调 */
export class DataLayer {
  /** 会话存储：key = "type:conversationId" */
  private _conversations: Map<string, Conversation> = new Map();
  /** 消息窗口：key = "type:conversationId" → Message 列表 */
  private _messageWindows: Map<string, Message[]> = new Map();
  /** 发送中消息：localId → 窗口 key（用于 id swap） */
  private _sendingMap: Map<string, string> = new Map();
  /** 联系人存储：key = userId */
  private _contacts: Map<string, User> = new Map();
  /** 好友申请存储：key = userId（同一人多次申请只保留最新一条） */
  private _contactRequests: Map<string, ContactRequest> = new Map();
  /** 群组存储：key = groupId */
  private _groups: Map<string, Group> = new Map();
  /** 群成员存储：key = groupId → Map<userId, GroupMember> */
  private _groupMembers: Map<string, Map<string, GroupMember>> = new Map();
  /** 用户资料缓存：key = userId */
  private _userCache: Map<string, User> = new Map();

  // 订阅监听器
  private _convListeners: ConversationListListener[] = [];
  private _msgListeners: Map<string, MessageWindowListener[]> = new Map();
  private _contactListeners: ContactListListener[] = [];
  private _requestListeners: ContactRequestListListener[] = [];
  private _groupListeners: GroupListListener[] = [];
  private _groupMemberListeners: Map<string, GroupMemberListListener[]> = new Map();

  // ── 会话 ──────────────────────────────────────────────────────────────────

  /** 幂等写入或更新单条会话 */
  upsertConversation(conv: Conversation): void {
    const key = convKey(conv.type, conv.conversationId);
    const prev = this._conversations.get(key);
    const merged: Conversation = {
      conversationId: conv.conversationId,
      type: conv.type,
      unreadCount: conv.unreadCount,
      lastMessage: conv.lastMessage !== undefined ? conv.lastMessage : (prev !== undefined ? prev.lastMessage : undefined),
      lastMessageAt: conv.lastMessageAt > 0 ? conv.lastMessageAt : (prev !== undefined ? prev.lastMessageAt : 0),
      isPinned: conv.isPinned,
      isMuted: conv.isMuted,
      name: conv.name !== undefined && conv.name.length > 0 ? conv.name : (prev !== undefined ? prev.name : undefined),
      avatarUrl: conv.avatarUrl !== undefined && conv.avatarUrl.length > 0 ? conv.avatarUrl : (prev !== undefined ? prev.avatarUrl : undefined),
    };
    this._conversations.set(key, merged);
    this._notifyConvListeners();
  }

  /** 批量替换会话列表 */
  setConversations(convs: Conversation[]): void {
    this._conversations.clear();
    for (let i = 0; i < convs.length; i++) {
      const c = convs[i];
      this._conversations.set(convKey(c.type, c.conversationId), c);
    }
    this._notifyConvListeners();
  }

  /** 移除指定会话（可选同时清空消息窗口） */
  removeConversation(type: ConversationType, conversationId: string, deleteMessages: boolean): void {
    const key = convKey(type, conversationId);
    this._conversations.delete(key);
    if (deleteMessages) {
      this._messageWindows.delete(key);
      this._notifyMsgListeners(key);
    }
    this._notifyConvListeners();
  }

  /** 清空指定会话的消息窗口 */
  clearConversationMessages(type: ConversationType, conversationId: string): void {
    const key = convKey(type, conversationId);
    this._messageWindows.set(key, []);
    const c = this._conversations.get(key);
    if (c !== undefined) {
      const updated: Conversation = {
        conversationId: c.conversationId,
        type: c.type,
        unreadCount: 0,
        lastMessage: undefined,
        lastMessageAt: c.lastMessageAt,
        isPinned: c.isPinned,
        isMuted: c.isMuted,
        name: c.name,
        avatarUrl: c.avatarUrl,
      };
      this._conversations.set(key, updated);
      this._notifyConvListeners();
    }
    this._notifyMsgListeners(key);
  }

  /** 获取当前会话列表快照（置顶优先，其次按 lastMessageAt 倒序） */
  getConversations(): Conversation[] {
    const list: Conversation[] = [];
    this._conversations.forEach((c: Conversation): void => {
      list.push(c);
    });
    list.sort((a: Conversation, b: Conversation): number => {
      if (a.isPinned !== b.isPinned) {
        return a.isPinned ? -1 : 1;
      }
      return b.lastMessageAt - a.lastMessageAt;
    });
    return list;
  }

  /** 获取单个会话 */
  getConversation(type: ConversationType, conversationId: string): Conversation | undefined {
    return this._conversations.get(convKey(type, conversationId));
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
        lastMessageAt: c.lastMessageAt,
        isPinned: c.isPinned,
        isMuted: c.isMuted,
        name: c.name,
        avatarUrl: c.avatarUrl,
      };
      this._conversations.set(key, updated);
      this._notifyConvListeners();
    }
  }

  /** 更新会话置顶状态 */
  setConversationPinned(type: ConversationType, conversationId: string, pinned: boolean): void {
    const key = convKey(type, conversationId);
    const c = this._conversations.get(key);
    if (c !== undefined) {
      const updated: Conversation = {
        conversationId: c.conversationId,
        type: c.type,
        unreadCount: c.unreadCount,
        lastMessage: c.lastMessage,
        lastMessageAt: c.lastMessageAt,
        isPinned: pinned,
        isMuted: c.isMuted,
        name: c.name,
        avatarUrl: c.avatarUrl,
      };
      this._conversations.set(key, updated);
      this._notifyConvListeners();
    }
  }

  /** 更新会话免打扰状态 */
  setConversationMuted(type: ConversationType, conversationId: string, muted: boolean): void {
    const key = convKey(type, conversationId);
    const c = this._conversations.get(key);
    if (c !== undefined) {
      const updated: Conversation = {
        conversationId: c.conversationId,
        type: c.type,
        unreadCount: c.unreadCount,
        lastMessage: c.lastMessage,
        lastMessageAt: c.lastMessageAt,
        isPinned: c.isPinned,
        isMuted: muted,
        name: c.name,
        avatarUrl: c.avatarUrl,
      };
      this._conversations.set(key, updated);
      this._notifyConvListeners();
    }
  }

  /** 订阅会话列表，立即返回当前快照 */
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

  /** 幂等写入或更新单条消息 */
  upsertMessage(type: ConversationType, msg: Message): void {
    const wkey = convKey(type, msg.conversationId);
    let win = this._messageWindows.get(wkey);
    if (win === undefined) {
      win = [];
      this._messageWindows.set(wkey, win);
    }

    let found = false;
    for (let i = 0; i < win.length; i++) {
      if (win[i].messageId === msg.messageId) {
        win[i] = msg;
        found = true;
        break;
      }
    }
    if (!found) {
      win.push(msg);
    }

    if (msg.status === MessageStatus.Sending) {
      this._sendingMap.set(msg.localId, wkey);
    }

    this._messageWindows.set(wkey, sortMessages(win));
    this._notifyMsgListeners(wkey);
  }

  /** 发送成功：将 localId 替换为服务端 messageId，避免窗口重复 */
  swapMessageId(type: ConversationType, conversationId: string, localId: string, serverMsg: Message): void {
    const wkey = convKey(type, conversationId);
    let win = this._messageWindows.get(wkey);
    if (win === undefined) {
      win = [];
    }

    const filtered: Message[] = [];
    for (let i = 0; i < win.length; i++) {
      if (win[i].messageId !== localId && win[i].localId !== localId) {
        filtered.push(win[i]);
      }
    }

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

  /** 批量合并历史消息（按 messageId 去重并排序） */
  mergeMessages(type: ConversationType, conversationId: string, incoming: Message[]): void {
    const wkey = convKey(type, conversationId);
    let win = this._messageWindows.get(wkey);
    if (win === undefined) {
      win = [];
    }

    const msgMap: Map<string, Message> = new Map();
    for (let i = 0; i < win.length; i++) {
      msgMap.set(win[i].messageId, win[i]);
    }
    for (let i = 0; i < incoming.length; i++) {
      msgMap.set(incoming[i].messageId, incoming[i]);
    }

    const merged: Message[] = [];
    msgMap.forEach((m: Message): void => {
      merged.push(m);
    });
    this._messageWindows.set(wkey, sortMessages(merged));
    this._notifyMsgListeners(wkey);
  }

  /** 按 messageId 删除窗口中的消息 */
  removeMessageById(messageId: string): void {
    const affectedKeys: string[] = [];
    this._messageWindows.forEach((win: Message[], wkey: string): void => {
      const next: Message[] = [];
      let changed = false;
      for (let i = 0; i < win.length; i++) {
        if (win[i].messageId === messageId || win[i].localId === messageId) {
          changed = true;
        } else {
          next.push(win[i]);
        }
      }
      if (changed) {
        this._messageWindows.set(wkey, next);
        affectedKeys.push(wkey);
      }
    });
    for (let i = 0; i < affectedKeys.length; i++) {
      this._notifyMsgListeners(affectedKeys[i]);
    }
  }

  /** 按 messageId 查找内存中的消息 */
  findMessageById(messageId: string): Message | undefined {
    let found: Message | undefined = undefined;
    this._messageWindows.forEach((win: Message[]): void => {
      if (found !== undefined) {
        return;
      }
      for (let i = 0; i < win.length; i++) {
        if (win[i].messageId === messageId || win[i].localId === messageId) {
          found = win[i];
          return;
        }
      }
    });
    return found;
  }

  /** 获取消息窗口快照 */
  getMessages(type: ConversationType, conversationId: string): Message[] {
    const wkey = convKey(type, conversationId);
    const win = this._messageWindows.get(wkey);
    return win !== undefined ? win.slice() : [];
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

  // ── 联系人与用户资料 ──────────────────────────────────────────────────────

  /** 批量替换联系人列表 */
  setContacts(users: User[]): void {
    this._contacts.clear();
    for (let i = 0; i < users.length; i++) {
      const u = users[i];
      this._contacts.set(u.userId, u);
      this._userCache.set(u.userId, u);
    }
    this._notifyContactListeners();
  }

  /** 幂等写入或更新单个联系人 */
  upsertContact(user: User): void {
    this._contacts.set(user.userId, user);
    this._userCache.set(user.userId, user);
    this._notifyContactListeners();
  }

  /** 删除联系人 */
  removeContact(userId: string): void {
    this._contacts.delete(userId);
    this._notifyContactListeners();
  }

  /** 获取联系人列表快照（按 userId 升序） */
  getContacts(): User[] {
    const list: User[] = [];
    this._contacts.forEach((u: User): void => {
      list.push(u);
    });
    list.sort((a: User, b: User): number => (a.userId < b.userId ? -1 : (a.userId > b.userId ? 1 : 0)));
    return list;
  }

  /** 订阅联系人列表 */
  subscribeContacts(listener: ContactListListener): () => void {
    this._contactListeners.push(listener);
    listener(this.getContacts());
    const self = this;
    return (): void => {
      const idx = self._contactListeners.indexOf(listener);
      if (idx >= 0) {
        self._contactListeners.splice(idx, 1);
      }
    };
  }

  private _notifyContactListeners(): void {
    const snapshot = this.getContacts();
    for (let i = 0; i < this._contactListeners.length; i++) {
      this._contactListeners[i](snapshot);
    }
  }

  /** 批量写入用户资料缓存（宿主可主动补充资料） */
  upsertUsers(users: User[]): void {
    for (let i = 0; i < users.length; i++) {
      const u = users[i];
      this._userCache.set(u.userId, u);
      if (this._contacts.has(u.userId)) {
        this._contacts.set(u.userId, u);
      }
    }
    this._notifyContactListeners();
  }

  /** 读取用户资料缓存 */
  getUser(userId: string): User | undefined {
    return this._userCache.get(userId);
  }

  // ── 好友申请 ──────────────────────────────────────────────────────────────

  /** 幂等写入或更新好友申请（按 userId 覆盖保留最新） */
  upsertContactRequest(req: ContactRequest): void {
    this._contactRequests.set(req.userId, req);
    this._notifyRequestListeners();
  }

  /** 更新好友申请状态 */
  updateContactRequestStatus(userId: string, status: ContactRequestStatus): void {
    const prev = this._contactRequests.get(userId);
    if (prev !== undefined) {
      const next: ContactRequest = {
        userId: prev.userId,
        nickname: prev.nickname,
        avatarUrl: prev.avatarUrl,
        reason: prev.reason,
        timestamp: prev.timestamp,
        status: status,
      };
      this._contactRequests.set(userId, next);
      this._notifyRequestListeners();
    }
  }

  /** 获取好友申请列表（按时间倒序） */
  getContactRequests(): ContactRequest[] {
    const list: ContactRequest[] = [];
    this._contactRequests.forEach((r: ContactRequest): void => {
      list.push(r);
    });
    list.sort((a: ContactRequest, b: ContactRequest): number => b.timestamp - a.timestamp);
    return list;
  }

  /** 订阅好友申请列表 */
  subscribeContactRequests(listener: ContactRequestListListener): () => void {
    this._requestListeners.push(listener);
    listener(this.getContactRequests());
    const self = this;
    return (): void => {
      const idx = self._requestListeners.indexOf(listener);
      if (idx >= 0) {
        self._requestListeners.splice(idx, 1);
      }
    };
  }

  private _notifyRequestListeners(): void {
    const snapshot = this.getContactRequests();
    for (let i = 0; i < this._requestListeners.length; i++) {
      this._requestListeners[i](snapshot);
    }
  }

  // ── 群组与群成员 ──────────────────────────────────────────────────────────

  /** 批量替换已加入群组列表 */
  setGroups(groups: Group[]): void {
    this._groups.clear();
    for (let i = 0; i < groups.length; i++) {
      this._groups.set(groups[i].groupId, groups[i]);
    }
    this._notifyGroupListeners();
  }

  /** 幂等写入或更新单个群组 */
  upsertGroup(group: Group): void {
    this._groups.set(group.groupId, group);
    this._notifyGroupListeners();
  }

  /** 移除群组及其成员缓存 */
  removeGroup(groupId: string): void {
    this._groups.delete(groupId);
    this._groupMembers.delete(groupId);
    this._notifyGroupListeners();
    this._notifyGroupMemberListeners(groupId);
  }

  /** 获取已加入群组列表 */
  getGroups(): Group[] {
    const list: Group[] = [];
    this._groups.forEach((g: Group): void => {
      list.push(g);
    });
    return list;
  }

  /** 获取单个群组详情 */
  getGroup(groupId: string): Group | undefined {
    return this._groups.get(groupId);
  }

  /** 订阅群组列表 */
  subscribeGroups(listener: GroupListListener): () => void {
    this._groupListeners.push(listener);
    listener(this.getGroups());
    const self = this;
    return (): void => {
      const idx = self._groupListeners.indexOf(listener);
      if (idx >= 0) {
        self._groupListeners.splice(idx, 1);
      }
    };
  }

  private _notifyGroupListeners(): void {
    const snapshot = this.getGroups();
    for (let i = 0; i < this._groupListeners.length; i++) {
      this._groupListeners[i](snapshot);
    }
  }

  /** 批量合并群成员列表 */
  upsertGroupMembers(groupId: string, members: GroupMember[]): void {
    let map = this._groupMembers.get(groupId);
    if (map === undefined) {
      map = new Map();
      this._groupMembers.set(groupId, map);
    }
    for (let i = 0; i < members.length; i++) {
      map.set(members[i].userId, members[i]);
    }
    this._notifyGroupMemberListeners(groupId);
  }

  /** 移除群成员 */
  removeGroupMembers(groupId: string, userIds: string[]): void {
    const map = this._groupMembers.get(groupId);
    if (map === undefined) {
      return;
    }
    for (let i = 0; i < userIds.length; i++) {
      map.delete(userIds[i]);
    }
    this._notifyGroupMemberListeners(groupId);
  }

  /** 获取指定群组的成员快照 */
  getGroupMembers(groupId: string): GroupMember[] {
    const map = this._groupMembers.get(groupId);
    if (map === undefined) {
      return [];
    }
    const list: GroupMember[] = [];
    map.forEach((m: GroupMember): void => {
      list.push(m);
    });
    return list;
  }

  /** 订阅群成员列表 */
  subscribeGroupMembers(groupId: string, listener: GroupMemberListListener): () => void {
    let ls = this._groupMemberListeners.get(groupId);
    if (ls === undefined) {
      ls = [];
      this._groupMemberListeners.set(groupId, ls);
    }
    ls.push(listener);
    listener(this.getGroupMembers(groupId));
    const self = this;
    return (): void => {
      const ls2 = self._groupMemberListeners.get(groupId);
      if (ls2 !== undefined) {
        const idx = ls2.indexOf(listener);
        if (idx >= 0) {
          ls2.splice(idx, 1);
        }
      }
    };
  }

  private _notifyGroupMemberListeners(groupId: string): void {
    const ls = this._groupMemberListeners.get(groupId);
    if (ls === undefined) {
      return;
    }
    const snapshot = this.getGroupMembers(groupId);
    for (let i = 0; i < ls.length; i++) {
      ls[i](snapshot);
    }
  }

  // ── 清空数据（切换用户 / 登出时调用；不清空宿主订阅句柄，只清空业务数据） ───

  /** 清空全部用户态内存数据 */
  clear(): void {
    this._conversations.clear();
    this._messageWindows.clear();
    this._sendingMap.clear();
    this._contacts.clear();
    this._contactRequests.clear();
    this._groups.clear();
    this._groupMembers.clear();
    this._userCache.clear();
    this._notifyConvListeners();
    this._notifyContactListeners();
    this._notifyRequestListeners();
    this._notifyGroupListeners();
  }
}
