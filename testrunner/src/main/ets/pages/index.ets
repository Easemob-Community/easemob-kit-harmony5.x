import { UserProfilePage, RequestComposePage } from '@emkit/harmony';
import { sharedNavStack } from '../NavStackHolder';

/**
 * pageBuilder — registers emkit's NavDestination pages so NavPathStack.pushPathByName
 * works from HarmonyNavAdapter in T2/T3 real-UI tests.
 */
@Builder
function pageBuilder(name: string, param: Object) {
  if (name === 'UserProfilePage') {
    UserProfilePage()
  } else if (name === 'RequestComposePage') {
    RequestComposePage()
  }
}

@Entry
@Component
struct Index {
  build() {
    Navigation(sharedNavStack) {
      Column() {
        Text('EmKit Test Runner')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
        Text('Running tests...')
          .fontSize(14)
          .margin({ top: 8 })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    }
    .navDestination(pageBuilder)
    .mode(NavigationMode.Stack)
  }
}
