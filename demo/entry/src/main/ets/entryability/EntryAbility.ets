// Demo 入口 Ability：初始化环信 5.x SDK，并配置窗口键盘避让模式（RESIZE）

import { UIAbility, AbilityConstant, Want } from '@kit.AbilityKit';
import { window, KeyboardAvoidMode } from '@kit.ArkUI';
import { ChatClient, ChatOptions, AppParam } from '@easemob/chatsdk';
import { APP_KEY } from '../easemobConfig';

/**
 * EntryAbility — 负责在应用启动时使用 AppKey 初始化环信 SDK（SDK 初始化由宿主直接完成，kit 不中转）
 */
export default class EntryAbility extends UIAbility {
  onCreate(_want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    const param: AppParam = { appKey: APP_KEY };
    const options = new ChatOptions(param);
    ChatClient.getInstance().init(this.context, options);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err): void => {
      if (err !== undefined && err !== null && err.code !== 0) {
        return;
      }
      // 启用 RESIZE 键盘避让模式，保证聊天页软键盘弹起时输入栏与消息列表不被遮挡
      try {
        windowStage.getMainWindowSync().getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
      } catch (_e) {
        // 忽略低版本或模拟器不支持异常
      }
    });
  }
}
