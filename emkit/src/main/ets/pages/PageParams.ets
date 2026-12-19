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
