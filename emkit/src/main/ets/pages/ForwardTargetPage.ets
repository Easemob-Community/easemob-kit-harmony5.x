// 转发目标选择页（PageIds.forwardTarget）：
// - 展示最近会话、好友与群组列表，支持多选转发目标
// - 支持单条/逐条转发（Ops.messageForward）与合并转发（Ops.messageForwardCombine）
// - 同时兼容流程步骤模式（通过 NavPageParam 读写 session.data）与直达模式

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import { NavHandle, NavPageParam } from '../core/NavAdapter';
import {
  Ops,
  EventNames,
  ConversationType,
  ForwardTarget,
  MessageForwardInput,
  MessageForwardCombineInput,
  MessageForwardFlowData,
  MessageForwardCombineFlowData,
  FeedbackPayload,
} from '../catalog/Catalog';
import { ForwardTargetPageParam } from './PageParams';
import { EmColors, emAvatarColor, emAvatarInitial } from '../theme/EmTheme';

/** 转发候选目标条目 */
interface TargetOption {
  /** 复合唯一键 */
  key: string;
  /** 目标会话 ID */
  conversationId: string;
  /** 会话类型 */
  type: ConversationType;
  /** 展示名称 */
  label: string;
}

/**
 * ForwardTargetPage — 选择转发目标会话页（NavDestination）
 */
@Component
export struct ForwardTargetPage {
  @State private _options: TargetOption[] = [];
  @State private _selectedKeys: string[] = [];
  @State private _submitting: boolean = false;
  @State private _modeLabel: string = '逐条转发';
  private _directParam: ForwardTargetPageParam | null = null;
  private _sessionId: string = '';
  private _handle: NavHandle | null = null;
  private _navStack: NavPathStack | null = null;

  /** 加载可选转发目标（会话 + 联系人 + 群组去重汇总） */
  private _loadOptions(): void {
    const seen: Set<string> = new Set();
    const list: TargetOption[] = [];

    const convs = emKitSdk.dataLayer.getConversations();
    for (let i = 0; i < convs.length; i++) {
      const c = convs[i];
      const key = c.type + ':' + c.conversationId;
      if (!seen.has(key)) {
        seen.add(key);
        list.push({
          key: key,
          conversationId: c.conversationId,
          type: c.type,
          label: (c.name !== undefined && c.name.length > 0) ? c.name : c.conversationId,
        });
      }
    }

    const contacts = emKitSdk.dataLayer.getContacts();
    for (let i = 0; i < contacts.length; i++) {
      const u = contacts[i];
      const key = ConversationType.Single + ':' + u.userId;
      if (!seen.has(key)) {
        seen.add(key);
        list.push({
          key: key,
          conversationId: u.userId,
          type: ConversationType.Single,
          label: (u.nickname !== undefined && u.nickname.length > 0) ? u.nickname : u.userId,
        });
      }
    }

    const groups = emKitSdk.dataLayer.getGroups();
    for (let i = 0; i < groups.length; i++) {
      const g = groups[i];
      const key = ConversationType.Group + ':' + g.groupId;
      if (!seen.has(key)) {
        seen.add(key);
        list.push({
          key: key,
          conversationId: g.groupId,
          type: ConversationType.Group,
          label: (g.name !== undefined && g.name.length > 0) ? g.name : g.groupId,
        });
      }
    }

    this._options = list;
  }

  /** 切换单个目标选中状态 */
  private _toggleKey(key: string): void {
    const idx = this._selectedKeys.indexOf(key);
    const next = this._selectedKeys.slice();
    if (idx >= 0) {
      next.splice(idx, 1);
    } else {
      next.push(key);
    }
    this._selectedKeys = next;
  }

  /** 构建已选 ForwardTarget 列表 */
  private _buildSelectedTargets(): ForwardTarget[] {
    const targets: ForwardTarget[] = [];
    for (let i = 0; i < this._options.length; i++) {
      const opt = this._options[i];
      if (this._selectedKeys.indexOf(opt.key) >= 0) {
        targets.push({
          conversationId: opt.conversationId,
          type: opt.type,
        });
      }
    }
    return targets;
  }

