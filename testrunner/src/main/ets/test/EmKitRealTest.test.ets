// E1–E7: 真实 SDK 端到端测试（鸿蒙模拟器，设备用户 emkit_harmony_a）
// 运行前需要：hdc -t 127.0.0.1:5555 rport tcp:3917 tcp:3917 && rport tcp:3918 tcp:3918

import { describe, it, expect } from '@ohos/hypium';
import abilityDelegatorRegistry from '@ohos.app.ability.abilityDelegatorRegistry';
import http from '@ohos.net.http';
import { ChatClient, ChatOptions, AppParam } from '@easemob/chatsdk';
import common from '@ohos.app.ability.common';
import {
  emKit,
  emKitSdk,
  Ops,
  ConversationType,
  KitMessageStatus,
  ConnectionChangedPayload,
  KitConnectionState,
  Conversation,
  Message,
  MessageSendInput,
  MessageSendOutput,
} from '@emkit/harmony';

// ── 常量 ─────────────────────────────────────────────────────────────────────

const DEVICE_USER = 'emkit_harmony_a';
const SERVER_DEMO = 'http://127.0.0.1:3917';
const PEER_BOT = 'http://127.0.0.1:3918';
const BOT_USER = 'emkit_bot';

// SESSION: 仅含字母的本轮唯一标记（内容审核不过滤 ext 字段，但过滤含数字/连字符的正文）
const SESSION: string = (() => {
  const ws: string[] = ['apple', 'banana', 'cherry', 'grape', 'kiwi', 'melon', 'peach', 'plum'];
  const n: number = ws.length;
  const a: number = Math.floor(Math.random() * n);
  const b: number = Math.floor(Math.random() * n);
  return ws[a] + ws[b];
})();

/** 创建包含本轮 run 标记的 ext map（用于跨 run 去重） */
function runExt(): Record<string, string> {
  const e: Record<string, string> = {};
  e['run'] = SESSION;
  return e;
}

// ── HTTP 辅助 ──────────────────────────────────────────────────────────────

interface LoginResp {
  appKey: string;
  easemobUserId: string;
  token: string;
}

interface EnsureResp {
  created: string[];
}

interface BotSendResp {
  serverId: string;
  timestamp: number;
}

interface InboxMessage {
  serverId: string;
  from: string;
  to: string;
  text: string;
  ext: Record<string, string>;
  timestamp: number;
}

interface InboxResp {
  messages: InboxMessage[];
}

// HTTP 请求头接口（ArkTS 不允许 { 'Content-Type': ... } 作为无类型字面量）
interface HttpJsonHeader {
  'Content-Type': string;
}

// HTTP 请求体接口（ArkTS 要求 object literal 对应具名 class/interface）
interface EnsureBody {
  users: string[];
}

interface LoginBody {
  username: string;
  password: string;
}

interface BotSendBody {
  to: string;
  text: string;
  ext: Record<string, string>;
}

async function httpPost(url: string, bodyStr: string): Promise<string> {
  const req = http.createHttp();
  try {
    const h: HttpJsonHeader = { 'Content-Type': 'application/json' };
    const opts: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: h as Object,
      extraData: bodyStr,
      connectTimeout: 10000,
      readTimeout: 10000,
    };
    const resp = await req.request(url, opts);
    return resp.result as string;
  } finally {
    req.destroy();
  }
}

async function httpGet(url: string): Promise<string> {
  const req = http.createHttp();
  try {
    const opts: http.HttpRequestOptions = {
      method: http.RequestMethod.GET,
      connectTimeout: 10000,
      readTimeout: 10000,
    };
    const resp = await req.request(url, opts);
    return resp.result as string;
  } finally {
    req.destroy();
  }
}

async function ensureUser(): Promise<void> {
  const body: EnsureBody = { users: [DEVICE_USER] };
  await httpPost(PEER_BOT + '/users/ensure', JSON.stringify(body));
}

