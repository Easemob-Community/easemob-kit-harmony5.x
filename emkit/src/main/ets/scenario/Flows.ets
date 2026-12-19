import { EmKit, emKit } from '../core/EmKit';
import { EmFlow, FlowCtx, StepDef } from '../core/EmFlow';
import { StepResult, okResult } from '../core/types';
import { fakeSdk } from './FakeSdk';
import { contactSendRequest, SendRequestInput, SendRequestOutput } from './Ops';
import { groupMemberTap, GroupMemberTapPayload } from './Intents';
import { ContactAddData } from './ContactAddData';

/**
 * setupScenario — registers the default contact.add op, flow, and
 * the groupMember.tap → contact.add intent binding onto a kit instance.
 */
export function setupScenario(kit: EmKit): void {
  // ── 1. Register default op ────────────────────────────────────────────────
  kit.register(contactSendRequest, async (input: SendRequestInput): Promise<SendRequestOutput> => {
    const requestId = fakeSdk.sendFriendRequest(input.userId, input.reason);
    const out: SendRequestOutput = { requestId: requestId };
    return out;
  });

  // ── 2. Build the step library ─────────────────────────────────────────────

  /**
   * "send" — reads typed data from ctx and calls kit.run(contactSendRequest).
   * Steps are responsible for writing page results into data fields.
   */
  const sendStep: StepDef = {
    id: 'send',
    async run(ctx: FlowCtx): Promise<StepResult<Object>> {
      const data = ctx.data as ContactAddData;
      const reason = data.reason.length > 0 ? data.reason : undefined;
      const out = await kit.run(contactSendRequest, { userId: data.userId, reason });
      return okResult(out as Object);
    }
  };

  // ── 3. Register the contact.add flow ──────────────────────────────────────
  const contactAddFlow = new EmFlow([sendStep]);
  kit.registerFlow('contact.add', contactAddFlow);

  // ── 4. Bind groupMember.tap → contact.add ─────────────────────────────────
  kit.intents.bind(groupMemberTap, (payload: GroupMemberTapPayload) => {
    const data = new ContactAddData();
    data.userId = payload.userId;
    data.groupId = payload.groupId;
    kit.runFlow('contact.add', data).catch((e: Error) => {
      console.error('emkit flow error', e.message);
    });
  });
}

/**
 * userProfileStep — built-in step that pushes UserProfilePage via NavAdapter.
 * Steps write page results into data; UserProfilePage produces no field output
 * (it only confirms the user and advances to the next step).
 */
export function userProfileStep(kit: EmKit): StepDef {
  return {
    id: 'userProfile',
    async run(ctx: FlowCtx): Promise<StepResult<Object>> {
      const result = await kit.pushPage('UserProfilePage', ctx.sessionId);
      if (result.kind === 'back') {
        return { kind: 'back' };
      }
      return okResult(result.value as Object);
    }
  };
}

/**
 * requestComposeStep — built-in step that pushes RequestComposePage.
 * On ok, writes the returned reason into data.reason (the page also wrote
 * it via onChange, so this is authoritative on the final submit value).
 */
export function requestComposeStep(kit: EmKit): StepDef {
  return {
    id: 'requestCompose',
    async run(ctx: FlowCtx): Promise<StepResult<Object>> {
      const result = await kit.pushPage('RequestComposePage', ctx.sessionId);
      if (result.kind === 'back') {
        return { kind: 'back' };
      }
      const data = ctx.data as ContactAddData;
      data.reason = result.value;
      return okResult(result.value as Object);
    }
  };
}

/**
 * FakeStep — test double for a UI step, used in T1/T4/T6/T7/T9/T10.
 * Drive it from the test without a real page or adapter.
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
