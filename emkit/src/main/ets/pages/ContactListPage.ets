// 通讯录页（对齐设计稿翡翠绿主题）：
// - 顶部搜索框实时过滤好友列表
// - 「新的朋友」（琥珀橙圆角图标 + 未读红点）与「我的群聊」（翡翠绿圆角图标）入口
// - 好友列表：圆角彩色头像，点击发起单聊，长按弹出删除好友二次确认弹窗

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import {
  Ops,
  Intents,
  User,
  ContactRequest,
  ContactRequestStatus,
  ContactTapPayload,
  ContactRemoveInput,
} from '../catalog/Catalog';
import { EmColors, emAvatarColor, emAvatarInitial } from '../theme/EmTheme';

/**
 * ContactListPage — 通讯录组件（可嵌入宿主 Tab，也可独立推入）
 */
@Component
export struct ContactListPage {
  /** 点击好友申请入口回调 */
  onOpenRequests?: () => void = undefined;
  /** 点击群聊列表入口回调 */
  onOpenGroups?: () => void = undefined;
  /** 点击添加好友入口回调 */
  onAddContactTap?: () => void = undefined;
  /** 点击联系人回调 */
  onSelectContact?: (user: User) => void = undefined;

  @State private _contacts: User[] = [];
  @State private _pendingCount: number = 0;
  @State private _searchKeyword: string = '';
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

  /** 获取联系人显示名称 */
  private _displayName(user: User): string {
    if (user.nickname !== undefined && user.nickname.length > 0) {
      return user.nickname;
    }
    return user.userId;
  }

  /** 按搜索关键字过滤好友列表 */
  private _filteredContacts(): User[] {
    const kw = this._searchKeyword.trim().toLowerCase();
    if (kw.length === 0) {
      return this._contacts;
    }
    const result: User[] = [];
    for (let i = 0; i < this._contacts.length; i++) {
      const u = this._contacts[i];
      const nick = this._displayName(u).toLowerCase();
      const id = u.userId.toLowerCase();
      if (nick.indexOf(kw) >= 0 || id.indexOf(kw) >= 0) {
        result.push(u);
      }
    }
    return result;
  }

