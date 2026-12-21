// 环信 UIKit 5.x 鸿蒙端统一主题色与视觉工具（对齐 design/uikit-design.html 翡翠绿视觉体系）
// 严格遵循 ArkTS 静态类型规范，不使用 any。

/**
 * EmColors — 设计稿统一色板常量（支持通过 applyEmTheme 进行第 1 档主题 Token 覆写）
 */
export class EmColors {
  /** 品牌翡翠绿主色 */
  static brand: string = '#0E8A78';
  /** 品牌浅绿柔底（置顶会话底色、弱高亮） */
  static brandSoft: string = '#EDF3F1';
  /** 品牌浅翡翠绿标签底色 */
  static brandTint: string = '#D9ECE8';
  /** 全局浅灰绿页面背景 */
  static bg: string = '#F2F5F4';
  /** 纯白卡片 / 顶栏 / 底部栏背景 */
  static surface: string = '#FFFFFF';
  /** 深绿黑主正文色 */
  static ink: string = '#16201E';
  /** 次级/辅助文字灰绿 */
  static muted: string = '#7E8C88';
  /** 分割线与细边框色 */
  static line: string = '#E4E9E7';
  /** 未读红点与危险操作红 */
  static danger: string = '#E5484D';
  /** 危险按钮浅红底 */
  static dangerSoft: string = '#FDECEC';
  /** 琥珀橙（新的朋友等图标底色） */
  static amber: string = '#C97A16';
  /** 靛蓝（彩色头像/入口图标） */
  static indigo: string = '#4A5BB5';
  /** 玫瑰红（彩色头像） */
  static rose: string = '#C2486A';
}

/**
 * EmRadius — 统一圆角 Token（支持通过 applyEmTheme 覆写）
 */
export class EmRadius {
  /** 消息气泡圆角（vp） */
  static bubble: number = 14;
  /** 聊天页头像圆角（vp） */
  static avatar: number = 10;
  /** 会话列表头像圆角（vp） */
  static convAvatar: number = 12;
  /** 卡片圆角（vp） */
  static card: number = 12;
  /** 主按钮圆角（vp） */
  static button: number = 12;
}

/**
 * 第 1 档主题 Token 覆写配置（全部字段可选，仅覆盖传入项）
 */
export interface EmThemeTokens {
  /** 品牌主色 */
  brand?: string;
  /** 品牌浅色柔底 */
  brandSoft?: string;
  /** 品牌标签底色 */
  brandTint?: string;
  /** 页面背景色 */
  bg?: string;
  /** 卡片/顶栏/底栏表面色 */
  surface?: string;
  /** 主正文色 */
  ink?: string;
  /** 次级文字色 */
  muted?: string;
  /** 分割线与细边框色 */
  line?: string;
  /** 危险/未读红 */
  danger?: string;
  /** 危险浅红底 */
  dangerSoft?: string;
  /** 消息气泡圆角（vp） */
  bubbleRadius?: number;
  /** 头像圆角（vp） */
  avatarRadius?: number;
  /** 卡片圆角（vp） */
  cardRadius?: number;
  /** 按钮圆角（vp） */
  buttonRadius?: number;
}

/**
 * 应用第 1 档主题 Token 覆写（建议在应用启动或 emKitSdk.setup 阶段调用）
 */
export function applyEmTheme(tokens: EmThemeTokens): void {
  if (tokens.brand !== undefined) {
    EmColors.brand = tokens.brand;
  }
  if (tokens.brandSoft !== undefined) {
    EmColors.brandSoft = tokens.brandSoft;
  }
  if (tokens.brandTint !== undefined) {
    EmColors.brandTint = tokens.brandTint;
  }
  if (tokens.bg !== undefined) {
    EmColors.bg = tokens.bg;
  }
  if (tokens.surface !== undefined) {
    EmColors.surface = tokens.surface;
  }
  if (tokens.ink !== undefined) {
    EmColors.ink = tokens.ink;
  }
  if (tokens.muted !== undefined) {
    EmColors.muted = tokens.muted;
  }
  if (tokens.line !== undefined) {
    EmColors.line = tokens.line;
  }
  if (tokens.danger !== undefined) {
    EmColors.danger = tokens.danger;
  }
  if (tokens.dangerSoft !== undefined) {
    EmColors.dangerSoft = tokens.dangerSoft;
  }
  if (tokens.bubbleRadius !== undefined) {
    EmRadius.bubble = tokens.bubbleRadius;
  }
  if (tokens.avatarRadius !== undefined) {
    EmRadius.avatar = tokens.avatarRadius;
    EmRadius.convAvatar = tokens.avatarRadius;
  }
  if (tokens.cardRadius !== undefined) {
    EmRadius.card = tokens.cardRadius;
  }
  if (tokens.buttonRadius !== undefined) {
    EmRadius.button = tokens.buttonRadius;
  }
}

