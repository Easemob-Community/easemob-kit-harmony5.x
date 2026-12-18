import { StepResult } from './types';

/**
 * FlowCtx — shared mutable context threaded through every step in a flow.
 * Steps read and write ctx.data; host extensions use ctx.extra.
 */
export interface FlowCtx {
  data: Record<string, Object>;
  extra: Record<string, Object>;
}

export function makeCtx(initial?: Record<string, Object>): FlowCtx {
  return { data: initial ?? {}, extra: {} };
}

/**
 * StepDef — the uniform interface for every step, whether UI or logic.
 * run() receives the shared ctx and returns a StepResult.
 * UI steps block internally (via PageNavigator) until the user acts.
 * Logic steps resolve synchronously or after an async operation.
 */
export interface StepDef {
  readonly id: string;
  run(ctx: FlowCtx): Promise<StepResult<Object>>;
}

/**
 * Flow — an ordered, editable list of StepDef objects.
 * The host can insertBefore / insertAfter / replace / remove steps by id.
 * Each flow template is cloned before execution so templates stay pristine.
 */
export class Flow {
  private _steps: StepDef[];

  constructor(steps: StepDef[]) {
    this._steps = steps.slice();
  }

  getSteps(): StepDef[] {
    return this._steps.slice();
  }

  clone(): Flow {
    return new Flow(this._steps.slice());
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
