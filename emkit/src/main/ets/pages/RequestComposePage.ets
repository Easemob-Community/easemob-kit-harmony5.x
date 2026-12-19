import { NavHandle, NavPageParam } from '../core/NavAdapter';
import { emKit } from '../core/EmKit';
import { ContactAddData } from '../scenario/ContactAddData';

/**
 * RequestComposePage — text input for the friend-request reason.
 *
 * Nav contract (HarmonyOS NavDestination):
 *   Pushed via NavPathStack.pushPathByName('RequestComposePage', NavPageParam).
 *   • User clicks 发送 → handle.report({ kind: 'ok', value: reason }), system pops.
 *   • System back (onBackPressed) → handle.report({ kind: 'back', value: '' }),
 *     return false so the system pops the page.
 *
 * Draft retention:
 *   onChange writes data.reason immediately so the value survives back/re-entry.
 *   onReady reads data.reason as the TextInput initial value.
 *   back carries NO data (data.reason was already written by onChange).
 */
@Component
export struct RequestComposePage {
  private _handle: NavHandle = new NavHandle();
  private _sessionId: string = '';
  @State private _reason: string = '';

  build() {
    NavDestination() {
      Column({ space: 24 }) {
        Text('申请理由')
          .fontSize(16)
        TextInput({ placeholder: '输入申请理由…', text: this._reason })
          .onChange((v: string) => {
            this._reason = v;
            // Write draft into session so back-and-revisit restores it.
            const session = emKit.sessions.get(this._sessionId);
            if (session !== null) {
              (session.data as ContactAddData).reason = v;
            }
          })
          .width('80%')
        Button('发送')
          .width('80%')
          .onClick(() => {
            this._handle.report({ kind: 'ok', value: this._reason });
          })
      }
      .width('100%')
      .padding(24)
      .justifyContent(FlexAlign.Center)
    }
    .title('发送好友申请')
    .onReady((ctx: NavDestinationContext) => {
      const p = ctx.pathInfo.param as NavPageParam;
      this._handle = p.handle;
      this._sessionId = p.sessionId;
      // Restore draft written during a previous visit.
      const session = emKit.sessions.get(p.sessionId);
      if (session !== null) {
        this._reason = (session.data as ContactAddData).reason;
      }
    })
    .onBackPressed(() => {
      // Back detection lives here and only here (Harmony adapter convention).
      this._handle.report({ kind: 'back', value: '' });
      return false;
    })
  }
}

@Builder
export function RequestComposePageBuilder() {
  RequestComposePage()
}
