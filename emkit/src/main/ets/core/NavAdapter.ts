/**
 * NavAdapter — the ONLY interface between EmKit core and platform navigation.
 *
 * Platform specifics (NavPathStack, UINavigationController, Navigator, etc.)
 * belong entirely in the adapter implementation; the core never touches them.
 *
 * Back detection (system back key / gesture / onBackPressed) is wired up
 * once per platform inside the adapter, not in the core.
 */
export interface PageResult {
  kind: 'ok' | 'back';
  value: string;  // empty string for back
}

/**
 * NavHandle — a reusable rendezvous object between the NavAdapter and the
 * NavDestination page it pushed.
 *
 * The adapter creates one handle per page slot and passes it in the push
 * param.  On the first push the handle is activated with a fresh Promise
 * resolve; on back-and-revisit the same handle object is activated again
 * with a new resolve so the already-visible page can fire report() a second
 * time without being re-pushed.
 */
export class NavHandle {
  private _resolve: ((r: PageResult) => void) | null = null;

  activate(resolve: (r: PageResult) => void): void {
    this._resolve = resolve;
  }

  report(result: PageResult): void {
    if (this._resolve !== null) {
      const r = this._resolve;
      this._resolve = null;
      r(result);
    }
  }
}

/**
 * NavPageParam — pushed with every pushPathByName call.
 * Pages read it in NavDestination.onReady.
 */
export interface NavPageParam {
  sessionId: string;
  handle: NavHandle;
}

/**
 * NavAdapter — interface implemented by HarmonyNavAdapter (real) and
 * FakeNavAdapter (tests).
 */
export interface NavAdapter {
  /** Push a page and await user action.  Returns ok(value) or back. */
  push(pageName: string, sessionId: string): Promise<PageResult>;

  /** Pop all pages this flow pushed back to the entry point. */
  popToRoot(): void;
}
