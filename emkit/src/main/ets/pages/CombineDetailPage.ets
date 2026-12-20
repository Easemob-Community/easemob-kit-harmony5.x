// 合并转发聊天记录详情页（PageIds.combineDetail）：
// - 调用 Ops.messageDownloadCombine 下载并解析合并转发消息内的子消息列表
// - 展示每条子消息的发送者头像、昵称、时间与内容摘要

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import {
  Ops,
  Message,
  MessageDownloadCombineInput,
} from '../catalog/Catalog';
import { CombineDetailPageParam } from './PageParams';
import { EmColors, emAvatarColor, emAvatarInitial, emFormatMessageTime } from '../theme/EmTheme';

/**
 * CombineDetailPage — 合并转发聊天记录详情页（NavDestination）
 */
@Component
export struct CombineDetailPage {
  @State private _title: string = '聊天记录';
  @State private _messages: Message[] = [];
  @State private _loading: boolean = true;
  @State private _errorText: string = '';

  /** 加载并解析合并转发子消息 */
  private _loadCombine(param: CombineDetailPageParam): void {
    const parentMsg = emKitSdk.dataLayer.findMessageById(param.messageId);
    if (param.title !== undefined && param.title.length > 0) {
      this._title = param.title;
    } else if (parentMsg !== undefined && parentMsg.combine !== undefined && parentMsg.combine.title.length > 0) {
      this._title = parentMsg.combine.title;
    } else {
      this._title = '聊天记录';
    }
    this._loading = true;
    this._errorText = '';
    const dlIn: MessageDownloadCombineInput = { messageId: param.messageId };
    emKit.run(Ops.messageDownloadCombine, dlIn)
      .then((out): void => {
        this._messages = out.messages;
      })
      .catch((e: Object): void => {
        this._errorText = (e instanceof Error) ? e.message : '加载聊天记录失败';
      })
      .finally((): void => {
        this._loading = false;
      });
  }

  build() {
    NavDestination() {
      Column() {
        if (this._loading) {
          Column() {
            Text('正在解析聊天记录…')
              .fontSize(14)
              .fontColor(EmColors.muted)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        } else if (this._errorText.length > 0) {
          Column({ space: 6 }) {
            Text('无法加载聊天记录')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.ink)
            Text(this._errorText)
              .fontSize(12.5)
              .fontColor(EmColors.muted)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .padding(24)
        } else if (this._messages.length === 0) {
          Column() {
            Text('暂无可展示的聊天记录')
              .fontSize(14)
              .fontColor(EmColors.muted)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        } else {
          List({ space: 10 }) {
            ForEach(this._messages, (msg: Message, idx: number) => {
              ListItem() {
                Row({ space: 10 }) {
                  Stack({ alignContent: Alignment.Center }) {
                    Text(emAvatarInitial(msg.from.length > 0 ? msg.from : '用'))
                      .fontSize(13)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(EmColors.surface)
                  }
                  .width(36)
                  .height(36)
                  .borderRadius(9)
                  .backgroundColor(emAvatarColor(msg.from.length > 0 ? msg.from : String(idx)))

                  Column({ space: 4 }) {
                    Row() {
                      Text(msg.from.length > 0 ? msg.from : '未知发送者')
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(EmColors.muted)
                      Blank()
                      Text(msg.timestamp > 0 ? emFormatMessageTime(msg.timestamp) : '')
                        .fontSize(11)
                        .fontColor(EmColors.muted)
                    }
                    .width('100%')

                    Text(emKit.renderMessageSummary(msg))
                      .fontSize(14.5)
                      .lineHeight(20)
                      .fontColor(EmColors.ink)
                      .width('100%')
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                }
                .width('100%')
                .alignItems(VerticalAlign.Top)
                .padding(12)
                .backgroundColor(EmColors.surface)
                .borderRadius(12)
                .border({ width: 0.5, color: EmColors.line })
              }
            }, (msg: Message, idx: number): string => (msg.messageId.length > 0 ? msg.messageId : String(idx)))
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
    .title(this._title)
    .backgroundColor(EmColors.bg)
    .onReady((ctx: NavDestinationContext) => {
      const p = ctx.pathInfo.param as CombineDetailPageParam;
      if (p !== undefined && p !== null) {
        this._loadCombine(p);
      }
    })
  }
}

/** 合并转发详情页构建器 */
@Builder
export function CombineDetailPageBuilder() {
  CombineDetailPage()
}
