// 聊天页（单聊、群聊通用，对齐设计稿翡翠绿主题与 iOS v0.2.3 富媒体气泡与输入栏标准）：
// - 居中时间分组条（相邻消息间隔 > 5 分钟，显示 HH:mm / 昨天 HH:mm / 星期X HH:mm / M月d日 HH:mm）
// - 微信风视频三态气泡（封面 + 底部渐变 + M:SS 时长 + 播放/下载/上传与下载环形进度条）
// - 微信风文件卡片（纯白圆角卡片 + 2 行文件名 + 收发方区分上传/下载进度与文案 + 后缀着色文档图标）
// - 纯净圆角图片气泡（无绿/白外框，支持上传/下载实时进度遮罩与点击大图预览）
// - 微信风语音条（弹性宽度 + 三道声波 1→2→3 逐级律动动画 + 上传/下载双进度 + 秒数）
// - 底部输入栏（语音/表情/加号三按钮统一图标尺寸 + 多行 TextArea 自动增高 + VerticalAlign.Bottom 底对齐）
// - 位置地图卡片（优先走宿主自定义气泡渲染器，内置支持 ext.thumbnailUrl 动态地图渲染）
// - 保留全部 6 个 @BuilderParam 扩展插槽与长按操作菜单

import pasteboard from '@ohos.pasteboard';
import { fileIo as fs } from '@kit.CoreFileKit';
import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import {
  EmAction,
  ActionStyle,
  ChatSlotContext,
  MessageSlotContext,
  ChatSlotRendererEntry,
  MessageSlotRendererEntry,
  MessageActionContext,
  ReactionDetailRequest,
} from '../core/Plugin';
import {
  Ops,
  Intents,
  SlotIds,
  FlowNames,
  EventNames,
  FeatureIds,
  ConversationType,
  Message,
  MessageType,
  MessageStatus,
  MessageDirection,
  Attachment,
  ChatInfoTapPayload,
  MessageLongPressPayload,
  MessageLoadHistoryInput,
  MessageLoadPinnedInput,
  MessageEditInput,
  MessageReactionDetailInput,
  ConversationMarkReadInput,
  MessageSendInput,
  MessageSendVoiceFlowData,
  MessageRecallInput,
  MessageDeleteInput,
  MessageResendInput,
  LocationViewInput,
  FeatureUnavailablePayload,
  FeedbackPayload,
} from '../catalog/Catalog';
import { ChatPageParam } from './PageParams';
import { ComposerPlusPanel } from './ComposerPlusPanel';
import { EmAvatar } from '../components/EmAvatar';
import { EmColors, EmRadius, emAvatarColor, emAvatarInitial, emFormatMessageTime } from '../theme/EmTheme';

@Builder
function emptySlotBuilder() {}

@Builder
function emptyMsgSlotBuilder(_msg: Message) {}

/** 底部输入栏图标按钮统一尺寸（vp） */
const COMPOSER_ICON_BTN_SIZE: number = 36;
/** 底部输入栏三枚图标按钮统一字号（vp），确保视觉大小完全一致 */
const COMPOSER_ICON_FONT_SIZE: number = 18;

/** 内置常用表情快捷列表 */
const QUICK_EMOJIS: string[] = [
  '😀', '😁', '😂', '🤣', '😊', '😍', '🥰', '😎',
  '🤔', '😮', '😢', '😡', '👍', '👏', '🙏', '🎉',
  '❤️', '🔥', '✅', '👌', '🤝', '💪', '🌟', '☕',
];

/** 图片显示尺寸结构 */
interface ImageDisplaySize {
  width: number;
  height: number;
}

/** 文件后缀图标配色与标签 */
interface FileBadgeStyle {
  bgColor: string;
  tag: string;
}

/** 获取消息稳定唯一键（用于进度表、语音播放态与列表键） */
function getMessageKey(msg: Message): string {
  return msg.messageId.length > 0 ? msg.messageId : msg.localId;
}

/** 判断本地沙箱文件路径是否存在 */
function hasValidLocalFile(path: string | undefined): boolean {
  if (path === undefined || path.length === 0) {
    return false;
  }
  try {
    return fs.accessSync(path);
  } catch (_e) {
    return false;
  }
}

/** 将本地路径或远端 URL 规范化为 ArkUI Image / Video 可加载的 URI */
function resolveMediaUri(raw: string | undefined): string {
  if (raw === undefined || raw.length === 0) {
    return '';
  }
  if (raw.startsWith('http://') || raw.startsWith('https://') || raw.startsWith('file://')) {
    return raw;
  }
  if (raw.startsWith('/')) {
    return 'file://' + raw;
  }
  return raw;
}

/** 格式化视频时长为 M:SS（如 0:05、1:23） */
function formatVideoDuration(durationMs: number | undefined): string {
  const totalSec = Math.max(1, Math.round((durationMs !== undefined ? durationMs : 1000) / 1000));
  const mins = Math.floor(totalSec / 60);
  const secs = totalSec % 60;
  const secStr = secs < 10 ? ('0' + String(secs)) : String(secs);
  return String(mins) + ':' + secStr;
}

/** 格式化语音秒数（至少 1 秒） */
function getVoiceSeconds(durationMs: number | undefined): number {
  return Math.max(1, Math.round((durationMs !== undefined ? durationMs : 1000) / 1000));
}

/** 根据语音秒数计算微信风弹性气泡宽度（84vp ~ 210vp） */
function calcVoiceBubbleWidth(durationMs: number | undefined): number {
  const sec = getVoiceSeconds(durationMs);
  return Math.min(210, Math.max(84, 72 + sec * 6));
}

/** 格式化文件字节数（B / KB / M） */
function formatFileSize(bytes: number | undefined): string {
  const size = bytes !== undefined ? bytes : 0;
  if (size >= 1024 * 1024) {
    return (size / (1024 * 1024)).toFixed(1) + ' M';
  }
  if (size >= 1024) {
    return (size / 1024).toFixed(1) + ' KB';
  }
  return String(Math.max(1, size)) + ' B';
}

/** 按文件扩展名返回对应的微信风图标底色与缩写标签 */
function resolveFileBadgeStyle(fileName: string | undefined): FileBadgeStyle {
  const name = fileName !== undefined ? fileName.toLowerCase() : '';
  const dotIdx = name.lastIndexOf('.');
  const ext = dotIdx >= 0 && dotIdx < name.length - 1 ? name.slice(dotIdx + 1) : '';
  if (ext === 'pdf') {
    return { bgColor: '#DC3C3C', tag: 'PDF' };
  }
  if (ext === 'doc' || ext === 'docx') {
    return { bgColor: '#2B6CB0', tag: 'DOC' };
  }
  if (ext === 'xls' || ext === 'xlsx' || ext === 'csv') {
    return { bgColor: '#248A5A', tag: 'XLS' };
  }
  if (ext === 'ppt' || ext === 'pptx') {
    return { bgColor: '#D96B27', tag: 'PPT' };
  }
  if (ext === 'zip' || ext === 'rar' || ext === '7z' || ext === 'tar' || ext === 'gz') {
    return { bgColor: '#C97A16', tag: 'ZIP' };
  }
  if (ext === 'md' || ext === 'txt' || ext === 'json' || ext === 'ets' || ext === 'ts' || ext === 'swift' || ext === 'kt') {
    return { bgColor: '#0E8A78', tag: ext.length <= 4 ? ext.toUpperCase() : 'TXT' };
  }
  return { bgColor: '#4A5BB5', tag: ext.length > 0 && ext.length <= 4 ? ext.toUpperCase() : 'FILE' };
}

/** 按原图宽高比约束图片气泡展示尺寸（min 96, maxW 188, maxH 210） */
function calcImageDisplaySize(att: Attachment | undefined): ImageDisplaySize {
  const rawW = att !== undefined && att.width !== undefined ? att.width : 0;
  const rawH = att !== undefined && att.height !== undefined ? att.height : 0;
  if (rawW <= 0 || rawH <= 0) {
    return { width: 164, height: 164 };
  }
  const maxW = 188;
  const maxH = 210;
  const minSide = 96;
  const ratio = rawW / rawH;
  let w = maxW;
  let h = Math.round(w / ratio);
  if (h > maxH) {
    h = maxH;
    w = Math.round(h * ratio);
  }
  w = Math.max(minSide, Math.min(maxW, w));
  h = Math.max(minSide, Math.min(maxH, h));
  return { width: w, height: h };
}

/** 复制进度字典并更新/删除单项，触发 ArkUI @State 响应式重绘 */
function cloneProgressMap(
  source: Record<string, number>,
  key: string,
  value: number | undefined
): Record<string, number> {
  const next: Record<string, number> = {};
  const keys = Object.keys(source);
  for (let i = 0; i < keys.length; i++) {
    const k = keys[i];
    if (k !== key) {
      next[k] = source[k];
    }
  }
  if (value !== undefined) {
    next[key] = value;
  }
  return next;
}

/**
 * ChatPage — 聊天页（NavDestination，支持 6 个扩展插槽与全套微信风富媒体气泡）
 */
