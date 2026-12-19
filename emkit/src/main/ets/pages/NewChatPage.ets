// 发起聊天页：搜索用户 ID 或从联系人列表选择发起单聊，支持新建群聊入口

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import { Intents, User, NewChatContactTapPayload } from '../catalog/Catalog';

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

  build() {
    NavDestination() {
      Column({ space: 12 }) {
        Row({ space: 8 }) {
          TextInput({ placeholder: '输入对方用户 ID 发起单聊', text: this._targetUserId })
            .layoutWeight(1)
            .height(40)
            .onChange((v: string) => {
              this._targetUserId = v;
            })
          Button('发起聊天')
            .height(40)
            .onClick(() => {
              const uid = this._targetUserId.trim();
              if (uid.length > 0) {
                const payload: NewChatContactTapPayload = { userId: uid };
                emKit.intents.emit(Intents.newChatContactTap, payload);
              }
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12 })

        Button('新建群聊')
          .width('92%')
          .onClick(() => {
            emKit.intents.emit(Intents.newChatCreateGroupTap, undefined);
          })

        Divider().color('#E5E7EB')

        List() {
          ForEach(this._contacts, (u: User) => {
            ListItem() {
              Row() {
                Text(u.nickname ?? u.userId)
                  .fontSize(16)
                  .fontColor('#111827')
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 12, bottom: 12 })
              .onClick(() => {
                const payload: NewChatContactTapPayload = { userId: u.userId };
                emKit.intents.emit(Intents.newChatContactTap, payload);
              })
            }
          }, (u: User): string => u.userId)
        }
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
    }
    .title('发起聊天')
  }
}

@Builder
export function NewChatPageBuilder() {
  NewChatPage()
}
