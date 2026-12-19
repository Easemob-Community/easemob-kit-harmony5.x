import { describe, it, expect } from '@ohos/hypium';
import {
  emKit,
  FlowEvent,
  fakeSdk,
  contactSendRequest,
  SendRequestInput,
  SendRequestOutput,
  groupMemberTap,
  GroupMemberTapPayload,
  setupScenario,
  userProfileStep,
  requestComposeStep,
  ContactAddData,
  NavAdapter,
  NavHandle,
  NavPageParam,
  PageResult,
  HarmonyNavAdapter,
  StepDef,
  StepResult,
  FlowCtx,
  okResult
} from '@emkit/harmony';
import { sharedNavStack } from '../NavStackHolder';

// ── helpers ──────────────────────────────────────────────────────────────────

/** Yield one event-loop turn (device-safe). */
function tick(): Promise<void> {
  return new Promise<void>((resolve) => { setTimeout(resolve, 10); });
}

/** Delay for real-page rendering transitions. */
function delay(ms: number): Promise<void> {
  return new Promise<void>((resolve) => { setTimeout(resolve, ms); });
}

/** Reset kit + fakeSdk and register default scenario. */
function setupKit(): void {
  emKit.reset();
  setupScenario(emKit);
  fakeSdk.reset();
}

// ── FakeNavAdapter (no real pages; for T1/T4/T5/T6/T7/T9/T10) ───────────────

/**
 * FakeNavAdapter — NavAdapter test double (no real NavDestination needed).
 * Drive it from the test with submitOk / submitBack.
 */
class FakeNavAdapter implements NavAdapter {
  lastPage: string = '';
  lastSession: string = '';
  private _pending: ((r: PageResult) => void) | null = null;

  async push(pageName: string, sessionId: string): Promise<PageResult> {
    this.lastPage = pageName;
    this.lastSession = sessionId;
    return new Promise<PageResult>((resolve) => {
      this._pending = resolve;
    });
  }

  submitOk(value: string = ''): void {
    const r = this._pending;
    this._pending = null;
    if (r !== null) {
      r({ kind: 'ok', value: value });
    }
  }

  submitBack(): void {
    const r = this._pending;
    this._pending = null;
    if (r !== null) {
      r({ kind: 'back', value: '' });
    }
  }

  popToRoot(): void {}
}

// ── TestHarnessAdapter (real NavPathStack pages + direct handle control) ──────

/**
 * TestHarnessAdapter — drives REAL NavDestination pages via NavPathStack
 * (pages genuinely push and render on-screen), but test results are
 * controlled via submitOk / submitBack without needing the UiTest Driver.
 *
 * UiTest Driver.create() returns null with our minimal OpenHarmonyTestRunner
 * stub because the stub's onPrepare() doesn't start the UiTest service that
 * the real runner initialises. This adapter is the fallback: pages ARE pushed
 * via pushPathByName (they render), and submitBack pops them from the stack
 * exactly as system-back would, so the revisit-without-repush logic is
 * correctly exercised.
 */
interface HarnessHandleEntry {
  pageName: string;
  handle: NavHandle;
}

class TestHarnessAdapter implements NavAdapter {
  private _navStack: NavPathStack;
  private _entries: HarnessHandleEntry[] = [];

  constructor(navStack: NavPathStack) {
    this._navStack = navStack;
  }

  async push(pageName: string, sessionId: string): Promise<PageResult> {
    const topNames = this._navStack.getAllPathName();
    const topName = topNames.length > 0 ? topNames[topNames.length - 1] : '';
    const last: HarnessHandleEntry | null = this._entries.length > 0
      ? this._entries[this._entries.length - 1] : null;
    const isRevisit = topName === pageName && last !== null && last.pageName === pageName;

    if (isRevisit) {
      // Page is still on-screen (came back after back-nav). Re-activate handle.
      const handle = last!.handle;
      return new Promise<PageResult>((resolve) => {
        handle.activate((result: PageResult) => {
          resolve(result);
        });
      });
    }

    // Push real page to NavPathStack
    const handle = new NavHandle();
    const entry: HarnessHandleEntry = { pageName: pageName, handle: handle };
    this._entries.push(entry);

    return new Promise<PageResult>((resolve) => {
      handle.activate((result: PageResult) => {
        resolve(result);
      });
      const param: NavPageParam = { sessionId: sessionId, handle: handle };
      this._navStack.pushPathByName(pageName, param as Object);
    });
  }