@Component
export struct ChatPage {
  /** 聊天页顶部横幅插槽（SlotIds.chatBanner） */
  @BuilderParam bannerSlot: () => void = emptySlotBuilder;
  /** 输入框上方插槽（SlotIds.composerTop） */
  @BuilderParam composerTopSlot: () => void = emptySlotBuilder;
  /** 输入框下方插槽（SlotIds.composerBottom） */
  @BuilderParam composerBottomSlot: () => void = emptySlotBuilder;
  /** 消息气泡上方插槽（SlotIds.messageBubbleTop） */
  @BuilderParam bubbleTopSlot: (msg: Message) => void = emptyMsgSlotBuilder;
  /** 消息气泡下方插槽（SlotIds.messageBubbleBottom） */
  @BuilderParam bubbleBottomSlot: (msg: Message) => void = emptyMsgSlotBuilder;
  /** 消息状态区域插槽（SlotIds.messageStatus） */
  @BuilderParam messageStatusSlot: (msg: Message) => void = emptyMsgSlotBuilder;

  @State private _conversationId: string = '';
  @State private _convType: ConversationType = ConversationType.Single;
  @State private _title: string = '聊天';
  @State private _messages: Message[] = [];
  @State private _inputText: string = '';
  @State private _voiceMode: boolean = false;
  @State private _showEmojiPanel: boolean = false;
  @State private _showPlusPanel: boolean = false;
  @State private _selectedMsg: Message | null = null;

  // 富媒体交互态：附件上传进度（0–100）、附件下载进度（0–100）、语音声波律动动画、大图/视频预览遮罩
  @State private _uploadProgress: Record<string, number> = {};
  @State private _downloadProgress: Record<string, number> = {};
  @State private _playingVoiceId: string = '';
  @State private _voiceWaveStep: number = 3;
  @State private _previewImageUri: string = '';
  @State private _previewVideoUri: string = '';

  // 二期交互态：多选模式、定位高亮消息、编辑弹窗、表情回应成员详情弹窗
  @State private _multiSelectActive: boolean = false;
  @State private _selectedMsgIds: string[] = [];
  @State private _highlightMsgId: string = '';
  @State private _editingMsg: Message | null = null;
  @State private _editDraftText: string = '';
  @State private _savingEdit: boolean = false;
  @State private _reactionDetailReq: ReactionDetailRequest | null = null;
  @State private _reactionDetailUsers: string[] = [];
  @State private _loadingReactionDetail: boolean = false;
  /** 用户资料缓存版本号（资料更新时驱动头像与昵称即时刷新） */
  @State private _profileVersion: number = 0;

  private _listScroller: Scroller = new Scroller();
  private _unsub: (() => void) | null = null;
  private _unsubUsers: (() => void) | null = null;
  private _unsubUpload: (() => void) | null = null;
  private _unsubMultiSelect: (() => void) | null = null;
  private _unsubScroll: (() => void) | null = null;
  private _unsubEdit: (() => void) | null = null;
  private _unsubReactionDetail: (() => void) | null = null;
  private _voiceAnimTimer: number = -1;
  private _voiceStopTimer: number = -1;

  /** 初始化聊天会话并拉取历史消息、置顶消息、清除未读数 */
  private _initChat(param: ChatPageParam): void {
    this._conversationId = param.conversationId;
    this._convType = param.type;
    this._title = (param.title !== undefined && param.title.length > 0) ? param.title : param.conversationId;

    this._cleanupSubscriptions();
    // 订阅全附件发送上传实时进度，驱动图片/视频/文件/语音气泡上传态刷新
    this._unsubUpload = emKitSdk.subscribeUploadProgress((progressMap: Record<string, number>): void => {
      this._uploadProgress = progressMap;
    });
    // 订阅多选模式与选中消息列表
    this._unsubMultiSelect = emKit.subscribeMultiSelect((convId: string, selectedIds: string[]): void => {
      this._multiSelectActive = convId.length > 0 && convId === this._conversationId;
      this._selectedMsgIds = selectedIds;
    });
    // 订阅引用点击 / 置顶回跳滚动定位原消息请求
    this._unsubScroll = emKit.subscribeScrollToMessage(this._conversationId, (targetMsgId: string): void => {
      this._scrollToAndHighlight(targetMsgId);
    });
    // 订阅编辑消息弹窗请求
    this._unsubEdit = emKit.subscribeEditMessageRequest((msg: Message): void => {
      if (msg.conversationId === this._conversationId) {
        this._editingMsg = msg;
        this._editDraftText = msg.text ?? '';
      }
    });
    // 订阅表情回应成员详情弹窗请求
    this._unsubReactionDetail = emKit.subscribeReactionDetail((req: ReactionDetailRequest): void => {
      this._openReactionDetail(req);
    });

    // 订阅用户资料缓存变更，驱动气泡头像、发送者昵称与单聊标题栏实时刷新
    this._unsubUsers = emKitSdk.dataLayer.subscribeUsers((ver: number): void => {
      this._profileVersion = ver;
      this._refreshSingleTitle();
    });

    this._unsub = emKitSdk.dataLayer.subscribeMessages(
      this._convType,
      this._conversationId,
      (items: Message[]): void => {
        const prevLen = this._messages.length;
        this._messages = items;
        // 针对消息列表中的发送者与当前登录用户批量触发缺失资料拉取
        this._requestMissingProfiles(items);
        if (items.length > 0 && items.length >= prevLen) {
          setTimeout((): void => {
            this._listScroller.scrollToIndex(items.length - 1);
          }, 50);
        }
      }
    );

    // 进入聊天页立即对当前用户与会话对象触发缺失资料拉取
    this._requestMissingProfiles(this._messages);

    const histIn: MessageLoadHistoryInput = {
      conversationId: this._conversationId,
      type: this._convType,
      limit: 20,
    };
    emKit.run(Ops.messageLoadHistory, histIn).catch((): void => {});

    // 拉取会话置顶消息列表以驱动顶部置顶横幅
    const pinLoadIn: MessageLoadPinnedInput = {
      conversationId: this._conversationId,
      type: this._convType,
    };
    emKit.run(Ops.messageLoadPinned, pinLoadIn).catch((): void => {});

    const readIn: ConversationMarkReadInput = {
      conversationId: this._conversationId,
      type: this._convType,
    };
    emKit.run(Ops.conversationMarkRead, readIn).catch((): void => {});
  }

  /** 清理全部页面订阅句柄 */
  private _cleanupSubscriptions(): void {
    if (this._unsub !== null) {
      this._unsub();
      this._unsub = null;
    }
    if (this._unsubUsers !== null) {
      this._unsubUsers();
      this._unsubUsers = null;
    }
    if (this._unsubUpload !== null) {
      this._unsubUpload();
      this._unsubUpload = null;
    }
    if (this._unsubMultiSelect !== null) {
      this._unsubMultiSelect();
      this._unsubMultiSelect = null;
    }
    if (this._unsubScroll !== null) {
      this._unsubScroll();
      this._unsubScroll = null;
    }
    if (this._unsubEdit !== null) {
      this._unsubEdit();
      this._unsubEdit = null;
    }
    if (this._unsubReactionDetail !== null) {
      this._unsubReactionDetail();
      this._unsubReactionDetail = null;
    }
  }

  aboutToDisappear(): void {
    this._stopVoicePlayback();
    this._cleanupSubscriptions();
    if (this._multiSelectActive) {
      emKit.exitMultiSelect();
    }
  }

  /** 滚动定位到指定原消息并短暂高亮提示 */
  private _scrollToAndHighlight(targetMsgId: string): void {
    for (let i = 0; i < this._messages.length; i++) {
      if (this._messages[i].messageId === targetMsgId || this._messages[i].localId === targetMsgId) {
        this._listScroller.scrollToIndex(i, true);
        this._highlightMsgId = targetMsgId;
        setTimeout((): void => {
          if (this._highlightMsgId === targetMsgId) {
            this._highlightMsgId = '';
          }
        }, 1600);
        return;
      }
    }
    const fb: FeedbackPayload = { kind: 'info', messageKey: 'message_not_in_window' };
    emKit.emitEvent(EventNames.feedback, fb as Object);
  }

  /** 提交已编辑文本消息（调用 Ops.messageEdit） */
  private async _submitEditMessage(): Promise<void> {
    const target = this._editingMsg;
    const nextText = this._editDraftText.trim();
    if (target === null || nextText.length === 0 || this._savingEdit) {
      return;
    }
    this._savingEdit = true;
    try {
      const editIn: MessageEditInput = {
        messageId: target.messageId,
        text: nextText,
      };
      await emKit.run(Ops.messageEdit, editIn);
      this._editingMsg = null;
      this._editDraftText = '';
      const fb: FeedbackPayload = { kind: 'info', messageKey: 'message_edited' };
      emKit.emitEvent(EventNames.feedback, fb as Object);
    } catch (_e) {
      const fb: FeedbackPayload = { kind: 'error', messageKey: 'edit_failed' };
      emKit.emitEvent(EventNames.feedback, fb as Object);
    } finally {
      this._savingEdit = false;
    }
  }

