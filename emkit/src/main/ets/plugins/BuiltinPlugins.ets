// 一期内置插件实现：
// - builtin.location（示例位置页、位置选择/查看、默认位置气泡）
// - builtin.card（名片选择、发送与名片气泡）
// - builtin.file（文件选择、发送与文件气泡）
// - builtin.media（图片/视频/拍摄选择与气泡）
// - builtin.voice（录音、语音气泡）
// - builtin.core（通用选择器、确认框、一期 17 个默认流程、默认动作列表与意图绑定）
// 第三方插件可通过 replaces: ['builtin.location'] 等显式或直接替换内置插件。

import { EmKit } from '../core/EmKit';
import { EmFlow, FlowCtx, StepDef } from '../core/EmFlow';
import { EmKitPlugin, EmKitPluginApi, EmAction, ActionStyle, ActionPlacement } from '../core/Plugin';
import { StepResult, okResult, backResult, cancelResult } from '../core/types';
import { createPhase2BuiltinPlugins } from './Phase2BuiltinPlugins';
import {
  Ops,
  Intents,
  PageIds,
  EventNames,
  FeatureIds,
  ActionListIds,
  MessageTypeIds,
  BuiltinPluginIds,
  FlowNames,
  ComposerPlusActions,
  MessageLongPressActions,
  ConversationLongPressActions,
  ConversationSwipeActions,
  ChatHeaderActionsActions,
  UserProfileActionsActions,
  GroupDetailActionsActions,
  GroupMemberActionsActions,
  ContactAddFlowSteps,
  ContactRemoveFlowSteps,
  ConversationDeleteFlowSteps,
  GroupCreateFlowSteps,
  GroupInviteFlowSteps,
  GroupKickFlowSteps,
  GroupLeaveFlowSteps,
  GroupDestroyFlowSteps,
  GroupTransferFlowSteps,
  MessageSendImageFlowSteps,
  MessageSendVideoFlowSteps,
  MessageSendCaptureFlowSteps,
  MessageSendFileFlowSteps,
  MessageSendLocationFlowSteps,
  MessageSendCardFlowSteps,
  MessageSendVoiceFlowSteps,
  MessageRecallFlowSteps,
  Message,
  MessageType,
  MessageStatus,
  MessageDirection,
  ConversationType,
  CandidateSource,
  CaptureMode,
  Location,
  MediaFile,
  UserCard,
  MessageSendInput,
  MessageRecallInput,
  ContactSendRequestInput,
  ContactRemoveInput,
  ConversationDeleteInput,
  GroupCreateInput,
  GroupAddMembersInput,
  GroupRemoveMembersInput,
  GroupLeaveInput,
  GroupDestroyInput,
  GroupTransferOwnerInput,
  MembersSelectInput,
  MembersSelectOutput,
  ContactPickInput,
  ContactPickOutput,
  MediaPickImageInput,
  MediaPickImageOutput,
  MediaPickVideoOutput,
  MediaCaptureInput,
  MediaCaptureOutput,
  FilePickOutput,
  LocationPickOutput,
  LocationViewInput,
  VoiceRecordInput,
  VoiceRecordOutput,
  DialogConfirmInput,
  DialogConfirmOutput,
  ContactAddFlowData,
  ContactRemoveFlowData,
  ConversationDeleteFlowData,
  GroupCreateFlowData,
  GroupInviteFlowData,
  GroupKickFlowData,
  GroupLeaveFlowData,
  GroupDestroyFlowData,
  GroupTransferFlowData,
  MessageSendImageFlowData,
  MessageSendVideoFlowData,
  MessageSendCaptureFlowData,
  MessageSendFileFlowData,
  MessageSendLocationFlowData,
  MessageSendCardFlowData,
  MessageSendVoiceFlowData,
  MessageRecallFlowData,
  FeatureUnavailablePayload,
  FeatureCustomPayload,
  ComposerPlusActionPayload,
  UserProfileAddContactPayload,
  GroupMemberTapPayload,
} from '../catalog/Catalog';

/** 构造一条待发送消息壳（供各媒体/位置/名片/语音流程复用） */
function buildOutgoingMessage(
  conversationId: string,
  convType: ConversationType,
  msgType: MessageType
): Message {
  const now = Date.now();
  const ext: Record<string, string> = {};
  const msg: Message = {
    messageId: '',
    localId: 'local_' + String(now),
    conversationId: conversationId,
    conversationType: convType,
    from: '',
    to: conversationId,
    type: msgType,
    timestamp: now,
    localTimestamp: now,
    status: MessageStatus.Sending,
    direction: MessageDirection.Send,
    ext: ext,
  };
  return msg;
}

/** 通用函数步骤包装类 */
class FnStep implements StepDef {
  readonly id: string;
  private _fn: (ctx: FlowCtx) => Promise<StepResult<Object>>;

  constructor(id: string, fn: (ctx: FlowCtx) => Promise<StepResult<Object>>) {
    this.id = id;
    this._fn = fn;
  }

  run(ctx: FlowCtx): Promise<StepResult<Object>> {
    return this._fn(ctx);
  }
}

/** 页面步骤包装类：若绑定了 NavAdapter 则推入页面并等待结果，否则直接 ok */
class PageNavStep implements StepDef {
  readonly id: string;
  private _kit: EmKit;
  private _pageId: string;

  constructor(id: string, kit: EmKit, pageId: string) {
    this.id = id;
    this._kit = kit;
    this._pageId = pageId;
  }

  async run(ctx: FlowCtx): Promise<StepResult<Object>> {
    if (this._kit.getAdapter() === null) {
      return okResult(ctx.data);
    }
    const res = await this._kit.pushPage(this._pageId, ctx.sessionId);
    if (res.kind === 'back') {
      return backResult;
    }
    return okResult(ctx.data);
  }
}

/** 触发后续期未开放功能事件 */
function emitUnavailable(api: EmKitPluginApi, featureId: string): void {
  const payload: FeatureUnavailablePayload = { feature: featureId };
  api.emitEvent(EventNames.featureUnavailable, payload);
}