/**
 * 重置全部主题 Token 为默认翡翠绿视觉规范
 */
export function resetEmTheme(): void {
  EmColors.brand = '#0E8A78';
  EmColors.brandSoft = '#EDF3F1';
  EmColors.brandTint = '#D9ECE8';
  EmColors.bg = '#F2F5F4';
  EmColors.surface = '#FFFFFF';
  EmColors.ink = '#16201E';
  EmColors.muted = '#7E8C88';
  EmColors.line = '#E4E9E7';
  EmColors.danger = '#E5484D';
  EmColors.dangerSoft = '#FDECEC';
  EmColors.amber = '#C97A16';
  EmColors.indigo = '#4A5BB5';
  EmColors.rose = '#C2486A';
  EmRadius.bubble = 14;
  EmRadius.avatar = 10;
  EmRadius.convAvatar = 12;
  EmRadius.card = 12;
  EmRadius.button = 12;
}

/** 头像预设调色板（按 ID 稳定映射，保证跨页一致） */
const AVATAR_PALETTE: string[] = [
  '#0E8A78',
  '#4A5BB5',
  '#C97A16',
  '#C2486A',
  '#2E7D6B',
  '#5C6BC0',
  '#B86B27',
  '#2C6E91',
];

/**
 * 根据用户 ID / 群 ID 计算稳定的彩色头像底色
 */
export function emAvatarColor(seed: string): string {
  if (seed.length === 0) {
    return EmColors.brand;
  }
  let hash = 0;
  for (let i = 0; i < seed.length; i++) {
    hash = ((hash * 31) + seed.charCodeAt(i)) & 0x7fffffff;
  }
  return AVATAR_PALETTE[hash % AVATAR_PALETTE.length];
}

/**
 * 提取显示名称的首字符作为头像文字（英文自动大写）
 */
export function emAvatarInitial(name: string): string {
  const trimmed = name.trim();
  if (trimmed.length === 0) {
    return '环';
  }
  return trimmed.slice(0, 1).toUpperCase();
}

/**
 * 两位数补零格式化
 */
function padTwo(n: number): string {
  return n < 10 ? ('0' + String(n)) : String(n);
}

/**
 * 格式化会话/消息时间戳（当天显示 HH:mm，昨天显示「昨天」，更早显示 MM/dd）
 */
export function emFormatTime(timestamp: number): string {
  if (timestamp <= 0) {
    return '';
  }
  const target = new Date(timestamp);
  const now = new Date();
  const sameYear = target.getFullYear() === now.getFullYear();
  const sameMonth = target.getMonth() === now.getMonth();
  const sameDay = target.getDate() === now.getDate();
  if (sameYear && sameMonth && sameDay) {
    return padTwo(target.getHours()) + ':' + padTwo(target.getMinutes());
  }
  const yesterday = new Date(now.getTime() - 24 * 60 * 60 * 1000);
  if (
    target.getFullYear() === yesterday.getFullYear() &&
    target.getMonth() === yesterday.getMonth() &&
    target.getDate() === yesterday.getDate()
  ) {
    return '昨天';
  }
  return padTwo(target.getMonth() + 1) + '/' + padTwo(target.getDate());
}

/** 星期中文名称表（0 为星期日） */
const WEEKDAY_NAMES: string[] = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];

/**
 * 格式化聊天页居中时间分组条文案（对齐微信与 iOS v0.2.1 标准）：
 * - 当天：`HH:mm`
 * - 昨天：`昨天 HH:mm`
 * - 最近 7 天内：`星期X HH:mm`
 * - 更早：`M月d日 HH:mm`
 */
export function emFormatMessageTime(timestamp: number): string {
  if (timestamp <= 0) {
    return '';
  }
  const target = new Date(timestamp);
  const now = new Date();
  const hhmm = padTwo(target.getHours()) + ':' + padTwo(target.getMinutes());

  // 归零到各自当天的 00:00:00 计算自然日差
  const targetDay = new Date(target.getFullYear(), target.getMonth(), target.getDate()).getTime();
  const todayDay = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
  const dayDiff = Math.floor((todayDay - targetDay) / (24 * 60 * 60 * 1000));

  if (dayDiff === 0) {
    return hhmm;
  }
  if (dayDiff === 1) {
    return '昨天 ' + hhmm;
  }
  if (dayDiff > 1 && dayDiff < 7) {
    const weekday = WEEKDAY_NAMES[target.getDay()];
    return weekday + ' ' + hhmm;
  }
  return String(target.getMonth() + 1) + '月' + String(target.getDate()) + '日 ' + hhmm;
}