  /** 打开表情回应成员详情弹窗并调用 Ops.messageReactionDetail */
  private _openReactionDetail(req: ReactionDetailRequest): void {
    this._reactionDetailReq = req;
    this._reactionDetailUsers = [];
    this._loadingReactionDetail = true;
    const detailIn: MessageReactionDetailInput = {
      messageId: req.messageId,
      reaction: req.reaction,
      limit: 50,
    };
    emKit.run(Ops.messageReactionDetail, detailIn)
      .then((res): void => {
        this._reactionDetailUsers = res.userIds;
      })
      .catch((): void => {
        // 回退读取本地消息缓存上的 userList
        const localMsg = emKitSdk.dataLayer.findMessageById(req.messageId);
        if (localMsg !== undefined && localMsg.reactions !== undefined) {
          for (let i = 0; i < localMsg.reactions.length; i++) {
            if (localMsg.reactions[i].reaction === req.reaction) {
              this._reactionDetailUsers = localMsg.reactions[i].userList.slice();
              break;
            }
          }
        }
      })
      .finally((): void => {
        this._loadingReactionDetail = false;
      });
  }

  /** 构造当前被长按消息的完整菜单动作列表（基础动作 + 全部插件上下文动作） */
  private _buildLongPressActions(msg: Message): EmAction[] {
    const list: EmAction[] = [];
    // 基础动作：复制
    list.push({
      id: 'copy',
      label: '复制',
      icon: 'copy',
      style: ActionStyle.Default,
      perform: (): void => {
        this._selectedMsg = null;
        this._copyMessage(msg);
      },
    });
    // 基础动作：撤回（仅己方消息）
    if (msg.direction === MessageDirection.Send) {
      list.push({
        id: 'recall',
        label: '撤回',
        icon: 'recall',
        style: ActionStyle.Default,
        perform: (): void => {
          this._selectedMsg = null;
          this._confirmRecallMessage(msg);
        },
      });
    }
    // 汇总全部内置与外部插件提供的上下文动作（引用 / 编辑 / 置顶 / 转发 / 多选 / 举报 / 表情回应 / 翻译 / 话题）
    const actCtx: MessageActionContext = {
      message: msg,
      conversationId: this._conversationId,
      conversationType: this._convType,
      closeMenu: (): void => {
        this._selectedMsg = null;
      },
    };
    const pluginActions = emKit.getMessageActions(actCtx);
    for (let i = 0; i < pluginActions.length; i++) {
      list.push(pluginActions[i]);
    }
    // 基础动作：删除
    list.push({
      id: 'delete',
      label: '删除',
      icon: 'delete',
      style: ActionStyle.Destructive,
      perform: (): void => {
        this._selectedMsg = null;
        this._confirmDeleteMessage(msg);
      },
    });
    return list;
  }

  /** 构造聊天页级插槽上下文 */
  private _chatSlotCtx(): ChatSlotContext {
    return {
      conversationId: this._conversationId,
      conversationType: this._convType,
    };
  }

  /** 构造消息级插槽上下文 */
  private _msgSlotCtx(msg: Message): MessageSlotContext {
    return {
      conversationId: this._conversationId,
      conversationType: this._convType,
      message: msg,
    };
  }

  /** 发送文本消息 */
  private _sendText(): void {
    const content = this._inputText.trim();
    if (content.length === 0 || this._conversationId.length === 0) {
      return;
    }
    this._inputText = '';
    const now = Date.now();
    const ext: Record<string, string> = {};
    const msg: Message = {
      messageId: '',
      localId: 'local_' + String(now),
      conversationId: this._conversationId,
      conversationType: this._convType,
      from: emKitSdk.currentUserId,
      to: this._conversationId,
      type: MessageType.Text,
      text: content,
      timestamp: now,
      localTimestamp: now,
      status: MessageStatus.Sending,
      direction: MessageDirection.Send,
      ext: ext,
    };
    const sendIn: MessageSendInput = { message: msg };
    emKit.run(Ops.messageSend, sendIn).catch((): void => {});
  }

  /** 查询单条消息的实时上传进度（兼容 messageId 与 localId 双键） */
  private _getUploadProgress(msg: Message): number | undefined {
    const key = getMessageKey(msg);
    const byKey = this._uploadProgress[key];
    if (byKey !== undefined) {
      return byKey;
    }
    if (msg.localId.length > 0 && msg.localId !== key) {
      return this._uploadProgress[msg.localId];
    }
    return undefined;
  }

  /** 查询单条消息的实时下载进度 */
  private _getDownloadProgress(msg: Message): number | undefined {
    return this._downloadProgress[getMessageKey(msg)];
  }

  /** 查询单条消息当前生效的传输进度（优先上传进度，其次下载进度） */
  private _getActiveTransferProgress(msg: Message): number | undefined {
    const up = this._getUploadProgress(msg);
    if (up !== undefined) {
      return up;
    }
    return this._getDownloadProgress(msg);
  }

  /** 触发带实时进度的附件下载（图片 / 视频 / 文件 / 语音共用） */
  private _startAttachmentDownload(msg: Message): void {
    const key = getMessageKey(msg);
    if (this._downloadProgress[key] !== undefined || msg.messageId.length === 0) {
      return;
    }
    this._downloadProgress = cloneProgressMap(this._downloadProgress, key, 1);
    emKitSdk.downloadAttachmentWithProgress(msg.messageId, (pct: number): void => {
      this._downloadProgress = cloneProgressMap(this._downloadProgress, key, pct);
    }).then((_localPath: string): void => {
      this._downloadProgress = cloneProgressMap(this._downloadProgress, key, undefined);
    }).catch((): void => {
      this._downloadProgress = cloneProgressMap(this._downloadProgress, key, undefined);
      const fb: FeedbackPayload = { kind: 'error', messageKey: 'download_failed' };
      emKit.emitEvent(EventNames.feedback, fb as Object);
    });
  }

  /** 停止语音播放并复位三道声波指示 */
  private _stopVoicePlayback(): void {
    if (this._voiceAnimTimer !== -1) {
      clearInterval(this._voiceAnimTimer);
      this._voiceAnimTimer = -1;
    }
    if (this._voiceStopTimer !== -1) {
      clearTimeout(this._voiceStopTimer);
      this._voiceStopTimer = -1;
    }
    this._playingVoiceId = '';
    this._voiceWaveStep = 3;
  }

  /** 点击语音气泡：切换播放/停止并触发 1→2→3 声波逐级律动动画 */
  private _toggleVoicePlayback(msg: Message): void {
    const key = getMessageKey(msg);
    if (this._playingVoiceId === key) {
      this._stopVoicePlayback();
      return;
    }
    this._stopVoicePlayback();

    // 若为接收方且本地附件尚未下载，触发带实时进度的下载
    if (
      msg.direction === MessageDirection.Receive &&
      !hasValidLocalFile(msg.attachment?.localPath) &&
      msg.messageId.length > 0
    ) {
      this._startAttachmentDownload(msg);
    }

    this._playingVoiceId = key;
    this._voiceWaveStep = 1;
    this._voiceAnimTimer = setInterval((): void => {
      this._voiceWaveStep = (this._voiceWaveStep % 3) + 1;
    }, 320);

    const playMs = Math.max(1500, getVoiceSeconds(msg.attachment?.durationMs) * 1000);
    this._voiceStopTimer = setTimeout((): void => {
      this._stopVoicePlayback();
    }, playMs);
  }

  /** 点击视频气泡：未下载时开始下载，已下载/发送方则打开视频播放层 */
  private _onVideoBubbleTap(msg: Message): void {
    const key = getMessageKey(msg);
    if (this._downloadProgress[key] !== undefined) {
      return;
    }
    const isSend = msg.direction === MessageDirection.Send;
    const localPath = msg.attachment?.localPath;
    const ready = isSend || hasValidLocalFile(localPath);
    if (!ready) {
      this._startAttachmentDownload(msg);
      return;
    }
    const videoUri = resolveMediaUri(
      hasValidLocalFile(localPath) ? localPath : msg.attachment?.remoteUrl
    );
    if (videoUri.length > 0) {
      this._previewVideoUri = videoUri;
    } else {
      const fb: FeedbackPayload = { kind: 'info', messageKey: 'video_not_ready' };
      emKit.emitEvent(EventNames.feedback, fb as Object);
    }
  }

  /** 点击文件卡片：接收方未下载时触发带进度下载，已下载/发送方弹窗展示文件详情 */
  private _onFileBubbleTap(msg: Message): void {
    const key = getMessageKey(msg);
    if (this._downloadProgress[key] !== undefined) {
      return;
    }
    const isSend = msg.direction === MessageDirection.Send;
    const localPath = msg.attachment?.localPath;
    const hasLocal = hasValidLocalFile(localPath);
    if (!isSend && !hasLocal) {
      this._startAttachmentDownload(msg);
      return;
    }
    const fileName = msg.attachment?.fileName ?? '未知文件';
    const sizeText = formatFileSize(msg.attachment?.sizeBytes);
    AlertDialog.show({
      title: '文件详情',
      message: fileName + '\n大小：' + sizeText + (localPath !== undefined && localPath.length > 0 ? '\n路径：' + localPath : ''),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      confirm: {
        value: '知道了',
        fontColor: EmColors.brand,
        action: (): void => {},
      },
    });
  }