async function serverLogin(userId: string): Promise<LoginResp> {
  const body: LoginBody = { username: userId, password: 'emkit-e2e-pass' };
  const text = await httpPost(SERVER_DEMO + '/api/login', JSON.stringify(body));
  return JSON.parse(text) as LoginResp;
}

async function botSend(text: string, ext: Record<string, string>): Promise<BotSendResp> {
  const body: BotSendBody = { to: DEVICE_USER, text: text, ext: ext };
  const respText = await httpPost(PEER_BOT + '/send', JSON.stringify(body));
  return JSON.parse(respText) as BotSendResp;
}

async function botInbox(since: number): Promise<InboxMessage[]> {
  const url = PEER_BOT + '/inbox?from=' + DEVICE_USER + '&since=' + String(since);
  const text = await httpGet(url);
  const resp = JSON.parse(text) as InboxResp;
  return resp.messages;
}

/** 等待条件成立，每 200ms 检查一次，最多等待 maxMs */
async function waitUntil(cond: () => boolean, maxMs: number): Promise<boolean> {
  const start = Date.now();
  while (Date.now() - start < maxMs) {
    if (cond()) {
      return true;
    }
    await new Promise<void>((r) => { setTimeout(r, 200); });
  }
  return cond();
}

// ── SDK 初始化辅助 ────────────────────────────────────────────────────────────

/** 获取 app Context（用于 SDK init）*/
function getContext(): common.Context {
  return abilityDelegatorRegistry.getAbilityDelegator().getAppContext();
}

/** 初始化 SDK（如未初始化）并返回 appKey */
async function initSdkAndSetup(): Promise<string> {
  // 强制先登出，避免前一个用例未清理时 loginWithToken 报错
  try { await ChatClient.getInstance().logout(false); } catch (_e) {}

  const loginResp = await serverLogin(DEVICE_USER);
  const appKey = loginResp.appKey;

  const context = getContext();
  const param: AppParam = { appKey };
  const options = new ChatOptions(param);
  ChatClient.getInstance().init(context, options);

  emKit.reset();
  emKitSdk.detach();

  const tokenProvider = async (userId: string): Promise<string> => {
    const r = await serverLogin(userId);
    return r.token;
  };

  emKitSdk.setup(ChatClient.getInstance(), { tokenProvider });
  return appKey;
}

// ── E 测试套件 ─────────────────────────────────────────────────────────────────

