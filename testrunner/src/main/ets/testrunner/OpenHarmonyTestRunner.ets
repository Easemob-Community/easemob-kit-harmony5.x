import { abilityDelegatorRegistry } from '@kit.TestKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import TestRunner from '@ohos.application.testRunner';
import { Hypium } from '@ohos/hypium';
import testsuite from '../test/EmKitTest.test';
import realtestsuite from '../test/EmKitRealTest.test';

let abilityDelegator: abilityDelegatorRegistry.AbilityDelegator;
let abilityDelegatorArguments: abilityDelegatorRegistry.AbilityDelegatorArgs;

export default class OpenHarmonyTestRunner implements TestRunner {
  constructor() {}

  onPrepare() {
    abilityDelegator = abilityDelegatorRegistry.getAbilityDelegator();
    abilityDelegatorArguments = abilityDelegatorRegistry.getArguments();
    hilog.info(0x0000, 'emkitTest', 'OpenHarmonyTestRunner onPrepare');
  }

  async onRun() {
    hilog.info(0x0000, 'emkitTest', 'OpenHarmonyTestRunner onRun start');
    Hypium.hypiumTest(abilityDelegator, abilityDelegatorArguments, () => {
      testsuite();
      realtestsuite();
    });
    hilog.info(0x0000, 'emkitTest', 'OpenHarmonyTestRunner onRun end');
  }
}