/** 触发内置占位自定义功能事件 */
function emitCustom(api: EmKitPluginApi, actionId: string): void {
  const payload: FeatureCustomPayload = { actionId: actionId };
  api.emitEvent(EventNames.featureCustom, payload);
}

// ── 1. 内置位置插件 (builtin.location) ────────────────────────────────────────

export function createBuiltinLocationPlugin(kit: EmKit): EmKitPlugin {
  const plugin: EmKitPlugin = {
    id: BuiltinPluginIds.location,
    version: '0.2.0',
    builtin: true,
    install: (api: EmKitPluginApi): void => {
      api.registerPage(PageIds.locationExample);

      api.registerMessageRenderer(MessageTypeIds.location, (msg: Message): string => {
        if (msg.location !== undefined) {
          const title = msg.location.name ?? msg.location.address ?? '位置';
          return '[位置] ' + title;
        }
        return '[位置]';
      });

      api.registerOp(
        Ops.locationPick,
        async (_input: void): Promise<LocationPickOutput> => {
          const defaultLoc: Location = {
            latitude: 39.908722,
            longitude: 116.397499,
            name: '环信示例位置',
            address: '北京市海淀区中关村',
          };
          const out: LocationPickOutput = { location: defaultLoc };
          return out;
        }
      );

      api.registerOp(
        Ops.locationView,
        async (_input: LocationViewInput): Promise<void> => {
          emitCustom(api, 'location.view');
        }
      );

      const locFlow = new EmFlow([
        new FnStep(MessageSendLocationFlowSteps.pick, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageSendLocationFlowData;
          if (d.location === undefined) {
            const res = await api.runOp(Ops.locationPick, undefined);
            d.location = res.location;
          }
          return okResult(d);
        }),
        new FnStep(MessageSendLocationFlowSteps.send, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageSendLocationFlowData;
          if (d.location === undefined) {
            return cancelResult;
          }
          const msg = buildOutgoingMessage(d.conversationId, d.type, MessageType.Location);
          msg.location = d.location;
          msg.ext['coordType'] = 'gcj02';
          const sendIn: MessageSendInput = { message: msg };
          await api.runOp(Ops.messageSend, sendIn);
          return okResult(d);
        }),
      ]);
      api.registerFlow(FlowNames.messageSendLocationFlow, locFlow);

      const locAction: EmAction = {
        id: ComposerPlusActions.location,
        label: '位置',
        icon: 'location',
        style: ActionStyle.Default,
        placement: ActionPlacement.Menu,
        perform: (): void => {
          emitCustom(api, ComposerPlusActions.location);
        },
      };
      api.registerAction(ActionListIds.composerPlus, locAction);
      void kit;
    },
  };
  return plugin;
}

// ── 2. 内置名片插件 (builtin.card) ────────────────────────────────────────────

export function createBuiltinCardPlugin(kit: EmKit): EmKitPlugin {
  const plugin: EmKitPlugin = {
    id: BuiltinPluginIds.card,
    version: '0.2.0',
    builtin: true,
    install: (api: EmKitPluginApi): void => {
      api.registerPage(PageIds.contactPick);

      api.registerMessageRenderer(MessageTypeIds.userCard, (msg: Message): string => {
        if (msg.card !== undefined) {
          const display = msg.card.nickname ?? msg.card.userId;
          return '[个人名片] ' + display;
        }
        return '[个人名片]';
      });

      api.registerOp(
        Ops.contactPick,
        async (input: ContactPickInput): Promise<ContactPickOutput> => {
          // 默认占位实现：未由宿主覆盖时发出 feature.custom 通知宿主，避免点击无反馈
          emitCustom(api, ComposerPlusActions.card);
          const out: ContactPickOutput = { userId: input.groupId ?? '' };
          return out;
        }
      );

      const cardFlow = new EmFlow([
        new FnStep(MessageSendCardFlowSteps.pick, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageSendCardFlowData;
          if (d.userId === undefined || d.userId.length === 0) {
            const pickInput: ContactPickInput = { source: CandidateSource.Contacts };
            const res = await api.runOp(Ops.contactPick, pickInput);
            d.userId = res.userId;
          }
          if (d.userId === undefined || d.userId.length === 0) {
            return cancelResult;
          }
          return okResult(d);
        }),
        new FnStep(MessageSendCardFlowSteps.confirm, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageSendCardFlowData;
          const confirmInput: DialogConfirmInput = {
            title: '发送名片',
            message: '确定向当前会话发送 ' + (d.userId ?? '') + ' 的名片吗？',
            confirmText: '发送',
            destructive: false,
          };
          const res = await api.runOp(Ops.dialogConfirm, confirmInput);
          return res.confirmed ? okResult(d) : cancelResult;
        }),
        new FnStep(MessageSendCardFlowSteps.send, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageSendCardFlowData;
          if (d.userId === undefined || d.userId.length === 0) {
            return cancelResult;
          }
          const card: UserCard = { userId: d.userId };
          const msg = buildOutgoingMessage(d.conversationId, d.type, MessageType.UserCard);
          msg.card = card;
          const sendIn: MessageSendInput = { message: msg };
          await api.runOp(Ops.messageSend, sendIn);
          return okResult(d);
        }),
      ]);
      api.registerFlow(FlowNames.messageSendCardFlow, cardFlow);

      const cardAction: EmAction = {
        id: ComposerPlusActions.card,
        label: '名片',
        icon: 'card',
        style: ActionStyle.Default,
        placement: ActionPlacement.Menu,
        perform: (): void => {
          emitCustom(api, ComposerPlusActions.card);
        },
      };
      api.registerAction(ActionListIds.composerPlus, cardAction);
      void kit;
    },
  };
  return plugin;
}

// ── 3. 内置文件插件 (builtin.file) ────────────────────────────────────────────

