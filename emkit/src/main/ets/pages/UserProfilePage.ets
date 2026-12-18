import { StepHandle, StepParam } from '../core/PageNavigator';
import { okResult, backResult } from '../core/types';

/**
 * UserProfilePage — built-in step page that shows a user ID and an "Add Friend" button.
 *
 * Navigation contract:
 *   - Pushed via NavPathStack.pushPathByName('UserProfilePage', StepParam)
 *   - User clicks "加好友" → handle.report(okResult({})), page pops itself.
 *   - System back (onBackPressed) → handle.report(backResult), return false
 *     so the system pops the page.
 *
 * Data preservation:
 *   This step produces no persistent data to ctx; on back the flow simply
 *   re-awaits (handle.waitForResult()) without re-pushing the page.
 */
@Component
export struct UserProfilePage {
  private _handle: StepHandle = new StepHandle();
  private _userId: string = '';
  @State private _shown: boolean = false;

  build() {
    NavDestination() {
      Column({ space: 24 }) {
        Text('用户 ID: ' + this._userId)
          .fontSize(18)
        Button('加好友')
          .width('80%')
          .onClick(() => {
            this._handle.report(okResult('done' as Object));
          })
      }
      .width('100%')
      .padding(24)
      .justifyContent(FlexAlign.Center)
    }
    .title('用户详情')
    .onReady((ctx: NavDestinationContext) => {
      const p = ctx.pathInfo.param as StepParam;
      this._handle = p.handle;
      this._userId = (p.ctx.data['userId'] as string) ?? '';
    })
    .onBackPressed(() => {
      this._handle.report(backResult);
      return false; // let the system pop the page
    })
  }
}

/**
 * Router map entry — register in module.json5 under routerMap if using
 * the router-map-based Navigation setup, or use a @Builder-based map.
 */
@Builder
export function UserProfilePageBuilder() {
  UserProfilePage()
}
