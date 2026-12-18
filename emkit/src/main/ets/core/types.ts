/**
 * StepResult — the return type of every flow step.
 * ok(value)  : proceed to the next step
 * back       : go back to the previous step (data preserved); first step back = cancel
 * cancel     : abort the entire flow immediately
 */
export interface OkResult<T> {
  readonly kind: 'ok';
  readonly value: T;
}
export interface BackResult {
  readonly kind: 'back';
}
export interface CancelResult {
  readonly kind: 'cancel';
}
export type StepResult<T> = OkResult<T> | BackResult | CancelResult;

export function okResult<T>(value: T): OkResult<T> {
  return { kind: 'ok', value };
}
export const backResult: BackResult = { kind: 'back' };
export const cancelResult: CancelResult = { kind: 'cancel' };
