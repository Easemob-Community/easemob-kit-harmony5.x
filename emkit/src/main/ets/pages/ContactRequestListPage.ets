// 好友申请列表页：展示收到的好友申请并支持同意/拒绝

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import {
  Ops,
  ContactRequest,
  ContactRequestStatus,
  ContactAcceptRequestInput,
  ContactDeclineRequestInput,
} from '../catalog/Catalog';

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

  build() {
    NavDestination() {
      if (this._requests.length === 0) {
        Column() {
          Text('暂无好友申请')
            .fontSize(15)
            .fontColor('#9CA3AF')
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this._requests, (req: ContactRequest) => {
            ListItem() {
              Row({ space: 12 }) {
                Column({ space: 4 }) {
                  Text(req.nickname ?? req.userId)
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#111827')
                  Text(req.reason ?? '请求添加你为好友')
                    .fontSize(13)
                    .fontColor('#6B7280')
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                if (req.status === ContactRequestStatus.Pending) {
                  Button('同意')
                    .height(32)
                    .fontSize(13)
                    .onClick(() => {
                      const acceptIn: ContactAcceptRequestInput = { userId: req.userId };
                      emKit.run(Ops.contactAcceptRequest, acceptIn).catch((): void => {});
                    })
                  Button('拒绝')
                    .height(32)
                    .fontSize(13)
                    .backgroundColor('#9CA3AF')
                    .onClick(() => {
                      const declineIn: ContactDeclineRequestInput = { userId: req.userId };
                      emKit.run(Ops.contactDeclineRequest, declineIn).catch((): void => {});
                    })
                } else {
                  Text(req.status === ContactRequestStatus.Accepted ? '已同意' : '已拒绝')
                    .fontSize(13)
                    .fontColor('#6B7280')
                }
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 12, bottom: 12 })
            }
          }, (r: ContactRequest): string => r.userId)
        }
        .divider({ strokeWidth: 0.5, color: '#F3F4F6' })
        .width('100%')
        .height('100%')
      }
    }
    .title('好友申请')
  }
}

@Builder
export function ContactRequestListPageBuilder() {
  ContactRequestListPage()
}
