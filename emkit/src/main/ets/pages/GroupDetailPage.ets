// 群详情页：展示群信息、群成员入口、退出/解散群聊等操作（NavDestination，不使用 @Entry）

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import {
  Ops,
  Intents,
  Group,
  GroupDetailMembersTapPayload,
  GroupFetchInfoInput,
  GroupDestroyInput,
  GroupLeaveInput,
} from '../catalog/Catalog';
import { GroupPageParam } from './PageParams';

/**
 * GroupDetailPage — 群详情页（NavDestination）
 */
@Component
export struct GroupDetailPage {
  @State private _groupId: string = '';
  @State private _group: Group | null = null;

  private _loadGroup(groupId: string): void {
    this._groupId = groupId;
    const cached = emKitSdk.dataLayer.getGroup(groupId);
    if (cached !== undefined) {
      this._group = cached;
    }
    const fetchIn: GroupFetchInfoInput = { groupId: groupId };
    emKit.run(Ops.groupFetchInfo, fetchIn)
      .then((res) => {
        this._group = res.group;
      })
      .catch((): void => {});
  }

  build() {
    NavDestination() {
      Column({ space: 16 }) {
        Column({ space: 6 }) {
          Text(this._group?.name ?? this._groupId)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor('#111827')
          Text('群 ID: ' + this._groupId)
            .fontSize(13)
            .fontColor('#6B7280')
          if (this._group?.description !== undefined && this._group.description.length > 0) {
            Text('简介: ' + this._group.description)
              .fontSize(14)
              .fontColor('#374151')
          }
          Text('成员数: ' + String(this._group?.memberCount ?? 0))
            .fontSize(14)
            .fontColor('#374151')
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding(16)
        .backgroundColor('#FFFFFF')
        .borderRadius(12)

        Button('查看群成员')
          .width('100%')
          .onClick(() => {
            const payload: GroupDetailMembersTapPayload = { groupId: this._groupId };
            emKit.intents.emit(Intents.groupDetailMembersTap, payload);
          })

        if (this._group !== null && this._group.ownerId === emKitSdk.currentUserId) {
          Button('解散群聊')
            .width('100%')
            .backgroundColor('#EF4444')
            .onClick(() => {
              const destroyIn: GroupDestroyInput = { groupId: this._groupId };
              emKit.run(Ops.groupDestroy, destroyIn).catch((): void => {});
            })
        } else {
          Button('退出群聊')
            .width('100%')
            .backgroundColor('#EF4444')
            .onClick(() => {
              const leaveIn: GroupLeaveInput = { groupId: this._groupId };
              emKit.run(Ops.groupLeave, leaveIn).catch((): void => {});
            })
        }
      }
      .width('100%')
      .height('100%')
      .padding(16)
      .backgroundColor('#F3F4F6')
    }
    .title('群详情')
    .onReady((ctx: NavDestinationContext) => {
      const p = ctx.pathInfo.param as GroupPageParam;
      if (p !== undefined && p !== null) {
        this._loadGroup(p.groupId);
      }
    })
  }
}

@Builder
export function GroupDetailPageBuilder() {
  GroupDetailPage()
}
