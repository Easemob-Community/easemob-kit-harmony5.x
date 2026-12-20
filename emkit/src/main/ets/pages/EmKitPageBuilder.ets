// 统一 NavDestination 页面构建器：宿主在 Navigation(navStack).navDestination(EmKitPageBuilder) 中一行注册全部页面
// 优先支持外部插件通过 emKit.registerPageBuilder 动态注册的页面（如 ThreadListPage / ThreadChatPage）

import { emKit } from '../core/EmKit';
import { PageIds } from '../catalog/Catalog';
import { ChatPage } from './ChatPage';
import { ContactRequestListPage } from './ContactRequestListPage';
import { AddContactPage } from './AddContactPage';
import { UserProfilePage } from './UserProfilePage';
import { RequestComposePage } from './RequestComposePage';
import { GroupListPage } from './GroupListPage';
import { GroupDetailPage } from './GroupDetailPage';
import { GroupMemberListPage } from './GroupMemberListPage';
import { GroupInfoFormPage } from './GroupInfoFormPage';
import { NewChatPage } from './NewChatPage';
import { PinnedMessagesPage } from './PinnedMessagesPage';
import { CombineDetailPage } from './CombineDetailPage';
import { ForwardTargetPage } from './ForwardTargetPage';
import { ReportMessagePage } from './ReportMessagePage';

/** 添加好友页面路由名常量 */
export const ADD_CONTACT_PAGE_NAME: string = 'addContact';

/**
 * EmKitPageBuilder — 根据 PageIds（及外部插件动态注册页面名）分发 NavDestination 页面
 */
@Builder
export function EmKitPageBuilder(name: string, param: Object) {
  if (emKit.getPageBuilder(name) !== undefined) {
    emKit.getPageBuilder(name)!.builder(param)
  } else if (name === PageIds.chat) {
    ChatPage()
  } else if (name === PageIds.contactRequestList) {
    ContactRequestListPage()
  } else if (name === ADD_CONTACT_PAGE_NAME) {
    AddContactPage()
  } else if (name === PageIds.userProfile || name === 'UserProfilePage') {
    UserProfilePage()
  } else if (name === PageIds.requestCompose || name === 'RequestComposePage') {
    RequestComposePage()
  } else if (name === PageIds.groupList) {
    GroupListPage()
  } else if (name === PageIds.groupDetail) {
    GroupDetailPage()
  } else if (name === PageIds.groupMemberList) {
    GroupMemberListPage()
  } else if (name === PageIds.groupInfoForm) {
    GroupInfoFormPage()
  } else if (name === PageIds.newChat) {
    NewChatPage()
  } else if (name === PageIds.pinnedMessages) {
    PinnedMessagesPage()
  } else if (name === PageIds.combineDetail) {
    CombineDetailPage()
  } else if (name === PageIds.forwardTarget) {
    ForwardTargetPage()
  } else if (name === PageIds.reportMessage) {
    ReportMessagePage()
  }
}