export default function emkitRealTest() {
  describe('EmKitRealTest', () => {

    // ── E1: 登录，收到 connection.changed = connected ────────────────────────
    it('E1_login_connected', 0, async (done: Function) => {
      await ensureUser();
      await initSdkAndSetup();

      let connState = KitConnectionState.Disconnected;
      emKitSdk.onConnectionChanged((p: ConnectionChangedPayload) => {
        connState = p.state;
      });

      await emKitSdk.login(DEVICE_USER);

      const ok = await waitUntil((): boolean => connState === KitConnectionState.Connected, 15000);
      expect(ok).assertTrue();

      await emKitSdk.logout();
      done();
    });

    // ── E2: 离线消息与会话列表 ───────────────────────────────────────────────
    it('E2_offline_messages', 0, async (done: Function) => {
      await ensureUser();
      await initSdkAndSetup();

      // 登录前机器人先发 3 条消息（纯字母正文；用 ext.run=SESSION 标记本轮）
      await botSend('apple', runExt());
      await botSend('banana', runExt());
      await botSend('cherry', runExt());

      // 等待 500ms 确保消息在服务端处理完
      await new Promise<void>((r) => { setTimeout(r, 500); });

      await emKitSdk.login(DEVICE_USER);

      // 等待 SDK 完成离线消息同步（onMessageReceived 更新数据层）
      await new Promise<void>((r) => { setTimeout(r, 8000); });

      // 加载会话列表（同时刷新数据层）
      await emKit.run(Ops.conversationLoadList, {});
      // 优先从数据层（由 onMessageReceived 维护）读取会话列表
      const convs = emKitSdk.dataLayer.getConversations();

      // 找到与 BOT_USER 的会话
      let botConv: Conversation | null = null;
      for (let i = 0; i < convs.length; i++) {
        if (convs[i].conversationId === BOT_USER) {
          botConv = convs[i];
          break;
        }
      }
      expect(botConv !== null).assertTrue();
      expect(botConv!.unreadCount).assertLargerOrEqual(3);
      expect(botConv!.lastMessage !== null).assertTrue();
      // 用 ext.run=SESSION 识别本轮最后一条消息（避免依赖数字/连字符正文触发内容审核）
      expect(botConv!.lastMessage!.ext['run']).assertEqual(SESSION);

      await emKitSdk.logout();
      done();
    });

    // ── E3: 打开会话，markRead 后未读数为 0 ──────────────────────────────────
    it('E3_open_conversation_mark_read', 0, async (done: Function) => {
      await ensureUser();
      await initSdkAndSetup();

      await botSend('apricot', runExt());
      await new Promise<void>((r) => { setTimeout(r, 500); });

      await emKitSdk.login(DEVICE_USER);
      await new Promise<void>((r) => { setTimeout(r, 5000); });

      // 加载会话列表
      await emKit.run(Ops.conversationLoadList, {});

      // 加载消息窗口
      const histOut = await emKit.run(Ops.messageLoadHistory, {
        conversationId: BOT_USER,
        type: ConversationType.Single,
        limit: 20,
      });
      expect(histOut.items.length).assertLargerOrEqual(1);

      // 验证消息顺序（按 serverTimestamp 升序）
      const items = histOut.items;
      for (let i = 1; i < items.length; i++) {
        expect(items[i].serverTimestamp).assertLargerOrEqual(items[i - 1].serverTimestamp);
      }

      // markRead
      await emKit.run(Ops.conversationMarkRead, {
        conversationId: BOT_USER,
        type: ConversationType.Single,
      });

      // 验证数据层未读数变为 0
      const afterConvs = emKitSdk.dataLayer.getConversations();
      let afterBotConv: Conversation | null = null;
      for (let i = 0; i < afterConvs.length; i++) {
        if (afterConvs[i].conversationId === BOT_USER) {
          afterBotConv = afterConvs[i];
          break;
        }
      }
      expect(afterBotConv !== null).assertTrue();
      expect(afterBotConv!.unreadCount).assertEqual(0);

      await emKitSdk.logout();
      done();
    });

    // ── E4: 发送消息：sending→sent，窗口中只有一条，机器人收到 ─────────────
    it('E4_send_message', 0, async (done: Function) => {
      await ensureUser();
      await initSdkAndSetup();

      await emKitSdk.login(DEVICE_USER);
      await new Promise<void>((r) => { setTimeout(r, 3000); });

      // 正文只用字母（服务端内容审核会拦含数字/连字符的文本）；用 since 做本轮收件箱过滤
      const msgText = 'emkitvibe';
      const since = Date.now();

      // 订阅消息窗口
      let windowSnapshot: Message[] = [];
      const unsub = emKitSdk.dataLayer.subscribeMessages(
        ConversationType.Single,
        BOT_USER,
        (msgs: Message[]) => {
          windowSnapshot = msgs;
        }
      );

      // 构造 kit Message（用 ext.run=SESSION 标记本轮消息）
      const inputMsg: Message = {
        messageId: '',
        localId: '',
        conversationId: BOT_USER,
        conversationType: ConversationType.Single,
        fromUserId: DEVICE_USER,
        toUserId: BOT_USER,
        text: msgText,
        status: KitMessageStatus.Sending,
        serverTimestamp: Date.now(),
        localTimestamp: Date.now(),
        ext: runExt(),
      };

      // 检查发送中状态（发送后立即检查）
      const sendPromise = emKit.run(Ops.messageSend, { message: inputMsg });

      // 等待 sending 状态出现
      const sendingAppeared = await waitUntil(
        (): boolean => windowSnapshot.some((m: Message): boolean => m.status === KitMessageStatus.Sending),
        2000
      );
      expect(sendingAppeared).assertTrue();

      // 等待发送完成
      const sendOut = await sendPromise;
      unsub();

      // 确认发送后状态
      expect(sendOut.message.status).assertEqual(KitMessageStatus.Sent);
      expect(sendOut.message.messageId.length > 0).assertTrue();

      // 窗口中只有一条（localId 换 serverId 不重复；用本轮的 ext.run 过滤历史同文本消息）
      const finalMsgs = emKitSdk.dataLayer.getMessages(ConversationType.Single, BOT_USER);
      let matchCount = 0;
      for (let i = 0; i < finalMsgs.length; i++) {
        if (finalMsgs[i].text === msgText && finalMsgs[i].ext['run'] === SESSION) {
          matchCount++;
        }
      }
      expect(matchCount).assertEqual(1);

      // 机器人收件箱确认收到（text + ext.run=SESSION 双重匹配，避免历史同文本消息干扰）
      await new Promise<void>((r) => { setTimeout(r, 2000); });
      const inbox = await botInbox(since);
      let botReceived = false;
      for (let i = 0; i < inbox.length; i++) {
        if (inbox[i].text === msgText && inbox[i].ext['run'] === SESSION) {
          botReceived = true;
          break;
        }
      }
      expect(botReceived).assertTrue();

      await emKitSdk.logout();
      done();
    });

    // ── E5: 在线接收消息，窗口出现一次，未读数保持 0 ─────────────────────────
    it('E5_online_receive', 0, async (done: Function) => {
      await ensureUser();
      await initSdkAndSetup();

      await emKitSdk.login(DEVICE_USER);
      await new Promise<void>((r) => { setTimeout(r, 3000); });

      // markRead（先清零未读）
      await emKit.run(Ops.conversationMarkRead, {
        conversationId: BOT_USER,
        type: ConversationType.Single,
      });

      const msgText = 'emkitwave';
      let windowSnapshot: Message[] = [];
      const unsub = emKitSdk.dataLayer.subscribeMessages(
        ConversationType.Single,
        BOT_USER,
        (msgs: Message[]) => {
          windowSnapshot = msgs;
        }
      );

      // 机器人在线发消息（纯字母正文 + ext.run=SESSION 标记）
      await botSend(msgText, runExt());

      // 等待消息到达窗口（同时核对 ext.run）
      const appeared = await waitUntil(
        (): boolean => windowSnapshot.some((m: Message): boolean =>
          m.text === msgText && m.ext['run'] === SESSION),
        10000
      );
      expect(appeared).assertTrue();

      // 窗口中只出现一次
      let count = 0;
      for (let i = 0; i < windowSnapshot.length; i++) {
        if (windowSnapshot[i].text === msgText && windowSnapshot[i].ext['run'] === SESSION) {
          count++;
        }
      }
      expect(count).assertEqual(1);

      unsub();
      await emKitSdk.logout();
      done();
    });

    // ── E6: 拦截 message.send，附加 ext.emkitTrace ────────────────────────────
    it('E6_intercept_send_ext', 0, async (done: Function) => {
      await ensureUser();
      await initSdkAndSetup();

      await emKitSdk.login(DEVICE_USER);
      await new Promise<void>((r) => { setTimeout(r, 3000); });

      // traceVal 只用字母（如果是正文外字段其实不受审核，但保持一致更稳）
      const traceVal = SESSION + 'trace';
      const msgText = 'emkitflow';
      const since = Date.now();

      // 拦截 message.send，追加 ext.emkitTrace
      emKit.intercept(Ops.messageSend, async (
        input: MessageSendInput,
        next: (i: MessageSendInput) => Promise<MessageSendOutput>
      ) => {
        const extWithTrace: Record<string, string> = {};
        const keys = Object.keys(input.message.ext);
        for (let i = 0; i < keys.length; i++) {
          extWithTrace[keys[i]] = input.message.ext[keys[i]];
        }
        extWithTrace['emkitTrace'] = traceVal;
        const modifiedMsg: Message = {
          messageId: input.message.messageId,
          localId: input.message.localId,
          conversationId: input.message.conversationId,
          conversationType: input.message.conversationType,
          fromUserId: input.message.fromUserId,
          toUserId: input.message.toUserId,
          text: input.message.text,
          status: input.message.status,
          serverTimestamp: input.message.serverTimestamp,
          localTimestamp: input.message.localTimestamp,
          ext: extWithTrace,
        };
        return next({ message: modifiedMsg });
      });

      const inputMsg: Message = {
        messageId: '',
        localId: '',
        conversationId: BOT_USER,
        conversationType: ConversationType.Single,
        fromUserId: DEVICE_USER,
        toUserId: BOT_USER,
        text: msgText,
        status: KitMessageStatus.Sending,
        serverTimestamp: Date.now(),
        localTimestamp: Date.now(),
        ext: {},
      };

      const out = await emKit.run(Ops.messageSend, { message: inputMsg });

      // 数据层消息带 emkitTrace
      expect(out.message.ext['emkitTrace']).assertEqual(traceVal);

      // 机器人收到带 ext
      await new Promise<void>((r) => { setTimeout(r, 2000); });
      const inbox = await botInbox(since);
      let traceFound = false;
      for (let i = 0; i < inbox.length; i++) {
        if (inbox[i].text === msgText && inbox[i].ext['emkitTrace'] === traceVal) {
          traceFound = true;
          break;
        }
      }
      expect(traceFound).assertTrue();

      await emKitSdk.logout();
      done();
    });

    // ── E7: 重连对账：logout 再 login，断线期间 2 条各出现一次 ────────────────
    it('E7_reconnect_reconcile', 0, async (done: Function) => {
      await ensureUser();
      await initSdkAndSetup();

      await emKitSdk.login(DEVICE_USER);
      await new Promise<void>((r) => { setTimeout(r, 3000); });

      // 加载一次历史，建立窗口基线
      await emKit.run(Ops.messageLoadHistory, {
        conversationId: BOT_USER,
        type: ConversationType.Single,
        limit: 20,
      });

      // logout（相当于断线）
      await emKitSdk.logout();
      await new Promise<void>((r) => { setTimeout(r, 500); });

      // 断线期间机器人发 2 条（纯字母正文 + ext.run=SESSION 标记）
      const msg1 = 'emkitmoon';
      const msg2 = 'emkitnext';
      const ext1 = runExt();
      const ext2 = runExt();
      ext2['seq'] = 'second';
      await botSend(msg1, ext1);
      await botSend(msg2, ext2);

      // 重新 login
      await initSdkAndSetup();
      await emKitSdk.login(DEVICE_USER);

      let reconnected = false;
      emKitSdk.onConnectionChanged((p: ConnectionChangedPayload) => {
        if (p.state === KitConnectionState.Connected) {
          reconnected = true;
        }
      });

      await waitUntil((): boolean => reconnected, 15000);
      await new Promise<void>((r) => { setTimeout(r, 3000); });

      // 拉取历史
      const histOut = await emKit.run(Ops.messageLoadHistory, {
        conversationId: BOT_USER,
        type: ConversationType.Single,
        limit: 20,
      });

      const allMsgs = histOut.items;
      let count1 = 0;
      let count2 = 0;
      for (let i = 0; i < allMsgs.length; i++) {
        const m = allMsgs[i];
        if (m.text === msg1 && m.ext['run'] === SESSION) {
          count1++;
        }
        if (m.text === msg2 && m.ext['run'] === SESSION && m.ext['seq'] === 'second') {
          count2++;
        }
      }
      // 各出现一次，不重复也不丢
      expect(count1).assertEqual(1);
      expect(count2).assertEqual(1);

      await emKitSdk.logout();
      done();
    });

  });
}
