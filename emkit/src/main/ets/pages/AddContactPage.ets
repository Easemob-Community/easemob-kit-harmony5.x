// 添加好友页（对接 Ops.contactSearchUser 真模糊搜索 + 附言发送好友申请）
// 遵循分层边界：UIKit 只调用 Ops.contactSearchUser，由宿主 Demo 覆盖对接 server-demo /api/users/search。

import { emKit } from '../core/EmKit';
import {
  Ops,
  User,
  ContactSearchUserInput,
  ContactSendRequestInput,
} from '../catalog/Catalog';
import { EmColors, emAvatarColor, emAvatarInitial } from '../theme/EmTheme';

/**
 * AddContactPage — 搜索用户并附言发送好友申请（NavDestination）
 */
@Component
export struct AddContactPage {
  @State private _keyword: string = '';
  @State private _searching: boolean = false;
  @State private _hasSearched: boolean = false;
  @State private _results: User[] = [];
  @State private _selectedUser: User | null = null;
  @State private _reason: string = '你好，请求添加你为好友';
  @State private _sending: boolean = false;
  @State private _sentIds: string[] = [];
  @State private _statusHint: string = '';

  /** 执行用户搜索（走 Ops.contactSearchUser，可被宿主覆盖为真模糊搜索） */
  private async _doSearch(): Promise<void> {
    const kw = this._keyword.trim();
    if (kw.length === 0) {
      this._results = [];
      this._hasSearched = false;
      this._statusHint = '请输入用户名或昵称关键字';
      return;
    }
    this._searching = true;
    this._statusHint = '';
    this._selectedUser = null;
    try {
      const searchIn: ContactSearchUserInput = { keyword: kw };
      const out = await emKit.run(Ops.contactSearchUser, searchIn);
      this._results = out.items;
      this._hasSearched = true;
    } catch (e) {
      const msg = (e instanceof Error) ? e.message : '搜索失败，请稍后重试';
      this._statusHint = msg;
      this._results = [];
    } finally {
      this._searching = false;
    }
  }

  /** 向选中用户发送带附言的好友申请 */
  private async _sendRequest(target: User): Promise<void> {
    if (this._sending) {
      return;
    }
    this._sending = true;
    this._statusHint = '';
    try {
      const reqIn: ContactSendRequestInput = {
        userId: target.userId,
        reason: this._reason.trim().length > 0 ? this._reason.trim() : '你好，请求添加你为好友',
      };
      await emKit.run(Ops.contactSendRequest, reqIn);
      const nextSent = this._sentIds.slice();
      if (nextSent.indexOf(target.userId) < 0) {
        nextSent.push(target.userId);
      }
      this._sentIds = nextSent;
      this._selectedUser = null;
      this._statusHint = '已向 ' + this._displayName(target) + ' 发送好友申请';
    } catch (e) {
      const msg = (e instanceof Error) ? e.message : '发送申请失败';
      this._statusHint = msg;
    } finally {
      this._sending = false;
    }
  }

  /** 获取用户显示名 */
  private _displayName(u: User): string {
    if (u.nickname !== undefined && u.nickname.length > 0) {
      return u.nickname;
    }
    return u.userId;
  }

  /** 判断是否已向该用户发送申请 */
  private _isSent(userId: string): boolean {
    return this._sentIds.indexOf(userId) >= 0;
  }

