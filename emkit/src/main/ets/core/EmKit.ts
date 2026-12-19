import { Op } from './Op';
import { Intent } from './Intent';
import { EmFlow, FlowCtx, StepDef } from './EmFlow';
import { NavAdapter, PageResult } from './NavAdapter';
import { SessionTable } from './SessionTable';
import { StepResult, okResult } from './types';

type AnyFn = (...args: Object[]) => Promise<Object>;

/**
 * FlowEvent — emitted by EmKit when a flow run ends.
 * kind: 'completed' | 'cancelled' | 'failed'
 */
export interface FlowEvent {
  kind: string;        // 'completed' | 'cancelled' | 'failed'
  flowName: string;
  sessionId: string;
  output: Object;      // typed data on completed; empty string otherwise
  error: string;       // error message on failed; empty string otherwise
}

type FlowEventListener = (event: FlowEvent) => void;

/**
 * EmKit — central kit registry.
 *
 * Ops API:    register / run / intercept / override / on
 * Intents:   intents.bind / intents.emit
 * Flows:     flows.get(id) → EmFlow (insertBefore / replace / etc.)
 * Sessions:  sessions (readonly SessionTable)
 * Nav:       setAdapter / pushPage
 * Events:    onFlowEvent
 * Testing:   reset()
 */
export class EmKit {
  private _impls = new Map<string, AnyFn>();
  private _overrides = new Map<string, AnyFn>();
  private _interceptors = new Map<string, AnyFn[]>();
  private _listeners = new Map<string, Array<(input: Object, output: Object) => void>>();
  private _intentHandlers = new Map<string, (payload: Object) => void>();
  private _flowTemplates = new Map<string, EmFlow>();
  private _flowListeners: FlowEventListener[] = [];
  private _adapter: NavAdapter | null = null;

  readonly sessions: SessionTable = new SessionTable();

  // ── Reset (test helper) ──────────────────────────────────────────────────

  reset(): void {
    this._impls.clear();
    this._overrides.clear();
    this._interceptors.clear();
    this._listeners.clear();
    this._intentHandlers.clear();
    this._flowTemplates.clear();
    this._flowListeners = [];
    this._adapter = null;
    this.sessions.clear();
  }

  // ── Nav adapter ──────────────────────────────────────────────────────────

  setAdapter(adapter: NavAdapter): void {
    this._adapter = adapter;
  }

  async pushPage(pageName: string, sessionId: string): Promise<PageResult> {
    if (this._adapter === null) {
      throw new Error('emkit: nav adapter not set for page: ' + pageName);
    }
    return this._adapter.push(pageName, sessionId);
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

    const ics = this._interceptors.get(name) ?? [];
    let chain: AnyFn = base;
    for (let i = 0; i < ics.length; i++) {
      const ic = ics[i];
      const inner = chain;
      chain = (inp: Object) => ic(inp, inner);
    }

    const output = await chain(input);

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

  registerFlow(id: string, flow: EmFlow): void {
    this._flowTemplates.set(id, flow);
  }

  get flows(): FlowProxy {
    return new FlowProxy(this._flowTemplates);
  }

  // ── Flow events ───────────────────────────────────────────────────────────

  onFlowEvent(listener: FlowEventListener): void {
    this._flowListeners.push(listener);
  }

  private _emitFlowEvent(event: FlowEvent): void {
    for (let i = 0; i < this._flowListeners.length; i++) {
      this._flowListeners[i](event);
    }
  }

  // ── Flow runner ───────────────────────────────────────────────────────────

  /**
   * Run a named flow with the provided data object.
   * Creates a session (data accessible by pages via sessionId), runs steps
   * sequentially (back re-runs the previous step), fires a flow event on
   * completion/cancellation/failure, then deletes the session.
   */
  async runFlow(flowId: string, data: Object): Promise<void> {
    const tmpl = this._flowTemplates.get(flowId);
    if (tmpl === undefined) {
      throw new Error('emkit: flow not found: ' + flowId);
    }

    // Create session
    const sessionId = this.sessions.create(flowId, data);
    const session = this.sessions.get(sessionId)!;
    const ctx: FlowCtx = { sessionId, data };
    const flow = tmpl.clone();
    const steps = flow.getSteps();
    let idx = 0;

    try {
      while (idx >= 0 && idx < steps.length) {
        session.stepIdx = idx;
        const step: StepDef = steps[idx];
        const result: StepResult<Object> = await step.run(ctx);

        if (result.kind === 'ok') {
          idx++;
        } else if (result.kind === 'back') {
          if (idx === 0) {
            // First step back = cancel
            this._emitFlowEvent({
              kind: 'cancelled',
              flowName: flowId,
              sessionId,
              output: '',
              error: ''
            });
            return;
          }
          idx--;
        } else {
          // kind === 'cancel'
          this._emitFlowEvent({
            kind: 'cancelled',
            flowName: flowId,
            sessionId,
            output: '',
            error: ''
          });
          return;
        }
      }

      // All steps completed
      this._emitFlowEvent({
        kind: 'completed',
        flowName: flowId,
        sessionId,
        output: data,
        error: ''
      });
    } catch (e) {
      const msg = (e instanceof Error) ? e.message : 'unknown error';
      this._emitFlowEvent({
        kind: 'failed',
        flowName: flowId,
        sessionId,
        output: '',
        error: msg
      });
      throw e;
    } finally {
      this.sessions.delete(sessionId);
      if (this._adapter !== null) {
        this._adapter.popToRoot();
      }
    }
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

// ── Flow proxy ────────────────────────────────────────────────────────────

class FlowProxy {
  constructor(private _templates: Map<string, EmFlow>) {}

  get(id: string): EmFlow {
    const f = this._templates.get(id);
    if (f === undefined) {
      throw new Error('emkit: flow not found: ' + id);
    }
    return f;
  }
}

// ── Singleton ─────────────────────────────────────────────────────────────

/**
 * emKit — the global kit singleton.
 * Tests call emKit.reset() before each case.
 */
export const emKit: EmKit = new EmKit();