  /** 点击图片气泡：打开大图预览遮罩 */
  private _onImageBubbleTap(msg: Message): void {
    const uri = this._resolveImageSource(msg);
    if (uri.length > 0) {
      this._previewImageUri = uri;
    }
  }

  /** 点击位置卡片：触发标准 Ops.locationView 操作 */
  private _onLocationBubbleTap(msg: Message): void {
    if (msg.location === undefined) {
      return;
    }
    const viewIn: LocationViewInput = {
      location: msg.location,
      messageId: getMessageKey(msg),
    };
    emKit.run(Ops.locationView, viewIn).catch((): void => {});
  }

  /** 解析图片气泡最佳加载源（优先本地存在文件，其次缩略图，最后原图 URL） */
  private _resolveImageSource(msg: Message): string {
    const att = msg.attachment;
    if (att === undefined) {
      return '';
    }
    if (hasValidLocalFile(att.localPath)) {
      return resolveMediaUri(att.localPath);
    }
    if (att.thumbnailUrl !== undefined && att.thumbnailUrl.length > 0) {
      return resolveMediaUri(att.thumbnailUrl);
    }
    if (att.remoteUrl !== undefined && att.remoteUrl.length > 0) {
      return resolveMediaUri(att.remoteUrl);
    }
    return resolveMediaUri(att.localPath);
  }

  /** 解析视频封面加载源 */
  private _resolveVideoThumbSource(msg: Message): string {
    const att = msg.attachment;
    if (att === undefined) {
      return '';
    }
    if (att.thumbnailUrl !== undefined && att.thumbnailUrl.length > 0) {
      return resolveMediaUri(att.thumbnailUrl);
    }
    return '';
  }

