// 发起聊天页（对齐设计稿翡翠绿主题）：输入用户 ID 或从好友列表选择发起单聊，支持发起群聊入口

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import { Intents, User, NewChatContactTapPayload } from '../catalog/Catalog';
import { EmColors, emAvatarColor, emAvatarInitial } from '../theme/EmTheme';

/**
 * NewChatPage — 发起聊天页（NavDestination）
 */
@Component
export struct NewChatPage {
  @State private _targetUserId: string = '';
  @State private _contacts: User[] = [];
  private _unsub: (() => void) | null = null;

  aboutToAppear(): void {
    this._unsub = emKitSdk.dataLayer.subscribeContacts((items: User[]): void => {
      this._contacts = items;
    });
  }

  aboutToDisappear(): void {
    if (this._unsub !== null) {
      this._unsub();
      this._unsub = null;
    }
  }

  private _displayName(u: User): string {
    if (u.nickname !== undefined && u.nickname.length > 0) {
      return u.nickname;
    }
    return u.userId;
  }

  build() {
    NavDestination() {
      Column({ space: 12 }) {
        // 输入用户 ID 快捷单聊
        Row({ space: 8 }) {
          TextInput({ placeholder: '输入对方用户 ID 发起单聊', text: this._targetUserId })
            .layoutWeight(1)
            .height(40)
            .fontSize(14)
            .fontColor(EmColors.ink)
            .placeholderColor(EmColors.muted)
            .backgroundColor(EmColors.bg)
            .borderRadius(10)
            .onChange((v: string) => {
              this._targetUserId = v;
            })
            .onSubmit(() => {
              const uid = this._targetUserId.trim();
              if (uid.length > 0) {
                const payload: NewChatContactTapPayload = { userId: uid };
                emKit.intents.emit(Intents.newChatContactTap, payload);
              }
            })

          Button('发起单聊')
            .height(40)
            .fontSize(14)
            .fontColor(EmColors.surface)
            .backgroundColor(EmColors.brand)
            .borderRadius(10)
            .onClick(() => {
              const uid = this._targetUserId.trim();
              if (uid.length > 0) {
                const payload: NewChatContactTapPayload = { userId: uid };
                emKit.intents.emit(Intents.newChatContactTap, payload);
              }
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .backgroundColor(EmColors.surface)

        // 发起群聊入口卡片
        Row({ space: 12 }) {
          Stack() {
            Text('群')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(EmColors.surface)
          }
          .width(40)
          .height(40)
          .borderRadius(10)
          .backgroundColor(EmColors.brand)

          Column({ space: 2 }) {
            Text('发起群聊')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.ink)
            Text('选择好友并设置群名称')
              .fontSize(12)
              .fontColor(EmColors.muted)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Text('›')
            .fontSize(20)
            .fontColor(EmColors.muted)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .backgroundColor(EmColors.surface)
        .onClick(() => {
          emKit.intents.emit(Intents.newChatCreateGroupTap, undefined);
        })

        // 好友列表
        List() {
          ForEach(this._contacts, (u: User) => {
            ListItem() {
              Row({ space: 12 }) {
                Stack() {
                  Text(emAvatarInitial(this._displayName(u)))
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(EmColors.surface)
                }
                .width(40)
                .height(40)
                .borderRadius(10)
                .backgroundColor(emAvatarColor(u.userId))

                Column({ space: 2 }) {
                  Text(this._displayName(u))
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(EmColors.ink)
                  Text('@' + u.userId)
                    .fontSize(12)
                    .fontColor(EmColors.muted)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 11, bottom: 11 })
              .backgroundColor(EmColors.surface)
              .onClick(() => {
                const payload: NewChatContactTapPayload = { userId: u.userId };
                emKit.intents.emit(Intents.newChatContactTap, payload);
              })
            }
          }, (u: User): string => u.userId)
        }
        .divider({ strokeWidth: 0.5, color: EmColors.line, startMargin: 68, endMargin: 16 })
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(EmColors.bg)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(EmColors.bg)
    }
    .title('发起聊天')
    .backgroundColor(EmColors.bg)
  }
}

@Builder
export function NewChatPageBuilder() {
  NewChatPage()
}
