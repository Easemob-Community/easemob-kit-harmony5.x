// 群成员列表页（对齐设计稿翡翠绿主题）：展示成员彩色头像与角色标签，点击触发 groupMember.tap

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import {
  Ops,
  Intents,
  GroupMember,
  GroupMemberRole,
  GroupMemberTapPayload,
  GroupLoadMembersInput,
} from '../catalog/Catalog';
import { GroupPageParam } from './PageParams';
import { EmColors, emAvatarColor, emAvatarInitial } from '../theme/EmTheme';

/**
 * GroupMemberListPage — 群成员列表（NavDestination）
 */
@Component
export struct GroupMemberListPage {
  @State private _groupId: string = '';
  @State private _members: GroupMember[] = [];
  private _unsub: (() => void) | null = null;

  private _loadMembers(groupId: string): void {
    this._groupId = groupId;
    if (this._unsub !== null) {
      this._unsub();
    }
    this._unsub = emKitSdk.dataLayer.subscribeGroupMembers(groupId, (items: GroupMember[]): void => {
      this._members = items;
    });
    const loadIn: GroupLoadMembersInput = { groupId: groupId };
    emKit.run(Ops.groupLoadMembers, loadIn).catch((): void => {});
  }

  aboutToDisappear(): void {
    if (this._unsub !== null) {
      this._unsub();
      this._unsub = null;
    }
  }

  private _roleText(role: GroupMemberRole): string {
    if (role === GroupMemberRole.Owner) {
      return '群主';
    }
    if (role === GroupMemberRole.Admin) {
      return '管理员';
    }
    return '成员';
  }

  build() {
    NavDestination() {
      List() {
        ForEach(this._members, (m: GroupMember) => {
          ListItem() {
            Row({ space: 12 }) {
              Stack() {
                Text(emAvatarInitial(m.userId))
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(EmColors.surface)
              }
              .width(40)
              .height(40)
              .borderRadius(10)
              .backgroundColor(emAvatarColor(m.userId))

              Text(m.userId)
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(EmColors.ink)
                .layoutWeight(1)

              Text(this._roleText(m.role))
                .fontSize(12)
                .fontColor(m.role === GroupMemberRole.Owner ? EmColors.amber : (m.role === GroupMemberRole.Admin ? EmColors.brand : EmColors.muted))
                .backgroundColor(m.role === GroupMemberRole.Owner ? '#FEF3E2' : (m.role === GroupMemberRole.Admin ? EmColors.brandSoft : EmColors.bg))
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(6)
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 12 })
            .backgroundColor(EmColors.surface)
            .onClick(() => {
              const payload: GroupMemberTapPayload = {
                groupId: this._groupId,
                userId: m.userId,
              };
              emKit.intents.emit(Intents.groupMemberTap, payload);
            })
          }
        }, (m: GroupMember): string => m.groupId + ':' + m.userId)
      }
      .divider({ strokeWidth: 0.5, color: EmColors.line, startMargin: 68, endMargin: 16 })
      .width('100%')
      .height('100%')
      .backgroundColor(EmColors.bg)
    }
    .title('群成员')
    .backgroundColor(EmColors.bg)
    .onReady((ctx: NavDestinationContext) => {
      const p = ctx.pathInfo.param as GroupPageParam;
      if (p !== undefined && p !== null) {
        this._loadMembers(p.groupId);
      }
    })
  }
}

@Builder
export function GroupMemberListPageBuilder() {
  GroupMemberListPage()
}
