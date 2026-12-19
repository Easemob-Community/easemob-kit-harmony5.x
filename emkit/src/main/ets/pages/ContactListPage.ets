// 通讯录页：好友申请入口、群聊入口、联系人列表、添加好友入口

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import {
  Ops,
  Intents,
  User,
  ContactRequest,
  ContactRequestStatus,
  ContactTapPayload,
  ContactSendRequestInput,
} from '../catalog/Catalog';

/**
 * ContactListPage — 通讯录组件（可嵌入宿主 Tab，也可独立推入）
 */
@Component
export struct ContactListPage {
  /** 点击好友申请入口回调 */
  onOpenRequests?: () => void = undefined;
  /** 点击群聊列表入口回调 */
  onOpenGroups?: () => void = undefined;
  /** 点击联系人回调 */
  onSelectContact?: (user: User) => void = undefined;

  @State private _contacts: User[] = [];
  @State private _pendingCount: number = 0;
  @State private _addUserId: string = '';
  @State private _showAddBar: boolean = false;
  private _unsubContacts: (() => void) | null = null;
  private _unsubRequests: (() => void) | null = null;

  aboutToAppear(): void {
    this._unsubContacts = emKitSdk.dataLayer.subscribeContacts((items: User[]): void => {
      this._contacts = items;
    });
    this._unsubRequests = emKitSdk.dataLayer.subscribeContactRequests((reqs: ContactRequest[]): void => {
      let cnt = 0;
      for (let i = 0; i < reqs.length; i++) {
        if (reqs[i].status === ContactRequestStatus.Pending) {
          cnt++;
        }
      }
      this._pendingCount = cnt;
    });
    emKit.run(Ops.contactLoadList, undefined).catch((): void => {});
  }

  aboutToDisappear(): void {
    if (this._unsubContacts !== null) {
      this._unsubContacts();
      this._unsubContacts = null;
    }
    if (this._unsubRequests !== null) {
      this._unsubRequests();
      this._unsubRequests = null;
    }
  }

  build() {
    Column() {
      // 顶部标题栏
      Row() {
        Text('通讯录')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
        Blank()
        Button('添加好友')
          .fontSize(13)
          .height(32)
          .onClick(() => {
            this._showAddBar = !this._showAddBar;
            emKit.intents.emit(Intents.contactsAddTap, undefined);
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .backgroundColor('#FFFFFF')

      if (this._showAddBar) {
        Row({ space: 8 }) {
          TextInput({ placeholder: '输入对方用户 ID', text: this._addUserId })
            .layoutWeight(1)
            .height(36)
            .onChange((v: string) => {
              this._addUserId = v;
            })
          Button('发送申请')
            .height(36)
            .fontSize(13)
            .onClick(() => {
              const uid = this._addUserId.trim();
              if (uid.length > 0) {
                const reqIn: ContactSendRequestInput = { userId: uid, reason: '你好，请求添加好友' };
                emKit.run(Ops.contactSendRequest, reqIn).catch((): void => {});
                this._addUserId = '';
                this._showAddBar = false;
              }
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        .backgroundColor('#F9FAFB')
      }

      Divider().color('#E5E7EB')

      // 固定入口：好友申请与群聊
      Row() {
        Text('好友申请')
          .fontSize(16)
          .fontColor('#111827')
        Blank()
        if (this._pendingCount > 0) {
          Text(String(this._pendingCount))
            .fontSize(12)
            .fontColor('#FFFFFF')
            .backgroundColor('#EF4444')
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(10)
            .margin({ right: 8 })
        }
        Text('>')
          .fontSize(16)
          .fontColor('#9CA3AF')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 14 })
      .onClick(() => {
        emKit.intents.emit(Intents.contactListRequestsTap, undefined);
        if (this.onOpenRequests !== undefined) {
          this.onOpenRequests();
        }
      })

      Divider().color('#F3F4F6')

      Row() {
        Text('我的群聊')
          .fontSize(16)
          .fontColor('#111827')
        Blank()
        Text('>')
          .fontSize(16)
          .fontColor('#9CA3AF')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 14 })
      .onClick(() => {
        emKit.intents.emit(Intents.contactListGroupsTap, undefined);
        if (this.onOpenGroups !== undefined) {
          this.onOpenGroups();
        }
      })

      Divider().strokeWidth(6).color('#F3F4F6')

      // 联系人列表
      if (this._contacts.length === 0) {
        Column() {
          Text('暂无联系人')
            .fontSize(15)
            .fontColor('#9CA3AF')
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this._contacts, (user: User) => {
            ListItem() {
              Row({ space: 12 }) {
                Stack() {
                  Text(user.userId.slice(0, 1).toUpperCase())
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#FFFFFF')
                }
                .width(40)
                .height(40)
                .borderRadius(20)
                .backgroundColor('#3B82F6')

                Column({ space: 2 }) {
                  Text(user.nickname !== undefined && user.nickname.length > 0 ? user.nickname : user.userId)
                    .fontSize(16)
                    .fontColor('#111827')
                  if (user.nickname !== undefined && user.nickname.length > 0) {
                    Text(user.userId)
                      .fontSize(12)
                      .fontColor('#6B7280')
                  }
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 12, bottom: 12 })
              .onClick(() => {
                const payload: ContactTapPayload = { userId: user.userId };
                emKit.intents.emit(Intents.contactTap, payload);
                if (this.onSelectContact !== undefined) {
                  this.onSelectContact(user);
                }
              })
            }
          }, (u: User): string => u.userId)
        }
        .divider({ strokeWidth: 0.5, color: '#F3F4F6', startMargin: 68, endMargin: 16 })
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }
}
