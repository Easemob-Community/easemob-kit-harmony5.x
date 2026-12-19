// E1–E12: 真实 SDK 端到端测试（鸿蒙模拟器，设备用户 emkit_harmony_a）
// 运行前需要：hdc -t 127.0.0.1:5555 rport tcp:3917 tcp:3917 && hdc -t 127.0.0.1:5555 rport tcp:3918 tcp:3918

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
  MessageType,
  MessageStatus,
  MessageDirection,
  ConnectionChangedPayload,
  KitConnectionState,
  Conversation,
  Message,
  Location,
  UserCard,
  ConversationLoadListInput,
  ConversationMarkReadInput,
  ConversationSetPinnedInput,
  ConversationSetMutedInput,
  MessageSendInput,
  MessageSendOutput,
  MessageLoadHistoryInput,
  MessageRecallInput,
  MessageDeleteInput,
  GroupCreateInput,
  GroupFetchInfoInput,
  GroupUpdateInfoInput,
  GroupLoadMembersInput,
  GroupDestroyInput,
  GroupLoadJoinedInput,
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

/** 构造文本发送消息 */
function makeTextMsg(to: string, convType: ConversationType, text: string, ext: Record<string, string>): Message {
  const now = Date.now();
  return {
    messageId: '',
    localId: '',
    conversationId: to,
    conversationType: convType,
    from: DEVICE_USER,
    to: to,
    type: MessageType.Text,
    text: text,
    timestamp: now,
    localTimestamp: now,
    status: MessageStatus.Sending,
    direction: MessageDirection.Send,
    ext: ext,
  };
}

// ── HTTP 辅助 ──────────────────────────────────────────────────────────────

interface LoginResp {
  appKey: string;
  easemobUserId: string;
  token: string;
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

interface HttpJsonHeader {
  'Content-Type': string;
}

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

function getContext(): common.Context {
  return abilityDelegatorRegistry.getAbilityDelegator().getAppContext();
}

async function initSdkAndSetup(): Promise<string> {
  try { await ChatClient.getInstance().logout(false); } catch (_e) {}

  const loginResp = await serverLogin(DEVICE_USER);
  const appKey = loginResp.appKey;

  const context = getContext();
  const param: AppParam = { appKey: appKey };
  const options = new ChatOptions(param);
  ChatClient.getInstance().init(context, options);

  emKit.reset();
  emKitSdk.detach();

  const tokenProvider = async (userId: string): Promise<string> => {
    const r = await serverLogin(userId);
    return r.token;
  };

  emKitSdk.setup(ChatClient.getInstance(), { tokenProvider: tokenProvider });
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

      await botSend('apple', runExt());
      await botSend('banana', runExt());
      await botSend('cherry', runExt());

      await new Promise<void>((r) => { setTimeout(r, 500); });

      await emKitSdk.login(DEVICE_USER);
      await new Promise<void>((r) => { setTimeout(r, 8000); });

      const loadIn: ConversationLoadListInput = {};
      await emKit.run(Ops.conversationLoadList, loadIn);
      const convs = emKitSdk.dataLayer.getConversations();

      let botConv: Conversation | null = null;
      for (let i = 0; i < convs.length; i++) {
        if (convs[i].conversationId === BOT_USER) {
          botConv = convs[i];
          break;
        }
      }
      expect(botConv !== null).assertTrue();
      expect(botConv!.unreadCount).assertLargerOrEqual(3);
      expect(botConv!.lastMessage !== undefined).assertTrue();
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

      const loadIn: ConversationLoadListInput = {};
      await emKit.run(Ops.conversationLoadList, loadIn);

      const histIn: MessageLoadHistoryInput = {
        conversationId: BOT_USER,
        type: ConversationType.Single,
        limit: 20,
      };
      const histOut = await emKit.run(Ops.messageLoadHistory, histIn);
      expect(histOut.items.length).assertLargerOrEqual(1);

      const items = histOut.items;
      for (let i = 1; i < items.length; i++) {
        expect(items[i].timestamp).assertLargerOrEqual(items[i - 1].timestamp);
      }

      const readIn: ConversationMarkReadInput = {
        conversationId: BOT_USER,
        type: ConversationType.Single,
      };
      await emKit.run(Ops.conversationMarkRead, readIn);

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

      const msgText = 'emkitvibe';
      const since = Date.now();

      let windowSnapshot: Message[] = [];
      const unsub = emKitSdk.dataLayer.subscribeMessages(
        ConversationType.Single,
        BOT_USER,
        (msgs: Message[]) => {
          windowSnapshot = msgs;
        }
      );

      const inputMsg = makeTextMsg(BOT_USER, ConversationType.Single, msgText, runExt());
      const sendIn: MessageSendInput = { message: inputMsg };
      const sendPromise = emKit.run(Ops.messageSend, sendIn);

      const sendingAppeared = await waitUntil(
        (): boolean => windowSnapshot.some((m: Message): boolean => m.status === MessageStatus.Sending),
        2000
      );
      expect(sendingAppeared).assertTrue();

      const sendOut = await sendPromise;
      unsub();

      expect(sendOut.message.status).assertEqual(MessageStatus.Sent);
      expect(sendOut.message.messageId.length > 0).assertTrue();

      const finalMsgs = emKitSdk.dataLayer.getMessages(ConversationType.Single, BOT_USER);
      let matchCount = 0;
      for (let i = 0; i < finalMsgs.length; i++) {
        if (finalMsgs[i].text === msgText && finalMsgs[i].ext['run'] === SESSION) {
          matchCount++;
        }
      }
      expect(matchCount).assertEqual(1);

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

    // ── E5: 在线接收消息，窗口出现一次 ────────────────────────────────────────
    it('E5_online_receive', 0, async (done: Function) => {
      await ensureUser();
      await initSdkAndSetup();

      await emKitSdk.login(DEVICE_USER);
      await new Promise<void>((r) => { setTimeout(r, 3000); });

      const readIn: ConversationMarkReadInput = {
        conversationId: BOT_USER,
        type: ConversationType.Single,
      };
      await emKit.run(Ops.conversationMarkRead, readIn);

      const msgText = 'emkitwave';
      let windowSnapshot: Message[] = [];
      const unsub = emKitSdk.dataLayer.subscribeMessages(
        ConversationType.Single,
        BOT_USER,
        (msgs: Message[]) => {
          windowSnapshot = msgs;
        }
      );

      await botSend(msgText, runExt());

      const appeared = await waitUntil(
        (): boolean => windowSnapshot.some((m: Message): boolean =>
          m.text === msgText && m.ext['run'] === SESSION),
        10000
      );
      expect(appeared).assertTrue();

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

      const traceVal = SESSION + 'trace';
      const msgText = 'emkitflow';
      const since = Date.now();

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
          from: input.message.from,
          to: input.message.to,
          type: input.message.type,
          text: input.message.text,
          timestamp: input.message.timestamp,
          localTimestamp: input.message.localTimestamp,
          status: input.message.status,
          direction: input.message.direction,
          ext: extWithTrace,
        };
        const nextIn: MessageSendInput = { message: modifiedMsg };
        return next(nextIn);
      });

