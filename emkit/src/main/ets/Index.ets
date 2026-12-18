// Public API surface for @emkit/harmony

export { Op } from './core/Op';
export { Intent } from './core/Intent';
export { Flow, FlowCtx, StepDef, makeCtx } from './core/Flow';
export { StepResult, OkResult, BackResult, CancelResult, okResult, backResult, cancelResult } from './core/types';
export { StepHandle, StepParam, PageNavigator } from './core/PageNavigator';
export { EmKit } from './core/EmKit';

// Scenario (spike-only, not a real production API)
export { FakeSdk, fakeSdk, FriendRequestCall } from './scenario/FakeSdk';
export { contactSendRequest, SendRequestInput, SendRequestOutput } from './scenario/Ops';
export { groupMemberTap, GroupMemberTapPayload } from './scenario/Intents';
export { setupScenario, FakeStep, userProfileStep, requestComposeStep } from './scenario/Flows';
