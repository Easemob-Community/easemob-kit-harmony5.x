// @emkit/harmony 公开 API 入口（v0.3.4 通讯录中文 A–Z 字母分组与侧滑索引版）

// 主题与视觉工具
export { EmColors, emAvatarColor, emAvatarInitial, emFormatTime, emFormatMessageTime } from './theme/EmTheme';

// 核心框架
export { Op } from './core/Op';
export { Intent } from './core/Intent';
export { EmFlow, FlowCtx, StepDef } from './core/EmFlow';
export { StepResult, OkResult, BackResult, CancelResult, okResult, backResult, cancelResult } from './core/types';
export { NavAdapter, NavHandle, NavPageParam, PageResult } from './core/NavAdapter';
export { Session, SessionTable } from './core/SessionTable';
export { EmKit, emKit, FlowEvent } from './core/EmKit';
export { KitConfig } from './core/KitConfig';
export { EmKitSdk, emKitSdk } from './core/EmKitSdk';

// 插件机制与扩展点
export {
  ActionStyle,
  ActionPlacement,
  EmAction,
  ActionListModifier,
  BeforeSendMiddleware,
  AfterReceiveMiddleware,
  MessageSummaryRenderer,
  KitEventListener,
  EmKitPluginApi,
  EmKitPlugin,
} from './core/Plugin';
export {
  createBuiltinPlugins,
  createBuiltinCorePlugin,
  createBuiltinLocationPlugin,
  createBuiltinCardPlugin,
  createBuiltinFilePlugin,
  createBuiltinMediaPlugin,
  createBuiltinVoicePlugin,
} from './plugins/BuiltinPlugins';

// 导航适配层
export { HarmonyNavAdapter } from './adapter/HarmonyNavAdapter';

// 数据层
export {
  DataLayer,
  ConversationListListener,
  MessageWindowListener,
  ContactListListener,
  ContactRequestListListener,
  GroupListListener,
  GroupMemberListListener,
} from './data/DataLayer';

// 一期 ArkUI 页面与路由构建器
export { ChatPageParam, GroupPageParam, UserProfileDirectParam } from './pages/PageParams';
export { ComposerPlusPanel } from './pages/ComposerPlusPanel';
export { ConversationListPage } from './pages/ConversationListPage';
export { ChatPage, ChatPageBuilder } from './pages/ChatPage';
export { ContactListPage } from './pages/ContactListPage';
export {
  CONTACT_INDEX_LETTERS,
  ContactLetterGroup,
  contactDisplayName,
  contactIndexLetter,
  groupContactsByLetter,
} from './pages/ContactIndex';
export { ContactRequestListPage, ContactRequestListPageBuilder } from './pages/ContactRequestListPage';
export { AddContactPage, AddContactPageBuilder } from './pages/AddContactPage';
export { UserProfilePage, UserProfilePageBuilder } from './pages/UserProfilePage';
export { RequestComposePage, RequestComposePageBuilder } from './pages/RequestComposePage';
export { GroupListPage, GroupListPageBuilder } from './pages/GroupListPage';
export { GroupDetailPage, GroupDetailPageBuilder } from './pages/GroupDetailPage';
export { GroupMemberListPage, GroupMemberListPageBuilder } from './pages/GroupMemberListPage';
export { GroupInfoFormPage, GroupInfoFormPageBuilder } from './pages/GroupInfoFormPage';
export { NewChatPage, NewChatPageBuilder } from './pages/NewChatPage';
export { EmKitPageBuilder, ADD_CONTACT_PAGE_NAME } from './pages/EmKitPageBuilder';

// Spike 兼容导出（保留供 T1–T10 回归用例使用）
export { FakeSdk, fakeSdk, FriendRequestCall } from './scenario/FakeSdk';
export { contactSendRequest, SendRequestInput, SendRequestOutput } from './scenario/Ops';
export { groupMemberTap, GroupMemberTapPayload as SpikeGroupMemberTapPayload } from './scenario/Intents';
export { ContactAddData } from './scenario/ContactAddData';
export { setupScenario, FakeStep, userProfileStep, requestComposeStep } from './scenario/Flows';

