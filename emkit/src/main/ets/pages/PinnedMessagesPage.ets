// 会话置顶消息列表页（PageIds.pinnedMessages）：
// - 展示当前会话的全部置顶消息（内容摘要、操作人、置顶时间）
// - 点击条目返回聊天页并滚动定位到原消息
// - 支持点击「取消置顶」调用 Ops.messageUnpin

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import {
  Ops,
  EventNames,
  ConversationType,
  PinnedMessageInfo,
  MessageLoadPinnedInput,
  MessageUnpinInput,
  FeedbackPayload,
} from '../catalog/Catalog';
import { PinnedMessagesPageParam } from './PageParams';
import { EmColors, emFormatTime } from '../theme/EmTheme';

/**
 * PinnedMessagesPage — 会话置顶消息列表页（NavDestination）
 */
@Component
export struct PinnedMessagesPage {
  @State private _conversationId: string = '';
  @State private _convType: ConversationType = ConversationType.Single;
  @State private _items: PinnedMessageInfo[] = [];
  @State private _loading: boolean = false;
  private _navStack: NavPathStack | null = null;
  private _unsub: (() => void) | null = null;

  /** 初始化会话置顶消息订阅并从服务端拉取最新列表 */
  private _initPage(param: PinnedMessagesPageParam): void {
    this._conversationId = param.conversationId;
    this._convType = param.type;
    if (this._unsub !== null) {
      this._unsub();
    }
    this._unsub = emKitSdk.dataLayer.subscribePinnedMessages(
      this._conversationId,
      (list: PinnedMessageInfo[]): void => {
        this._items = list;
      }
    );
    this._loading = true;
    const loadIn: MessageLoadPinnedInput = {
      conversationId: this._conversationId,
      type: this._convType,
    };
    emKit.run(Ops.messageLoadPinned, loadIn)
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

  /** 根据置顶条目获取消息预览文本 */
  private _resolvePreview(info: PinnedMessageInfo): string {
    const msg = emKitSdk.dataLayer.findMessageById(info.messageId);
    if (msg !== undefined) {
      return emKit.renderMessageSummary(msg);
    }
    return '消息 #' + info.messageId;
  }

  /** 点击置顶消息项：返回聊天页并请求滚动定位原消息 */
  private _jumpToMessage(info: PinnedMessageInfo): void {
    emKit.requestScrollToMessage(this._conversationId, info.messageId);
    if (this._navStack !== null) {
      this._navStack.pop();
    }
  }

  /** 取消置顶单条消息 */
  private _unpinMessage(info: PinnedMessageInfo): void {
    const unpinIn: MessageUnpinInput = { messageId: info.messageId };
    emKit.run(Ops.messageUnpin, unpinIn)
      .then((): void => {
        const fb: FeedbackPayload = { kind: 'info', messageKey: 'unpinned' };
        emKit.emitEvent(EventNames.feedback, fb as Object);
      })
      .catch((): void => {
        const fb: FeedbackPayload = { kind: 'error', messageKey: 'unpin_failed' };
        emKit.emitEvent(EventNames.feedback, fb as Object);
      });
  }

  build() {
    NavDestination() {
      Column() {
        if (this._loading && this._items.length === 0) {
          Column() {
            Text('加载置顶消息中…')
              .fontSize(14)
              .fontColor(EmColors.muted)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        } else if (this._items.length === 0) {
          Column({ space: 8 }) {
            Text('暂无置顶消息')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.ink)
            Text('长按聊天消息并选择「置顶」即可将重要消息固定在此处')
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
            ForEach(this._items, (info: PinnedMessageInfo) => {
              ListItem() {
                Column({ space: 8 }) {
                  Row() {
                    Text('📌 ' + (info.operatorId.length > 0 ? (info.operatorId + ' 置顶') : '已置顶'))
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(EmColors.brand)
                    Blank()
                    Text(info.pinnedAt > 0 ? emFormatTime(info.pinnedAt) : '')
                      .fontSize(11.5)
                      .fontColor(EmColors.muted)
                  }
                  .width('100%')

                  Text(this._resolvePreview(info))
                    .fontSize(14.5)
                    .lineHeight(20)
                    .fontColor(EmColors.ink)
                    .maxLines(3)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')

                  Row({ space: 10 }) {
                    Blank()
                    Button('定位原消息')
                      .height(30)
                      .fontSize(12.5)
                      .fontColor(EmColors.brand)
                      .backgroundColor(EmColors.brandSoft)
                      .borderRadius(15)
                      .padding({ left: 12, right: 12 })
                      .onClick(() => {
                        this._jumpToMessage(info);
                      })
                    Button('取消置顶')
                      .height(30)
                      .fontSize(12.5)
                      .fontColor(EmColors.danger)
                      .backgroundColor(EmColors.dangerSoft)
                      .borderRadius(15)
                      .padding({ left: 12, right: 12 })
                      .onClick(() => {
                        this._unpinMessage(info);
                      })
                  }
                  .width('100%')
                }
                .width('100%')
                .padding(14)
                .backgroundColor(EmColors.surface)
                .borderRadius(12)
                .border({ width: 0.6, color: EmColors.line })
                .onClick(() => {
                  this._jumpToMessage(info);
                })
              }
            }, (info: PinnedMessageInfo): string => info.messageId + '_' + String(info.pinnedAt))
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
    .title('置顶消息')
    .backgroundColor(EmColors.bg)
    .onReady((ctx: NavDestinationContext) => {
      this._navStack = ctx.pathStack;
      const p = ctx.pathInfo.param as PinnedMessagesPageParam;
      if (p !== undefined && p !== null) {
        this._initPage(p);
      }
    })
  }
}

/** 置顶消息列表页构建器 */
@Builder
export function PinnedMessagesPageBuilder() {
  PinnedMessagesPage()
}