export function createBuiltinFilePlugin(kit: EmKit): EmKitPlugin {
  const plugin: EmKitPlugin = {
    id: BuiltinPluginIds.file,
    version: '0.2.0',
    builtin: true,
    install: (api: EmKitPluginApi): void => {
      api.registerMessageRenderer(MessageTypeIds.file, (msg: Message): string => {
        const name = msg.attachment?.fileName ?? '文件';
        return '[文件] ' + name;
      });

      api.registerOp(
        Ops.filePick,
        async (_input: void): Promise<FilePickOutput> => {
          // 默认占位实现：未由宿主覆盖时发出 feature.custom 通知宿主
          emitCustom(api, ComposerPlusActions.file);
          const f: MediaFile = { localPath: '', fileName: 'example.txt', mimeType: 'text/plain' };
          const out: FilePickOutput = { file: f };
          return out;
        }
      );

      const fileFlow = new EmFlow([
        new FnStep(MessageSendFileFlowSteps.pick, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageSendFileFlowData;
          if (d.file === undefined) {
            const res = await api.runOp(Ops.filePick, undefined);
            d.file = res.file;
          }
          if (d.file === undefined || d.file.localPath.length === 0) {
            return cancelResult;
          }
          return okResult(d);
        }),
        new FnStep(MessageSendFileFlowSteps.send, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageSendFileFlowData;
          if (d.file === undefined) {
            return cancelResult;
          }
          const msg = buildOutgoingMessage(d.conversationId, d.type, MessageType.File);
          msg.attachment = {
            localPath: d.file.localPath,
            fileName: d.file.fileName,
            mimeType: d.file.mimeType,
            sizeBytes: d.file.sizeBytes,
          };
          const sendIn: MessageSendInput = { message: msg };
          await api.runOp(Ops.messageSend, sendIn);
          return okResult(d);
        }),
      ]);
      api.registerFlow(FlowNames.messageSendFileFlow, fileFlow);

      const fileAction: EmAction = {
        id: ComposerPlusActions.file,
        label: '文件',
        icon: 'file',
        style: ActionStyle.Default,
        placement: ActionPlacement.Menu,
        perform: (): void => {
          emitCustom(api, ComposerPlusActions.file);
        },
      };
      api.registerAction(ActionListIds.composerPlus, fileAction);
      void kit;
    },
  };
  return plugin;
}

// ── 4. 内置媒体插件 (builtin.media) ───────────────────────────────────────────

export function createBuiltinMediaPlugin(kit: EmKit): EmKitPlugin {
  const plugin: EmKitPlugin = {
    id: BuiltinPluginIds.media,
    version: '0.2.0',
    builtin: true,
    install: (api: EmKitPluginApi): void => {
      api.registerMessageRenderer(MessageTypeIds.image, (_msg: Message): string => '[图片]');
      api.registerMessageRenderer(MessageTypeIds.video, (_msg: Message): string => '[视频]');

      api.registerOp(
        Ops.mediaPickImage,
        async (_input: MediaPickImageInput): Promise<MediaPickImageOutput> => {
          // 默认占位实现：未由宿主覆盖时发出 feature.custom 通知宿主
          emitCustom(api, ComposerPlusActions.image);
          const out: MediaPickImageOutput = { files: [] };
          return out;
        }
      );

      api.registerOp(
        Ops.mediaPickVideo,
        async (_input: void): Promise<MediaPickVideoOutput> => {
          // 默认占位实现：未由宿主覆盖时发出 feature.custom 通知宿主
          emitCustom(api, ComposerPlusActions.video);
          const f: MediaFile = { localPath: '' };
          const out: MediaPickVideoOutput = { file: f };
          return out;
        }
      );

      api.registerOp(
        Ops.mediaCapture,
        async (_input: MediaCaptureInput): Promise<MediaCaptureOutput> => {
          // 默认占位实现：未由宿主覆盖时发出 feature.custom 通知宿主
          emitCustom(api, ComposerPlusActions.camera);
          const f: MediaFile = { localPath: '' };
          const out: MediaCaptureOutput = { file: f };
          return out;
        }
      );

      api.registerFlow(FlowNames.messageSendImageFlow, new EmFlow([
        new FnStep(MessageSendImageFlowSteps.pick, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageSendImageFlowData;
          if (d.files.length === 0) {
            const pickIn: MediaPickImageInput = { maxCount: 9 };
            const res = await api.runOp(Ops.mediaPickImage, pickIn);
            d.files = res.files;
          }
          return d.files.length > 0 ? okResult(d) : cancelResult;
        }),
        new FnStep(MessageSendImageFlowSteps.send, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageSendImageFlowData;
          for (let i = 0; i < d.files.length; i++) {
            const f = d.files[i];
            const msg = buildOutgoingMessage(d.conversationId, d.type, MessageType.Image);
            msg.attachment = {
              localPath: f.localPath,
              fileName: f.fileName,
              width: f.width,
              height: f.height,
            };
            const sendIn: MessageSendInput = { message: msg };
            await api.runOp(Ops.messageSend, sendIn);
          }
          return okResult(d);
        }),
      ]));

      api.registerFlow(FlowNames.messageSendVideoFlow, new EmFlow([
        new FnStep(MessageSendVideoFlowSteps.pick, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageSendVideoFlowData;
          if (d.file === undefined) {
            const res = await api.runOp(Ops.mediaPickVideo, undefined);
            d.file = res.file;
          }
          return (d.file !== undefined && d.file.localPath.length > 0) ? okResult(d) : cancelResult;
        }),
        new FnStep(MessageSendVideoFlowSteps.send, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageSendVideoFlowData;
          if (d.file === undefined) {
            return cancelResult;
          }
          const msg = buildOutgoingMessage(d.conversationId, d.type, MessageType.Video);
          msg.attachment = {
            localPath: d.file.localPath,
            durationMs: d.file.durationMs,
          };
          const sendIn: MessageSendInput = { message: msg };
          await api.runOp(Ops.messageSend, sendIn);
          return okResult(d);
        }),
      ]));

      api.registerFlow(FlowNames.messageSendCaptureFlow, new EmFlow([
        new FnStep(MessageSendCaptureFlowSteps.capture, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageSendCaptureFlowData;
          if (d.file === undefined) {
            // 通过 Ops.mediaCapture 采集，允许宿主 override 接入真实相机
            const capIn: MediaCaptureInput = { mode: CaptureMode.Photo };
            const res = await api.runOp(Ops.mediaCapture, capIn);
            d.file = res.file;
          }
          return (d.file !== undefined && d.file.localPath.length > 0) ? okResult(d) : cancelResult;
        }),
        new FnStep(MessageSendCaptureFlowSteps.send, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageSendCaptureFlowData;
          if (d.file === undefined) {
            return cancelResult;
          }
          const msg = buildOutgoingMessage(d.conversationId, d.type, MessageType.Image);
          msg.attachment = { localPath: d.file.localPath };
          const sendIn: MessageSendInput = { message: msg };
          await api.runOp(Ops.messageSend, sendIn);
          return okResult(d);
        }),
      ]));

      api.registerAction(ActionListIds.composerPlus, {
        id: ComposerPlusActions.image,
        label: '相册',
        icon: 'image',
        style: ActionStyle.Default,
        placement: ActionPlacement.Menu,
        perform: (): void => { emitCustom(api, ComposerPlusActions.image); },
      });
      api.registerAction(ActionListIds.composerPlus, {
        id: ComposerPlusActions.camera,
        label: '拍摄',
        icon: 'camera',
        style: ActionStyle.Default,
        placement: ActionPlacement.Menu,
        perform: (): void => { emitCustom(api, ComposerPlusActions.camera); },
      });
      api.registerAction(ActionListIds.composerPlus, {
        id: ComposerPlusActions.video,
        label: '视频',
        icon: 'video',
        style: ActionStyle.Default,
        placement: ActionPlacement.Menu,
        perform: (): void => { emitCustom(api, ComposerPlusActions.video); },
      });
      void kit;
    },
  };
  return plugin;
}

