// 群列表页（对齐设计稿翡翠绿主题）：展示当前用户已加入的全部群组

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import { Ops, Intents, Group, ConversationType, ConversationTapPayload, GroupLoadJoinedInput } from '../catalog/Catalog';
import { EmColors, emAvatarColor } from '../theme/EmTheme';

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
            .fontColor(EmColors.muted)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(EmColors.bg)
      } else {
        List({ space: 10 }) {
          ForEach(this._groups, (g: Group) => {
            ListItem() {
              Row({ space: 12 }) {
                Stack() {
                  Text('群')
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(EmColors.surface)
                }
                .width(44)
                .height(44)
                .borderRadius(12)
                .backgroundColor(emAvatarColor(g.groupId))

                Column({ space: 4 }) {
                  Text(g.name !== undefined && g.name.length > 0 ? g.name : g.groupId)
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(EmColors.ink)
                  Text('成员数：' + String(g.memberCount))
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
              .padding(14)
              .backgroundColor(EmColors.surface)
              .borderRadius(12)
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
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 16 })
        .backgroundColor(EmColors.bg)
      }
    }
    .title('我的群聊')
    .backgroundColor(EmColors.bg)
  }
}

@Builder
export function GroupListPageBuilder() {
  GroupListPage()
}