  /** 复制消息文本到系统剪贴板并发出 feedback 事件 */
  private _copyMessage(msg: Message): void {
    const text = msg.text !== undefined && msg.text.length > 0 ? msg.text : emKit.renderMessageSummary(msg);
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setData(data).catch((): void => {});
    } catch (_e) {
      // 模拟器无剪贴板服务时静默降级
    }
    const fb: FeedbackPayload = { kind: 'copied', messageKey: 'copied' };
    emKit.emitEvent(EventNames.feedback, fb as Object);
  }

  /** 二次确认后撤回消息 */
  private _confirmRecallMessage(msg: Message): void {
    AlertDialog.show({
      title: '撤回消息',
      message: '确认撤回这条消息吗？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        fontColor: EmColors.muted,
        action: (): void => {},
      },
      secondaryButton: {
        value: '确认撤回',
        fontColor: EmColors.danger,
        action: (): void => {
          const recallIn: MessageRecallInput = { messageId: msg.messageId };
          emKit.run(Ops.messageRecall, recallIn).catch((): void => {
            const fb: FeedbackPayload = { kind: 'error', messageKey: 'recall_failed' };
            emKit.emitEvent(EventNames.feedback, fb as Object);
          });
        },
      },
    });
  }

  /** 二次确认后删除消息 */
  private _confirmDeleteMessage(msg: Message): void {
    AlertDialog.show({
      title: '删除消息',
      message: '确认删除这条消息吗？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        fontColor: EmColors.muted,
        action: (): void => {},
      },
      secondaryButton: {
        value: '确认删除',
        fontColor: EmColors.danger,
        action: (): void => {
          const delIn: MessageDeleteInput = { messageId: msg.messageId };
          emKit.run(Ops.messageDelete, delIn).catch((): void => {});
        },
      },
    });
  }

  /** 触发后续期翻译占位事件 */
  private _triggerTranslateUnavailable(): void {
    const payload: FeatureUnavailablePayload = { feature: FeatureIds.messageTranslate };
    emKit.emitEvent(EventNames.featureUnavailable, payload as Object);
  }

  /** 获取消息状态文案 */
  private _statusLabel(status: MessageStatus): string {
    if (status === MessageStatus.Sending) {
      return '发送中';
    }
    if (status === MessageStatus.Failed) {
      return '重发';
    }
    return '';
  }

  /** 判断是否需要展示居中时间分组条（首条消息或与上一条消息间隔超过 5 分钟） */
  private _shouldShowTime(idx: number): boolean {
    if (idx === 0) {
      return true;
    }
    const prev = this._messages[idx - 1];
    const curr = this._messages[idx];
    return (curr.timestamp - prev.timestamp) > 5 * 60 * 1000;
  }

  /** 获取头像标识 ID */
  private _avatarUserId(msg: Message): string {
    if (msg.direction === MessageDirection.Send) {
      return emKitSdk.currentUserId.length > 0 ? emKitSdk.currentUserId : '我';
    }
    return msg.from.length > 0 ? msg.from : this._conversationId;
  }

  /** 根据用户 ID 读取展示昵称（优先 user.nickname，回退 userId） */
  private _senderDisplayName(uid: string): string {
    if (uid.length === 0) {
      return '';
    }
    const user = emKitSdk.dataLayer.getUser(uid);
    if (user !== undefined && user.nickname !== undefined && user.nickname.length > 0) {
      return user.nickname;
    }
    return uid;
  }

  /** 根据用户 ID 读取头像 URL（无头像时返回空串，由 EmAvatar 回退彩色首字占位） */
  private _senderAvatarUrl(uid: string): string {
    if (uid.length === 0) {
      return '';
    }
    const user = emKitSdk.dataLayer.getUser(uid);
    if (user !== undefined && user.avatarUrl !== undefined && user.avatarUrl.length > 0) {
      return user.avatarUrl;
    }
    return '';
  }

  /** 单聊模式下若对端昵称已写入数据层，自动同步顶部导航标题 */
  private _refreshSingleTitle(): void {
    if (this._convType !== ConversationType.Single || this._conversationId.length === 0) {
      return;
    }
    const peer = emKitSdk.dataLayer.getUser(this._conversationId);
    if (peer !== undefined && peer.nickname !== undefined && peer.nickname.length > 0) {
      this._title = peer.nickname;
    }
  }

  /** 批量触发当前会话缺失发送者资料（含当前登录用户与单聊对端）的按需拉取 */
  private _requestMissingProfiles(messages: Message[]): void {
    const ids: string[] = [];
    if (emKitSdk.currentUserId.length > 0) {
      ids.push(emKitSdk.currentUserId);
    }
    if (this._convType === ConversationType.Single && this._conversationId.length > 0) {
      ids.push(this._conversationId);
    }
    for (let i = 0; i < messages.length; i++) {
      const sender = messages[i].from;
      if (sender.length > 0) {
        ids.push(sender);
      }
    }
    if (ids.length > 0) {
      emKitSdk.ensureUsersLoaded(ids).catch((): void => {});
    }
  }

  /** 触发消息长按菜单与命名意图 */
  private _onBubbleLongPress(msg: Message): void {
    this._selectedMsg = msg;
    const payload: MessageLongPressPayload = { messageId: msg.messageId };
    emKit.intents.emit(Intents.messageLongPress, payload);
  }

  // ── 富媒体气泡 @Builder ───────────────────────────────────────────────────

  /** 纯净圆角图片气泡（无多余绿/白气泡外框，支持实时上传与下载双进度遮罩） */
  @Builder
  private _imageBubble(msg: Message) {
    Stack({ alignContent: Alignment.Center }) {
      if (this._resolveImageSource(msg).length > 0) {
        Image(this._resolveImageSource(msg))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
      } else {
        Text('图片')
          .fontSize(13)
          .fontColor(EmColors.muted)
      }

      // 上传或下载进行中时，叠加半透明遮罩与实时百分比进度
      if (this._getActiveTransferProgress(msg) !== undefined) {
        Column({ space: 6 }) {
          Progress({
            value: this._getActiveTransferProgress(msg) ?? 0,
            total: 100,
            type: ProgressType.Ring,
          })
            .width(36)
            .height(36)
            .color('#FFFFFF')
            .backgroundColor('#47FFFFFF')
            .style({ strokeWidth: 2.6 })

          Text(
            (this._getUploadProgress(msg) !== undefined ? '上传中 ' : '下载中 ') +
              String(this._getActiveTransferProgress(msg) ?? 0) + '%'
          )
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor('#73000000')
      }
    }
    .width(calcImageDisplaySize(msg.attachment).width)
    .height(calcImageDisplaySize(msg.attachment).height)
    .borderRadius(12)
    .clip(true)
    .backgroundColor(EmColors.brandSoft)
    .onClick(() => {
      this._onImageBubbleTap(msg);
    })
  }

  /** 微信风视频三态气泡（封面 + 底部渐变 + M:SS 时长 + 播放/下载/上传与下载环形进度条） */
  @Builder
  private _videoBubble(msg: Message) {
    Stack({ alignContent: Alignment.Center }) {
      // 底层视频封面缩略图
      if (this._resolveVideoThumbSource(msg).length > 0) {
        Image(this._resolveVideoThumbSource(msg))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
      }

      // 底部渐变暗角 + 右下角 M:SS 时长标签
      Column() {
        Blank()
        Row() {
          Blank()
          Text(formatVideoDuration(msg.attachment?.durationMs))
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .margin({ right: 8, bottom: 6 })
        }
        .width('100%')
        .height(44)
        .alignItems(VerticalAlign.Bottom)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [['#00000000', 0.0], ['#8C000000', 1.0]],
        })
      }
      .width('100%')
      .height('100%')

      // 中央三态圆形控制浮层：上传/下载中（环形进度 + 百分比） / 已就绪（播放） / 未下载（下载箭头）
      if (this._getActiveTransferProgress(msg) !== undefined) {
        Stack({ alignContent: Alignment.Center }) {
          Progress({
            value: this._getActiveTransferProgress(msg) ?? 0,
            total: 100,
            type: ProgressType.Ring,
          })
            .width(44)
            .height(44)
            .color('#FFFFFF')
            .backgroundColor('#47FFFFFF')
            .style({ strokeWidth: 2.8 })

          Text(String(this._getActiveTransferProgress(msg) ?? 0) + '%')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
        }
        .width(48)
        .height(48)
        .borderRadius(24)
        .backgroundColor('#61000000')
      } else {
        Stack({ alignContent: Alignment.Center }) {
          Text(
            (msg.direction === MessageDirection.Send || hasValidLocalFile(msg.attachment?.localPath))
              ? '▶'
              : '↓'
          )
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .margin({
              left: (msg.direction === MessageDirection.Send || hasValidLocalFile(msg.attachment?.localPath)) ? 3 : 0,
            })
        }
        .width(48)
        .height(48)
        .borderRadius(24)
        .backgroundColor('#61000000')
        .border({ width: 1.6, color: '#EBFFFFFF' })
      }
    }
    .width(196)
    .height(152)
    .borderRadius(12)
    .clip(true)
    .backgroundColor('#1A2220')
    .onClick(() => {
      this._onVideoBubbleTap(msg);
    })
  }

  /** 微信风文件卡片（纯白圆角卡片 + 2 行文件名 + 收发方区分上传/下载文案与进度条 + 后缀着色图标） */
  @Builder
  private _fileBubble(msg: Message) {
    Row({ space: 10 }) {
      Column({ space: 5 }) {
        Text(msg.attachment?.fileName ?? '未知文件')
          .fontSize(14.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(EmColors.ink)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        // 发送方区分「上传中 xx% / 已上传」，接收方区分「点击下载 / 下载中 xx% / 已下载」
        if (msg.direction === MessageDirection.Send) {
          if (this._getUploadProgress(msg) !== undefined) {
            Text(formatFileSize(msg.attachment?.sizeBytes) + ' · 上传中 ' + String(this._getUploadProgress(msg) ?? 0) + '%')
              .fontSize(11.5)
              .fontColor(EmColors.brand)
            Progress({
              value: this._getUploadProgress(msg) ?? 0,
              total: 100,
              type: ProgressType.Linear,
            })
              .width('100%')
              .color(EmColors.brand)
              .backgroundColor(EmColors.line)
              .style({ strokeWidth: 3 })
          } else {
            Text(formatFileSize(msg.attachment?.sizeBytes) + ' · 已上传')
              .fontSize(11.5)
              .fontColor(EmColors.muted)
          }
        } else {
          if (this._getDownloadProgress(msg) !== undefined) {
            Text(formatFileSize(msg.attachment?.sizeBytes) + ' · 下载中 ' + String(this._getDownloadProgress(msg) ?? 0) + '%')
              .fontSize(11.5)
              .fontColor(EmColors.brand)
            Progress({
              value: this._getDownloadProgress(msg) ?? 0,
              total: 100,
              type: ProgressType.Linear,
            })
              .width('100%')
              .color(EmColors.brand)
              .backgroundColor(EmColors.line)
              .style({ strokeWidth: 3 })
          } else {
            Text(
              hasValidLocalFile(msg.attachment?.localPath)
                ? (formatFileSize(msg.attachment?.sizeBytes) + ' · 已下载')
                : (formatFileSize(msg.attachment?.sizeBytes) + ' · 点击下载')
            )
              .fontSize(11.5)
              .fontColor(EmColors.muted)
          }
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      // 右侧按后缀着色的文档图标
      Stack({ alignContent: Alignment.Center }) {
        Text(resolveFileBadgeStyle(msg.attachment?.fileName).tag)
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
      }
      .width(42)
      .height(48)
      .borderRadius(8)
      .backgroundColor(resolveFileBadgeStyle(msg.attachment?.fileName).bgColor)
    }
    .width(236)
    .padding({ left: 12, right: 12, top: 12, bottom: 10 })
    .backgroundColor(EmColors.surface)
    .borderRadius(12)
    .border({ width: 0.8, color: EmColors.line })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this._onFileBubbleTap(msg);
    })
  }

  /** 三道声波指示（支持 1→2→3 逐级律动动画；发送方自右向左递增，接收方自左向右递增） */
  @Builder
  private _voiceWaveBars(isSend: boolean, activeStep: number) {
    Row({ space: 2.5 }) {
      if (isSend) {
        // 发送方：左高右低，自右向左 1→2→3 扩散
        Column()
          .width(2.5)
          .height(14)
          .borderRadius(1.5)
          .backgroundColor('#FFFFFF')
          .opacity(activeStep >= 3 ? 1.0 : 0.25)
        Column()
          .width(2.5)
          .height(10)
          .borderRadius(1.5)
          .backgroundColor('#FFFFFF')
          .opacity(activeStep >= 2 ? 1.0 : 0.25)
        Column()
          .width(2.5)
          .height(6)
          .borderRadius(1.5)
          .backgroundColor('#FFFFFF')
          .opacity(activeStep >= 1 ? 1.0 : 0.25)
      } else {
        // 接收方：左低右高，自左向右 1→2→3 扩散
        Column()
          .width(2.5)
          .height(6)
          .borderRadius(1.5)
          .backgroundColor(EmColors.brand)
          .opacity(activeStep >= 1 ? 1.0 : 0.25)
        Column()
          .width(2.5)
          .height(10)
          .borderRadius(1.5)
          .backgroundColor(EmColors.brand)
          .opacity(activeStep >= 2 ? 1.0 : 0.25)
        Column()
          .width(2.5)
          .height(14)
          .borderRadius(1.5)
          .backgroundColor(EmColors.brand)
          .opacity(activeStep >= 3 ? 1.0 : 0.25)
      }
    }
    .height(18)
    .alignItems(VerticalAlign.Center)
  }

  /** 语音气泡显示文案（上传中 / 下载中 / 秒数） */
  private _voiceBubbleLabel(msg: Message): string {
    const up = this._getUploadProgress(msg);
    if (up !== undefined) {
      return '上传中 ' + String(up) + '%';
    }
    const down = this._getDownloadProgress(msg);
    if (down !== undefined) {
      return '下载中 ' + String(down) + '%';
    }
    return String(getVoiceSeconds(msg.attachment?.durationMs)) + '"';
  }

  /** 微信风语音条（弹性宽度 + 三道声波逐级律动动画 + 上传/下载双进度 + 秒数） */
  @Builder
  private _voiceBubble(msg: Message) {
    Row({ space: 8 }) {
      if (msg.direction === MessageDirection.Send) {
        Blank()
        Text(this._voiceBubbleLabel(msg))
          .fontSize(this._getActiveTransferProgress(msg) !== undefined ? 12 : 14)
          .fontWeight(FontWeight.Medium)
          .fontColor(EmColors.surface)
        this._voiceWaveBars(
          true,
          this._playingVoiceId === getMessageKey(msg) ? this._voiceWaveStep : 3
        )
      } else {
        this._voiceWaveBars(
          false,
          this._playingVoiceId === getMessageKey(msg) ? this._voiceWaveStep : 3
        )
        Text(this._voiceBubbleLabel(msg))
          .fontSize(this._getActiveTransferProgress(msg) !== undefined ? 12 : 14)
          .fontWeight(FontWeight.Medium)
          .fontColor(EmColors.ink)
        Blank()
      }
    }
    .width(
      this._getActiveTransferProgress(msg) !== undefined
        ? Math.max(132, calcVoiceBubbleWidth(msg.attachment?.durationMs))
        : calcVoiceBubbleWidth(msg.attachment?.durationMs)
    )
    .height(40)
    .padding({ left: 13, right: 13 })
    .borderRadius(
      msg.direction === MessageDirection.Send
        ? { topLeft: EmRadius.bubble, topRight: 4, bottomLeft: EmRadius.bubble, bottomRight: EmRadius.bubble }
        : { topLeft: 4, topRight: EmRadius.bubble, bottomLeft: EmRadius.bubble, bottomRight: EmRadius.bubble }
    )
    .backgroundColor(msg.direction === MessageDirection.Send ? EmColors.brand : EmColors.surface)
    .border(
      msg.direction === MessageDirection.Receive
        ? { width: 0.5, color: EmColors.line }
        : { width: 0, color: Color.Transparent }
    )
    .onClick(() => {
      this._toggleVoicePlayback(msg);
    })
  }

  /** 内置位置地图卡片（当宿主未注册自定义气泡渲染器时兜底，直接支持 ext.thumbnailUrl 地图渲染） */
  @Builder
  private _locationBubble(msg: Message) {
    Column({ space: 0 }) {
      Column({ space: 2 }) {
        Text(msg.location?.name ?? '位置')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(EmColors.ink)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Text(
          msg.location?.address !== undefined && msg.location.address.length > 0
            ? msg.location.address
            : (msg.location !== undefined
              ? (msg.location.latitude.toFixed(4) + ', ' + msg.location.longitude.toFixed(4))
              : '')
        )
          .fontSize(11.5)
          .fontColor(EmColors.muted)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 10, bottom: 8 })
      .alignItems(HorizontalAlign.Start)

      // 下方地图缩略图（支持 ext['thumbnailUrl'] 真实渲染）
      Stack({ alignContent: Alignment.Center }) {
        if (msg.ext['thumbnailUrl'] !== undefined && msg.ext['thumbnailUrl'].length > 0) {
          Image(resolveMediaUri(msg.ext['thumbnailUrl']))
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
        } else {
          Text('📍 地图预览')
            .fontSize(12)
            .fontColor(EmColors.muted)
        }
      }
      .width('100%')
      .height(110)
      .backgroundColor(EmColors.brandSoft)
    }
    .width(230)
    .backgroundColor(EmColors.surface)
    .borderRadius(12)
    .border({ width: 0.8, color: EmColors.line })
    .clip(true)
    .onClick(() => {
      this._onLocationBubbleTap(msg);
    })
  }

  /** 个人名片卡片气泡 */
  @Builder
  private _userCardBubble(msg: Message) {
    Column({ space: 0 }) {
      Row({ space: 10 }) {
        EmAvatar({
          userId: msg.card?.userId ?? 'card',
          displayName: msg.card?.nickname ?? msg.card?.userId ?? '名',
          avatarUrl: msg.card?.avatarUrl ?? '',
          avatarSize: 40,
          radius: 8,
          initialFontSize: 15,
        })

        Column({ space: 2 }) {
          Text(msg.card?.nickname ?? msg.card?.userId ?? '用户')
            .fontSize(14.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(EmColors.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(msg.card?.userId ?? '')
            .fontSize(11.5)
            .fontColor(EmColors.muted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 12, bottom: 10 })

      Divider().color(EmColors.line)

      Text('个人名片')
        .fontSize(11)
        .fontColor(EmColors.muted)
        .width('100%')
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    }
    .width(220)
    .backgroundColor(EmColors.surface)
    .borderRadius(12)
    .border({ width: 0.8, color: EmColors.line })
    .clip(true)
  }

  /** 默认文本消息气泡 */
  @Builder
  private _textBubble(msg: Message) {
    Column() {
      Text(emKit.renderMessageSummary(msg))
        .fontSize(15)
        .lineHeight(21)
        .fontColor(msg.direction === MessageDirection.Send ? EmColors.surface : EmColors.ink)
    }
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 13, right: 13, top: 9, bottom: 9 })
    .borderRadius(
      msg.direction === MessageDirection.Send
        ? { topLeft: EmRadius.bubble, topRight: 4, bottomLeft: EmRadius.bubble, bottomRight: EmRadius.bubble }
        : { topLeft: 4, topRight: EmRadius.bubble, bottomLeft: EmRadius.bubble, bottomRight: EmRadius.bubble }
    )
    .backgroundColor(msg.direction === MessageDirection.Send ? EmColors.brand : EmColors.surface)
    .border(
      msg.direction === MessageDirection.Receive
        ? { width: 0.5, color: EmColors.line }
        : { width: 0, color: Color.Transparent }
    )
  }

  /** 按消息类型分发气泡内容（优先走宿主注册的自定义气泡渲染器） */
  @Builder
  private _messageBubbleContent(msg: Message) {
    Column() {
      if (emKit.getMessageBubbleRenderer(msg.type) !== undefined) {
        Column() {
          emKit.getMessageBubbleRenderer(msg.type)!.builder(msg)
        }
        .onClick(() => {
          if (msg.type === MessageType.Location) {
            this._onLocationBubbleTap(msg);
          }
        })
      } else if (msg.type === MessageType.Image) {
        this._imageBubble(msg)
      } else if (msg.type === MessageType.Video) {
        this._videoBubble(msg)
      } else if (msg.type === MessageType.File) {
        this._fileBubble(msg)
      } else if (msg.type === MessageType.Voice) {
        this._voiceBubble(msg)
      } else if (msg.type === MessageType.Location) {
        this._locationBubble(msg)
      } else if (msg.type === MessageType.UserCard) {
        this._userCardBubble(msg)
      } else {
        this._textBubble(msg)
      }
    }
    .gesture(
      LongPressGesture({ repeat: false })
        .onAction(() => {
          this._onBubbleLongPress(msg);
        })
    )
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Center }) {
        Column() {
          // 顶部横幅插槽（支持宿主 @BuilderParam 与多插件 SlotIds.chatBanner 有序叠加）
          this.bannerSlot()
          ForEach(
            emKit.getChatSlotRenderers(SlotIds.chatBanner),
            (entry: ChatSlotRendererEntry) => {
              entry.builder.builder(this._chatSlotCtx())
            },
            (entry: ChatSlotRendererEntry): string => entry.id
          )

          // 消息列表区域
          List({ space: 12, scroller: this._listScroller }) {
            ForEach(this._messages, (msg: Message, idx: number) => {
              ListItem() {
                Column({ space: 6 }) {
                  // 居中时间分组条（相邻消息间隔 > 5 分钟，HH:mm / 昨天 HH:mm / 星期X HH:mm / M月d日 HH:mm）
                  if (this._shouldShowTime(idx) && msg.timestamp > 0) {
                    Row() {
                      Text(emFormatMessageTime(msg.timestamp))
                        .fontSize(11.5)
                        .fontColor(EmColors.muted)
                        .backgroundColor('#E7ECEA')
                        .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                        .borderRadius(8)
                    }
                    .width('100%')
                    .justifyContent(FlexAlign.Center)
                    .margin({ top: 4, bottom: 2 })
                  }

                  this.bubbleTopSlot(msg)

                  Row({ space: 8 }) {
                    // 多选模式下在每条消息左侧展示圆形复选框
                    if (this._multiSelectActive) {
                      Stack({ alignContent: Alignment.Center }) {
                        Text(this._selectedMsgIds.indexOf(msg.messageId) >= 0 ? '✓' : '')
                          .fontSize(12)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(EmColors.surface)
                      }
                      .width(22)
                      .height(22)
                      .borderRadius(11)
                      .margin({ top: 8 })
                      .backgroundColor(
                        this._selectedMsgIds.indexOf(msg.messageId) >= 0 ? EmColors.brand : EmColors.surface
                      )
                      .border({
                        width: 1.5,
                        color: this._selectedMsgIds.indexOf(msg.messageId) >= 0 ? EmColors.brand : EmColors.line,
                      })
                    }

                    // 接收方：左侧圆角头像（优先展示真实 avatarUrl，失败回退彩色首字占位）
                    if (msg.direction === MessageDirection.Receive) {
                      EmAvatar({
                        userId: this._avatarUserId(msg),
                        displayName: this._senderDisplayName(this._avatarUserId(msg)),
                        avatarUrl: this._senderAvatarUrl(this._avatarUserId(msg)),
                        avatarSize: 38,
                        radius: EmRadius.avatar,
                        initialFontSize: 14,
                      })
                    }

                    // 发送方：左侧占位 + 状态指示 + SlotIds.messageStatus 多插件叠加
                    if (msg.direction === MessageDirection.Send) {
                      Blank()
                      Row({ space: 2 }) {
                        ForEach(
                          emKit.getMessageSlotRenderers(SlotIds.messageStatus),
                          (entry: MessageSlotRendererEntry) => {
                            entry.builder.builder(this._msgSlotCtx(msg))
                          },
                          (entry: MessageSlotRendererEntry): string => entry.id
                        )
                        if (this._statusLabel(msg.status).length > 0) {
                          Text(this._statusLabel(msg.status))
                            .fontSize(11)
                            .fontColor(msg.status === MessageStatus.Failed ? EmColors.danger : EmColors.muted)
                            .padding({ right: 2 })
                            .onClick(() => {
                              if (msg.status === MessageStatus.Failed) {
                                const resendIn: MessageResendInput = { messageId: msg.messageId };
                                emKit.run(Ops.messageResend, resendIn).catch((): void => {});
                              }
                            })
                        }
                        this.messageStatusSlot(msg)
                      }
                      .alignItems(VerticalAlign.Center)
                    }

                    // 消息内容区（群聊接收方显示发送者昵称/ID + 气泡顶插槽 + 气泡内容 + 气泡底多插件插槽）
                    Column({ space: 4 }) {
                      if (msg.direction === MessageDirection.Receive && this._convType === ConversationType.Group) {
                        Text(this._senderDisplayName(msg.from))
                          .fontSize(11)
                          .fontColor(EmColors.muted)
                          .padding({ left: 2 })
                      }

                      // 气泡上方插槽（如引用回复块）
                      ForEach(
                        emKit.getMessageSlotRenderers(SlotIds.messageBubbleTop),
                        (entry: MessageSlotRendererEntry) => {
                          entry.builder.builder(this._msgSlotCtx(msg))
                        },
                        (entry: MessageSlotRendererEntry): string => entry.id
                      )

                      this._messageBubbleContent(msg)

                      // 接收方若已编辑，在气泡下方紧凑显示已编辑标注
                      if (msg.direction === MessageDirection.Receive) {
                        ForEach(
                          emKit.getMessageSlotRenderers(SlotIds.messageStatus),
                          (entry: MessageSlotRendererEntry) => {
                            entry.builder.builder(this._msgSlotCtx(msg))
                          },
                          (entry: MessageSlotRendererEntry): string => entry.id
                        )
                      }

                      // 气泡下方插槽（多插件有序叠加：表情回应胶囊 / 群话题入口条 / 译文卡片等）
                      ForEach(
                        emKit.getMessageSlotRenderers(SlotIds.messageBubbleBottom),
                        (entry: MessageSlotRendererEntry) => {
                          entry.builder.builder(this._msgSlotCtx(msg))
                        },
                        (entry: MessageSlotRendererEntry): string => entry.id
                      )
                    }
                    .alignItems(
                      msg.direction === MessageDirection.Send ? HorizontalAlign.End : HorizontalAlign.Start
                    )
                    .constraintSize({ maxWidth: '72%' })

                    // 发送方：右侧自己头像（优先展示真实 avatarUrl，失败回退品牌底色首字占位）
                    if (msg.direction === MessageDirection.Send) {
                      EmAvatar({
                        userId: this._avatarUserId(msg),
                        displayName: this._senderDisplayName(this._avatarUserId(msg)),
                        avatarUrl: this._senderAvatarUrl(this._avatarUserId(msg)),
                        avatarSize: 38,
                        radius: EmRadius.avatar,
                        fallbackBg: EmColors.brand,
                        initialFontSize: 14,
                      })
                    }

                    // 接收方：右侧占位
                    if (msg.direction === MessageDirection.Receive) {
                      Blank()
                    }
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Top)

                  this.bubbleBottomSlot(msg)
                }
                .width('100%')
                .padding({ left: 12, right: 12, top: 2, bottom: 2 })
                .backgroundColor(
                  (this._highlightMsgId.length > 0 &&
                    (msg.messageId === this._highlightMsgId || msg.localId === this._highlightMsgId))
                    ? EmColors.brandSoft
                    : Color.Transparent
                )
                .borderRadius(10)
                .onClick(() => {
                  if (this._multiSelectActive) {
                    emKit.toggleSelectMessage(this._conversationId, msg.messageId);
                  }
                })
              }
            }, (msg: Message): string => getMessageKey(msg) + '_p' + String(this._profileVersion) + '_' + String(msg.editedAt ?? 0) + '_' + String(msg.reactions?.length ?? 0) + '_' + (msg.translation?.translatedText ?? '') + '_' + (msg.threadInfo?.threadId ?? ''))
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ top: 12, bottom: 12 })
          .backgroundColor(EmColors.bg)
          .onClick(() => {
            this._showPlusPanel = false;
            this._showEmojiPanel = false;
          })

          // 输入框上方插槽（支持宿主 @BuilderParam 与多插件 SlotIds.composerTop，如引用预览条）
          this.composerTopSlot()
          ForEach(
            emKit.getChatSlotRenderers(SlotIds.composerTop),
            (entry: ChatSlotRendererEntry) => {
              entry.builder.builder(this._chatSlotCtx())
            },
            (entry: ChatSlotRendererEntry): string => entry.id
          )

          Divider().color(EmColors.line)

          // 非多选模式下展示常规底部输入栏
          if (!this._multiSelectActive) {
          Row({ space: 8 }) {
            // 左侧语音切换按钮（与表情、加号统一 36×36 尺寸与 18vp 图标字号）
            Button(this._voiceMode ? '⌨' : '🎙')
              .width(COMPOSER_ICON_BTN_SIZE)
              .height(COMPOSER_ICON_BTN_SIZE)
              .fontSize(COMPOSER_ICON_FONT_SIZE)
              .fontWeight(FontWeight.Medium)
              .fontColor(this._voiceMode ? EmColors.brand : EmColors.ink)
              .backgroundColor(this._voiceMode ? EmColors.brandSoft : EmColors.bg)
              .borderRadius(COMPOSER_ICON_BTN_SIZE / 2)
              .padding(0)
              .onClick(() => {
                this._voiceMode = !this._voiceMode;
                this._showEmojiPanel = false;
                this._showPlusPanel = false;
              })

            if (this._voiceMode) {
              // 按住说话条（触发标准语音发送流程 message.sendVoiceFlow）
              Button('按住 说话')
                .layoutWeight(1)
                .height(38)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(EmColors.ink)
                .backgroundColor(EmColors.bg)
                .borderRadius(10)
                .onClick(() => {
                  const voiceData: MessageSendVoiceFlowData = {
                    conversationId: this._conversationId,
                    type: this._convType,
                  };
                  emKit.runFlow(FlowNames.messageSendVoiceFlow, voiceData).catch((): void => {});
                })
            } else {
              // 多行文本输入框（自动增高至约 4 行，超出内部滚动，所有按钮稳稳底对齐）
              TextArea({ placeholder: '输入消息…', text: this._inputText })
                .layoutWeight(1)
                .constraintSize({ minHeight: 38, maxHeight: 112 })
                .fontSize(15)
                .lineHeight(21)
                .fontColor(EmColors.ink)
                .placeholderColor(EmColors.muted)
                .backgroundColor(EmColors.bg)
                .borderRadius(10)
                .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                .enterKeyType(EnterKeyType.Send)
                .onChange((v: string) => {
                  this._inputText = v;
                })
                .onFocus(() => {
                  this._showEmojiPanel = false;
                  this._showPlusPanel = false;
                })
                .onSubmit((_enterKey: EnterKeyType) => {
                  this._sendText();
                })
            }

            // 表情切换按钮（与语音、加号统一 36×36 尺寸与 18vp 图标字号）
            Button('☺')
              .width(COMPOSER_ICON_BTN_SIZE)
              .height(COMPOSER_ICON_BTN_SIZE)
              .fontSize(COMPOSER_ICON_FONT_SIZE)
              .fontWeight(FontWeight.Medium)
              .fontColor(this._showEmojiPanel ? EmColors.brand : EmColors.ink)
              .backgroundColor(this._showEmojiPanel ? EmColors.brandSoft : EmColors.bg)
              .borderRadius(COMPOSER_ICON_BTN_SIZE / 2)
              .padding(0)
              .onClick(() => {
                this._voiceMode = false;
                this._showPlusPanel = false;
                this._showEmojiPanel = !this._showEmojiPanel;
              })

            // 动态右侧按钮：有输入内容显示翡翠绿「发送」，无内容显示「+」
            if (this._inputText.trim().length > 0) {
              Button('发送')
                .height(COMPOSER_ICON_BTN_SIZE)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(EmColors.surface)
                .backgroundColor(EmColors.brand)
                .borderRadius(COMPOSER_ICON_BTN_SIZE / 2)
                .padding({ left: 14, right: 14 })
                .onClick(() => {
                  this._sendText();
                })
            } else {
              Button('+')
                .width(COMPOSER_ICON_BTN_SIZE)
                .height(COMPOSER_ICON_BTN_SIZE)
                .fontSize(COMPOSER_ICON_FONT_SIZE)
                .fontWeight(FontWeight.Medium)
                .fontColor(this._showPlusPanel ? EmColors.surface : EmColors.ink)
                .backgroundColor(this._showPlusPanel ? EmColors.brand : EmColors.bg)
                .borderRadius(COMPOSER_ICON_BTN_SIZE / 2)
                .padding(0)
                .onClick(() => {
                  this._voiceMode = false;
                  this._showEmojiPanel = false;
                  this._showPlusPanel = !this._showPlusPanel;
                })
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Bottom)
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .backgroundColor(EmColors.surface)
          }

          // 输入框下方插槽（支持宿主 @BuilderParam 与多插件 SlotIds.composerBottom，如多选操作栏）
          this.composerBottomSlot()
          ForEach(
            emKit.getChatSlotRenderers(SlotIds.composerBottom),
            (entry: ChatSlotRendererEntry) => {
              entry.builder.builder(this._chatSlotCtx())
            },
            (entry: ChatSlotRendererEntry): string => entry.id
          )

          // 快捷表情面板
          if (this._showEmojiPanel) {
            Grid() {
              ForEach(QUICK_EMOJIS, (emoji: string) => {
                GridItem() {
                  Text(emoji)
                    .fontSize(24)
                    .textAlign(TextAlign.Center)
                    .width('100%')
                    .height(44)
                    .onClick(() => {
                      this._inputText = this._inputText + emoji;
                    })
                }
              }, (item: string): string => item)
            }
            .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr 1fr')
            .rowsGap(4)
            .width('100%')
            .height(156)
            .padding({ left: 10, right: 10, top: 8, bottom: 10 })
            .backgroundColor(EmColors.bg)
          }

          // 4x2 白底图标卡片加号面板
          if (this._showPlusPanel) {
            ComposerPlusPanel({
              conversationId: this._conversationId,
              conversationType: this._convType,
              onActionTriggered: (): void => {
                this._showPlusPanel = false;
              },
            })
          }
        }
        .width('100%')
        .height('100%')

        // 长按消息弹出的操作菜单弹窗（顶部支持插件快捷表情栏 + 动态汇总基础与全部二期插件动作）
        if (this._selectedMsg !== null) {
          Stack({ alignContent: Alignment.Center }) {
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor('#55000000')
              .onClick(() => {
                this._selectedMsg = null;
              })

            Column({ space: 0 }) {
              // 若已安装表情回应插件（emkit_reaction），在长按菜单顶部渲染快捷表情栏
              if (emKit.getQuickReactionBar() !== null) {
                Column() {
                  emKit.getQuickReactionBar()!.builder(this._msgSlotCtx(this._selectedMsg))
                }
                .width('100%')
                .padding({ left: 10, right: 10, top: 10, bottom: 8 })
                .onClick(() => {
                  this._selectedMsg = null;
                })
                Divider().color(EmColors.line)
              }

              Text('消息操作')
                .fontSize(12.5)
                .fontColor(EmColors.muted)
                .padding({ top: 10, bottom: 8 })

              Divider().color(EmColors.line)

              // 3 列网格呈现全部动作，避免二期菜单项增多后超出屏幕高度
              Grid() {
                ForEach(
                  this._buildLongPressActions(this._selectedMsg),
                  (act: EmAction) => {
                    GridItem() {
                      Button(act.label)
                        .width('100%')
                        .height(42)
                        .fontSize(13.5)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(
                          act.style === ActionStyle.Destructive
                            ? EmColors.danger
                            : (act.style === ActionStyle.Primary ? EmColors.brand : EmColors.ink)
                        )
                        .backgroundColor(EmColors.bg)
                        .borderRadius(10)
                        .onClick(() => {
                          act.perform();
                        })
                    }
                  },
                  (act: EmAction): string => act.id
                )
              }
              .columnsTemplate('1fr 1fr 1fr')
              .columnsGap(8)
              .rowsGap(8)
              .width('100%')
              .padding({ left: 12, right: 12, top: 10, bottom: 12 })

              Divider().strokeWidth(6).color(EmColors.bg)

              Button('取消')
                .width('100%')
                .height(44)
                .fontSize(15)
                .fontColor(EmColors.muted)
                .backgroundColor(EmColors.surface)
                .onClick(() => {
                  this._selectedMsg = null;
                })
            }
            .width('86%')
            .backgroundColor(EmColors.surface)
            .borderRadius(16)
            .clip(true)
          }
          .width('100%')
          .height('100%')
        }

        // 编辑己方文本消息弹窗（由 builtin.edit 触发）
        if (this._editingMsg !== null) {
          Stack({ alignContent: Alignment.Center }) {
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor('#55000000')
              .onClick(() => {
                if (!this._savingEdit) {
                  this._editingMsg = null;
                }
              })

            Column({ space: 12 }) {
              Text('编辑消息')
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(EmColors.ink)
                .width('100%')

              TextArea({ placeholder: '输入修改后的文本内容…', text: this._editDraftText })
                .width('100%')
                .height(100)
                .fontSize(14.5)
                .fontColor(EmColors.ink)
                .backgroundColor(EmColors.bg)
                .borderRadius(10)
                .padding(10)
                .onChange((v: string) => {
                  this._editDraftText = v;
                })

              Row({ space: 10 }) {
                Button('取消')
                  .layoutWeight(1)
                  .height(40)
                  .fontSize(14)
                  .fontColor(EmColors.muted)
                  .backgroundColor(EmColors.bg)
                  .borderRadius(10)
                  .enabled(!this._savingEdit)
                  .onClick(() => {
                    this._editingMsg = null;
                  })

                Button(this._savingEdit ? '保存中…' : '保存修改')
                  .layoutWeight(1)
                  .height(40)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(EmColors.surface)
                  .backgroundColor(EmColors.brand)
                  .borderRadius(10)
                  .enabled(!this._savingEdit && this._editDraftText.trim().length > 0)
                  .onClick(() => {
                    this._submitEditMessage();
                  })
              }
              .width('100%')
            }
            .width('84%')
            .padding(18)
            .backgroundColor(EmColors.surface)
            .borderRadius(16)
          }
          .width('100%')
          .height('100%')
        }

        // 表情回应成员详情弹窗（由 emkit_reaction 插件触发）
        if (this._reactionDetailReq !== null) {
          Stack({ alignContent: Alignment.Center }) {
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor('#55000000')
              .onClick(() => {
                this._reactionDetailReq = null;
              })

            Column({ space: 10 }) {
              Row() {
                Text(this._reactionDetailReq.reaction + ' 回应成员')
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(EmColors.ink)
                Blank()
                Text('✕')
                  .fontSize(16)
                  .fontColor(EmColors.muted)
                  .padding(4)
                  .onClick(() => {
                    this._reactionDetailReq = null;
                  })
              }
              .width('100%')

              Divider().color(EmColors.line)

              if (this._loadingReactionDetail) {
                Text('加载回应成员中…')
                  .fontSize(13.5)
                  .fontColor(EmColors.muted)
                  .padding({ top: 16, bottom: 16 })
              } else if (this._reactionDetailUsers.length === 0) {
                Text('暂无成员记录')
                  .fontSize(13.5)
                  .fontColor(EmColors.muted)
                  .padding({ top: 16, bottom: 16 })
              } else {
                List({ space: 8 }) {
                  ForEach(this._reactionDetailUsers, (uid: string) => {
                    ListItem() {
                      Row({ space: 10 }) {
                        EmAvatar({
                          userId: uid,
                          displayName: this._senderDisplayName(uid),
                          avatarUrl: this._senderAvatarUrl(uid),
                          avatarSize: 30,
                          radius: 8,
                          initialFontSize: 12,
                        })

                        Text(this._senderDisplayName(uid))
                          .fontSize(14)
                          .fontColor(EmColors.ink)
                      }
                      .width('100%')
                      .padding({ top: 4, bottom: 4 })
                    }
                  }, (uid: string): string => uid)
                }
                .width('100%')
                .constraintSize({ maxHeight: 220 })
              }
            }
            .width('80%')
            .padding(16)
            .backgroundColor(EmColors.surface)
            .borderRadius(16)
          }
          .width('100%')
          .height('100%')
        }

        // 大图预览遮罩
        if (this._previewImageUri.length > 0) {
          Stack({ alignContent: Alignment.Center }) {
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor('#E6000000')

            Image(this._previewImageUri)
              .width('92%')
              .height('80%')
              .objectFit(ImageFit.Contain)
          }
          .width('100%')
          .height('100%')
          .onClick(() => {
            this._previewImageUri = '';
          })
        }

        // 视频播放遮罩
        if (this._previewVideoUri.length > 0) {
          Stack({ alignContent: Alignment.TopEnd }) {
            Column() {
              Video({ src: this._previewVideoUri })
                .width('100%')
                .height('100%')
                .autoPlay(true)
                .controls(true)
                .objectFit(ImageFit.Contain)
            }
            .width('100%')
            .height('100%')
            .backgroundColor('#000000')

            Button('关闭')
              .height(34)
              .fontSize(13)
              .fontColor('#FFFFFF')
              .backgroundColor('#80000000')
              .borderRadius(17)
              .padding({ left: 14, right: 14 })
              .margin({ top: 16, right: 16 })
              .onClick(() => {
                this._previewVideoUri = '';
              })
          }
          .width('100%')
          .height('100%')
        }
      }
      .width('100%')
      .height('100%')
    }
    .title(this._title)
    .backgroundColor(EmColors.bg)
    .menus([
      {
        value: '详情',
        action: (): void => {
          const payload: ChatInfoTapPayload = {
            conversationId: this._conversationId,
            type: this._convType,
          };
          emKit.intents.emit(Intents.chatInfoTap, payload);
        },
      },
    ])
    .onReady((ctx: NavDestinationContext) => {
      const p = ctx.pathInfo.param as ChatPageParam;
      if (p !== undefined && p !== null) {
        this._initChat(p);
      }
    })
  }
}

@Builder
export function ChatPageBuilder() {
  ChatPage()
}
