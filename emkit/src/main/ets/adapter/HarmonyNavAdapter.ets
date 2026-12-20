import { NavAdapter, NavHandle, NavPageParam, PageResult } from '../core/NavAdapter';

/**
 * HandleEntry — one slot in the adapter's page-handle stack.
 */
interface HandleEntry {
  pageName: string;
  handle: NavHandle;
}

/**
 * HarmonyNavAdapter — NavAdapter implementation for HarmonyOS NavPathStack.
 *
 * Back detection: each NavDestination calls handle.report({kind:'back'}) from
 * its onBackPressed callback — that is the single place per platform where
 * system back is converted to a PageResult.  No duplicate detection elsewhere.
 *
 * Revisit after back:
 *   When flow runner re-enters a step (back from step N → re-run step N-1),
 *   the N-1 NavDestination is still on the stack and visible.  The adapter
 *   detects that the top-of-stack page name matches and re-activates the
 *   existing NavHandle with a fresh Promise, avoiding a duplicate push.
 */
export class HarmonyNavAdapter implements NavAdapter {
  private _navStack: NavPathStack;
  private _handles: HandleEntry[] = [];

  constructor(navStack: NavPathStack) {
    this._navStack = navStack;
  }

  /** 获取底层 NavPathStack，供插件与默认意图路由直接推页 */
  getNavStack(): NavPathStack {
    return this._navStack;
  }

  /** 直接推入指定名称的 NavDestination 页面（非流程步骤页） */
  pushDirect(pageName: string, param: Object): void {
    this._navStack.pushPathByName(pageName, param);
  }

  async push(pageName: string, sessionId: string): Promise<PageResult> {
    const topName = this._getTopPageName();
    const last: HandleEntry | null = this._handles.length > 0 ? this._handles[this._handles.length - 1] : null;
    const isRevisit = topName === pageName && last !== null && last.pageName === pageName;

    if (isRevisit) {
      // Page is already on-screen (came back via back nav). Re-activate handle.
      const handle = last!.handle;
      return new Promise<PageResult>((resolve) => {
        handle.activate((result: PageResult) => {
          if (result.kind === 'back') {
            this._removeHandle(handle);
          }
          resolve(result);
        });
      });
    }

    // New push
    const handle = new NavHandle();
    const entry: HandleEntry = { pageName: pageName, handle: handle };
    this._handles.push(entry);

    const promise = new Promise<PageResult>((resolve) => {
      handle.activate((result: PageResult) => {
        if (result.kind === 'back') {
          this._removeHandle(handle);
        }
        resolve(result);
      });
    });

    const param: NavPageParam = { sessionId: sessionId, handle: handle };
    this._navStack.pushPathByName(pageName, param as Object);
    return promise;
  }

  popToRoot(): void {
    this._navStack.clear();
    this._handles = [];
  }

  private _getTopPageName(): string {
    const names = this._navStack.getAllPathName();
    return names.length > 0 ? names[names.length - 1] : '';
  }

  private _removeHandle(handle: NavHandle): void {
    for (let i = this._handles.length - 1; i >= 0; i--) {
      if (this._handles[i].handle === handle) {
        this._handles.splice(i, 1);
        break;
      }
    }
  }
}
