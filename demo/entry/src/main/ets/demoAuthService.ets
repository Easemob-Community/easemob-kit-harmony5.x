// Demo 层 AppServer 鉴权与资料/搜索/举报服务：
// 对接 server-demo 的 /api/register、/api/login、/api/me（GET/PATCH）、/api/users/search、/api/messages/report
// 遵循分层边界：所有与 AppServer 的通信仅在 Demo 层实现，UIKit 只通过回调和 Op override 接入。

import http from '@ohos.net.http';
import { SERVER_DEMO_BASE } from './easemobConfig';

/** server-demo 登录响应结构 */
export interface DemoLoginResponse {
  /** 应用 AppKey */
  appKey: string;
  /** 用户名 */
  username: string;
  /** 环信用户 ID */
  easemobUserId: string;
  /** 昵称 */
  nickname: string;
  /** 头像 URL */
  avatarUrl: string;
  /** 个人签名 */
  signature: string;
  /** 环信登录 token */
  token: string;
  /** server-demo 会话鉴权 token（Bearer） */
  sessionToken: string;
}

/** server-demo 公开用户资料结构 */
export interface DemoUserProfile {
  /** 环信用户 ID */
  userId: string;
  /** 用户名 */
  username: string;
  /** 环信用户 ID */
  easemobUserId: string;
  /** 昵称 */
  nickname: string;
  /** 头像 URL */
  avatarUrl: string;
  /** 个人签名 */
  signature: string;
}

/** 用户搜索响应结构 */
interface DemoSearchResponse {
  users: DemoUserProfile[];
}

/** 错误响应体结构 */
interface DemoErrorResponse {
  error?: string;
}

/** JSON 请求头 */
interface JsonHeader {
  'Content-Type': string;
}

/** 带 Bearer Token 的 JSON 请求头 */
interface AuthJsonHeader {
  'Content-Type': string;
  'Authorization': string;
}

/** 账号密码请求体 */
interface CredentialsBody {
  username: string;
  password: string;
}

/** 更新个人资料请求体 */
interface UpdateProfileBody {
  nickname: string;
  signature: string;
  avatarUrl?: string;
}

/** 消息举报请求体 */
interface ReportMessageBody {
  messageId: string;
  conversationId: string;
  conversationType: string;
  tag: string;
  reason: string;
}

/** server-demo 消息举报响应结构 */
export interface DemoReportMessageResponse {
  /** 举报记录 ID */
  reportId: string;
  /** 被举报消息 ID */
  messageId: string;
  /** 所属会话 ID */
  conversationId: string;
  /** 所属会话类型 */
  conversationType: string;
  /** 举报分类标签 */
  tag: string;
  /** 举报补充说明 */
  reason: string;
  /** 举报人环信用户 ID */
  reporterId: string;
  /** 受理状态 */
  status: string;
  /** 创建时间 */
  createdAt: string;
}

/** 解析服务端错误文案 */
function parseErrorMessage(raw: string, fallback: string): string {
  try {
    const parsed = JSON.parse(raw) as DemoErrorResponse;
    if (parsed.error !== undefined && parsed.error.length > 0) {
      return parsed.error;
    }
  } catch (_e) {
    // 非 JSON 响应直接回退
  }
  return fallback;
}

/**
 * 向 server-demo 注册新账号（POST /api/register）
 */
export async function registerDemoAccount(username: string, password: string): Promise<void> {
  const req = http.createHttp();
  try {
    const header: JsonHeader = { 'Content-Type': 'application/json' };
    const body: CredentialsBody = { username: username, password: password };
    const opts: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: header as Object,
      extraData: JSON.stringify(body),
      connectTimeout: 10000,
      readTimeout: 10000,
    };
    const resp = await req.request(SERVER_DEMO_BASE + '/api/register', opts);
    const raw = resp.result as string;
    if (resp.responseCode < 200 || resp.responseCode >= 300) {
      throw new Error(parseErrorMessage(raw, '注册失败(' + String(resp.responseCode) + ')'));
    }
  } finally {
    req.destroy();
  }
}

/**
 * 凭账号密码向 server-demo 登录获取环信 token 与会话 token（POST /api/login）
 */
export async function fetchDemoToken(username: string, password: string): Promise<DemoLoginResponse> {
  const req = http.createHttp();
  try {
    const header: JsonHeader = { 'Content-Type': 'application/json' };
    const body: CredentialsBody = { username: username, password: password };
    const opts: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: header as Object,
      extraData: JSON.stringify(body),
      connectTimeout: 10000,
      readTimeout: 10000,
    };
    const resp = await req.request(SERVER_DEMO_BASE + '/api/login', opts);
    const raw = resp.result as string;
    if (resp.responseCode < 200 || resp.responseCode >= 300) {
      throw new Error(parseErrorMessage(raw, '登录失败(' + String(resp.responseCode) + ')'));
    }
    return JSON.parse(raw) as DemoLoginResponse;
  } finally {
    req.destroy();
  }
}