      const emptyExt: Record<string, string> = {};
      const inputMsg = makeTextMsg(BOT_USER, ConversationType.Single, msgText, emptyExt);
      const sendIn: MessageSendInput = { message: inputMsg };
      const out = await emKit.run(Ops.messageSend, sendIn);

      expect(out.message.ext['emkitTrace']).assertEqual(traceVal);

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

      const histIn1: MessageLoadHistoryInput = {
        conversationId: BOT_USER,
        type: ConversationType.Single,
        limit: 20,
      };
      await emKit.run(Ops.messageLoadHistory, histIn1);

      await emKitSdk.logout();
      await new Promise<void>((r) => { setTimeout(r, 500); });

      const msg1 = 'emkitmoon';
      const msg2 = 'emkitnext';
      const ext1 = runExt();
      const ext2 = runExt();
      ext2['seq'] = 'second';
      await botSend(msg1, ext1);
      await botSend(msg2, ext2);

      await initSdkAndSetup();
      let reconnected = false;
      emKitSdk.onConnectionChanged((p: ConnectionChangedPayload) => {
        if (p.state === KitConnectionState.Connected) {
          reconnected = true;
        }
      });
      await emKitSdk.login(DEVICE_USER);

      await waitUntil((): boolean => reconnected, 15000);
      await new Promise<void>((r) => { setTimeout(r, 3000); });

      const histIn2: MessageLoadHistoryInput = {
        conversationId: BOT_USER,
        type: ConversationType.Single,
        limit: 20,
      };
      const histOut = await emKit.run(Ops.messageLoadHistory, histIn2);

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
      expect(count1).assertEqual(1);
      expect(count2).assertEqual(1);