  /** 确认转发 */
  private async _confirmForward(): Promise<void> {
    const targets = this._buildSelectedTargets();
    if (targets.length === 0 || this._submitting) {
      return;
    }

    // 流程步骤模式：写回 ctx.data 并交回 ok 结果
    if (this._sessionId.length > 0 && this._handle !== null) {
      const sess = emKit.sessions.get(this._sessionId);
      if (sess !== null) {
        if (sess.flowName === 'message.forwardCombineFlow') {
          const data = sess.data as MessageForwardCombineFlowData;
          data.targets = targets;
        } else {
          const data = sess.data as MessageForwardFlowData;
          data.targets = targets;
        }
      }
      this._handle.report({ kind: 'ok', value: '' });
      return;
    }

    // 直达模式：直接调用对应 Op
    const dp = this._directParam;
    if (dp === null) {
      return;
    }
    this._submitting = true;
    try {
      if (dp.mode === 'combine') {
        const combineIn: MessageForwardCombineInput = {
          messageIds: dp.messageIds,
          targets: targets,
          title: dp.title !== undefined && dp.title.length > 0 ? dp.title : '聊天记录',
          summary: dp.summary !== undefined && dp.summary.length > 0 ? dp.summary : '合并转发的聊天记录',
          compatibleText: '[聊天记录]',
        };
        await emKit.run(Ops.messageForwardCombine, combineIn);
      } else {
        const fwdIn: MessageForwardInput = {
          messageIds: dp.messageIds,
          targets: targets,
        };
        await emKit.run(Ops.messageForward, fwdIn);
      }
      emKit.exitMultiSelect();
      const fb: FeedbackPayload = { kind: 'info', messageKey: 'forward_success' };
      emKit.emitEvent(EventNames.feedback, fb as Object);
      if (this._navStack !== null) {
        this._navStack.pop();
      }
    } catch (_e) {
      const fb: FeedbackPayload = { kind: 'error', messageKey: 'forward_failed' };
      emKit.emitEvent(EventNames.feedback, fb as Object);
    } finally {
      this._submitting = false;
    }
  }

  build() {
    NavDestination() {
      Column() {
        if (this._options.length === 0) {
          Column() {
            Text('暂无可转发的联系人或群聊')
              .fontSize(14)
              .fontColor(EmColors.muted)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        } else {
          List({ space: 0 }) {
            ForEach(this._options, (opt: TargetOption) => {
              ListItem() {
                Row({ space: 12 }) {
                  Stack({ alignContent: Alignment.Center }) {
                    Text(this._selectedKeys.indexOf(opt.key) >= 0 ? '✓' : '')
                      .fontSize(13)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(EmColors.surface)
                  }
                  .width(22)
                  .height(22)
                  .borderRadius(11)
                  .backgroundColor(
                    this._selectedKeys.indexOf(opt.key) >= 0 ? EmColors.brand : EmColors.surface
                  )
                  .border({
                    width: 1.5,
                    color: this._selectedKeys.indexOf(opt.key) >= 0 ? EmColors.brand : EmColors.line,
                  })

                  Stack({ alignContent: Alignment.Center }) {
                    Text(opt.type === ConversationType.Group ? '群' : emAvatarInitial(opt.label))
                      .fontSize(14)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(EmColors.surface)
                  }
                  .width(40)
                  .height(40)
                  .borderRadius(10)
                  .backgroundColor(emAvatarColor(opt.conversationId))

                  Column({ space: 2 }) {
                    Text(opt.label)
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(EmColors.ink)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(opt.type === ConversationType.Group ? ('群聊 · ' + opt.conversationId) : ('单聊 · ' + opt.conversationId))
                      .fontSize(12)
                      .fontColor(EmColors.muted)
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 12, bottom: 12 })
                .backgroundColor(EmColors.surface)
                .onClick(() => {
                  this._toggleKey(opt.key);
                })
              }
            }, (opt: TargetOption): string => opt.key)
          }
          .divider({ strokeWidth: 0.5, color: EmColors.line, startMargin: 50 })
          .width('100%')
          .layoutWeight(1)
        }

        Divider().color(EmColors.line)

        Row({ space: 12 }) {
          Text('已选 ' + String(this._selectedKeys.length) + ' 个会话（' + this._modeLabel + '）')
            .fontSize(13.5)
            .fontColor(EmColors.muted)
            .layoutWeight(1)

          Button(this._submitting ? '发送中…' : '确认转发')
            .height(38)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(EmColors.surface)
            .backgroundColor(this._selectedKeys.length > 0 ? EmColors.brand : EmColors.muted)
            .borderRadius(19)
            .padding({ left: 18, right: 18 })
            .enabled(this._selectedKeys.length > 0 && !this._submitting)
            .onClick(() => {
              this._confirmForward();
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 12 })
        .backgroundColor(EmColors.surface)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(EmColors.bg)
    }
    .title('选择转发目标')
    .backgroundColor(EmColors.bg)
    .onReady((ctx: NavDestinationContext) => {
      this._navStack = ctx.pathStack;
      this._loadOptions();
      const rawParam: Object | undefined = ctx.pathInfo.param as Object | undefined;
      if (rawParam !== undefined && rawParam !== null) {
        const navParam = rawParam as NavPageParam;
        if (navParam.sessionId !== undefined && navParam.handle !== undefined) {
          this._sessionId = navParam.sessionId;
          this._handle = navParam.handle;
          const sess = emKit.sessions.get(this._sessionId);
          this._modeLabel = (sess !== null && sess.flowName === 'message.forwardCombineFlow')
            ? '合并转发'
            : '逐条转发';
        } else {
          const dp = rawParam as ForwardTargetPageParam;
          this._directParam = dp;
          this._modeLabel = dp.mode === 'combine' ? '合并转发' : '逐条转发';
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

/** 转发目标选择页构建器 */
@Builder
export function ForwardTargetPageBuilder() {
  ForwardTargetPage()
}