// 定稿 Catalog 全部导出（对齐 spec/generated/arkts/Catalog.ets）
export {
  ConversationType,
  CandidateSource,
  CaptureMode,
  PermissionKind,
  ConnectionState as KitConnectionState,
  MessageType,
  MessageStatus,
  MessageDirection,
  GroupMemberRole,
  ContactRequestStatus,
  Conversation,
  Message,
  User,
  ContactRequest,
  Group,
  GroupMember,
  Location,
  Attachment,
  MediaFile,
  UserCard,
  AuthLoginInput,
  ConversationLoadListInput,
  ConversationLoadListOutput,
  ConversationDeleteInput,
  ConversationClearMessagesInput,
  ConversationMarkReadInput,
  ConversationSetPinnedInput,
  ConversationSetMutedInput,
  MessageSendInput,
  MessageSendOutput,
  MessageResendInput,
  MessageResendOutput,
  MessageLoadHistoryInput,
  MessageLoadHistoryOutput,
  MessageRecallInput,
  MessageDeleteInput,
  MessageSendReadAckInput,
  MessageDownloadAttachmentInput,
  MessageDownloadAttachmentOutput,
  ContactLoadListOutput,
  ContactSearchUserInput,
  ContactSearchUserOutput,
  ContactSendRequestInput,
  ContactLoadRequestsOutput,
  ContactAcceptRequestInput,
  ContactDeclineRequestInput,
  ContactRemoveInput,
  GroupLoadJoinedInput,
  GroupLoadJoinedOutput,
  GroupFetchInfoInput,
  GroupFetchInfoOutput,
  GroupCreateInput,
  GroupCreateOutput,
  GroupUpdateInfoInput,
  GroupLoadMembersInput,
  GroupLoadMembersOutput,
  GroupAddMembersInput,
  GroupRemoveMembersInput,
  GroupSetAdminInput,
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
  ContactAddFlowInput,
  ContactAddFlowData,
  ContactRemoveFlowInput,
  ContactRemoveFlowData,
  ConversationDeleteFlowInput,
  ConversationDeleteFlowData,
  GroupCreateFlowData,
  GroupCreateFlowOutput,
  GroupInviteFlowInput,
  GroupInviteFlowData,
  GroupKickFlowInput,
  GroupKickFlowData,
  GroupLeaveFlowInput,
  GroupLeaveFlowData,
  GroupDestroyFlowInput,
  GroupDestroyFlowData,
  GroupTransferFlowInput,
  GroupTransferFlowData,
  MessageSendImageFlowInput,
  MessageSendImageFlowData,
  MessageSendVideoFlowInput,
  MessageSendVideoFlowData,
  MessageSendCaptureFlowInput,
  MessageSendCaptureFlowData,
  MessageSendFileFlowInput,
  MessageSendFileFlowData,
  MessageSendLocationFlowInput,
  MessageSendLocationFlowData,
  MessageSendCardFlowInput,
  MessageSendCardFlowData,
  MessageSendVoiceFlowInput,
  MessageSendVoiceFlowData,
  MessageRecallFlowInput,
  MessageRecallFlowData,
  ConversationTapPayload,
  ConversationLongPressPayload,
  ContactTapPayload,
  ContactRequestTapPayload,
  GroupMemberTapPayload,
  GroupMemberLongPressPayload,
  GroupMemberViewProfilePayload,
  MessageAvatarTapPayload,
  MessageTapPayload,
  MessageLongPressPayload,
  ChatInfoTapPayload,
  UserProfileAddContactPayload,
  UserProfileSendMessagePayload,
  GroupDetailMembersTapPayload,
  ComposerPlusActionPayload,
  NewChatContactTapPayload,
  FlowCompletedPayload,
  FlowCancelledPayload,
  FlowFailedPayload,
  OpStartedPayload,
  OpFinishedPayload,
  FeatureUnavailablePayload,
  FeatureCustomPayload,
  PermissionDeniedPayload,
  FeedbackPayload,
  ConnectionChangedPayload,
  Ops,
  Intents as CatalogIntents,
  PageIds,
  EventNames,
  FeatureIds,
  SlotIds,
  ActionListIds,
  MessageTypeIds,
  BuiltinPluginIds,
  FlowNames,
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
  ComposerPlusActions,
  MessageLongPressActions,
  ConversationLongPressActions,
  ConversationSwipeActions,
  ChatHeaderActionsActions,
  UserProfileActionsActions,
  GroupDetailActionsActions,
  GroupMemberActionsActions,
  FlowStepSpec,
  FlowStepSpecs,
} from './catalog/Catalog';
