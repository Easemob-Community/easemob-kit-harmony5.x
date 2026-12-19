// Public API surface for @emkit/harmony

// Core types
export { Op } from './core/Op';
export { Intent } from './core/Intent';
export { EmFlow, FlowCtx, StepDef } from './core/EmFlow';
export { StepResult, OkResult, BackResult, CancelResult, okResult, backResult, cancelResult } from './core/types';
export { NavAdapter, NavHandle, NavPageParam, PageResult } from './core/NavAdapter';
export { Session, SessionTable } from './core/SessionTable';
export { EmKit, emKit, FlowEvent } from './core/EmKit';

// Navigation adapter
export { HarmonyNavAdapter } from './adapter/HarmonyNavAdapter';

// Built-in NavDestination pages (exported so testrunner can register them in its Navigation)
export { UserProfilePage, UserProfilePageBuilder } from './pages/UserProfilePage';
export { RequestComposePage, RequestComposePageBuilder } from './pages/RequestComposePage';

// Scenario (spike-only)
export { FakeSdk, fakeSdk, FriendRequestCall } from './scenario/FakeSdk';
export { contactSendRequest, SendRequestInput, SendRequestOutput } from './scenario/Ops';
export { groupMemberTap, GroupMemberTapPayload } from './scenario/Intents';
export { ContactAddData } from './scenario/ContactAddData';
export { setupScenario, FakeStep, userProfileStep, requestComposeStep } from './scenario/Flows';
