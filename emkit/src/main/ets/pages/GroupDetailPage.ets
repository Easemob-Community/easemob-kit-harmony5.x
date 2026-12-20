// 群详情页（对齐设计稿翡翠绿主题）：
// - 展示群头像、群名称、群 ID、简介与成员数
// - 查看群成员入口
// - 退出群聊 / 解散群聊均带二次确认弹窗，确认后执行并自动返回

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import { EmAction } from '../core/Plugin';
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
import { EmColors, emAvatarColor } from '../theme/EmTheme';

/**
 * GroupDetailPage — 群详情页（NavDestination）
 */
@Component
export struct GroupDetailPage {
  @State private _groupId: string = '';
  @State private _group: Group | null = null;
  private _navStack: NavPathStack | null = null;

  /** 加载群详情 */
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

  /** 二次确认后解散群聊 */
  private _confirmDestroyGroup(): void {
    const name = this._group?.name ?? this._groupId;
    AlertDialog.show({
      title: '解散群聊',
      message: '确认解散群聊「' + name + '」？解散后所有成员将被移出且无法恢复。',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        fontColor: EmColors.muted,
        action: (): void => {},
      },
      secondaryButton: {
        value: '确认解散',
        fontColor: EmColors.danger,
        action: (): void => {
          const destroyIn: GroupDestroyInput = { groupId: this._groupId };
          emKit.run(Ops.groupDestroy, destroyIn)
            .then((): void => {
              if (this._navStack !== null) {
                this._navStack.pop();
              }
            })
            .catch((): void => {});
        },
      },
    });
  }

  /** 二次确认后退出群聊 */
  private _confirmLeaveGroup(): void {
    const name = this._group?.name ?? this._groupId;
    AlertDialog.show({
      title: '退出群聊',
      message: '确认退出群聊「' + name + '」？退出后将不再接收此群消息。',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        fontColor: EmColors.muted,
        action: (): void => {},
      },
      secondaryButton: {
        value: '确认退出',
        fontColor: EmColors.danger,
        action: (): void => {
          const leaveIn: GroupLeaveInput = { groupId: this._groupId };
          emKit.run(Ops.groupLeave, leaveIn)
            .then((): void => {
              if (this._navStack !== null) {
                this._navStack.pop();
              }
            })
            .catch((): void => {});
        },
      },
    });
  }

  build() {
    NavDestination() {
      Column({ space: 14 }) {
        // 群基础信息白底卡片
        Row({ space: 14 }) {
          Stack() {
            Text('群')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(EmColors.surface)
          }
          .width(56)
          .height(56)
          .borderRadius(14)
          .backgroundColor(emAvatarColor(this._groupId))

          Column({ space: 4 }) {
            Text(this._group?.name ?? this._groupId)
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(EmColors.ink)
            Text('群 ID：' + this._groupId)
              .fontSize(12)
              .fontColor(EmColors.muted)
            if (this._group?.description !== undefined && this._group.description.length > 0) {
              Text(this._group.description)
                .fontSize(13)
                .fontColor(EmColors.muted)
                .margin({ top: 2 })
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .padding(16)
        .backgroundColor(EmColors.surface)
        .borderRadius(14)

        // 群成员入口卡片
        Row() {
          Text('群成员')
            .fontSize(16)
            .fontColor(EmColors.ink)
          Blank()
          Text(String(this._group?.memberCount ?? 0) + ' 人')
            .fontSize(14)
            .fontColor(EmColors.muted)
            .margin({ right: 6 })
          Text('›')
            .fontSize(20)
            .fontColor(EmColors.muted)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 15, bottom: 15 })
        .backgroundColor(EmColors.surface)
        .borderRadius(12)
        .onClick(() => {
          const payload: GroupDetailMembersTapPayload = { groupId: this._groupId };
          emKit.intents.emit(Intents.groupDetailMembersTap, payload);
        })

        // 插件扩展入口（如 emkit_thread 注入的「群话题」入口）
        ForEach(
          emKit.getGroupDetailActions({ groupId: this._groupId }),
          (act: EmAction) => {
            Row() {
              Text(act.label)
                .fontSize(16)
                .fontColor(EmColors.ink)
              Blank()
              if (act.subtitle !== undefined && act.subtitle.length > 0) {
                Text(act.subtitle)
                  .fontSize(13)
                  .fontColor(EmColors.muted)
                  .margin({ right: 6 })
              }
              Text('›')
                .fontSize(20)
                .fontColor(EmColors.muted)
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 15, bottom: 15 })
            .backgroundColor(EmColors.surface)
            .borderRadius(12)
            .onClick(() => {
              act.perform();
            })
          },
          (act: EmAction): string => act.id
        )

        // 危险操作按钮（均带二次确认弹窗）
        if (this._group !== null && this._group.ownerId === emKitSdk.currentUserId) {
          Button('解散群聊')
            .width('100%')
            .height(46)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(EmColors.danger)
            .backgroundColor(EmColors.surface)
            .borderRadius(12)
            .border({ width: 1, color: EmColors.dangerSoft })
            .margin({ top: 8 })
            .onClick(() => {
              this._confirmDestroyGroup();
            })
        } else {
          Button('退出群聊')
            .width('100%')
            .height(46)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(EmColors.danger)
            .backgroundColor(EmColors.surface)
            .borderRadius(12)
            .border({ width: 1, color: EmColors.dangerSoft })
            .margin({ top: 8 })
            .onClick(() => {
              this._confirmLeaveGroup();
            })
        }
      }
      .width('100%')
      .height('100%')
      .padding(16)
      .backgroundColor(EmColors.bg)
    }
    .title('群详情')
    .backgroundColor(EmColors.bg)
    .onReady((ctx: NavDestinationContext) => {
      this._navStack = ctx.pathStack;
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
