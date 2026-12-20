// @emkit/harmony-reaction 公开入口：消息表情回应独立外部插件
// 仅依赖 @emkit/harmony，通过公开扩展点注入快捷表情栏、气泡下方回应胶囊与回应成员详情弹窗。

export {
  DEFAULT_REACTION_EMOJIS,
  ReactionPluginOptions,
  createReactionPlugin,
} from './ReactionPlugin';
