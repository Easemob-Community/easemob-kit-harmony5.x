// 群话题列表页（PageIds.threadList，由 @emkit/harmony-thread 插件注册）：
// - 展示指定群组的全部话题（标题、消息数、创建时间与最新回复预览）
// - 点击条目发出 Intents.messageThreadTap 进入话题聊天页

import {
  emKit,
  emKitSdk,
  EmColors,
  emFormatTime,
  Ops,
  CatalogIntents,
  ChatThreadInfo,
  ThreadLoadListInput,
  MessageThreadTapPayload,
  ThreadListPageParam,
} from '@emkit/harmony';

/**
 * ThreadListPage — 群话题列表页（NavDestination）
 */
@Component
export struct ThreadListPage {
  @State private _groupId: string = '';
  @State private _threads: ChatThreadInfo[] = [];
  @State private _loading: boolean = false;
  private _unsub: (() => void) | null = null;

  /** 加载并订阅群话题列表 */
  private _initList(groupId: string): void {
    this._groupId = groupId;
    if (this._unsub !== null) {
      this._unsub();
    }
    this._unsub = emKitSdk.dataLayer.subscribeGroupThreads(
      groupId,
      (items: ChatThreadInfo[]): void => {
        this._threads = items;
      }
    );
    this._loading = true;
    const loadIn: ThreadLoadListInput = {
      groupId: groupId,
      limit: 50,
    };
    emKit.run(Ops.threadLoadList, loadIn)
      .catch((): void => {})
      .finally((): void => {
        this._loading = false;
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
      Column() {
        if (this._loading && this._threads.length === 0) {
          Column() {
            Text('加载群话题中…')
              .fontSize(14)
              .fontColor(EmColors.muted)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        } else if (this._threads.length === 0) {
          Column({ space: 8 }) {
            Text('暂无群话题')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.ink)
            Text('在群聊中长按任意消息并选择「话题」即可创建子区讨论')
              .fontSize(12.5)
              .fontColor(EmColors.muted)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .padding(24)
        } else {
          List({ space: 10 }) {
            ForEach(this._threads, (t: ChatThreadInfo) => {
              ListItem() {
                Column({ space: 6 }) {
                  Row() {
                    Text('# ' + t.threadName)
                      .fontSize(15.5)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(EmColors.ink)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)

                    Text(String(t.messageCount) + ' 条回复')
                      .fontSize(12)
                      .fontColor(EmColors.brand)
                      .backgroundColor(EmColors.brandSoft)
                      .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                      .borderRadius(10)
                  }
                  .width('100%')

                  Row() {
                    Text(
                      t.lastMessagePreview !== undefined && t.lastMessagePreview.length > 0
                        ? ((t.lastMessageFrom !== undefined && t.lastMessageFrom.length > 0 ? (t.lastMessageFrom + '：') : '') + t.lastMessagePreview)
                        : '点击进入话题参与讨论'
                    )
                      .fontSize(12.5)
                      .fontColor(EmColors.muted)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)

                    Text(t.createdAt > 0 ? emFormatTime(t.lastMessageAt ?? t.createdAt) : '')
                      .fontSize(11.5)
                      .fontColor(EmColors.muted)
                      .margin({ left: 8 })
                  }
                  .width('100%')
                }
                .width('100%')
                .padding(14)
                .backgroundColor(EmColors.surface)
                .borderRadius(12)
                .border({ width: 0.6, color: EmColors.line })
                .onClick(() => {
                  const payload: MessageThreadTapPayload = {
                    groupId: this._groupId,
                    threadId: t.threadId,
                    messageId: t.messageId,
                  };
                  emKit.intents.emit(CatalogIntents.messageThreadTap, payload);
                })
              }
            }, (t: ChatThreadInfo): string => t.threadId + '_' + t.threadName + '_' + String(t.messageCount))
          }
          .width('100%')
          .layoutWeight(1)
          .padding(14)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(EmColors.bg)
    }
    .title('群话题')
    .backgroundColor(EmColors.bg)
    .onReady((ctx: NavDestinationContext) => {
      const p = ctx.pathInfo.param as ThreadListPageParam;
      if (p !== undefined && p !== null) {
        this._initList(p.groupId);
      }
    })
  }
}

/** 群话题列表页构建器 */
@Builder
export function ThreadListPageBuilder(_param: Object) {
  ThreadListPage()
}
