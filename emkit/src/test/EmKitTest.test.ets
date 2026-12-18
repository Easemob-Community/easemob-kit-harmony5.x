import { describe, it, expect } from '@ohos/hypium';
import { EmKit } from '../main/ets/core/EmKit';
import { makeCtx } from '../main/ets/core/Flow';
import { okResult, backResult } from '../main/ets/core/types';
import { fakeSdk } from '../main/ets/scenario/FakeSdk';
import { contactSendRequest, SendRequestInput, SendRequestOutput } from '../main/ets/scenario/Ops';
import { groupMemberTap, GroupMemberTapPayload } from '../main/ets/scenario/Intents';
import { setupScenario, FakeStep } from '../main/ets/scenario/Flows';

// ── helpers ──────────────────────────────────────────────────────────────────

function tick(): Promise<void> {
  return new Promise<void>((resolve) => { resolve(); });
}

function makeKit(): EmKit {
  const kit = new EmKit();
  setupScenario(kit);
  fakeSdk.reset();
  return kit;
}

function insertUISteps(kit: EmKit, up: FakeStep, rc: FakeStep): void {
  kit.flows.get('contact.add').insertBefore('send', rc);
  kit.flows.get('contact.add').insertBefore('requestCompose', up);
}

// ── test suite ───────────────────────────────────────────────────────────────

export default function emkitTest() {
  describe('EmKitTest', () => {

    // ── T1: 默认流程 ─────────────────────────────────────────────────────────
    it('T1_default_flow', 0, async (done: Function) => {
      const kit = makeKit();
      let onRequestId: string = '';
      kit.on(contactSendRequest, (_i: SendRequestInput, out: SendRequestOutput) => {
        onRequestId = out.requestId;
      });

      const ctx = makeCtx();
      ctx.data['userId'] = 'user-42';
      ctx.data['groupId'] = 'group-1';
      await kit.runFlow('contact.add', ctx);

      expect(fakeSdk.calls.length).assertEqual(1);
      expect(fakeSdk.calls[0].userId).assertEqual('user-42');
      expect(fakeSdk.calls[0].reason).assertUndefined();
      expect(onRequestId).assertEqual('req-1');
      done();
    });

    // ── T2: 插入步骤 ─────────────────────────────────────────────────────────
    it('T2_insert_steps', 0, async (done: Function) => {
      const kit = makeKit();
      const fakeUserProfile = new FakeStep('userProfile');
      const fakeRequestCompose = new FakeStep('requestCompose');
      insertUISteps(kit, fakeUserProfile, fakeRequestCompose);

      const ctx = makeCtx();
      ctx.data['userId'] = 'user-42';
      ctx.data['groupId'] = 'group-1';
      const flowPromise = kit.runFlow('contact.add', ctx);

      await tick();
      fakeUserProfile.submitOk();
      await tick();
      ctx.data['reason'] = 'hi';
      fakeRequestCompose.submitOk('hi');

      await flowPromise;

      expect(fakeSdk.calls.length).assertEqual(1);
      expect(fakeSdk.calls[0].userId).assertEqual('user-42');
      expect(fakeSdk.calls[0].reason as string).assertEqual('hi');
      done();
    });

    // ── T3: 返回语义 ─────────────────────────────────────────────────────────
    it('T3_back_semantics', 0, async (done: Function) => {
      const kit = makeKit();
      const fakeUserProfile = new FakeStep('userProfile');
      const fakeRequestCompose = new FakeStep('requestCompose');
      insertUISteps(kit, fakeUserProfile, fakeRequestCompose);

      const ctx = makeCtx();
      ctx.data['userId'] = 'user-42';
      ctx.data['groupId'] = 'group-1';
      const flowPromise = kit.runFlow('contact.add', ctx);

      await tick();
      fakeUserProfile.submitOk();
      await tick();
      ctx.data['reason'] = 'draft';   // simulate page saving on back
      fakeRequestCompose.submitBack();
      await tick();
      fakeUserProfile.submitOk();
      await tick();
      // draft must still be there
      expect(ctx.data['reason'] as string).assertEqual('draft');
      fakeRequestCompose.submitBack();
      await tick();
      fakeUserProfile.submitBack();   // first step back = cancel
      await flowPromise;

      expect(fakeSdk.calls.length).assertEqual(0);
      done();
    });

    // ── T4: 拦截 ─────────────────────────────────────────────────────────────
    it('T4_intercept', 0, async (done: Function) => {
      const kit = makeKit();
      let interceptedRequestId: string = '';

      kit.intercept(contactSendRequest, async (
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

      const ctx = makeCtx();
      ctx.data['userId'] = 'u1';
      ctx.data['groupId'] = 'g1';
      ctx.data['reason'] = 'hello';
      await kit.runFlow('contact.add', ctx);

      expect(fakeSdk.calls.length).assertEqual(1);
      expect(fakeSdk.calls[0].reason as string).assertEqual('hello [via demo]');
      expect(interceptedRequestId).assertEqual('req-1');
      done();
    });

    // ── T5: 宿主页面替换步骤 ──────────────────────────────────────────────────
    it('T5_host_page_replace_step', 0, async (done: Function) => {
      const kit = makeKit();
      const fakeUserProfile = new FakeStep('userProfile');
      const fakeRequestCompose = new FakeStep('requestCompose');
      insertUISteps(kit, fakeUserProfile, fakeRequestCompose);

      const hostPage = new FakeStep('hostRequestPage');
      kit.flows.get('contact.add').replace('requestCompose', hostPage);

      const ctx = makeCtx();
      ctx.data['userId'] = 'user-42';
      ctx.data['groupId'] = 'group-1';
      const flowPromise = kit.runFlow('contact.add', ctx);

      await tick();
      fakeUserProfile.submitOk();
      await tick();
      ctx.data['reason'] = 'from host';
      hostPage.submitOk('from host');
      await flowPromise;

      expect(fakeSdk.calls.length).assertEqual(1);
      expect(fakeSdk.calls[0].reason as string).assertEqual('from host');
      done();
    });

    // ── T6: 替换数据操作 ───────────────────────────────────────────────────────
    it('T6_override_op', 0, async (done: Function) => {
      const kit = makeKit();
      let onRequestId: string = '';
      kit.on(contactSendRequest, (_i: SendRequestInput, out: SendRequestOutput) => {
        onRequestId = out.requestId;
      });

      kit.override(contactSendRequest, async (_input: SendRequestInput) => {
        const out: SendRequestOutput = { requestId: 'host-1' };
        return out;
      });

      const ctx = makeCtx();
      ctx.data['userId'] = 'u1';
      ctx.data['groupId'] = 'g1';
      await kit.runFlow('contact.add', ctx);

      expect(fakeSdk.calls.length).assertEqual(0);
      expect(onRequestId).assertEqual('host-1');
      done();
    });

    // ── T7: 意图改绑 ──────────────────────────────────────────────────────────
    it('T7_intent_rebind', 0, async (done: Function) => {
      const kit = makeKit();
      let capturedGroupId: string = '';
      let capturedUserId: string = '';
      let handlerCalled: boolean = false;

      kit.intents.bind(groupMemberTap, (payload: GroupMemberTapPayload) => {
        capturedGroupId = payload.groupId;
        capturedUserId = payload.userId;
        handlerCalled = true;
      });

      await kit.intents.emit(groupMemberTap, { groupId: 'g1', userId: 'u1' });

      expect(handlerCalled).assertTrue();
      expect(capturedGroupId).assertEqual('g1');
      expect(capturedUserId).assertEqual('u1');
      expect(fakeSdk.calls.length).assertEqual(0);
      done();
    });

  });
}
