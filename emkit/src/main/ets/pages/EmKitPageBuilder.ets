// 统一 NavDestination 页面构建器：宿主在 Navigation(navStack).navDestination(EmKitPageBuilder) 中一行注册全部页面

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

/** 添加好友页面路由名常量 */
export const ADD_CONTACT_PAGE_NAME: string = 'addContact';

/**
 * EmKitPageBuilder — 根据 PageIds（及扩展页面名）分发内置 NavDestination 页面
 */
@Builder
export function EmKitPageBuilder(name: string, _param: Object) {
  if (name === PageIds.chat) {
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
  }
}
