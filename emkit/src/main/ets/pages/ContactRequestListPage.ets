// 好友申请列表页（对齐设计稿翡翠绿主题）：
// - 纯白圆角卡片展示每条好友验证申请
// - 完整展示验证附言（不截断）
// - 待处理直接展示翡翠绿「同意」与灰底「拒绝」按钮

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import {
  Ops,
  ContactRequest,
  ContactRequestStatus,
  ContactAcceptRequestInput,
  ContactDeclineRequestInput,
} from '../catalog/Catalog';
import { EmColors, emAvatarColor, emAvatarInitial, emFormatTime } from '../theme/EmTheme';

/**
 * ContactRequestListPage — 好友申请列表（NavDestination）
 */
@Component
export struct ContactRequestListPage {
  @State private _requests: ContactRequest[] = [];
  private _unsub: (() => void) | null = null;

  aboutToAppear(): void {
    this._unsub = emKitSdk.dataLayer.subscribeContactRequests((items: ContactRequest[]): void => {
      this._requests = items;
    });
  }

  aboutToDisappear(): void {
    if (this._unsub !== null) {
      this._unsub();
      this._unsub = null;
    }
  }

  /** 获取申请人展示名称 */
  private _displayName(req: ContactRequest): string {
    if (req.nickname !== undefined && req.nickname.length > 0) {
      return req.nickname;
    }
    return req.userId;
  }

  build() {
    NavDestination() {
      if (this._requests.length === 0) {
        Column({ space: 8 }) {
          Text('暂无新的朋友申请')
            .fontSize(15)
            .fontColor(EmColors.muted)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(EmColors.bg)
      } else {
        List({ space: 10 }) {
          ForEach(this._requests, (req: ContactRequest) => {
            ListItem() {
              Column({ space: 10 }) {
                Row({ space: 12 }) {
                  // 彩色圆角头像
                  Stack() {
                    Text(emAvatarInitial(this._displayName(req)))
                      .fontSize(16)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(EmColors.surface)
                  }
                  .width(44)
                  .height(44)
                  .borderRadius(12)
                  .backgroundColor(emAvatarColor(req.userId))

                  Column({ space: 3 }) {
                    Row() {
                      Text(this._displayName(req))
                        .fontSize(16)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(EmColors.ink)
                        .layoutWeight(1)
                      if (req.timestamp > 0) {
                        Text(emFormatTime(req.timestamp))
                          .fontSize(11)
                          .fontColor(EmColors.muted)
                      }
                    }
                    .width('100%')

                    Text('@' + req.userId)
                      .fontSize(12)
                      .fontColor(EmColors.muted)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                }
                .width('100%')

                // 完整附言展示区（不截断）
                Row() {
                  Text('附言：' + (req.reason !== undefined && req.reason.length > 0 ? req.reason : '请求添加你为好友'))
                    .fontSize(13)
                    .fontColor(EmColors.ink)
                    .lineHeight(19)
                }
                .width('100%')
                .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                .backgroundColor(EmColors.bg)
                .borderRadius(8)

                // 操作区：直接展示同意/拒绝按钮或已处理状态
                Row({ space: 10 }) {
                  Blank()
                  if (req.status === ContactRequestStatus.Pending) {
                    Button('拒绝')
                      .height(34)
                      .fontSize(13)
                      .fontColor(EmColors.ink)
                      .backgroundColor(EmColors.bg)
                      .borderRadius(17)
                      .padding({ left: 18, right: 18 })
                      .onClick(() => {
                        const declineIn: ContactDeclineRequestInput = { userId: req.userId };
                        emKit.run(Ops.contactDeclineRequest, declineIn).catch((): void => {});
                      })
                    Button('同意')
                      .height(34)
                      .fontSize(13)
                      .fontColor(EmColors.surface)
                      .backgroundColor(EmColors.brand)
                      .borderRadius(17)
                      .padding({ left: 18, right: 18 })
                      .onClick(() => {
                        const acceptIn: ContactAcceptRequestInput = { userId: req.userId };
                        emKit.run(Ops.contactAcceptRequest, acceptIn).catch((): void => {});
                      })
                  } else {
                    Text(req.status === ContactRequestStatus.Accepted ? '已同意' : '已拒绝')
                      .fontSize(12)
                      .fontColor(req.status === ContactRequestStatus.Accepted ? EmColors.brand : EmColors.muted)
                      .backgroundColor(req.status === ContactRequestStatus.Accepted ? EmColors.brandSoft : EmColors.bg)
                      .padding({ left: 12, right: 12, top: 5, bottom: 5 })
                      .borderRadius(14)
                  }
                }
                .width('100%')
              }
              .width('100%')
              .padding(14)
              .backgroundColor(EmColors.surface)
              .borderRadius(12)
            }
          }, (r: ContactRequest): string => r.userId)
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 16 })
        .backgroundColor(EmColors.bg)
      }
    }
    .title('新的朋友')
    .backgroundColor(EmColors.bg)
  }
}

@Builder
export function ContactRequestListPageBuilder() {
  ContactRequestListPage()
}
