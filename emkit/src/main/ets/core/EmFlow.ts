import { StepResult } from './types';

/**
 * FlowCtx — the context threaded through every step in a flow run.
 *
 * sessionId: opaque key into EmKit.sessions; pages use it to look up and
 *            write typed data (e.g. ContactAddData) without holding the
 *            whole context object.
 * data:      the flow's typed data bag.  Cast to the concrete type inside
 *            steps and pages (e.g. `ctx.data as ContactAddData`).
 */
export interface FlowCtx {
  sessionId: string;
  data: Object;
}

/**
 * StepDef — uniform interface for every step, whether UI or logic.
 * UI steps block internally (via NavAdapter) until the user acts.
 * Logic steps resolve synchronously or after an async operation.
 */
export interface StepDef {
  readonly id: string;
  run(ctx: FlowCtx): Promise<StepResult<Object>>;
}

/**
 * EmFlow — an ordered, editable list of StepDef objects.
 *
 * Named EmFlow (not Flow) to avoid conflicts with Flutter's Flow widget
 * and other platform-reserved names across the six-platform codebase.
 *
 * The host can insertBefore / insertAfter / replace / remove steps by id.
 * Each flow template is cloned before execution so templates stay pristine.
 */
export class EmFlow {
  private _steps: StepDef[];

  constructor(steps: StepDef[]) {
    this._steps = steps.slice();
  }

  getSteps(): StepDef[] {
    return this._steps.slice();
  }

  clone(): EmFlow {
    return new EmFlow(this._steps.slice());
  }

  insertBefore(stepId: string, step: StepDef): void {
    const idx = this._indexOf(stepId);
    this._steps.splice(idx, 0, step);
  }

  insertAfter(stepId: string, step: StepDef): void {
    const idx = this._indexOf(stepId);
    this._steps.splice(idx + 1, 0, step);
  }

  replace(stepId: string, step: StepDef): void {
    const idx = this._indexOf(stepId);
    this._steps[idx] = step;
  }

  remove(stepId: string): void {
    const idx = this._indexOf(stepId);
    this._steps.splice(idx, 1);
  }

  private _indexOf(stepId: string): number {
    const idx = this._steps.findIndex((s: StepDef) => s.id === stepId);
    if (idx < 0) {
      throw new Error('emkit: step not found: ' + stepId);
    }
    return idx;
  }
}
