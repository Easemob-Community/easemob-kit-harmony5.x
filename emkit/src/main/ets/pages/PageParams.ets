// 一期 ArkUI 页面强类型路由参数（ArkTS 严格类型）

import { ConversationType } from '../catalog/Catalog';

/** 聊天页路由参数 */
export interface ChatPageParam {
  /** 会话 ID（单聊为对方 userId，群聊为 groupId） */
  conversationId: string;
  /** 会话类型 */
  type: ConversationType;
  /** 可选标题（优先于会话 ID 显示） */
  title?: string;
}

/** 群详情页 / 群成员列表页路由参数 */
export interface GroupPageParam {
  /** 群组 ID */
  groupId: string;
}

/** 通用用户详情页直达参数 */
export interface UserProfileDirectParam {
  /** 用户 ID */
  userId: string;
}

/** 置顶消息列表页路由参数 */
export interface PinnedMessagesPageParam {
  /** 会话 ID */
  conversationId: string;
  /** 会话类型 */
  type: ConversationType;
}

/** 合并转发详情页路由参数 */
export interface CombineDetailPageParam {
  /** 合并转发消息 ID */
  messageId: string;
  /** 标题（可选，优先用于导航栏显示） */
  title?: string;
}

/** 转发目标选择页路由参数（支持直达或流程步骤复用） */
export interface ForwardTargetPageParam {
  /** 待转发的消息 ID 列表 */
  messageIds: string[];
  /** 转发模式：single（逐条转发）或 combine（合并转发） */
  mode: string;
  /** 合并转发标题（mode === 'combine' 时有效） */
  title?: string;
  /** 合并转发摘要（mode === 'combine' 时有效） */
  summary?: string;
}

/** 消息举报页路由参数 */
export interface ReportMessagePageParam {
  /** 被举报的消息 ID */
  messageId: string;
}

/** 群话题列表页路由参数 */
export interface ThreadListPageParam {
  /** 所属群组 ID */
  groupId: string;
}

/** 群话题聊天页路由参数 */
export interface ThreadChatPageParam {
  /** 所属群组 ID */
  groupId: string;
  /** 话题 ID */
  threadId: string;
  /** 关联源消息 ID */
  messageId: string;
  /** 话题标题（可选） */
  threadName?: string;
}