// ── 5. 内置语音插件 (builtin.voice) ───────────────────────────────────────────

export function createBuiltinVoicePlugin(kit: EmKit): EmKitPlugin {
  const plugin: EmKitPlugin = {
    id: BuiltinPluginIds.voice,
    version: '0.2.0',
    builtin: true,
    install: (api: EmKitPluginApi): void => {
      api.registerPage(PageIds.voiceRecorder);
      api.registerMessageRenderer(MessageTypeIds.voice, (msg: Message): string => {
        const sec = msg.attachment?.durationMs !== undefined ? Math.max(1, Math.round(msg.attachment.durationMs / 1000)) : 1;
        return '[语音] ' + String(sec) + '"';
      });

      api.registerOp(
        Ops.voiceRecord,
        async (_input: VoiceRecordInput): Promise<VoiceRecordOutput> => {
          // 默认占位实现：未由宿主覆盖时发出 feature.custom 通知宿主
          emitCustom(api, 'voice.record');
          const f: MediaFile = { localPath: '', durationMs: 1000 };
          const out: VoiceRecordOutput = { file: f };
          return out;
        }
      );

      api.registerFlow(FlowNames.messageSendVoiceFlow, new EmFlow([
        new FnStep(MessageSendVoiceFlowSteps.record, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageSendVoiceFlowData;
          if (d.file === undefined) {
            const recIn: VoiceRecordInput = { maxDurationMs: 60000 };
            const res = await api.runOp(Ops.voiceRecord, recIn);
            d.file = res.file;
          }
          return (d.file !== undefined && d.file.localPath.length > 0) ? okResult(d) : cancelResult;
        }),
        new FnStep(MessageSendVoiceFlowSteps.send, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageSendVoiceFlowData;
          if (d.file === undefined) {
            return cancelResult;
          }
          const msg = buildOutgoingMessage(d.conversationId, d.type, MessageType.Voice);
          msg.attachment = {
            localPath: d.file.localPath,
            durationMs: d.file.durationMs ?? 1000,
          };
          const sendIn: MessageSendInput = { message: msg };
          await api.runOp(Ops.messageSend, sendIn);
          return okResult(d);
        }),
      ]));
      void kit;
    },
  };
  return plugin;
}

// ── 6. 内置核心流程、确认框与扩展入口插件 (builtin.core) ───────────────────────

