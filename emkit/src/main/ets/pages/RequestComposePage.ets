import { StepHandle, StepParam } from '../core/PageNavigator';
import { FlowCtx } from '../core/Flow';
import { okResult, backResult } from '../core/types';

/**
 * RequestComposePage — built-in step page with a text input for the friend-request reason.
 *
 * Navigation contract:
 *   - Pushed via NavPathStack.pushPathByName('RequestComposePage', StepParam)
 *   - Initial value of the input field is ctx.data['reason'] (string), enabling
 *     data preservation on back navigation.
 *   - User clicks "发送" → saves reason to ctx, handle.report(okResult(reason)).
 *   - System back → saves current input to ctx.data['reason'] (draft preservation),
 *     handle.report(backResult), return false.
 *
 * Back-navigation design note (Harmony-specific):
 *   onBackPressed returns false here to let the system pop the page.  The flow
 *   runner then re-awaits the SAME StepHandle (handle.waitForResult() called again).
 *   The page is still on the NavPathStack, so no re-push happens — the page just
 *   calls handle.report() again on the next user action.
 */
@Component
export struct RequestComposePage {
  private _handle: StepHandle = new StepHandle();
  private _ctx: FlowCtx = { data: {}, extra: {} };
  @State private _reason: string = '';

  build() {
    NavDestination() {
      Column({ space: 24 }) {
        Text('申请理由')
          .fontSize(16)
        TextInput({ placeholder: '输入申请理由…', text: this._reason })
          .onChange((v: string) => {
            this._reason = v;
          })
          .width('80%')
        Button('发送')
          .width('80%')
          .onClick(() => {
            this._ctx.data['reason'] = this._reason;
            this._handle.report(okResult(this._reason as Object));
          })
      }
      .width('100%')
      .padding(24)
      .justifyContent(FlexAlign.Center)
    }
    .title('发送好友申请')
    .onReady((ctx: NavDestinationContext) => {
      const p = ctx.pathInfo.param as StepParam;
      this._handle = p.handle;
      this._ctx = p.ctx;
      // Restore draft if user came back from a later step.
      this._reason = (p.ctx.data['reason'] as string) ?? '';
    })
    .onBackPressed(() => {
      // Persist the current draft so it shows again if the user returns.
      this._ctx.data['reason'] = this._reason;
      this._handle.report(backResult);
      return false;
    })
  }
}

@Builder
export function RequestComposePageBuilder() {
  RequestComposePage()
}