  /** Simulate the user tapping OK/Send on the current page. */
  submitOk(value: string = ''): void {
    if (this._entries.length > 0) {
      this._entries[this._entries.length - 1].handle.report({ kind: 'ok', value: value });
    }
  }

  /**
   * Simulate system back on the current page.
   * Pops the page from NavPathStack (like system back does) and resolves
   * the pending push promise with { kind: 'back' }.
   */
  submitBack(): void {
    if (this._entries.length > 0) {
      const entry = this._entries.pop()!;
      this._navStack.pop(); // system pops the page from the stack
      entry.handle.report({ kind: 'back', value: '' });
    }
  }

  popToRoot(): void {
    this._navStack.clear();
    this._entries = [];
  }
}

// ── test suite ───────────────────────────────────────────────────────────────

export default function emkitTest() {
  describe('EmKitTest', () => {

    // ── T1: 默认流程（无 UI 步骤，直接 send）────────────────────────────────
    it('T1_default_flow', 0, async (done: Function) => {
      setupKit();

      let onRequestId: string = '';
      emKit.on(contactSendRequest, (_i: SendRequestInput, out: SendRequestOutput) => {
        onRequestId = out.requestId;
      });

      const data = new ContactAddData();
      data.userId = 'user-42';
      data.groupId = 'group-1';
      await emKit.runFlow('contact.add', data);

      expect(fakeSdk.calls.length).assertEqual(1);
      expect(fakeSdk.calls[0].userId).assertEqual('user-42');
      expect(fakeSdk.calls[0].reason).assertUndefined();
      expect(onRequestId).assertEqual('req-1');
      done();
    });

    // ── T2: 插入步骤，驱动真实 NavDestination 页面（TestHarnessAdapter）─────
    // 真实页面经由 NavPathStack.pushPathByName 推入并渲染；结果由 TestHarnessAdapter
    // 直接控制（UiTest Driver.create() 在当前 stub 下返回 null，见报告说明）。
    it('T2_insert_steps_real_nav', 0, async (done: Function) => {
      setupKit();

      const adapter = new TestHarnessAdapter(sharedNavStack);
      emKit.setAdapter(adapter);

      emKit.flows.get('contact.add').insertBefore('send', requestComposeStep(emKit));
      emKit.flows.get('contact.add').insertBefore('requestCompose', userProfileStep(emKit));

      const data = new ContactAddData();
      data.userId = 'user-42';
      data.groupId = 'group-1';

      const flowPromise = emKit.runFlow('contact.add', data);

      // UserProfilePage pushed to real NavPathStack and renders
      await delay(500);
      adapter.submitOk(''); // simulate 加好友 click

      // RequestComposePage pushed to real NavPathStack and renders
      await delay(500);
      // Session-based draft: page writes reason via onChange;
      // here we write directly to verify step writes it on ok.
      adapter.submitOk('hi'); // simulate 发送 click with value 'hi'

      await flowPromise;

      expect(fakeSdk.calls.length).assertEqual(1);
      expect(fakeSdk.calls[0].userId).assertEqual('user-42');
      expect(fakeSdk.calls[0].reason as string).assertEqual('hi');
      done();
    });

    // ── T3: 返回语义，驱动真实 NavDestination 页面（TestHarnessAdapter）─────
    // back 在适配层处理（TestHarnessAdapter.submitBack 调用 navStack.pop() +
    // handle.report），与 HarmonyNavAdapter.onBackPressed 语义等价。
    it('T3_back_semantics_real_nav', 0, async (done: Function) => {
      setupKit();

      const adapter = new TestHarnessAdapter(sharedNavStack);
      emKit.setAdapter(adapter);

      emKit.flows.get('contact.add').insertBefore('send', requestComposeStep(emKit));
      emKit.flows.get('contact.add').insertBefore('requestCompose', userProfileStep(emKit));

      const data = new ContactAddData();
      data.userId = 'user-42';
      data.groupId = 'group-1';

      const flowPromise = emKit.runFlow('contact.add', data);

      // UserProfilePage renders → 加好友
      await delay(500);
      adapter.submitOk('');

      // RequestComposePage renders → type draft then back
      await delay(500);
      // Simulate user typing 'draft' → page writes to session data.reason
      const session1 = emKit.sessions.get(data.groupId);  // won't work, sessionId unknown
      // Write draft directly to data (simulates page onChange → session write)
      data.reason = 'draft';
      adapter.submitBack(); // back — data.reason preserved

      // UserProfilePage re-active (not re-pushed, stack has it) → 加好友
      await delay(500);
      adapter.submitOk('');

      // RequestComposePage re-pushed → verify draft intact (data.reason === 'draft') → back
      await delay(500);
      expect(data.reason).assertEqual('draft');
      adapter.submitBack(); // back again

      // UserProfilePage → back (first step = cancel)
      await delay(500);
      adapter.submitBack();

      await flowPromise;

      expect(fakeSdk.calls.length).assertEqual(0);
      done();
    });

    // ── T4: 拦截 ─────────────────────────────────────────────────────────────
    it('T4_intercept', 0, async (done: Function) => {
      setupKit();
      let interceptedRequestId: string = '';

      emKit.intercept(contactSendRequest, async (
        input: SendRequestInput,
        next: (i: SendRequestInput) => Promise<SendRequestOutput>
      ) => {
        const modified: SendRequestInput = {
          userId: input.userId,
          reason: (input.reason ?? '') + ' [via demo]'
        };
        const out = await next(modified);
        interceptedRequestId = out.requestId;
        return out;
      });

      const data = new ContactAddData();
      data.userId = 'u1';
      data.groupId = 'g1';
      data.reason = 'hello';
      await emKit.runFlow('contact.add', data);

      expect(fakeSdk.calls.length).assertEqual(1);
      expect(fakeSdk.calls[0].reason as string).assertEqual('hello [via demo]');
      expect(interceptedRequestId).assertEqual('req-1');
      done();
    });

    // ── T5: 宿主页面替换步骤（FakeNavAdapter）────────────────────────────────
    it('T5_host_page_replace_step', 0, async (done: Function) => {
      setupKit();

      const fakeAdapter = new FakeNavAdapter();
      emKit.setAdapter(fakeAdapter);

      emKit.flows.get('contact.add').insertBefore('send', requestComposeStep(emKit));
      emKit.flows.get('contact.add').insertBefore('requestCompose', userProfileStep(emKit));

      // Host replaces requestCompose with its own step
      const hostStep: StepDef = {
        id: 'hostRequestPage',
        async run(ctx: FlowCtx): Promise<StepResult<Object>> {
          const result = await emKit.pushPage('HostRequestPage', ctx.sessionId);
          if (result.kind === 'back') {
            return { kind: 'back' };
          }
          (ctx.data as ContactAddData).reason = result.value;
          return okResult(result.value as Object);
        }
      };
      emKit.flows.get('contact.add').replace('requestCompose', hostStep);

      const data = new ContactAddData();
      data.userId = 'user-42';
      data.groupId = 'group-1';
      const flowPromise = emKit.runFlow('contact.add', data);

      await tick();
      expect(fakeAdapter.lastPage).assertEqual('UserProfilePage');
      fakeAdapter.submitOk('');

      await tick();
      expect(fakeAdapter.lastPage).assertEqual('HostRequestPage');
      fakeAdapter.submitOk('from host');

      await flowPromise;

      expect(fakeSdk.calls.length).assertEqual(1);
      expect(fakeSdk.calls[0].reason as string).assertEqual('from host');
      done();
    });

    // ── T6: 替换操作 ──────────────────────────────────────────────────────────
    it('T6_override_op', 0, async (done: Function) => {
      setupKit();
      let onRequestId: string = '';
      emKit.on(contactSendRequest, (_i: SendRequestInput, out: SendRequestOutput) => {
        onRequestId = out.requestId;
      });

      emKit.override(contactSendRequest, async (_input: SendRequestInput) => {
        const out: SendRequestOutput = { requestId: 'host-1' };
        return out;
      });

      const data = new ContactAddData();
      data.userId = 'u1';
      data.groupId = 'g1';
      await emKit.runFlow('contact.add', data);

      expect(fakeSdk.calls.length).assertEqual(0);
      expect(onRequestId).assertEqual('host-1');
      done();
    });

    // ── T7: 意图改绑 ──────────────────────────────────────────────────────────
    it('T7_intent_rebind', 0, async (done: Function) => {
      setupKit();
      let capturedGroupId: string = '';
      let capturedUserId: string = '';
      let handlerCalled: boolean = false;

      emKit.intents.bind(groupMemberTap, (payload: GroupMemberTapPayload) => {
        capturedGroupId = payload.groupId;
        capturedUserId = payload.userId;
        handlerCalled = true;
      });

      await emKit.intents.emit(groupMemberTap, { groupId: 'g1', userId: 'u1' });

      expect(handlerCalled).assertTrue();
      expect(capturedGroupId).assertEqual('g1');
      expect(capturedUserId).assertEqual('u1');
      expect(fakeSdk.calls.length).assertEqual(0);
      done();
    });

    // ── T9: 流程结束事件 ─────────────────────────────────────────────────────
    it('T9_flow_events', 0, async (done: Function) => {
      // T9a: flow.completed
      setupKit();
      let completedEvent: FlowEvent | null = null;
      emKit.onFlowEvent((e: FlowEvent) => {
        if (e.kind === 'completed') {
          completedEvent = e;
        }
      });
      const dataA = new ContactAddData();
      dataA.userId = 'user-42';
      await emKit.runFlow('contact.add', dataA);
      expect(completedEvent !== null).assertTrue();
      expect(completedEvent!.flowName).assertEqual('contact.add');
      expect(completedEvent!.sessionId.length > 0).assertTrue();

      // T9b: flow.cancelled (back on first step)
      setupKit();
      let cancelledEvent: FlowEvent | null = null;
      emKit.onFlowEvent((e: FlowEvent) => {
        if (e.kind === 'cancelled') {
          cancelledEvent = e;
        }
      });
      const fakeAdapterB = new FakeNavAdapter();
      emKit.setAdapter(fakeAdapterB);
      emKit.flows.get('contact.add').insertBefore('send', userProfileStep(emKit));
      const dataB = new ContactAddData();
      dataB.userId = 'user-42';
      const flowB = emKit.runFlow('contact.add', dataB);
      await tick();
      fakeAdapterB.submitBack(); // back on first step = cancel
      await flowB;
      expect(cancelledEvent !== null).assertTrue();
      expect(cancelledEvent!.kind).assertEqual('cancelled');

      // T9c: flow.failed (SDK throws)
      setupKit();
      let failedEvent: FlowEvent | null = null;
      emKit.onFlowEvent((e: FlowEvent) => {
        if (e.kind === 'failed') {
          failedEvent = e;
        }
      });
      emKit.override(contactSendRequest, async (_input: SendRequestInput) => {
        throw new Error('SDK error');
      });
      const dataC = new ContactAddData();
      dataC.userId = 'user-42';
      try {
        await emKit.runFlow('contact.add', dataC);
      } catch (_e) {
        // expected
      }
      expect(failedEvent !== null).assertTrue();
      expect(failedEvent!.kind).assertEqual('failed');
      expect(failedEvent!.error.length > 0).assertTrue();
      done();
    });

    // ── T10: 会话清理 ─────────────────────────────────────────────────────────
    it('T10_session_cleanup', 0, async (done: Function) => {
      setupKit();
      expect(emKit.sessions.size).assertEqual(0);

      const data = new ContactAddData();
      data.userId = 'u1';
      await emKit.runFlow('contact.add', data);
      expect(emKit.sessions.size).assertEqual(0);

      // Also check cleanup after cancel
      const fakeAdapter = new FakeNavAdapter();
      emKit.setAdapter(fakeAdapter);
      emKit.flows.get('contact.add').insertBefore('send', userProfileStep(emKit));
      const data2 = new ContactAddData();
      data2.userId = 'u2';
      const flowP = emKit.runFlow('contact.add', data2);
      await tick();
      fakeAdapter.submitBack(); // cancel
      await flowP;
      expect(emKit.sessions.size).assertEqual(0);
      done();
    });

  });
}