  build() {
    NavDestination() {
      Column() {
        // 顶部搜索卡片
        Row({ space: 10 }) {
          Row({ space: 8 }) {
            Text('🔍')
              .fontSize(14)
              .fontColor(EmColors.muted)
            TextInput({ placeholder: '输入用户名或昵称搜索', text: this._keyword })
              .layoutWeight(1)
              .height(38)
              .fontSize(14)
              .fontColor(EmColors.ink)
              .placeholderColor(EmColors.muted)
              .backgroundColor(Color.Transparent)
              .padding({ left: 0, right: 0 })
              .onChange((v: string) => {
                this._keyword = v;
              })
              .onSubmit(() => {
                this._doSearch();
              })
          }
          .layoutWeight(1)
          .height(40)
          .padding({ left: 12, right: 12 })
          .backgroundColor(EmColors.bg)
          .borderRadius(10)

          Button(this._searching ? '搜索中' : '搜索')
            .height(40)
            .fontSize(14)
            .fontColor(EmColors.surface)
            .backgroundColor(EmColors.brand)
            .borderRadius(10)
            .enabled(!this._searching)
            .onClick(() => {
              this._doSearch();
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .backgroundColor(EmColors.surface)

        Divider().color(EmColors.line)

        // 状态反馈提示条
        if (this._statusHint.length > 0) {
          Row() {
            Text(this._statusHint)
              .fontSize(13)
              .fontColor(EmColors.brand)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .backgroundColor(EmColors.brandSoft)
        }

        // 选中用户的验证附言卡片
        if (this._selectedUser !== null) {
          Column({ space: 10 }) {
            Row({ space: 10 }) {
              Stack() {
                Text(emAvatarInitial(this._displayName(this._selectedUser)))
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(EmColors.surface)
              }
              .width(38)
              .height(38)
              .borderRadius(10)
              .backgroundColor(emAvatarColor(this._selectedUser.userId))

              Column({ space: 2 }) {
                Text('添加 ' + this._displayName(this._selectedUser))
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(EmColors.ink)
                Text('@' + this._selectedUser.userId)
                  .fontSize(12)
                  .fontColor(EmColors.muted)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Text('取消')
                .fontSize(13)
                .fontColor(EmColors.muted)
                .onClick(() => {
                  this._selectedUser = null;
                })
            }
            .width('100%')

            TextInput({ placeholder: '填写验证附言', text: this._reason })
              .width('100%')
              .height(40)
              .fontSize(14)
              .fontColor(EmColors.ink)
              .backgroundColor(EmColors.bg)
              .borderRadius(8)
              .onChange((v: string) => {
                this._reason = v;
              })

            Button(this._sending ? '发送中…' : '发送好友申请')
              .width('100%')
              .height(42)
              .fontSize(15)
              .fontColor(EmColors.surface)
              .backgroundColor(EmColors.brand)
              .borderRadius(10)
              .enabled(!this._sending)
              .onClick(() => {
                if (this._selectedUser !== null) {
                  this._sendRequest(this._selectedUser);
                }
              })
          }
          .width('100%')
          .padding(14)
          .backgroundColor(EmColors.surface)
          .borderRadius(12)
          .margin({ left: 16, right: 16, top: 12 })
          .border({ width: 1, color: EmColors.brandTint })
        }

        // 搜索结果列表
        if (this._results.length === 0) {
          Column({ space: 8 }) {
            Text(this._hasSearched ? '未找到相关用户' : '输入用户名或昵称关键字搜索好友')
              .fontSize(14)
              .fontColor(EmColors.muted)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          List({ space: 10 }) {
            ForEach(this._results, (user: User) => {
              ListItem() {
                Row({ space: 12 }) {
                  Stack() {
                    Text(emAvatarInitial(this._displayName(user)))
                      .fontSize(16)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(EmColors.surface)
                  }
                  .width(44)
                  .height(44)
                  .borderRadius(12)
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

                  if (this._isSent(user.userId)) {
                    Text('已发送')
                      .fontSize(12)
                      .fontColor(EmColors.muted)
                      .backgroundColor(EmColors.bg)
                      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                      .borderRadius(14)
                  } else {
                    Button('添加')
                      .height(32)
                      .fontSize(13)
                      .fontColor(EmColors.surface)
                      .backgroundColor(EmColors.brand)
                      .borderRadius(16)
                      .padding({ left: 14, right: 14 })
                      .onClick(() => {
                        this._selectedUser = user;
                      })
                  }
                }
                .width('100%')
                .padding(14)
                .backgroundColor(EmColors.surface)
                .borderRadius(12)
              }
            }, (u: User): string => u.userId)
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 16, right: 16, top: 12, bottom: 16 })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(EmColors.bg)
    }
    .title('添加好友')
    .backgroundColor(EmColors.bg)
  }
}

@Builder
export function AddContactPageBuilder() {
  AddContactPage()
}
