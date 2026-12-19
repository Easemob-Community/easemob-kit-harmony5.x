// 群列表页：展示当前用户已加入的全部群组

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import { Ops, Intents, Group, ConversationType, ConversationTapPayload, GroupLoadJoinedInput } from '../catalog/Catalog';

/**
 * GroupListPage — 群列表（NavDestination）
 */
@Component
export struct GroupListPage {
  @State private _groups: Group[] = [];
  private _unsub: (() => void) | null = null;

  aboutToAppear(): void {
    this._unsub = emKitSdk.dataLayer.subscribeGroups((items: Group[]): void => {
      this._groups = items;
    });
    const loadIn: GroupLoadJoinedInput = {};
    emKit.run(Ops.groupLoadJoined, loadIn).catch((): void => {});
  }

  aboutToDisappear(): void {
    if (this._unsub !== null) {
      this._unsub();
      this._unsub = null;
    }
  }

  build() {
    NavDestination() {
      if (this._groups.length === 0) {
        Column() {
          Text('暂未加入任何群组')
            .fontSize(15)
            .fontColor('#9CA3AF')
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this._groups, (g: Group) => {
            ListItem() {
              Row({ space: 12 }) {
                Stack() {
                  Text('群')
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#FFFFFF')
                }
                .width(40)
                .height(40)
                .borderRadius(20)
                .backgroundColor('#10B981')

                Column({ space: 4 }) {
                  Text(g.name ?? g.groupId)
                    .fontSize(16)
                    .fontColor('#111827')
                  Text('成员数: ' + String(g.memberCount))
                    .fontSize(12)
                    .fontColor('#6B7280')
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 12, bottom: 12 })
              .onClick(() => {
                const payload: ConversationTapPayload = {
                  conversationId: g.groupId,
                  type: ConversationType.Group,
                };
                emKit.intents.emit(Intents.conversationTap, payload);
              })
            }
          }, (g: Group): string => g.groupId)
        }
        .divider({ strokeWidth: 0.5, color: '#F3F4F6' })
        .width('100%')
        .height('100%')
      }
    }
    .title('我的群聊')
  }
}

@Builder
export function GroupListPageBuilder() {
  GroupListPage()
}
