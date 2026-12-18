import { StepResult } from './types';
import { FlowCtx } from './Flow';

/**
 * StepParam — passed to the page when a UI step is pushed.
 * The page reads ctx and calls handle.report() when the user is done.
 */
export interface StepParam {
  ctx: FlowCtx;
  handle: StepHandle;
}

/**
 * StepHandle — a reusable rendezvous between the flow runner and a step page.
 *
 * Key design for HarmonyOS NavPathStack back-navigation:
 *   - When step N pops with back, step N-1's page is still on the NavPathStack.
 *   - The flow runner calls waitForResult() AGAIN on step N-1's existing handle.
 *   - The page holds a reference to the same handle object and can call report()
 *     again when the user interacts a second time.
 *   - This avoids re-pushing pages and the visual flicker that would cause.
 *
 * For the fake adapter in tests, FakeStep bypasses the handle and resolves its
 * own internal Promise, which makes tests simpler and device-free.
 */
export class StepHandle {
  private _resolve: ((r: StepResult<Object>) => void) | null = null;

  report(result: StepResult<Object>): void {
    if (this._resolve !== null) {
      const r = this._resolve;
      this._resolve = null;
      r(result);
    }
  }

  waitForResult(): Promise<StepResult<Object>> {
    return new Promise<StepResult<Object>>((resolve) => {
      this._resolve = resolve;
    });
  }
}

/**
 * PageNavigator — abstracts page-stack operations for the flow runner.
 * Real implementation uses NavPathStack; tests use a FakeNavigator.
 */
export interface PageNavigator {
  /**
   * Push a UI page and await its result.
   * stepIdx identifies the step slot so the navigator can reuse existing
   * handles (and avoid re-pushing pages) on back-navigation.
   */
  pushStep(pageName: string, ctx: FlowCtx, stepIdx: number): Promise<StepResult<Object>>;

  /**
   * Pop all pages pushed by this flow runner back to the entry point.
   * Called when the flow completes or is cancelled.
   */
  popToEntry(entryIndex: number): void;
}