/**
 * 获取当前登录用户的个人资料（GET /api/me）
 */
export async function fetchMyProfile(sessionToken: string): Promise<DemoUserProfile> {
  const req = http.createHttp();
  try {
    const header: AuthJsonHeader = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + sessionToken,
    };
    const opts: http.HttpRequestOptions = {
      method: http.RequestMethod.GET,
      header: header as Object,
      connectTimeout: 10000,
      readTimeout: 10000,
    };
    const resp = await req.request(SERVER_DEMO_BASE + '/api/me', opts);
    const raw = resp.result as string;
    if (resp.responseCode < 200 || resp.responseCode >= 300) {
      throw new Error(parseErrorMessage(raw, '获取个人资料失败(' + String(resp.responseCode) + ')'));
    }
    return JSON.parse(raw) as DemoUserProfile;
  } finally {
    req.destroy();
  }
}

/**
 * 更新当前登录用户的昵称、头像 URL 与个人签名（PATCH /api/me）
 */
export async function updateMyProfile(
  sessionToken: string,
  nickname: string,
  signature: string,
  avatarUrl?: string
): Promise<DemoUserProfile> {
  const req = http.createHttp();
  try {
    const header: AuthJsonHeader = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + sessionToken,
    };
    const body: UpdateProfileBody = {
      nickname: nickname,
      signature: signature,
    };
    if (avatarUrl !== undefined) {
      body.avatarUrl = avatarUrl;
    }
    const opts: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: header as Object,
      extraData: JSON.stringify(body),
      connectTimeout: 10000,
      readTimeout: 10000,
    };
    // HarmonyOS @ohos.net.http RequestMethod 不一定内置 PATCH 枚举，先尝试标准自定义字符串方法
    opts.method = 'PATCH' as http.RequestMethod;
    const resp = await req.request(SERVER_DEMO_BASE + '/api/me', opts);
    const raw = resp.result as string;
    if (resp.responseCode < 200 || resp.responseCode >= 300) {
      throw new Error(parseErrorMessage(raw, '保存资料失败(' + String(resp.responseCode) + ')'));
    }
    return JSON.parse(raw) as DemoUserProfile;
  } finally {
    req.destroy();
  }
}

/**
 * 按用户名或昵称关键字真模糊搜索用户（GET /api/users/search?q=...）
 */
export async function searchDemoUsers(sessionToken: string, keyword: string): Promise<DemoUserProfile[]> {
  const req = http.createHttp();
  try {
    const header: AuthJsonHeader = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + sessionToken,
    };
    const opts: http.HttpRequestOptions = {
      method: http.RequestMethod.GET,
      header: header as Object,
      connectTimeout: 10000,
      readTimeout: 10000,
    };
    const url = SERVER_DEMO_BASE + '/api/users/search?q=' + encodeURIComponent(keyword.trim());
    const resp = await req.request(url, opts);
    const raw = resp.result as string;
    if (resp.responseCode < 200 || resp.responseCode >= 300) {
      throw new Error(parseErrorMessage(raw, '搜索用户失败(' + String(resp.responseCode) + ')'));
    }
    const parsed = JSON.parse(raw) as DemoSearchResponse;
    return parsed.users !== undefined ? parsed.users : [];
  } finally {
    req.destroy();
  }
}

/**
 * 向 server-demo 提交业务侧消息举报并持久化（POST /api/messages/report）
 */
export async function reportMessage(
  sessionToken: string,
  messageId: string,
  tag: string,
  reason?: string,
  conversationId?: string,
  conversationType?: string
): Promise<DemoReportMessageResponse> {
  const req = http.createHttp();
  try {
    // 构造携带 Bearer sessionToken 的 JSON 请求头
    const header: AuthJsonHeader = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ' + sessionToken,
    };
    // 构造严格类型的举报请求体
    const body: ReportMessageBody = {
      messageId: messageId,
      conversationId: conversationId !== undefined ? conversationId : '',
      conversationType: conversationType !== undefined ? conversationType : 'single',
      tag: tag,
      reason: reason !== undefined ? reason : '',
    };
    const opts: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: header as Object,
      extraData: JSON.stringify(body),
      connectTimeout: 10000,
      readTimeout: 10000,
    };
    const resp = await req.request(SERVER_DEMO_BASE + '/api/messages/report', opts);
    const raw = resp.result as string;
    if (resp.responseCode < 200 || resp.responseCode >= 300) {
      throw new Error(parseErrorMessage(raw, '提交举报失败(' + String(resp.responseCode) + ')'));
    }
    return JSON.parse(raw) as DemoReportMessageResponse;
  } finally {
    req.destroy();
  }
}
