// 通用圆角头像组件（优先加载真实 avatarUrl 图片，加载中或加载失败时平滑回退彩色首字占位）
// 严格遵循 ArkTS 静态类型规范，不使用 any。

import { EmColors, emAvatarColor, emAvatarInitial } from '../theme/EmTheme';

/**
 * EmAvatar — 统一圆角头像组件（支持真实图片 + 失败回退首字占位）
 */
@Component
export struct EmAvatar {
  /** 用户 ID 或会话 ID（用于稳定计算回退底色） */
  @Prop userId: string = '';
  /** 显示名称（用于提取回退首字） */
  @Prop displayName: string = '';
  /** 头像网络或本地 URL（为空时直接展示彩色首字占位） */
  @Prop @Watch('onAvatarUrlChange') avatarUrl: string = '';
  /** 头像宽高尺寸（vp） */
  @Prop avatarSize: number = 40;
  /** 头像圆角半径（vp） */
  @Prop radius: number = 10;
  /** 自定义回退背景色（为空时按 userId 自动分配） */
  @Prop fallbackBg: string = '';
  /** 首字字号（vp） */
  @Prop initialFontSize: number = 15;
  /** 自定义回退首字文案（如群聊固定显示「群」，为空时取 displayName 首字） */
  @Prop fallbackText: string = '';

  /** 标记当前 avatarUrl 是否加载失败，失败时隐藏 Image 显示底层首字占位 */
  @State private _loadFailed: boolean = false;

  /** 当 avatarUrl 发生变化时重置失败状态以重新加载新头像 */
  onAvatarUrlChange(): void {
    this._loadFailed = false;
  }

  /** 计算回退底色 */
  private _resolveBgColor(): string {
    if (this.fallbackBg.length > 0) {
      return this.fallbackBg;
    }
    return emAvatarColor(this.userId.length > 0 ? this.userId : this.displayName);
  }

  /** 计算回退首字文案 */
  private _resolveInitial(): string {
    if (this.fallbackText.length > 0) {
      return this.fallbackText;
    }
    const label = this.displayName.length > 0 ? this.displayName : this.userId;
    return emAvatarInitial(label);
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 底层始终渲染彩色首字占位，加载中与加载失败均无缝兜底
      Text(this._resolveInitial())
        .fontSize(this.initialFontSize)
        .fontWeight(FontWeight.Bold)
        .fontColor(EmColors.surface)

      // 优先展示真实头像图片，失败时触发 onError 回退首字占位
      if (this.avatarUrl.length > 0 && !this._loadFailed) {
        Image(this.avatarUrl)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .onError(() => {
            this._loadFailed = true;
          })
      }
    }
    .width(this.avatarSize)
    .height(this.avatarSize)
    .borderRadius(this.radius)
    .backgroundColor(this._resolveBgColor())
    .clip(true)
  }
}