export function createBuiltinCorePlugin(kit: EmKit): EmKitPlugin {
  const plugin: EmKitPlugin = {
    id: 'builtin.core',
    version: '0.2.0',
    builtin: true,
    install: (api: EmKitPluginApi): void => {
      api.registerPage(PageIds.conversationList);
      api.registerPage(PageIds.chat);
      api.registerPage(PageIds.newChat);
      api.registerPage(PageIds.contactList);
      api.registerPage(PageIds.contactRequestList);
      api.registerPage(PageIds.userProfile);
      api.registerPage(PageIds.groupDetail);
      api.registerPage(PageIds.groupMemberList);
      api.registerPage(PageIds.groupList);
      api.registerPage(PageIds.memberSelect);
      api.registerPage(PageIds.requestCompose);
      api.registerPage(PageIds.groupInfoForm);
      api.registerPage(PageIds.confirmDialog);

      api.registerMessageRenderer(MessageTypeIds.text, (msg: Message): string => {
        return msg.text ?? '';
      });

      api.registerOp(
        Ops.dialogConfirm,
        async (_input: DialogConfirmInput): Promise<DialogConfirmOutput> => {
          const out: DialogConfirmOutput = { confirmed: true };
          return out;
        }
      );

      api.registerOp(
        Ops.membersSelect,
        async (input: MembersSelectInput): Promise<MembersSelectOutput> => {
          const out: MembersSelectOutput = { userIds: input.preselected.slice() };
          return out;
        }
      );

      // contact.addFlow
      api.registerFlow(FlowNames.contactAddFlow, new EmFlow([
        new PageNavStep(ContactAddFlowSteps.compose, kit, PageIds.requestCompose),
        new FnStep(ContactAddFlowSteps.send, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as ContactAddFlowData;
          const sendIn: ContactSendRequestInput = { userId: d.userId, reason: d.reason };
          await api.runOp(Ops.contactSendRequest, sendIn);
          return okResult(d);
        }),
      ]));

      // contact.removeFlow
      api.registerFlow(FlowNames.contactRemoveFlow, new EmFlow([
        new FnStep(ContactRemoveFlowSteps.confirm, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as ContactRemoveFlowData;
          const confirmIn: DialogConfirmInput = {
            title: '删除好友',
            message: '确定删除好友 ' + d.userId + ' 吗？',
            confirmText: '删除',
            destructive: true,
          };
          const res = await api.runOp(Ops.dialogConfirm, confirmIn);
          return res.confirmed ? okResult(d) : cancelResult;
        }),
        new FnStep(ContactRemoveFlowSteps.remove, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as ContactRemoveFlowData;
          const remIn: ContactRemoveInput = { userId: d.userId };
          await api.runOp(Ops.contactRemove, remIn);
          return okResult(d);
        }),
      ]));

      // conversation.deleteFlow
      api.registerFlow(FlowNames.conversationDeleteFlow, new EmFlow([
        new FnStep(ConversationDeleteFlowSteps.confirm, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as ConversationDeleteFlowData;
          const confirmIn: DialogConfirmInput = {
            title: '删除会话',
            message: '确定删除该会话及聊天记录吗？',
            confirmText: '删除',
            destructive: true,
          };
          const res = await api.runOp(Ops.dialogConfirm, confirmIn);
          return res.confirmed ? okResult(d) : cancelResult;
        }),
        new FnStep(ConversationDeleteFlowSteps.delete, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as ConversationDeleteFlowData;
          const delIn: ConversationDeleteInput = {
            conversationId: d.conversationId,
            type: d.type,
            deleteMessages: true,
          };
          await api.runOp(Ops.conversationDelete, delIn);
          return okResult(d);
        }),
      ]));

      // group.createFlow
      api.registerFlow(FlowNames.groupCreateFlow, new EmFlow([
        new FnStep(GroupCreateFlowSteps.selectMembers, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as GroupCreateFlowData;
          if (d.memberIds.length === 0) {
            const selIn: MembersSelectInput = {
              source: CandidateSource.Contacts,
              preselected: [],
              excluded: [],
              min: 1,
              max: 200,
            };
            const res = await api.runOp(Ops.membersSelect, selIn);
            d.memberIds = res.userIds;
          }
          return okResult(d);
        }),
        new PageNavStep(GroupCreateFlowSteps.fillInfo, kit, PageIds.groupInfoForm),
        new FnStep(GroupCreateFlowSteps.create, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as GroupCreateFlowData;
          const createIn: GroupCreateInput = {
            name: d.name !== undefined && d.name.length > 0 ? d.name : '新建群聊',
            description: d.description,
            memberIds: d.memberIds,
            allowMemberInvite: d.allowMemberInvite,
          };
          const out = await api.runOp(Ops.groupCreate, createIn);
          d.groupId = out.groupId;
          return okResult(d);
        }),
        new FnStep(GroupCreateFlowSteps.openChat, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          return okResult(ctx.data);
        }),
      ]));

      // group.inviteFlow
      api.registerFlow(FlowNames.groupInviteFlow, new EmFlow([
        new FnStep(GroupInviteFlowSteps.selectMembers, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as GroupInviteFlowData;
          if (d.userIds.length === 0) {
            const selIn: MembersSelectInput = {
              source: CandidateSource.Contacts,
              groupId: d.groupId,
              preselected: [],
              excluded: [],
              min: 1,
              max: 200,
            };
            const res = await api.runOp(Ops.membersSelect, selIn);
            d.userIds = res.userIds;
          }
          return d.userIds.length > 0 ? okResult(d) : cancelResult;
        }),
        new FnStep(GroupInviteFlowSteps.add, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as GroupInviteFlowData;
          const addIn: GroupAddMembersInput = { groupId: d.groupId, userIds: d.userIds };
          await api.runOp(Ops.groupAddMembers, addIn);
          return okResult(d);
        }),
      ]));

      // group.kickFlow
      api.registerFlow(FlowNames.groupKickFlow, new EmFlow([
        new FnStep(GroupKickFlowSteps.selectMembers, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as GroupKickFlowData;
          if (d.userIds.length === 0) {
            const selIn: MembersSelectInput = {
              source: CandidateSource.GroupMembers,
              groupId: d.groupId,
              preselected: [],
              excluded: [],
              min: 1,
              max: 50,
            };
            const res = await api.runOp(Ops.membersSelect, selIn);
            d.userIds = res.userIds;
          }
          return d.userIds.length > 0 ? okResult(d) : cancelResult;
        }),
        new FnStep(GroupKickFlowSteps.confirm, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const confirmIn: DialogConfirmInput = {
            title: '移出群成员',
            message: '确定将所选成员移出群聊吗？',
            confirmText: '移出',
            destructive: true,
          };
          const res = await api.runOp(Ops.dialogConfirm, confirmIn);
          return res.confirmed ? okResult(ctx.data) : cancelResult;
        }),
        new FnStep(GroupKickFlowSteps.remove, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as GroupKickFlowData;
          const remIn: GroupRemoveMembersInput = { groupId: d.groupId, userIds: d.userIds };
          await api.runOp(Ops.groupRemoveMembers, remIn);
          return okResult(d);
        }),
      ]));

      // group.leaveFlow
      api.registerFlow(FlowNames.groupLeaveFlow, new EmFlow([
        new FnStep(GroupLeaveFlowSteps.confirm, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const confirmIn: DialogConfirmInput = {
            title: '退出群聊',
            message: '确定退出当前群聊吗？',
            confirmText: '退出',
            destructive: true,
          };
          const res = await api.runOp(Ops.dialogConfirm, confirmIn);
          return res.confirmed ? okResult(ctx.data) : cancelResult;
        }),
        new FnStep(GroupLeaveFlowSteps.leave, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as GroupLeaveFlowData;
          const leaveIn: GroupLeaveInput = { groupId: d.groupId };
          await api.runOp(Ops.groupLeave, leaveIn);
          return okResult(d);
        }),
        new FnStep(GroupLeaveFlowSteps.exitToList, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          return okResult(ctx.data);
        }),
      ]));

      // group.destroyFlow
      api.registerFlow(FlowNames.groupDestroyFlow, new EmFlow([
        new FnStep(GroupDestroyFlowSteps.confirm, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const confirmIn: DialogConfirmInput = {
            title: '解散群聊',
            message: '解散后所有成员将被移出，确定解散吗？',
            confirmText: '解散',
            destructive: true,
          };
          const res = await api.runOp(Ops.dialogConfirm, confirmIn);
          return res.confirmed ? okResult(ctx.data) : cancelResult;
        }),
        new FnStep(GroupDestroyFlowSteps.destroy, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as GroupDestroyFlowData;
          const destroyIn: GroupDestroyInput = { groupId: d.groupId };
          await api.runOp(Ops.groupDestroy, destroyIn);
          return okResult(d);
        }),
        new FnStep(GroupDestroyFlowSteps.exitToList, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          return okResult(ctx.data);
        }),
      ]));

      // group.transferFlow
      api.registerFlow(FlowNames.groupTransferFlow, new EmFlow([
        new FnStep(GroupTransferFlowSteps.selectMember, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as GroupTransferFlowData;
          if (d.newOwnerId === undefined || d.newOwnerId.length === 0) {
            const selIn: MembersSelectInput = {
              source: CandidateSource.GroupMembers,
              groupId: d.groupId,
              preselected: [],
              excluded: [],
              min: 1,
              max: 1,
            };
            const res = await api.runOp(Ops.membersSelect, selIn);
            d.newOwnerId = res.userIds.length > 0 ? res.userIds[0] : undefined;
          }
          return (d.newOwnerId !== undefined && d.newOwnerId.length > 0) ? okResult(d) : cancelResult;
        }),
        new FnStep(GroupTransferFlowSteps.confirm, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as GroupTransferFlowData;
          const confirmIn: DialogConfirmInput = {
            title: '转让群主',
            message: '确定将群主转让给 ' + (d.newOwnerId ?? '') + ' 吗？',
            confirmText: '转让',
            destructive: true,
          };
          const res = await api.runOp(Ops.dialogConfirm, confirmIn);
          return res.confirmed ? okResult(d) : cancelResult;
        }),
        new FnStep(GroupTransferFlowSteps.transfer, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as GroupTransferFlowData;
          if (d.newOwnerId === undefined) {
            return cancelResult;
          }
          const trIn: GroupTransferOwnerInput = { groupId: d.groupId, newOwnerId: d.newOwnerId };
          await api.runOp(Ops.groupTransferOwner, trIn);
          return okResult(d);
        }),
      ]));

      // message.recallFlow
      api.registerFlow(FlowNames.messageRecallFlow, new EmFlow([
        new FnStep(MessageRecallFlowSteps.confirm, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const confirmIn: DialogConfirmInput = {
            title: '撤回消息',
            message: '确定撤回这条消息吗？',
            confirmText: '撤回',
            destructive: true,
          };
          const res = await api.runOp(Ops.dialogConfirm, confirmIn);
          return res.confirmed ? okResult(ctx.data) : cancelResult;
        }),
        new FnStep(MessageRecallFlowSteps.recall, async (ctx: FlowCtx): Promise<StepResult<Object>> => {
          const d = ctx.data as MessageRecallFlowData;
          const recallIn: MessageRecallInput = { messageId: d.messageId };
          await api.runOp(Ops.messageRecall, recallIn);
          return okResult(d);
        }),
      ]));

      // 加号面板后续期预留入口
      api.registerAction(ActionListIds.composerPlus, {
        id: ComposerPlusActions.quickReply,
        label: '快捷回复',
        icon: 'quick_reply',
        style: ActionStyle.Default,
        placement: ActionPlacement.Menu,
        perform: (): void => { emitUnavailable(api, FeatureIds.quickReply); },
      });
      api.registerAction(ActionListIds.composerPlus, {
        id: ComposerPlusActions.callAudio,
        label: '语音通话',
        icon: 'call_audio',
        style: ActionStyle.Default,
        placement: ActionPlacement.Menu,
        perform: (): void => { emitUnavailable(api, FeatureIds.callAudio); },
      });
      api.registerAction(ActionListIds.composerPlus, {
        id: ComposerPlusActions.callVideo,
        label: '视频通话',
        icon: 'call_video',
        style: ActionStyle.Default,
        placement: ActionPlacement.Menu,
        perform: (): void => { emitUnavailable(api, FeatureIds.callVideo); },
      });

      // 聊天页标题栏预留入口
      api.registerAction(ActionListIds.chatHeaderActions, {
        id: ChatHeaderActionsActions.callAudio,
        label: '语音通话',
        icon: 'call_audio',
        style: ActionStyle.Default,
        placement: ActionPlacement.Header,
        perform: (): void => { emitUnavailable(api, FeatureIds.callAudio); },
      });
      api.registerAction(ActionListIds.chatHeaderActions, {
        id: ChatHeaderActionsActions.callVideo,
        label: '视频通话',
        icon: 'call_video',
        style: ActionStyle.Default,
        placement: ActionPlacement.Header,
        perform: (): void => { emitUnavailable(api, FeatureIds.callVideo); },
      });

      // 消息长按菜单
      api.registerAction(ActionListIds.messageLongPress, {
        id: MessageLongPressActions.copy,
        label: '复制',
        icon: 'copy',
        style: ActionStyle.Default,
        perform: (): void => { emitCustom(api, MessageLongPressActions.copy); },
      });
      api.registerAction(ActionListIds.messageLongPress, {
        id: MessageLongPressActions.reply,
        label: '引用',
        icon: 'reply',
        style: ActionStyle.Default,
        perform: (): void => { emitCustom(api, MessageLongPressActions.reply); },
      });
      api.registerAction(ActionListIds.messageLongPress, {
        id: MessageLongPressActions.recall,
        label: '撤回',
        icon: 'recall',
        style: ActionStyle.Destructive,
        perform: (): void => { emitCustom(api, MessageLongPressActions.recall); },
      });
      api.registerAction(ActionListIds.messageLongPress, {
        id: MessageLongPressActions.delete,
        label: '删除',
        icon: 'delete',
        style: ActionStyle.Destructive,
        perform: (): void => { emitCustom(api, MessageLongPressActions.delete); },
      });
      api.registerAction(ActionListIds.messageLongPress, {
        id: MessageLongPressActions.forward,
        label: '转发',
        icon: 'forward',
        style: ActionStyle.Default,
        perform: (): void => { emitUnavailable(api, FeatureIds.messageForward); },
      });
      api.registerAction(ActionListIds.messageLongPress, {
        id: MessageLongPressActions.multiSelect,
        label: '多选',
        icon: 'multi_select',
        style: ActionStyle.Default,
        perform: (): void => { emitUnavailable(api, FeatureIds.messageMultiSelect); },
      });
      api.registerAction(ActionListIds.messageLongPress, {
        id: MessageLongPressActions.reaction,
        label: '表情回应',
        icon: 'reaction',
        style: ActionStyle.Default,
        perform: (): void => { emitUnavailable(api, FeatureIds.messageReaction); },
      });
      api.registerAction(ActionListIds.messageLongPress, {
        id: MessageLongPressActions.translate,
        label: '翻译',
        icon: 'translate',
        style: ActionStyle.Default,
        perform: (): void => { emitUnavailable(api, FeatureIds.messageTranslate); },
      });
      api.registerAction(ActionListIds.messageLongPress, {
        id: MessageLongPressActions.voiceToText,
        label: '转文字',
        icon: 'voice_to_text',
        style: ActionStyle.Default,
        perform: (): void => { emitUnavailable(api, FeatureIds.messageVoiceToText); },
      });
      api.registerAction(ActionListIds.messageLongPress, {
        id: MessageLongPressActions.pin,
        label: '置顶',
        icon: 'pin',
        style: ActionStyle.Default,
        perform: (): void => { emitUnavailable(api, FeatureIds.messagePin); },
      });
      api.registerAction(ActionListIds.messageLongPress, {
        id: MessageLongPressActions.edit,
        label: '编辑',
        icon: 'edit',
        style: ActionStyle.Default,
        perform: (): void => { emitUnavailable(api, FeatureIds.messageEdit); },
      });
      api.registerAction(ActionListIds.messageLongPress, {
        id: MessageLongPressActions.report,
        label: '举报',
        icon: 'report',
        style: ActionStyle.Destructive,
        perform: (): void => { emitUnavailable(api, FeatureIds.messageReport); },
      });
      api.registerAction(ActionListIds.messageLongPress, {
        id: MessageLongPressActions.thread,
        label: '话题',
        icon: 'thread',
        style: ActionStyle.Default,
        perform: (): void => { emitUnavailable(api, FeatureIds.messageThread); },
      });

      // 会话长按 / 侧滑动作
      api.registerAction(ActionListIds.conversationLongPress, {
        id: ConversationLongPressActions.pin,
        label: '置顶',
        icon: 'pin',
        style: ActionStyle.Default,
        perform: (): void => {},
      });
      api.registerAction(ActionListIds.conversationLongPress, {
        id: ConversationLongPressActions.mute,
        label: '免打扰',
        icon: 'mute',
        style: ActionStyle.Default,
        perform: (): void => {},
      });
      api.registerAction(ActionListIds.conversationLongPress, {
        id: ConversationLongPressActions.markRead,
        label: '标为已读',
        icon: 'mark_read',
        style: ActionStyle.Default,
        perform: (): void => {},
      });
      api.registerAction(ActionListIds.conversationLongPress, {
        id: ConversationLongPressActions.clearMessages,
        label: '清空聊天记录',
        icon: 'clear',
        style: ActionStyle.Destructive,
        perform: (): void => {},
      });
      api.registerAction(ActionListIds.conversationLongPress, {
        id: ConversationLongPressActions.delete,
        label: '删除',
        icon: 'delete',
        style: ActionStyle.Destructive,
        perform: (): void => {},
      });

      api.registerAction(ActionListIds.conversationSwipe, {
        id: ConversationSwipeActions.pin,
        label: '置顶',
        icon: 'pin',
        style: ActionStyle.Primary,
        placement: ActionPlacement.TrailingSwipe,
        perform: (): void => {},
      });
      api.registerAction(ActionListIds.conversationSwipe, {
        id: ConversationSwipeActions.mute,
        label: '免打扰',
        icon: 'mute',
        style: ActionStyle.Default,
        placement: ActionPlacement.TrailingSwipe,
        perform: (): void => {},
      });
      api.registerAction(ActionListIds.conversationSwipe, {
        id: ConversationSwipeActions.delete,
        label: '删除',
        icon: 'delete',
        style: ActionStyle.Destructive,
        placement: ActionPlacement.TrailingSwipe,
        perform: (): void => {},
      });

      // 用户资料 / 群详情 / 群成员动作
      api.registerAction(ActionListIds.userProfileActions, {
        id: UserProfileActionsActions.sendMessage,
        label: '发消息',
        icon: 'chat',
        style: ActionStyle.Primary,
        perform: (): void => {},
      });
      api.registerAction(ActionListIds.userProfileActions, {
        id: UserProfileActionsActions.addContact,
        label: '加好友',
        icon: 'add',
        style: ActionStyle.Default,
        perform: (): void => {},
      });
      api.registerAction(ActionListIds.userProfileActions, {
        id: UserProfileActionsActions.removeContact,
        label: '删除好友',
        icon: 'delete',
        style: ActionStyle.Destructive,
        perform: (): void => {},
      });

      api.registerAction(ActionListIds.groupDetailActions, {
        id: GroupDetailActionsActions.invite,
        label: '邀请成员',
        icon: 'invite',
        style: ActionStyle.Default,
        perform: (): void => {},
      });
      api.registerAction(ActionListIds.groupDetailActions, {
        id: GroupDetailActionsActions.kick,
        label: '移除成员',
        icon: 'kick',
        style: ActionStyle.Default,
        perform: (): void => {},
      });
      api.registerAction(ActionListIds.groupDetailActions, {
        id: GroupDetailActionsActions.transfer,
        label: '转让群主',
        icon: 'transfer',
        style: ActionStyle.Default,
        perform: (): void => {},
      });
      api.registerAction(ActionListIds.groupDetailActions, {
        id: GroupDetailActionsActions.thread,
        label: '话题',
        icon: 'thread',
        style: ActionStyle.Default,
        perform: (): void => { emitUnavailable(api, FeatureIds.messageThread); },
      });
      api.registerAction(ActionListIds.groupDetailActions, {
        id: GroupDetailActionsActions.leave,
        label: '退出群聊',
        icon: 'leave',
        style: ActionStyle.Destructive,
        perform: (): void => {},
      });
      api.registerAction(ActionListIds.groupDetailActions, {
        id: GroupDetailActionsActions.destroy,
        label: '解散群聊',
        icon: 'destroy',
        style: ActionStyle.Destructive,
        perform: (): void => {},
      });

      api.registerAction(ActionListIds.groupMemberActions, {
        id: GroupMemberActionsActions.sendMessage,
        label: '发消息',
        icon: 'chat',
        style: ActionStyle.Primary,
        perform: (): void => {},
      });
      api.registerAction(ActionListIds.groupMemberActions, {
        id: GroupMemberActionsActions.viewProfile,
        label: '查看资料',
        icon: 'profile',
        style: ActionStyle.Default,
        perform: (): void => {},
      });
      api.registerAction(ActionListIds.groupMemberActions, {
        id: GroupMemberActionsActions.setAdmin,
        label: '设为管理员',
        icon: 'admin',
        style: ActionStyle.Default,
        perform: (): void => {},
      });
      api.registerAction(ActionListIds.groupMemberActions, {
        id: GroupMemberActionsActions.remove,
        label: '移出群聊',
        icon: 'remove',
        style: ActionStyle.Destructive,
        perform: (): void => {},
      });

      // 默认意图绑定
      api.bindIntent(Intents.userProfileAddContact, (payload: UserProfileAddContactPayload): void => {
        const data: ContactAddFlowData = { userId: payload.userId };
        api.runFlow(FlowNames.contactAddFlow, data);
      });

      api.bindIntent(Intents.groupMemberTap, (payload: GroupMemberTapPayload): void => {
        const data: ContactAddFlowData = { userId: payload.userId };
        api.runFlow(FlowNames.contactAddFlow, data);
      });

      api.bindIntent(Intents.composerPlusAction, (payload: ComposerPlusActionPayload): void => {
        const actionId = payload.actionId;
        if (actionId === ComposerPlusActions.quickReply) {
          emitUnavailable(api, FeatureIds.quickReply);
        } else if (actionId === ComposerPlusActions.callAudio) {
          emitUnavailable(api, FeatureIds.callAudio);
        } else if (actionId === ComposerPlusActions.callVideo) {
          emitUnavailable(api, FeatureIds.callVideo);
        } else if (actionId === ComposerPlusActions.location) {
          const data: MessageSendLocationFlowData = { conversationId: payload.conversationId, type: payload.type };
          api.runFlow(FlowNames.messageSendLocationFlow, data);
        } else if (actionId === ComposerPlusActions.card) {
          const data: MessageSendCardFlowData = { conversationId: payload.conversationId, type: payload.type };
          api.runFlow(FlowNames.messageSendCardFlow, data);
        } else if (actionId === ComposerPlusActions.image) {
          const data: MessageSendImageFlowData = { conversationId: payload.conversationId, type: payload.type, files: [] };
          api.runFlow(FlowNames.messageSendImageFlow, data);
        } else if (actionId === ComposerPlusActions.video) {
          const data: MessageSendVideoFlowData = { conversationId: payload.conversationId, type: payload.type };
          api.runFlow(FlowNames.messageSendVideoFlow, data);
        } else if (actionId === ComposerPlusActions.file) {
          const data: MessageSendFileFlowData = { conversationId: payload.conversationId, type: payload.type };
          api.runFlow(FlowNames.messageSendFileFlow, data);
        } else if (actionId === ComposerPlusActions.camera) {
          const data: MessageSendCaptureFlowData = { conversationId: payload.conversationId, type: payload.type };
          api.runFlow(FlowNames.messageSendCaptureFlow, data);
        }
      });
    },
  };
  return plugin;
}

/** 创建全部内置插件（一期核心与富媒体 + 二期引用/编辑/置顶/转发/举报，按固定顺序安装） */
export function createBuiltinPlugins(kit: EmKit): EmKitPlugin[] {
  const base: EmKitPlugin[] = [
    createBuiltinCorePlugin(kit),
    createBuiltinMediaPlugin(kit),
    createBuiltinFilePlugin(kit),
    createBuiltinLocationPlugin(kit),
    createBuiltinCardPlugin(kit),
    createBuiltinVoicePlugin(kit),
  ];
  const phase2 = createPhase2BuiltinPlugins(kit);
  for (let i = 0; i < phase2.length; i++) {
    base.push(phase2[i]);
  }
  return base;
}
