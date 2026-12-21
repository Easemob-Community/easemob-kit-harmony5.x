// 通讯录页（对齐设计稿翡翠绿主题，支持中文 A–Z 字母分组与右侧侧滑索引）：
// - 顶部标题栏与搜索框（实时按昵称/ID 过滤好友列表并重建分组）
// - 「新的朋友」（琥珀橙圆角图标 + 未读红点）与「我的群聊」（翡翠绿圆角图标）入口
// - 下方好友列表：List + ListItemGroup 浅灰底色字母分组头（支持吸顶），长按弹出删除好友二次确认弹窗
// - 右侧叠加原生 AlphabetIndexer（A–Z #），支持悬浮字母气泡与滑动/点击平滑跳转

import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import {
  Ops,
  Intents,
  User,
  ContactRequest,
  ContactRequestStatus,
  ContactTapPayload,
  ContactRemoveInput,
} from '../catalog/Catalog';
import { EmAvatar } from '../components/EmAvatar';
import { EmColors } from '../theme/EmTheme';
import {
  CONTACT_INDEX_LETTERS,
  ContactLetterGroup,
  contactDisplayName,
  groupContactsByLetter,
} from './ContactIndex';

/**
 * ContactListPage — 通讯录组件（可嵌入宿主 Tab，也可独立推入）
 */
@Component
export struct ContactListPage {
  /** 点击好友申请入口回调 */
  onOpenRequests?: () => void = undefined;
  /** 点击群聊列表入口回调 */
  onOpenGroups?: () => void = undefined;
  /** 点击添加好友入口回调 */
  onAddContactTap?: () => void = undefined;
  /** 点击联系人回调 */
  onSelectContact?: (user: User) => void = undefined;

  /** 原始好友列表 */
  @State private _contacts: User[] = [];
  /** 过滤并按 A–Z 分组后的好友分组列表 */
  @State private _groups: ContactLetterGroup[] = [];
  /** 当前过滤后的好友总数 */
  @State private _filteredCount: number = 0;
  /** 待处理的好友申请红点数量 */
  @State private _pendingCount: number = 0;
  /** 顶部搜索关键字 */
  @State private _searchKeyword: string = '';
  /** 右侧 AlphabetIndexer 当前高亮下标 */
  @State private _selectedIndexerIndex: number = 0;
  /** 用户资料缓存版本号（驱动通讯录头像与昵称即时刷新） */
  @State private _profileVersion: number = 0;

  /** 好友列表滚动控制器（用于右侧索引平滑跳转） */
  private _listScroller: ListScroller = new ListScroller();
  /** 好友列表数据层取消订阅句柄 */
  private _unsubContacts: (() => void) | null = null;
  /** 好友申请数据层取消订阅句柄 */
  private _unsubRequests: (() => void) | null = null;
  /** 用户资料缓存变更取消订阅句柄 */
  private _unsubUsers: (() => void) | null = null;

  aboutToAppear(): void {
    // 订阅用户资料缓存版本号变更
    this._unsubUsers = emKitSdk.dataLayer.subscribeUsers((ver: number): void => {
      this._profileVersion = ver;
    });
    // 订阅好友列表变更并重建字母分组
    this._unsubContacts = emKitSdk.dataLayer.subscribeContacts((items: User[]): void => {
      this._contacts = items;
      this._rebuildGroups();
    });
    // 订阅好友申请列表变更并统计待处理数量
    this._unsubRequests = emKitSdk.dataLayer.subscribeContactRequests((reqs: ContactRequest[]): void => {
      let cnt = 0;
      for (let i = 0; i < reqs.length; i++) {
        if (reqs[i].status === ContactRequestStatus.Pending) {
          cnt++;
        }
      }
      this._pendingCount = cnt;
    });
    // 触发一次好友列表加载
    emKit.run(Ops.contactLoadList, undefined).catch((): void => {});
  }

