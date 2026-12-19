// 加号分页网格面板组件（默认每行 4 个、每页 2 行，使用 Swiper 分页）
// 遵循 AGENTS.md 约定：一期展示全部能力（含后续期入口），点击后续期入口发出 feature.unavailable。

import { emKit } from '../core/EmKit';
import { EmAction } from '../core/Plugin';
import { ActionListIds, ConversationType, Intents, ComposerPlusActionPayload } from '../catalog/Catalog';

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

/**
 * ComposerPlusPanel — 聊天输入框加号扩展分页面板
 */
@Component
export struct ComposerPlusPanel {
  /** 当前会话 ID */
  @Prop conversationId: string = '';
  /** 当前会话类型 */
  @Prop conversationType: ConversationType = ConversationType.Single;
  /** 点击某动作后的关闭面板回调 */
  onActionTriggered: () => void = (): void => {};

  /** 将动作列表按每页 8 项（4列 x 2行）分页 */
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
      ForEach(this._getPages(), (pageActions: EmAction[], pageIdx: number) => {
        Grid() {
          ForEach(pageActions, (action: EmAction) => {
            GridItem() {
              Column({ space: 6 }) {
                Stack() {
                  Text(actionIconSymbol(action.icon))
                    .fontSize(18)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#1F2329')
                }
                .width(52)
                .height(52)
                .borderRadius(12)
                .backgroundColor('#FFFFFF')
                .border({ width: 1, color: '#E5E7EB' })

                Text(action.label)
                  .fontSize(12)
                  .fontColor('#4B5563')
                  .maxLines(1)
              }
              .width('100%')
              .padding({ top: 8, bottom: 8 })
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
        .height(196)
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
      }, (_item: EmAction[], idx: number): string => 'plus_page_' + String(idx))
    }
    .indicator(true)
    .loop(false)
    .width('100%')
    .height(220)
    .backgroundColor('#F7F8FA')
  }
}
