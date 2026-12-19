import { EmKitPageBuilder } from '@emkit/harmony';
import { sharedNavStack } from '../NavStackHolder';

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
    .navDestination(EmKitPageBuilder)
    .mode(NavigationMode.Stack)
  }
}