      await emKitSdk.logout();
      done();
    });

    // ── E8: 发送位置消息（验证 GCJ-02 坐标与类型映射） ────────────────────────
    it('E8_send_location_message', 0, async (done: Function) => {
      await ensureUser();
      await initSdkAndSetup();
      await emKitSdk.login(DEVICE_USER);
      await new Promise<void>((r) => { setTimeout(r, 2000); });

      const loc: Location = {
        latitude: 39.908722,
        longitude: 116.397499,
        name: 'emkitloc',
        address: 'beijing',
      };
      const now = Date.now();
      const locMsg: Message = {
        messageId: '',
        localId: '',
        conversationId: BOT_USER,
        conversationType: ConversationType.Single,
        from: DEVICE_USER,
        to: BOT_USER,
        type: MessageType.Location,
        location: loc,
        timestamp: now,
        localTimestamp: now,
        status: MessageStatus.Sending,
        direction: MessageDirection.Send,
        ext: runExt(),
      };
      const sendIn: MessageSendInput = { message: locMsg };
      const out = await emKit.run(Ops.messageSend, sendIn);

      expect(out.message.status).assertEqual(MessageStatus.Sent);
      expect(out.message.type).assertEqual(MessageType.Location);
      expect(out.message.ext['coordType']).assertEqual('gcj02');
      expect(out.message.location !== undefined).assertTrue();
      expect(out.message.location!.address ?? '').assertEqual('beijing');

      await emKitSdk.logout();
      done();
    });

    // ── E9: 发送名片消息（自定义消息 userCard） ───────────────────────────────
    it('E9_send_user_card_message', 0, async (done: Function) => {
      await ensureUser();
      await initSdkAndSetup();
      await emKitSdk.login(DEVICE_USER);
      await new Promise<void>((r) => { setTimeout(r, 2000); });

      const card: UserCard = {
        userId: 'emkit_bot',
        nickname: 'EmKitBot',
      };
      const now = Date.now();
      const cardMsg: Message = {
        messageId: '',
        localId: '',
        conversationId: BOT_USER,
        conversationType: ConversationType.Single,
        from: DEVICE_USER,
        to: BOT_USER,
        type: MessageType.UserCard,
        card: card,
        timestamp: now,
        localTimestamp: now,
        status: MessageStatus.Sending,
        direction: MessageDirection.Send,
        ext: runExt(),
      };
      const sendIn: MessageSendInput = { message: cardMsg };
      const out = await emKit.run(Ops.messageSend, sendIn);

      expect(out.message.status).assertEqual(MessageStatus.Sent);
      expect(out.message.type).assertEqual(MessageType.UserCard);
      expect(out.message.card !== undefined).assertTrue();
      expect(out.message.card!.userId).assertEqual('emkit_bot');

      await emKitSdk.logout();
      done();
    });

    // ── E10: 会话置顶 / 取消置顶 与 免打扰设置 ────────────────────────────────
    it('E10_conversation_pin_and_mute', 0, async (done: Function) => {
      await ensureUser();
      await initSdkAndSetup();
      await emKitSdk.login(DEVICE_USER);
      await new Promise<void>((r) => { setTimeout(r, 2000); });

      const loadIn: ConversationLoadListInput = {};
      await emKit.run(Ops.conversationLoadList, loadIn);

      // 置顶
      const pinOn: ConversationSetPinnedInput = {
        conversationId: BOT_USER,
        type: ConversationType.Single,
        pinned: true,
      };
      await emKit.run(Ops.conversationSetPinned, pinOn);
      const pinnedConv = emKitSdk.dataLayer.getConversation(ConversationType.Single, BOT_USER);
      expect(pinnedConv !== undefined).assertTrue();
      expect(pinnedConv!.isPinned).assertTrue();

      // 取消置顶
      const pinOff: ConversationSetPinnedInput = {
        conversationId: BOT_USER,
        type: ConversationType.Single,
        pinned: false,
      };
      await emKit.run(Ops.conversationSetPinned, pinOff);
      const unpinnedConv = emKitSdk.dataLayer.getConversation(ConversationType.Single, BOT_USER);
      expect(unpinnedConv!.isPinned).assertFalse();

      // 免打扰开/关
      const muteOn: ConversationSetMutedInput = {
        conversationId: BOT_USER,
        type: ConversationType.Single,
        muted: true,
      };
      await emKit.run(Ops.conversationSetMuted, muteOn);
      expect(emKitSdk.dataLayer.getConversation(ConversationType.Single, BOT_USER)!.isMuted).assertTrue();

      const muteOff: ConversationSetMutedInput = {
        conversationId: BOT_USER,
        type: ConversationType.Single,
        muted: false,
      };
      await emKit.run(Ops.conversationSetMuted, muteOff);
      expect(emKitSdk.dataLayer.getConversation(ConversationType.Single, BOT_USER)!.isMuted).assertFalse();

      await emKitSdk.logout();
      done();
    });

    // ── E11: 消息撤回与消息删除 ───────────────────────────────────────────────
    it('E11_message_recall_and_delete', 0, async (done: Function) => {
      await ensureUser();
      await initSdkAndSetup();
      await emKitSdk.login(DEVICE_USER);
      await new Promise<void>((r) => { setTimeout(r, 2000); });

      // 发一条消息并撤回
      const m1 = makeTextMsg(BOT_USER, ConversationType.Single, 'emkitrecall', runExt());
      const sendIn1: MessageSendInput = { message: m1 };
      const out1 = await emKit.run(Ops.messageSend, sendIn1);
      const recallIn: MessageRecallInput = { messageId: out1.message.messageId };
      await emKit.run(Ops.messageRecall, recallIn);
      expect(emKitSdk.dataLayer.findMessageById(out1.message.messageId) === undefined).assertTrue();

      // 再发一条消息并本地删除
      const m2 = makeTextMsg(BOT_USER, ConversationType.Single, 'emkitdelete', runExt());
      const sendIn2: MessageSendInput = { message: m2 };
      const out2 = await emKit.run(Ops.messageSend, sendIn2);
      const delIn: MessageDeleteInput = { messageId: out2.message.messageId };
      await emKit.run(Ops.messageDelete, delIn);
      expect(emKitSdk.dataLayer.findMessageById(out2.message.messageId) === undefined).assertTrue();

      await emKitSdk.logout();
      done();
    });

    // ── E12: 群组完整生命周期（建群→查详情→改名→查成员→发群消息→解散） ───────
    it('E12_group_full_lifecycle', 0, async (done: Function) => {
      await ensureUser();
      await initSdkAndSetup();
      await emKitSdk.login(DEVICE_USER);
      await new Promise<void>((r) => { setTimeout(r, 2000); });

      // 建群
      const createIn: GroupCreateInput = {
        name: 'emkitgroup',
        description: 'harmonytest',
        memberIds: [BOT_USER],
        allowMemberInvite: true,
      };
      const created = await emKit.run(Ops.groupCreate, createIn);
      expect(created.groupId.length > 0).assertTrue();
      const gid = created.groupId;

      try {
        // 查群详情
        const fetchIn: GroupFetchInfoInput = { groupId: gid };
        const info = await emKit.run(Ops.groupFetchInfo, fetchIn);
        expect(info.group.groupId).assertEqual(gid);
        expect(info.group.name ?? '').assertEqual('emkitgroup');

        // 更新群名
        const updateIn: GroupUpdateInfoInput = { groupId: gid, name: 'emkitgroupnew' };
        await emKit.run(Ops.groupUpdateInfo, updateIn);
        expect(emKitSdk.dataLayer.getGroup(gid)?.name ?? '').assertEqual('emkitgroupnew');

        // 拉取已加入群列表
        const joinedIn: GroupLoadJoinedInput = {};
        const joined = await emKit.run(Ops.groupLoadJoined, joinedIn);
        expect(joined.items.some((g): boolean => g.groupId === gid)).assertTrue();

        // 拉取群成员
        const memIn: GroupLoadMembersInput = { groupId: gid };
        const memOut = await emKit.run(Ops.groupLoadMembers, memIn);
        expect(memOut.items.length).assertLargerOrEqual(1);

        // 发送群聊文本消息
        const groupMsg = makeTextMsg(gid, ConversationType.Group, 'emkitgrouphello', runExt());
        const sendIn: MessageSendInput = { message: groupMsg };
        const sent = await emKit.run(Ops.messageSend, sendIn);
        expect(sent.message.status).assertEqual(MessageStatus.Sent);
        expect(sent.message.conversationType).assertEqual(ConversationType.Group);
      } finally {
        // 清理：解散群组
        const destroyIn: GroupDestroyInput = { groupId: gid };
        await emKit.run(Ops.groupDestroy, destroyIn);
        expect(emKitSdk.dataLayer.getGroup(gid) === undefined).assertTrue();
      }

      await emKitSdk.logout();
      done();
    });

  });
}
