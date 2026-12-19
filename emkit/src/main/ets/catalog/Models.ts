// emkit 数据层实体定义（kit 定义，catalog 引用）
// catalog version 0.1.0

export { Op } from '../core/Op';
export { Intent } from '../core/Intent';

/** 会话类型 */
export enum ConversationType {
  Single = 'single',
  Group = 'group',
}

/** kit 层消息状态 */
export enum KitMessageStatus {
  Sending = 'sending',
  Sent = 'sent',
  Failed = 'failed',
  Received = 'received',
}

/** 会话实体（内存视图，主键：type + conversationId） */
export interface Conversation {
  conversationId: string;
  type: ConversationType;
  unreadCount: number;
  lastMessage: Message | null;
  isPinned: boolean;
  pinnedTime: number;
}

/** 消息实体（内存视图，主键：messageId；发送中时 localId 作为别名） */
export interface Message {
  /** 服务端 id（发送确认后）；发送中时为本地 id */
  messageId: string;
  /** 本地临时 id，仅发送流程中非空 */
  localId: string;
  conversationId: string;
  conversationType: ConversationType;
  fromUserId: string;
  toUserId: string;
  /** 文本内容（仅文本消息） */
  text: string;
  status: KitMessageStatus;
  serverTimestamp: number;
  localTimestamp: number;
  /** 扩展字段，string/number/boolean value map */
  ext: Record<string, string>;
}

/** 用户资料实体（主键：userId） */
export interface User {
  userId: string;
  nickname: string;
  avatarUrl: string;
}

/** 好友申请实体（主键：userId） */
export interface ContactRequest {
  userId: string;
  reason: string;
  timestamp: number;
}

/** 群组实体（主键：groupId） */
export interface Group {
  groupId: string;
  name: string;
  description: string;
}

/** 群成员实体（主键：groupId + userId） */
export interface GroupMember {
  groupId: string;
  userId: string;
  role: string;
}