  aboutToDisappear(): void {
    // 清理好友列表订阅，避免页面销毁后泄漏
    if (this._unsubContacts !== null) {
      this._unsubContacts();
      this._unsubContacts = null;
    }
    // 清理好友申请订阅
    if (this._unsubRequests !== null) {
      this._unsubRequests();
      this._unsubRequests = null;
    }
    // 清理用户资料变更订阅
    if (this._unsubUsers !== null) {
      this._unsubUsers();
      this._unsubUsers = null;
    }
  }

  /** 获取联系人最新头像 URL（优先取 DataLayer 用户缓存） */
  private _contactAvatarUrl(user: User): string {
    const cached = emKitSdk.dataLayer.getUser(user.userId);
    if (cached !== undefined && cached.avatarUrl !== undefined && cached.avatarUrl.length > 0) {
      return cached.avatarUrl;
    }
    return user.avatarUrl !== undefined ? user.avatarUrl : '';
  }

  /** 获取联系人显示名称（优先 nickname，无昵称回退 userId） */
  private _displayName(user: User): string {
    return contactDisplayName(user);
  }

  /** 按当前搜索关键字过滤好友并重新生成 A–Z 分组 */
  private _rebuildGroups(): void {
    const kw = this._searchKeyword.trim().toLowerCase();
    let filtered: User[] = this._contacts;
    if (kw.length > 0) {
      const matched: User[] = [];
      for (let i = 0; i < this._contacts.length; i++) {
        const u = this._contacts[i];
        const nick = this._displayName(u).toLowerCase();
        const id = u.userId.toLowerCase();
        if (nick.indexOf(kw) >= 0 || id.indexOf(kw) >= 0) {
          matched.push(u);
        }
      }
      filtered = matched;
    }
    const groups = groupContactsByLetter(filtered);
    this._groups = groups;
    this._filteredCount = filtered.length;
    // 若存在有效分组，将右侧索引初始定位到首个分组字母
    if (groups.length > 0) {
      const firstIdx = CONTACT_INDEX_LETTERS.indexOf(groups[0].letter);
      if (firstIdx >= 0) {
        this._selectedIndexerIndex = firstIdx;
      }
    } else {
      this._selectedIndexerIndex = 0;
    }
  }

  /** 根据字母查找在当前分组数组中的下标（未命中返回 -1） */
  private _findGroupIndexByLetter(letter: string): number {
    for (let i = 0; i < this._groups.length; i++) {
      if (this._groups[i].letter === letter) {
        return i;
      }
    }
    return -1;
  }

