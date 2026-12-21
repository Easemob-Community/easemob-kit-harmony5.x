// @emkit/harmony-translate 消息翻译外部插件核心实现（id: 'plugin.translate'）：
// - 支持 translateProvider 自定义接管（默认优先走环信 SDK Ops.messageTranslate，未开通时优雅提示或回退）
// - 注册 SlotIds.messageBubbleBottom 气泡下方译文卡片（含目标语言标记与「收起」按钮，order = 30）
// - 注册文本消息长按动作「翻译 / 收起译文」

import {
  emKit,
  emKitSdk,
  EmColors,
  EmKitPlugin,
  EmKitPluginApi,
  EmAction,
  ActionStyle,
  ActionPlacement,
  MessageSlotContext,
  MessageActionContext,
  Ops,
  SlotIds,
  EventNames,
  MessageLongPressActions,
  Message,
  MessageType,
  MessageTranslateInput,
  MessageTranslateOutput,
  TranslationResult,
  FeedbackPayload,
} from '@emkit/harmony';

/** 自定义翻译提供者函数类型（由宿主注入，用于接管或降级翻译能力） */
export type TranslateProvider = (message: Message, targetLanguage: string) => Promise<string>;

/** 翻译插件配置选项 */
export interface TranslatePluginOptions {
  /** 默认目标语言代码（如 'zh-Hans' / 'en'），默认 'zh-Hans' */
  targetLanguage?: string;
  /** 可选自定义翻译提供者（若设置则直接接管全部翻译请求） */
  translateProvider?: TranslateProvider;
  /** 可选降级翻译提供者（优先走环信 SDK，仅在 SDK 未开通翻译服务或调用失败时回退） */
  fallbackProvider?: TranslateProvider;
}

/** 气泡下方译文卡片构建器（SlotIds.messageBubbleBottom，order = 30） */
@Builder
function translationCardBottomBuilder(ctx: MessageSlotContext) {
  if (ctx.message.translation !== undefined && ctx.message.translation.translatedText.length > 0) {
    Column({ space: 4 }) {
      // 使用自适应宽度与固定间距，避免 Blank()/width('100%') 在父 Column maxWidth:'72%' 下撑破气泡宽度
      Row({ space: 12 }) {
        Text('译文 · ' + ctx.message.translation.languageCode)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(EmColors.brand)
        Text('收起')
          .fontSize(11)
          .fontColor(EmColors.muted)
          .padding({ left: 8, top: 2, bottom: 2 })
          .onClick(() => {
            emKitSdk.dataLayer.clearMessageTranslation(ctx.message.messageId);
          })
      }

      Text(ctx.message.translation.translatedText)
        .fontSize(13.5)
        .lineHeight(19)
        .fontColor(EmColors.ink)
    }
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 10, right: 10, top: 7, bottom: 8 })
    .backgroundColor(EmColors.surface)
    .borderRadius(10)
    .border({ width: 0.6, color: EmColors.line })
  }
}

/** 创建消息翻译独立外部插件（id: 'plugin.translate'） */
export function createTranslatePlugin(options?: TranslatePluginOptions): EmKitPlugin {
  const defaultLang = (options !== undefined && options.targetLanguage !== undefined && options.targetLanguage.length > 0)
    ? options.targetLanguage
    : 'zh-Hans';
  const customProvider: TranslateProvider | undefined = options !== undefined ? options.translateProvider : undefined;
  const fallbackProvider: TranslateProvider | undefined = options !== undefined ? options.fallbackProvider : undefined;

  const plugin: EmKitPlugin = {
    id: 'plugin.translate',
    version: '0.4.3',
    requiresKitVersion: '0.4.0',
    install: (api: EmKitPluginApi): void => {
      // 支持自定义接管或「优先 SDK、未开通时回退 fallbackProvider」
      if (customProvider !== undefined || fallbackProvider !== undefined) {
        api.interceptOp(
          Ops.messageTranslate,
          async (
            input: MessageTranslateInput,
            next: (inp: MessageTranslateInput) => Promise<MessageTranslateOutput>
          ): Promise<MessageTranslateOutput> => {
            const msg = emKitSdk.dataLayer.findMessageById(input.messageId);
            const lang = input.targetLanguages.length > 0 ? input.targetLanguages[0] : defaultLang;
            if (msg === undefined) {
              throw new Error('emkit: message not found for translate');
            }
            if (customProvider !== undefined) {
              const translated = await customProvider(msg, lang);
              const result: TranslationResult = {
                messageId: input.messageId,
                languageCode: lang,
                translatedText: translated,
              };
              emKitSdk.dataLayer.setMessageTranslation(result);
              return { result: result };
            }
            try {
              return await next(input);
            } catch (_sdkErr) {
              if (fallbackProvider !== undefined) {
                const fallbackText = await fallbackProvider(msg, lang);
                const result: TranslationResult = {
                  messageId: input.messageId,
                  languageCode: lang,
                  translatedText: fallbackText,
                };
                emKitSdk.dataLayer.setMessageTranslation(result);
                return { result: result };
              }
              throw new Error('emkit: translation service unavailable');
            }
          }
        );
      }

      // 注册气泡下方译文卡片（order = 30，与表情回应/话题入口条有序叠加）
      api.registerMessageSlot(
        SlotIds.messageBubbleBottom,
        'plugin.translate.card',
        wrapBuilder(translationCardBottomBuilder),
        30
      );

      // 注册文本消息长按动作「翻译 / 收起译文」
      api.registerMessageActionProvider('plugin.translate', (ctx: MessageActionContext): EmAction[] => {
        if (ctx.message.type !== MessageType.Text) {
          return [];
        }
        const hasTranslation = ctx.message.translation !== undefined &&
          ctx.message.translation.translatedText.length > 0;
        const translateAction: EmAction = {
          id: MessageLongPressActions.translate,
          label: hasTranslation ? '收起译文' : '翻译',
          icon: 'translate',
          style: ActionStyle.Primary,
          placement: ActionPlacement.Menu,
          perform: (): void => {
            ctx.closeMenu();
            if (hasTranslation) {
              emKitSdk.dataLayer.clearMessageTranslation(ctx.message.messageId);
              return;
            }
            const transIn: MessageTranslateInput = {
              messageId: ctx.message.messageId,
              targetLanguages: [defaultLang],
            };
            api.runOp(Ops.messageTranslate, transIn).catch((): void => {
              const fb: FeedbackPayload = { kind: 'info', messageKey: 'translate_unavailable' };
              api.emitEvent(EventNames.feedback, fb as Object);
            });
          },
        };
        return [translateAction];
      });
    },
  };
  return plugin;
}
