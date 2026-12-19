import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { Hypium } from '@ohos/hypium';
import testsuite from '../test/EmKitTest.test';
import realtestsuite from '../test/EmKitRealTest.test';

export default class TestAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam) {
    hilog.info(0x0000, 'emkitTest', '%{public}s', 'TestAbility onCreate');
  }

  onDestroy() {
    hilog.info(0x0000, 'emkitTest', '%{public}s', 'TestAbility onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage) {
    hilog.info(0x0000, 'emkitTest', '%{public}s', 'TestAbility onWindowStageCreate');
    windowStage.loadContent('pages/index', (err) => {
      if (err.code) {
        hilog.error(0x0000, 'emkitTest', 'Failed to load content: %{public}s', JSON.stringify(err) ?? '');
        return;
      }
      hilog.info(0x0000, 'emkitTest', '%{public}s', 'Window loaded, starting Hypium after delay');
      // Wait for Navigation + NavPathStack to initialise in aboutToAppear
      // before Hypium starts T2/T3/T5 UI tests.
      setTimeout(() => {
        hilog.info(0x0000, 'emkitTest', 'start run testcase!!!');
        const delegator = abilityDelegatorRegistry.getAbilityDelegator();
        const args = abilityDelegatorRegistry.getArguments();
        Hypium.hypiumTest(delegator, args, () => {
          testsuite();
          realtestsuite();
        });
      }, 400);
    });
  }

  onForeground() {}
  onBackground() {}
}
