// 用户详情页（对齐设计稿翡翠绿主题，严格保留 NavDestination 流程步骤契约）

import { NavHandle, NavPageParam } from '../core/NavAdapter';
import { emKit } from '../core/EmKit';
import { ContactAddData } from '../scenario/ContactAddData';
import { EmColors, emAvatarColor, emAvatarInitial } from '../theme/EmTheme';

/**
 * UserProfilePage — 展示用户详情与「加好友」主操作（NavDestination）
 */
@Component
export struct UserProfilePage {
  private _handle: NavHandle = new NavHandle();
  @State private _userId: string = '';

  build() {
    NavDestination() {
      Column({ space: 20 }) {
        Column({ space: 12 }) {
          Stack() {
            Text(emAvatarInitial(this._userId))
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor(EmColors.surface)
          }
          .width(68)
          .height(68)
          .borderRadius(16)
          .backgroundColor(emAvatarColor(this._userId))

          Text(this._userId)
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor(EmColors.ink)

          Text('用户 ID：' + this._userId)
            .fontSize(13)
            .fontColor(EmColors.muted)
        }
        .width('100%')
        .padding(24)
        .backgroundColor(EmColors.surface)
        .borderRadius(14)

        Button('加好友')
          .width('100%')
          .height(46)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(EmColors.surface)
          .backgroundColor(EmColors.brand)
          .borderRadius(12)
          .onClick(() => {
            this._handle.report({ kind: 'ok', value: '' });
          })
      }
      .width('100%')
      .height('100%')
      .padding(16)
      .backgroundColor(EmColors.bg)
    }
    .title('用户详情')
    .backgroundColor(EmColors.bg)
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
      // 返回检测集中在适配层/页面 onBackPressed 单一入口
      this._handle.report({ kind: 'back', value: '' });
      return false;
    })
  }
}

@Builder
export function UserProfilePageBuilder() {
  UserProfilePage()
}