  /** 删除好友二次确认弹窗 */
  private _confirmRemoveContact(user: User): void {
    const name = this._displayName(user);
    AlertDialog.show({
      title: '删除好友',
      message: '确认将「' + name + '」从好友列表中移除？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        fontColor: EmColors.muted,
        action: (): void => {},
      },
      secondaryButton: {
        value: '确认删除',
        fontColor: EmColors.danger,
        action: (): void => {
          const remIn: ContactRemoveInput = { userId: user.userId };
          emKit.run(Ops.contactRemove, remIn).catch((): void => {});
        },
      },
    });
  }

  build() {
    Column() {
      // 顶部标题栏
      Row() {
        Text('通讯录')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(EmColors.ink)
        Blank()
        Button('添加好友')
          .fontSize(12)
          .fontColor(EmColors.surface)
          .backgroundColor(EmColors.brand)
          .height(32)
          .borderRadius(16)
          .padding({ left: 12, right: 12 })
          .onClick(() => {
            emKit.intents.emit(Intents.contactsAddTap, undefined);
            if (this.onAddContactTap !== undefined) {
              this.onAddContactTap();
            }
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })
      .backgroundColor(EmColors.surface)

      // 顶部搜索框
      Row({ space: 8 }) {
        Text('🔍')
          .fontSize(13)
          .fontColor(EmColors.muted)
        TextInput({ placeholder: '搜索联系人', text: this._searchKeyword })
          .layoutWeight(1)
          .height(36)
          .fontSize(14)
          .fontColor(EmColors.ink)
          .placeholderColor(EmColors.muted)
          .backgroundColor(Color.Transparent)
          .padding({ left: 0, right: 0 })
          .onChange((v: string) => {
            this._searchKeyword = v;
          })
        if (this._searchKeyword.length > 0) {
          Text('✕')
            .fontSize(13)
            .fontColor(EmColors.muted)
            .padding({ left: 6, right: 4 })
            .onClick(() => {
              this._searchKeyword = '';
            })
        }
      }
      .width('100%')
      .padding({ left: 12, right: 12 })
      .height(38)
      .backgroundColor(EmColors.bg)
      .borderRadius(10)
      .margin({ left: 16, right: 16, bottom: 10 })

      Divider().color(EmColors.line)

      // 固定彩色图标入口：新的朋友 & 我的群聊
      Column() {
        Row({ space: 12 }) {
          Stack() {
            Text('友')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(EmColors.surface)
          }
          .width(40)
          .height(40)
          .borderRadius(10)
          .backgroundColor(EmColors.amber)

          Column({ space: 2 }) {
            Text('新的朋友')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.ink)
            Text('查看并处理好友验证申请')
              .fontSize(12)
              .fontColor(EmColors.muted)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          if (this._pendingCount > 0) {
            Text(this._pendingCount > 99 ? '99+' : String(this._pendingCount))
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(EmColors.surface)
              .backgroundColor(EmColors.danger)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(10)
              .margin({ right: 4 })
          }
          Text('›')
            .fontSize(20)
            .fontColor(EmColors.muted)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .backgroundColor(EmColors.surface)
        .onClick(() => {
          emKit.intents.emit(Intents.contactListRequestsTap, undefined);
          if (this.onOpenRequests !== undefined) {
            this.onOpenRequests();
          }
        })

        Divider().color(EmColors.line).margin({ left: 68 })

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
            Text('我的群聊')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.ink)
            Text('已加入的全部群组')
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
          emKit.intents.emit(Intents.contactListGroupsTap, undefined);
          if (this.onOpenGroups !== undefined) {
            this.onOpenGroups();
          }
        })
      }
      .width('100%')
      .backgroundColor(EmColors.surface)

      // 分组提示条
      Row() {
        Text('好友列表 (' + String(this._filteredContacts().length) + ')')
          .fontSize(12)
          .fontColor(EmColors.muted)
        Blank()
        Text('长按可删除')
          .fontSize(11)
          .fontColor(EmColors.muted)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 6 })
      .backgroundColor(EmColors.bg)

      // 好友列表
      if (this._filteredContacts().length === 0) {
        Column({ space: 6 }) {
          Text(this._searchKeyword.trim().length > 0 ? '未找到匹配联系人' : '暂无好友')
            .fontSize(15)
            .fontColor(EmColors.muted)
          if (this._searchKeyword.trim().length === 0) {
            Text('点击右上角「添加好友」搜索并添加联系人')
              .fontSize(12)
              .fontColor(EmColors.muted)
          }
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(EmColors.bg)
      } else {
        List() {
          ForEach(this._filteredContacts(), (user: User) => {
            ListItem() {
              Row({ space: 12 }) {
                Stack() {
                  Text(emAvatarInitial(this._displayName(user)))
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(EmColors.surface)
                }
                .width(42)
                .height(42)
                .borderRadius(11)
                .backgroundColor(emAvatarColor(user.userId))

                Column({ space: 3 }) {
                  Text(this._displayName(user))
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(EmColors.ink)
                    .maxLines(1)
                  Text('@' + user.userId)
                    .fontSize(12)
                    .fontColor(EmColors.muted)
                    .maxLines(1)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 11, bottom: 11 })
              .backgroundColor(EmColors.surface)
              .onClick(() => {
                const payload: ContactTapPayload = { userId: user.userId };
                emKit.intents.emit(Intents.contactTap, payload);
                if (this.onSelectContact !== undefined) {
                  this.onSelectContact(user);
                }
              })
              .gesture(
                LongPressGesture({ repeat: false })
                  .onAction(() => {
                    this._confirmRemoveContact(user);
                  })
              )
            }
          }, (u: User): string => u.userId)
        }
        .divider({ strokeWidth: 0.5, color: EmColors.line, startMargin: 70, endMargin: 16 })
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(EmColors.bg)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(EmColors.surface)
  }
}
