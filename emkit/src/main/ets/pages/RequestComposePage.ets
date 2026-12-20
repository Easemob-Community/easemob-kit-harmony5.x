// 好友申请附言填写页（对齐设计稿翡翠绿主题，严格保留草稿写回与返回契约）

import { NavHandle, NavPageParam } from '../core/NavAdapter';
import { emKit } from '../core/EmKit';
import { ContactAddData } from '../scenario/ContactAddData';
import { EmColors } from '../theme/EmTheme';

/**
 * RequestComposePage — 填写好友申请验证附言（NavDestination）
 */
@Component
export struct RequestComposePage {
  private _handle: NavHandle = new NavHandle();
  private _sessionId: string = '';
  @State private _reason: string = '';

  build() {
    NavDestination() {
      Column({ space: 16 }) {
        Column({ space: 10 }) {
          Text('验证附言')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(EmColors.muted)
            .alignSelf(ItemAlign.Start)

          TextInput({ placeholder: '输入申请理由…', text: this._reason })
            .width('100%')
            .height(44)
            .fontSize(15)
            .fontColor(EmColors.ink)
            .placeholderColor(EmColors.muted)
            .backgroundColor(EmColors.bg)
            .borderRadius(10)
            .onChange((v: string) => {
              this._reason = v;
              // 实时写回会话草稿，返回重进可保留输入
              const session = emKit.sessions.get(this._sessionId);
              if (session !== null) {
                (session.data as ContactAddData).reason = v;
              }
            })
        }
        .width('100%')
        .padding(16)
        .backgroundColor(EmColors.surface)
        .borderRadius(14)

        Button('发送')
          .width('100%')
          .height(46)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(EmColors.surface)
          .backgroundColor(EmColors.brand)
          .borderRadius(12)
          .onClick(() => {
            this._handle.report({ kind: 'ok', value: this._reason });
          })
      }
      .width('100%')
      .height('100%')
      .padding(16)
      .backgroundColor(EmColors.bg)
    }
    .title('发送好友申请')
    .backgroundColor(EmColors.bg)
    .onReady((ctx: NavDestinationContext) => {
      const p = ctx.pathInfo.param as NavPageParam;
      this._handle = p.handle;
      this._sessionId = p.sessionId;
      // 恢复此前填写的草稿
      const session = emKit.sessions.get(p.sessionId);
      if (session !== null) {
        this._reason = (session.data as ContactAddData).reason;
      }
    })
    .onBackPressed(() => {
      this._handle.report({ kind: 'back', value: '' });
      return false;
    })
  }
}

@Builder
export function RequestComposePageBuilder() {
  RequestComposePage()
}