  /** 删除好友二次确认弹窗 */
  private _confirmRemoveContact(user: User): void {
    const name = this._displayName(user);
    AlertDialog.show({
      title: '删除好友',
      message: '确认将「' + name + '」从好友列表中移除？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        fontColor: EmColors.muted,
        action: (): void => {},
      },
      secondaryButton: {
        value: '确认删除',
        fontColor: EmColors.danger,
        action: (): void => {
          const remIn: ContactRemoveInput = { userId: user.userId };
          emKit.run(Ops.contactRemove, remIn).catch((): void => {});
        },
      },
    });
  }

  /** 字母分组吸顶头部视图（浅灰底色 + 字母标题） */
  @Builder
  private _letterGroupHeader(letter: string) {
    Row() {
      Text(letter)
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor(EmColors.muted)
    }
    .width('100%')
    .height(26)
    .padding({ left: 16, right: 28 })
    .backgroundColor(EmColors.bg)
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Column() {
      // 顶部标题栏
      Row() {
        Text('通讯录')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(EmColors.ink)
        Blank()
        Button('添加好友')
          .fontSize(12)
          .fontColor(EmColors.surface)
          .backgroundColor(EmColors.brand)
          .height(32)
          .borderRadius(16)
          .padding({ left: 12, right: 12 })
          .onClick(() => {
            emKit.intents.emit(Intents.contactsAddTap, undefined);
            if (this.onAddContactTap !== undefined) {
              this.onAddContactTap();
            }
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })
      .backgroundColor(EmColors.surface)

      // 顶部搜索框
      Row({ space: 8 }) {
        Text('🔍')
          .fontSize(13)
          .fontColor(EmColors.muted)
        TextInput({ placeholder: '搜索联系人', text: this._searchKeyword })
          .layoutWeight(1)
          .height(36)
          .fontSize(14)
          .fontColor(EmColors.ink)
          .placeholderColor(EmColors.muted)
          .backgroundColor(Color.Transparent)
          .padding({ left: 0, right: 0 })
          .onChange((v: string) => {
            this._searchKeyword = v;
            this._rebuildGroups();
          })
        if (this._searchKeyword.length > 0) {
          Text('✕')
            .fontSize(13)
            .fontColor(EmColors.muted)
            .padding({ left: 6, right: 4 })
            .onClick(() => {
              this._searchKeyword = '';
              this._rebuildGroups();
            })
        }
      }
      .width('100%')
      .padding({ left: 12, right: 12 })
      .height(38)
      .backgroundColor(EmColors.bg)
      .borderRadius(10)
      .margin({ left: 16, right: 16, bottom: 10 })

      Divider().color(EmColors.line)

      // 固定彩色图标入口：新的朋友 & 我的群聊
      Column() {
        Row({ space: 12 }) {
          Stack() {
            Text('友')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(EmColors.surface)
          }
          .width(40)
          .height(40)
          .borderRadius(10)
          .backgroundColor(EmColors.amber)

          Column({ space: 2 }) {
            Text('新的朋友')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.ink)
            Text('查看并处理好友验证申请')
              .fontSize(12)
              .fontColor(EmColors.muted)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          if (this._pendingCount > 0) {
            Text(this._pendingCount > 99 ? '99+' : String(this._pendingCount))
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(EmColors.surface)
              .backgroundColor(EmColors.danger)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(10)
              .margin({ right: 4 })
          }
          Text('›')
            .fontSize(20)
            .fontColor(EmColors.muted)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .backgroundColor(EmColors.surface)
        .onClick(() => {
          emKit.intents.emit(Intents.contactListRequestsTap, undefined);
          if (this.onOpenRequests !== undefined) {
            this.onOpenRequests();
          }
        })

        Divider().color(EmColors.line).margin({ left: 68 })

        Row({ space: 12 }) {
          Stack() {
            Text('群')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(EmColors.surface)
          }
          .width(40)
          .height(40)
          .borderRadius(10)
          .backgroundColor(EmColors.brand)

          Column({ space: 2 }) {
            Text('我的群聊')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.ink)
            Text('已加入的全部群组')
              .fontSize(12)
              .fontColor(EmColors.muted)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Text('›')
            .fontSize(20)
            .fontColor(EmColors.muted)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .backgroundColor(EmColors.surface)
        .onClick(() => {
          emKit.intents.emit(Intents.contactListGroupsTap, undefined);
          if (this.onOpenGroups !== undefined) {
            this.onOpenGroups();
          }
        })
      }
      .width('100%')
      .backgroundColor(EmColors.surface)

      // 好友总数与操作提示条
      Row() {
        Text('好友列表 (' + String(this._filteredCount) + ')')
          .fontSize(12)
          .fontColor(EmColors.muted)
        Blank()
        Text('长按可删除')
          .fontSize(11)
          .fontColor(EmColors.muted)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 4 })
      .backgroundColor(EmColors.bg)

      // 好友分组列表 + 右侧 A–Z 侧滑索引叠加区
      if (this._groups.length === 0) {
        Column({ space: 6 }) {
          Text(this._searchKeyword.trim().length > 0 ? '未找到匹配联系人' : '暂无好友')
            .fontSize(15)
            .fontColor(EmColors.muted)
          if (this._searchKeyword.trim().length === 0) {
            Text('点击右上角「添加好友」搜索并添加联系人')
              .fontSize(12)
              .fontColor(EmColors.muted)
          }
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(EmColors.bg)
      } else {
        Stack({ alignContent: Alignment.End }) {
          // 字母分组好友列表（支持吸顶分组头与滚动双向联动）
          List({ scroller: this._listScroller }) {
            ForEach(this._groups, (group: ContactLetterGroup) => {
              ListItemGroup({ header: this._letterGroupHeader(group.letter) }) {
                ForEach(group.contacts, (user: User) => {
                  ListItem() {
                    Row({ space: 12 }) {
                      // 圆角头像（优先展示真实 avatarUrl，失败回退彩色首字占位）
                      EmAvatar({
                        userId: user.userId,
                        displayName: this._displayName(user),
                        avatarUrl: this._contactAvatarUrl(user),
                        avatarSize: 42,
                        radius: 11,
                        initialFontSize: 16,
                      })

                      // 联系人昵称与账号 ID
                      Column({ space: 3 }) {
                        Text(this._displayName(user))
                          .fontSize(16)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(EmColors.ink)
                          .maxLines(1)
                        Text('@' + user.userId)
                          .fontSize(12)
                          .fontColor(EmColors.muted)
                          .maxLines(1)
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)
                    }
                    .width('100%')
                    // 右侧留出 28vp 给 AlphabetIndexer，防止长文案遮挡
                    .padding({ left: 16, right: 28, top: 11, bottom: 11 })
                    .backgroundColor(EmColors.surface)
                    .onClick(() => {
                      const payload: ContactTapPayload = { userId: user.userId };
                      emKit.intents.emit(Intents.contactTap, payload);
                      if (this.onSelectContact !== undefined) {
                        this.onSelectContact(user);
                      }
                    })
                    .gesture(
                      LongPressGesture({ repeat: false })
                        .onAction(() => {
                          this._confirmRemoveContact(user);
                        })
                    )
                  }
                }, (u: User): string => u.userId + '_' + (u.nickname ?? '') + '_' + (u.avatarUrl ?? '') + '_p' + String(this._profileVersion))
              }
              .divider({ strokeWidth: 0.5, color: EmColors.line, startMargin: 70, endMargin: 28 })
            }, (g: ContactLetterGroup): string => g.letter + '_' + String(g.contacts.length))
          }
          .sticky(StickyStyle.Header)
          .width('100%')
          .height('100%')
          .backgroundColor(EmColors.bg)
          .onScrollIndex((start: number) => {
            // 列表滚动时同步更新右侧索引高亮字母
            if (start >= 0 && start < this._groups.length) {
              const currentLetter = this._groups[start].letter;
              const letterIdx = CONTACT_INDEX_LETTERS.indexOf(currentLetter);
              if (letterIdx >= 0 && letterIdx !== this._selectedIndexerIndex) {
                this._selectedIndexerIndex = letterIdx;
              }
            }
          })

          // 右侧原生 A–Z # 侧滑字母索引条（带悬浮气泡提示与平滑滚动）
          AlphabetIndexer({
            arrayValue: CONTACT_INDEX_LETTERS,
            selected: this._selectedIndexerIndex,
          })
            .usingPopup(true)
            .selectedColor(Color.White)
            .selectedBackgroundColor(EmColors.brand)
            .color(EmColors.muted)
            .font({ size: 11, weight: FontWeight.Medium })
            .selectedFont({ size: 11, weight: FontWeight.Bold })
            .popupColor(EmColors.brand)
            .popupBackground(EmColors.surface)
            .popupFont({ size: 22, weight: FontWeight.Bold })
            .itemSize(16)
            .alignStyle(IndexerAlign.Right)
            .margin({ right: 2 })
            .onSelect((index: number) => {
              // 同步选中状态并平滑滚动到目标字母分组
              this._selectedIndexerIndex = index;
              if (index >= 0 && index < CONTACT_INDEX_LETTERS.length) {
                const targetLetter = CONTACT_INDEX_LETTERS[index];
                const groupIndex = this._findGroupIndexByLetter(targetLetter);
                if (groupIndex >= 0) {
                  this._listScroller.scrollToIndex(groupIndex, true);
                }
              }
            })
        }
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(EmColors.surface)
  }
}
