import { Op } from './Op';
import { Intent } from './Intent';
import { Flow, FlowCtx, StepDef, makeCtx } from './Flow';
import { PageNavigator } from './PageNavigator';
import { StepResult, okResult, cancelResult } from './types';

type AnyFn = (...args: Object[]) => Promise<Object>;

/**
 * EmKit — central kit registry.
 *
 * Ops API:
 *   register(op, impl)       register default implementation
 *   run(op, input)           execute with interceptor chain, then notify listeners
 *   intercept(op, fn)        wrap the chain (last-registered = outermost)
 *   override(op, impl)       replace the base implementation
 *   on(op, listener)         receive (input, output) on success
 *
 * Intents:
 *   intents.bind(intent, handler)
 *   intents.emit(intent, payload) → runs default or bound handler
 *
 * Flows:
 *   flows.<id>.insertBefore / insertAfter / replace / remove
 *
 * Navigation:
 *   setNavigator(nav)        inject the PageNavigator (real or fake)
 */
export class EmKit {
  private _impls = new Map<string, AnyFn>();
  private _overrides = new Map<string, AnyFn>();
  private _interceptors = new Map<string, AnyFn[]>();
  private _listeners = new Map<string, Array<(input: Object, output: Object) => void>>();
  private _intentHandlers = new Map<string, (payload: Object) => void>();
  private _flowTemplates = new Map<string, Flow>();
  private _navigator: PageNavigator | null = null;

  // ── Navigator ────────────────────────────────────────────────────────────

  setNavigator(nav: PageNavigator): void {
    this._navigator = nav;
  }

  // ── Op registry ──────────────────────────────────────────────────────────

  register<I extends Object, O extends Object>(
    op: Op<I, O>,
    impl: (input: I) => Promise<O>
  ): void {
    this._impls.set(op.name, impl as AnyFn);
  }

  async run<I extends Object, O extends Object>(op: Op<I, O>, input: I): Promise<O> {
    const name = op.name;
    const base: AnyFn | undefined = this._overrides.get(name) ?? this._impls.get(name);
    if (base === undefined) {
      throw new Error('emkit: no implementation for op: ' + name);
    }

    // Build interceptor chain: later registrations are outermost.
    const ics = this._interceptors.get(name) ?? [];
    let chain: AnyFn = base;
    for (let i = 0; i < ics.length; i++) {
      const ic = ics[i];
      const inner = chain;
      chain = (inp: Object) => ic(inp, inner);
    }

    const output = await chain(input);

    // Fire listeners (success only)
    const ls = this._listeners.get(name) ?? [];
    for (let i = 0; i < ls.length; i++) {
      ls[i](input, output);
    }

    return output as O;
  }

  intercept<I extends Object, O extends Object>(
    op: Op<I, O>,
    fn: (input: I, next: (input: I) => Promise<O>) => Promise<O>
  ): void {
    const name = op.name;
    if (!this._interceptors.has(name)) {
      this._interceptors.set(name, []);
    }
    this._interceptors.get(name)!.push(fn as AnyFn);
  }

  override<I extends Object, O extends Object>(
    op: Op<I, O>,
    impl: (input: I) => Promise<O>
  ): void {
    this._overrides.set(op.name, impl as AnyFn);
  }

  on<I extends Object, O extends Object>(
    op: Op<I, O>,
    listener: (input: I, output: O) => void
  ): void {
    const name = op.name;
    if (!this._listeners.has(name)) {
      this._listeners.set(name, []);
    }
    this._listeners.get(name)!.push(listener as (input: Object, output: Object) => void);
  }

  // ── Intent registry ───────────────────────────────────────────────────────

  readonly intents: IntentRegistry = new IntentRegistry(this._intentHandlers);

  // ── Flow registry ─────────────────────────────────────────────────────────

  registerFlow(id: string, flow: Flow): void {
    this._flowTemplates.set(id, flow);
  }

  /**
   * Returns a wrapper for the named flow that supports insertBefore etc.
   * Changes affect the TEMPLATE, so they apply to all future runs.
   */
  get flows(): FlowProxy {
    return new FlowProxy(this._flowTemplates);
  }

  /**
   * Run a named flow, cloning the template so mutations don't bleed across runs.
   * The flow runner executes steps sequentially; on back it re-runs the previous
   * step (the page is already visible if using NavPathStack — no re-push needed
   * because the page holds a StepHandle that can receive a new waitForResult).
   */
  async runFlow(flowId: string, ctx: FlowCtx): Promise<void> {
    const tmpl = this._flowTemplates.get(flowId);
    if (tmpl === undefined) {
      throw new Error('emkit: flow not found: ' + flowId);
    }
    const flow = tmpl.clone();
    const steps = flow.getSteps();
    let idx = 0;

    while (idx >= 0 && idx < steps.length) {
      const step: StepDef = steps[idx];
      const result: StepResult<Object> = await step.run(ctx);

      if (result.kind === 'ok') {
        idx++;
      } else if (result.kind === 'back') {
        if (idx === 0) {
          return; // first step back = cancel
        }
        idx--;
      } else {
        return; // cancel
      }
    }
    // All steps completed normally.
  }

  /**
   * Present a host-provided page as a flow step.
   * The page receives a StepHandle via NavPathStack param and calls
   * handle.report(result) when done; direct close maps to backResult.
   */
  async presentForResult<T extends Object>(pageName: string, ctx: FlowCtx): Promise<StepResult<T>> {
    if (this._navigator === null) {
      throw new Error('emkit: navigator not set');
    }
    return this._navigator.pushStep(pageName, ctx, -1) as Promise<StepResult<T>>;
  }
}

// ── Intent registry helper ────────────────────────────────────────────────

class IntentRegistry {
  constructor(private _handlers: Map<string, (payload: Object) => void>) {}

  bind<P extends Object>(intent: Intent<P>, handler: (payload: P) => void): void {
    this._handlers.set(intent.name, handler as (payload: Object) => void);
  }

  async emit<P extends Object>(intent: Intent<P>, payload: P): Promise<void> {
    const h = this._handlers.get(intent.name);
    if (h !== undefined) {
      h(payload);
    }
  }
}

// ── Flow proxy (exposes per-flow mutation API) ────────────────────────────

class FlowProxy {
  constructor(private _templates: Map<string, Flow>) {}

  get(id: string): Flow {
    const f = this._templates.get(id);
    if (f === undefined) {
      throw new Error('emkit: flow not found: ' + id);
    }
    return f;
  }
}
