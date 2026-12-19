import { NavHandle, NavPageParam } from '../core/NavAdapter';
import { emKit } from '../core/EmKit';
import { ContactAddData } from '../scenario/ContactAddData';

/**
 * UserProfilePage — shows a user and an "Add Friend" button.
 *
 * Nav contract (HarmonyOS NavDestination):
 *   Pushed via NavPathStack.pushPathByName('UserProfilePage', NavPageParam).
 *   • User clicks 加好友 → handle.report({ kind: 'ok', value: '' }), system pops.
 *   • System back (onBackPressed) → handle.report({ kind: 'back', value: '' }),
 *     return false so the system pops the page.
 *
 * Data: reads data.userId from session via emKit.sessions.
 * This page produces no output field; the userProfile step only advances flow.
 */
@Component
export struct UserProfilePage {
  private _handle: NavHandle = new NavHandle();
  @State private _userId: string = '';

  build() {
    NavDestination() {
      Column({ space: 24 }) {
        Text('用户 ID: ' + this._userId)
          .fontSize(18)
        Button('加好友')
          .width('80%')
          .onClick(() => {
            this._handle.report({ kind: 'ok', value: '' });
          })
      }
      .width('100%')
      .padding(24)
      .justifyContent(FlexAlign.Center)
    }
    .title('用户详情')
    .onReady((ctx: NavDestinationContext) => {
      const p = ctx.pathInfo.param as NavPageParam;
      this._handle = p.handle;
      const session = emKit.sessions.get(p.sessionId);
      if (session !== null) {
        const data = session.data as ContactAddData;
        this._userId = data.userId;
      }
    })
    .onBackPressed(() => {
      // Back detection lives here and only here (Harmony adapter convention).
      this._handle.report({ kind: 'back', value: '' });
      return false; // let the system pop
    })
  }
}

@Builder
export function UserProfilePageBuilder() {
  UserProfilePage()
}
