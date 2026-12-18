import { EmKit } from '../core/EmKit';
import { Flow, FlowCtx, StepDef } from '../core/Flow';
import { PageNavigator, StepHandle } from '../core/PageNavigator';
import { StepResult, okResult, cancelResult } from '../core/types';
import { fakeSdk } from './FakeSdk';
import { contactSendRequest } from './Ops';
import { groupMemberTap, GroupMemberTapPayload } from './Intents';

/**
 * Register the default op implementation, the contact.add flow, and
 * the default groupMember.tap → contact.add binding onto a kit instance.
 *
 * Call this once during kit initialisation.
 */
export function setupScenario(kit: EmKit): void {
  // ── 1. Register default op implementation ────────────────────────────────
  kit.register(contactSendRequest, async (input) => {
    const requestId = fakeSdk.sendFriendRequest(input.userId, input.reason);
    return { requestId };
  });

  // ── 2. Build the step library ────────────────────────────────────────────

  /**
   * "send" — the only default step in contact.add.
   * Reads userId / reason from ctx.data and calls kit.run(contactSendRequest).
   */
  const sendStep: StepDef = {
    id: 'send',
    async run(ctx: FlowCtx): Promise<StepResult<Object>> {
      const userId = ctx.data['userId'] as string;
      const reason = ctx.data['reason'] as string | undefined;
      const out = await kit.run(contactSendRequest, { userId, reason });
      return okResult(out as Object);
    }
  };

  // ── 3. Register the contact.add flow ─────────────────────────────────────
  const contactAddFlow = new Flow([sendStep]);
  kit.registerFlow('contact.add', contactAddFlow);

  // ── 4. Bind groupMember.tap → contact.add ────────────────────────────────
  kit.intents.bind(groupMemberTap, (payload: GroupMemberTapPayload) => {
    const ctx = { data: { userId: payload.userId, groupId: payload.groupId } as Record<string, Object>, extra: {} };
    kit.runFlow('contact.add', ctx).catch((e: Error) => {
      console.error('emkit flow error', e.message);
    });
  });
}

/**
 * Built-in step library — these steps are NOT in the default flow; hosts can
 * insertBefore('send', builtinSteps.userProfile) etc.
 *
 * UI steps use the kit's navigator.  For tests, replace them with FakeStep
 * objects (see EmKitTest.test.ets) so no device is needed.
 */
export function makeBuiltinUIStep(kit: EmKit, stepId: string, pageName: string, stepIdx: number): StepDef {
  return {
    id: stepId,
    async run(ctx: FlowCtx): Promise<StepResult<Object>> {
      const nav = (kit as unknown as { _navigator: PageNavigator | null })._navigator;
      if (nav === null) {
        throw new Error('emkit: navigator not set for UI step ' + stepId);
      }
      return nav.pushStep(pageName, ctx, stepIdx);
    }
  };
}

/** Convenience wrappers for the two built-in UI steps. */
export function userProfileStep(kit: EmKit): StepDef {
  return makeBuiltinUIStep(kit, 'userProfile', 'UserProfilePage', 0);
}
export function requestComposeStep(kit: EmKit): StepDef {
  return makeBuiltinUIStep(kit, 'requestCompose', 'RequestComposePage', 1);
}

/**
 * FakeStep — a test double for a UI step.
 * The test calls submitOk / submitBack / submitCancel to drive the flow
 * without needing a real page or device.
 */
export class FakeStep implements StepDef {
  readonly id: string;
  private _resolve: ((r: StepResult<Object>) => void) | null = null;
  public capturedCtx: FlowCtx | null = null;

  constructor(id: string) {
    this.id = id;
  }

  async run(ctx: FlowCtx): Promise<StepResult<Object>> {
    this.capturedCtx = ctx;
    return new Promise<StepResult<Object>>((resolve) => {
      this._resolve = resolve;
    });
  }

  submitOk(value: Object = ''): void {
    const r = this._resolve;
    this._resolve = null;
    if (r !== null) {
      r(okResult(value));
    }
  }

  submitBack(): void {
    const r = this._resolve;
    this._resolve = null;
    if (r !== null) {
      r({ kind: 'back' });
    }
  }

  submitCancel(): void {
    const r = this._resolve;
    this._resolve = null;
    if (r !== null) {
      r({ kind: 'cancel' });
    }
  }
}
