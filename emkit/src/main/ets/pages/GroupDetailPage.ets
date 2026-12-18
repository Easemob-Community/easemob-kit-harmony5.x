import { EmKit } from '../core/EmKit';
import { groupMemberTap } from '../scenario/Intents';
import { UserProfilePageBuilder } from './UserProfilePage';
import { RequestComposePageBuilder } from './RequestComposePage';

/**
 * GroupDetailPage — the "launch page" of the spike demo.
 *
 * Shows a single member button that emits groupMember.tap.
 * The intent is wired by setupScenario() to run the contact.add flow.
 *
 * Navigation setup:
 *   This page hosts a Navigation component and owns the NavPathStack.
 *   Kit pages (UserProfilePage, RequestComposePage) are registered in
 *   the @Builder map below so Navigation can instantiate them by name.
 */
@Entry
@Component
export struct GroupDetailPage {
  private _pageStack: NavPathStack = new NavPathStack();
  private _kit: EmKit = new EmKit();

  aboutToAppear(): void {
    // The host would normally inject a pre-configured kit here.
    // For the demo, kit setup is omitted — only the page scaffolding is shown.
  }

  @Builder
  pageMap(name: string) {
    if (name === 'UserProfilePage') {
      UserProfilePageBuilder()
    } else if (name === 'RequestComposePage') {
      RequestComposePageBuilder()
    }
  }

  build() {
    Navigation(this._pageStack) {
      Column({ space: 32 }) {
        Text('群组详情')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)

        Text('成员列表')
          .fontSize(16)
          .fontColor('#888')

        Button('成员：user-42')
          .width('70%')
          .onClick(() => {
            this._kit.intents.emit(groupMemberTap, {
              groupId: 'group-1',
              userId: 'user-42'
            });
          })
      }
      .width('100%')
      .padding(24)
      .justifyContent(FlexAlign.Center)
    }
    .navDestination(this.pageMap)
    .title('群组')
  }
}
