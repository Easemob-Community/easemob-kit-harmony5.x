// 消息举报页（PageIds.reportMessage）：
// - 提供常见违规举报分类标签选择与补充原因输入
// - 提交时调用 Ops.messageReport（同时兼容流程步骤模式与直达模式）

import { emKit } from '../core/EmKit';
import { NavHandle, NavPageParam } from '../core/NavAdapter';
import {
  Ops,
  EventNames,
  MessageReportInput,
  MessageReportFlowData,
  FeedbackPayload,
} from '../catalog/Catalog';
import { ReportMessagePageParam } from './PageParams';
import { EmColors } from '../theme/EmTheme';

/** 内置举报分类选项列表 */
const REPORT_TAGS: string[] = [
  '垃圾广告',
  '色情低俗',
  '政治敏感',
  '欺诈诱导',
  '违法违禁',
  '辱骂骚扰',
  '其他原因',
];

/**
 * ReportMessagePage — 消息举报原因选择页（NavDestination）
 */
@Component
export struct ReportMessagePage {
  @State private _selectedTag: string = REPORT_TAGS[0];
  @State private _reason: string = '';
  @State private _submitting: boolean = false;
  private _messageId: string = '';
  private _sessionId: string = '';
  private _handle: NavHandle | null = null;
  private _navStack: NavPathStack | null = null;

  /** 提交举报 */
  private async _submitReport(): Promise<void> {
    if (this._submitting) {
      return;
    }
    // 流程步骤模式：写回 session.data 并交回 ok
    if (this._sessionId.length > 0 && this._handle !== null) {
      const sess = emKit.sessions.get(this._sessionId);
      if (sess !== null) {
        const d = sess.data as MessageReportFlowData;
        d.tag = this._selectedTag;
        d.reason = this._reason.trim().length > 0 ? this._reason.trim() : undefined;
      }
      this._handle.report({ kind: 'ok', value: '' });
      return;
    }

    // 直达模式：直接调用 Ops.messageReport
    if (this._messageId.length === 0) {
      return;
    }
    this._submitting = true;
    try {
      const reportIn: MessageReportInput = {
        messageId: this._messageId,
        tag: this._selectedTag,
        reason: this._reason.trim().length > 0 ? this._reason.trim() : undefined,
      };
      await emKit.run(Ops.messageReport, reportIn);
      if (this._navStack !== null) {
        this._navStack.pop();
      }
    } catch (_e) {
      const fb: FeedbackPayload = { kind: 'error', messageKey: 'report_failed' };
      emKit.emitEvent(EventNames.feedback, fb as Object);
    } finally {
      this._submitting = false;
    }
  }

  build() {
    NavDestination() {
      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 10 }) {
            Text('请选择举报类型')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.ink)
              .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(REPORT_TAGS, (tag: string) => {
                Text(tag)
                  .fontSize(13.5)
                  .fontWeight(this._selectedTag === tag ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this._selectedTag === tag ? EmColors.surface : EmColors.ink)
                  .backgroundColor(this._selectedTag === tag ? EmColors.brand : EmColors.bg)
                  .borderRadius(16)
                  .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                  .margin({ right: 8, bottom: 8 })
                  .onClick(() => {
                    this._selectedTag = tag;
                  })
              }, (tag: string): string => tag)
            }
            .width('100%')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(EmColors.surface)
          .borderRadius(14)

          Column({ space: 8 }) {
            Text('补充说明（选填）')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.ink)
              .width('100%')

            TextArea({ placeholder: '请简要描述违规情况，有助于更快处理…', text: this._reason })
              .width('100%')
              .height(110)
              .fontSize(14.5)
              .fontColor(EmColors.ink)
              .placeholderColor(EmColors.muted)
              .backgroundColor(EmColors.bg)
              .borderRadius(10)
              .padding(10)
              .onChange((v: string) => {
                this._reason = v;
              })
          }
          .width('100%')
          .padding(16)
          .backgroundColor(EmColors.surface)
          .borderRadius(14)

          Button(this._submitting ? '提交中…' : '提交举报')
            .width('100%')
            .height(46)
            .fontSize(15.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(EmColors.surface)
            .backgroundColor(EmColors.danger)
            .borderRadius(12)
            .enabled(!this._submitting)
            .onClick(() => {
              this._submitReport();
            })
        }
        .width('100%')
        .padding(16)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(EmColors.bg)
    }
    .title('举报消息')
    .backgroundColor(EmColors.bg)
    .onReady((ctx: NavDestinationContext) => {
      this._navStack = ctx.pathStack;
      const raw: Object | undefined = ctx.pathInfo.param as Object | undefined;
      if (raw !== undefined && raw !== null) {
        const navParam = raw as NavPageParam;
        if (navParam.sessionId !== undefined && navParam.handle !== undefined) {
          this._sessionId = navParam.sessionId;
          this._handle = navParam.handle;
          const sess = emKit.sessions.get(this._sessionId);
          if (sess !== null) {
            const d = sess.data as MessageReportFlowData;
            this._messageId = d.messageId;
          }
        } else {
          const rp = raw as ReportMessagePageParam;
          this._messageId = rp.messageId;
        }
      }
    })
    .onBackPressed((): boolean => {
      if (this._handle !== null) {
        this._handle.report({ kind: 'back', value: '' });
        return true;
      }
      return false;
    })
  }
}

/** 消息举报页构建器 */
@Builder
export function ReportMessagePageBuilder() {
  ReportMessagePage()
}
