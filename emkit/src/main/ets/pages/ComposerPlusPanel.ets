// 加号分页网格面板组件（对齐设计稿：4×2 白底圆角图标卡片，浅灰绿底 #F2F5F4）
// 遵循 AGENTS.md 约定：一期展示全部能力（含后续期入口），点击后续期入口发出 feature.unavailable。

import { emKit } from '../core/EmKit';
import { EmAction } from '../core/Plugin';
import { ActionListIds, ConversationType, Intents, ComposerPlusActionPayload } from '../catalog/Catalog';
import { EmColors } from '../theme/EmTheme';

/** 图标名到简明字符的映射（无外部图标字体依赖，保证各设备清晰显示） */
function actionIconSymbol(icon: string): string {
  if (icon === 'image') {
    return '图';
  }
  if (icon === 'camera') {
    return '拍';
  }
  if (icon === 'video') {
    return '视';
  }
  if (icon === 'file') {
    return '文';
  }
  if (icon === 'location') {
    return '位';
  }
  if (icon === 'card') {
    return '名';
  }
  if (icon === 'quick_reply') {
    return '快';
  }
  if (icon === 'call_audio') {
    return '语';
  }
  if (icon === 'call_video') {
    return '通';
  }
  return '+';
}

/** 根据图标类型分配和谐的图标强调色 */
function actionIconTint(icon: string): string {
  if (icon === 'image' || icon === 'location') {
    return EmColors.brand;
  }
  if (icon === 'camera' || icon === 'card') {
    return EmColors.indigo;
  }
  if (icon === 'video' || icon === 'call_video') {
    return EmColors.amber;
  }
  if (icon === 'file' || icon === 'quick_reply') {
    return EmColors.rose;
  }
  return EmColors.brand;
}

/**
 * ComposerPlusPanel — 聊天输入框 4×2 白底图标卡片加号扩展面板
 */
@Component
export struct ComposerPlusPanel {
  /** 当前会话 ID */
  @Prop conversationId: string = '';
  /** 当前会话类型 */
  @Prop conversationType: ConversationType = ConversationType.Single;
  /** 点击某动作后的关闭面板回调 */
  onActionTriggered: () => void = (): void => {};

  /** 将动作列表按每页 8 项（4 列 × 2 行）分页 */
  private _getPages(): EmAction[][] {
    const all = emKit.getActions(ActionListIds.composerPlus);
    const pages: EmAction[][] = [];
    const pageSize = 8;
    for (let i = 0; i < all.length; i += pageSize) {
      pages.push(all.slice(i, i + pageSize));
    }
    if (pages.length === 0) {
      pages.push([]);
    }
    return pages;
  }

  build() {
    Swiper() {
      ForEach(this._getPages(), (pageActions: EmAction[], _pageIdx: number) => {
        Grid() {
          ForEach(pageActions, (action: EmAction) => {
            GridItem() {
              Column({ space: 6 }) {
                Stack() {
                  Text(actionIconSymbol(action.icon))
                    .fontSize(20)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(actionIconTint(action.icon))
                }
                .width(56)
                .height(56)
                .borderRadius(14)
                .backgroundColor(EmColors.surface)
                .border({ width: 0.5, color: EmColors.line })

                Text(action.label)
                  .fontSize(12)
                  .fontColor(EmColors.muted)
                  .maxLines(1)
              }
              .width('100%')
              .padding({ top: 6, bottom: 6 })
              .onClick(() => {
                const payload: ComposerPlusActionPayload = {
                  actionId: action.id,
                  conversationId: this.conversationId,
                  type: this.conversationType,
                };
                emKit.intents.emit(Intents.composerPlusAction, payload);
                this.onActionTriggered();
              })
            }
          }, (action: EmAction): string => action.id)
        }
        .columnsTemplate('1fr 1fr 1fr 1fr')
        .rowsTemplate('1fr 1fr')
        .width('100%')
        .height(200)
        .padding({ left: 12, right: 12, top: 10, bottom: 8 })
      }, (_item: EmAction[], idx: number): string => 'plus_page_' + String(idx))
    }
    .indicator(
      Indicator.dot()
        .selectedColor(EmColors.brand)
        .color(EmColors.line)
    )
    .loop(false)
    .width('100%')
    .height(226)
    .backgroundColor(EmColors.bg)
  }
}
