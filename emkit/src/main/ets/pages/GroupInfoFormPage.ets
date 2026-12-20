// 发起群聊页（对齐设计稿翡翠绿主题）：
// - 群名称、群简介输入卡片
// - 勾选好友多选列表（支持按关键词搜索，实时同步到 GroupCreateFlowData）
// - 既支持作为 groupCreateFlow 流程步骤运行，也支持直接推入独立创建群聊

import { NavHandle, NavPageParam } from '../core/NavAdapter';
import { emKit } from '../core/EmKit';
import { emKitSdk } from '../core/EmKitSdk';
import {
  Ops,
  Intents,
  User,
  ConversationType,
  GroupCreateFlowData,
  GroupCreateInput,
  ConversationTapPayload,
} from '../catalog/Catalog';
import { EmColors, emAvatarColor, emAvatarInitial } from '../theme/EmTheme';

/**
 * GroupInfoFormPage — 发起群聊：填写群名称 + 多选勾选好友（NavDestination）
 */
@Component
export struct GroupInfoFormPage {
  private _handle: NavHandle | null = null;
  private _sessionId: string = '';
  private _navStack: NavPathStack | null = null;
  private _unsubContacts: (() => void) | null = null;

  @State private _name: string = '';
  @State private _description: string = '';
  @State private _searchKeyword: string = '';
  @State private _contacts: User[] = [];
  @State private _selectedIds: string[] = [];
  @State private _submitting: boolean = false;
  @State private _errorHint: string = '';

  aboutToAppear(): void {
    this._unsubContacts = emKitSdk.dataLayer.subscribeContacts((items: User[]): void => {
      this._contacts = items;
    });
    if (emKitSdk.dataLayer.getContacts().length === 0) {
      emKit.run(Ops.contactLoadList, undefined).catch((): void => {});
    }
  }

  aboutToDisappear(): void {
    if (this._unsubContacts !== null) {
      this._unsubContacts();
      this._unsubContacts = null;
    }
  }

  /** 将当前表单数据写回流程会话草稿 */
  private _syncDraft(): void {
    if (this._sessionId.length === 0) {
      return;
    }
    const session = emKit.sessions.get(this._sessionId);
    if (session !== null) {
      const d = session.data as GroupCreateFlowData;
      d.name = this._name;
      d.description = this._description;
      d.memberIds = this._selectedIds.slice();
    }
  }

  /** 判断好友是否被勾选 */
  private _isSelected(userId: string): boolean {
    return this._selectedIds.indexOf(userId) >= 0;
  }

  /** 切换单个好友勾选状态 */
  private _toggleMember(userId: string): void {
    const next = this._selectedIds.slice();
    const idx = next.indexOf(userId);
    if (idx >= 0) {
      next.splice(idx, 1);
    } else {
      next.push(userId);
    }
    this._selectedIds = next;
    this._syncDraft();
  }

  /** 获取联系人显示名称 */
  private _displayName(u: User): string {
    if (u.nickname !== undefined && u.nickname.length > 0) {
      return u.nickname;
    }
    return u.userId;
  }

  /** 过滤好友列表 */
  private _filteredContacts(): User[] {
    const kw = this._searchKeyword.trim().toLowerCase();
    if (kw.length === 0) {
      return this._contacts;
    }
    const result: User[] = [];
    for (let i = 0; i < this._contacts.length; i++) {
      const u = this._contacts[i];
      if (this._displayName(u).toLowerCase().indexOf(kw) >= 0 || u.userId.toLowerCase().indexOf(kw) >= 0) {
        result.push(u);
      }
    }
    return result;
  }

  /** 提交创建群聊 */
  private async _submitCreate(): Promise<void> {
    const groupName = this._name.trim();
    if (groupName.length === 0) {
      this._errorHint = '请输入群名称';
      return;
    }
    this._errorHint = '';
    this._syncDraft();

    // 流程模式：汇报 ok 给流程执行器
    if (this._handle !== null) {
      this._handle.report({ kind: 'ok', value: groupName });
      return;
    }

    // 独立直达模式：直接调用 Ops.groupCreate 并跳转到群聊页
    this._submitting = true;
    try {
      const createIn: GroupCreateInput = {
        name: groupName,
        description: this._description.trim().length > 0 ? this._description.trim() : undefined,
        memberIds: this._selectedIds.slice(),
        allowMemberInvite: true,
      };
      const out = await emKit.run(Ops.groupCreate, createIn);
      if (this._navStack !== null) {
        this._navStack.pop();
      }
      const payload: ConversationTapPayload = {
        conversationId: out.groupId,
        type: ConversationType.Group,
      };
      emKit.intents.emit(Intents.conversationTap, payload);
    } catch (e) {
      this._errorHint = (e instanceof Error) ? e.message : '创建群聊失败';
    } finally {
      this._submitting = false;
    }
  }

  build() {
    NavDestination() {
      Column({ space: 12 }) {
        // 群信息输入卡片
        Column({ space: 10 }) {
          Text('群名称')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(EmColors.muted)
            .alignSelf(ItemAlign.Start)

          TextInput({ placeholder: '请输入群名称（必填）', text: this._name })
            .width('100%')
            .height(42)
            .fontSize(15)
            .fontColor(EmColors.ink)
            .placeholderColor(EmColors.muted)
            .backgroundColor(EmColors.bg)
            .borderRadius(10)
            .onChange((v: string) => {
              this._name = v;
              this._syncDraft();
            })

          Text('群简介（选填）')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(EmColors.muted)
            .alignSelf(ItemAlign.Start)

          TextInput({ placeholder: '介绍一下这个群聊…', text: this._description })
            .width('100%')
            .height(42)
            .fontSize(14)
            .fontColor(EmColors.ink)
            .placeholderColor(EmColors.muted)
            .backgroundColor(EmColors.bg)
            .borderRadius(10)
            .onChange((v: string) => {
              this._description = v;
              this._syncDraft();
            })
        }
        .width('100%')
        .padding(14)
        .backgroundColor(EmColors.surface)
        .borderRadius(12)

        if (this._errorHint.length > 0) {
          Text(this._errorHint)
            .fontSize(13)
            .fontColor(EmColors.danger)
            .alignSelf(ItemAlign.Start)
        }

        // 选择群成员标题与搜索框
        Column({ space: 8 }) {
          Row() {
            Text('选择群成员')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.ink)
            Blank()
            Text('已选 ' + String(this._selectedIds.length) + ' 人')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(EmColors.brand)
          }
          .width('100%')

          TextInput({ placeholder: '搜索好友', text: this._searchKeyword })
            .width('100%')
            .height(36)
            .fontSize(14)
            .fontColor(EmColors.ink)
            .placeholderColor(EmColors.muted)
            .backgroundColor(EmColors.surface)
            .borderRadius(10)
            .onChange((v: string) => {
              this._searchKeyword = v;
            })
        }
        .width('100%')

        // 勾选好友多选列表
        if (this._filteredContacts().length === 0) {
          Column() {
            Text('暂无可勾选的好友')
              .fontSize(14)
              .fontColor(EmColors.muted)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(EmColors.surface)
          .borderRadius(12)
        } else {
          List() {
            ForEach(this._filteredContacts(), (user: User) => {
              ListItem() {
                Row({ space: 12 }) {
                  // 圆形勾选指示器
                  Stack() {
                    if (this._isSelected(user.userId)) {
                      Text('✓')
                        .fontSize(13)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(EmColors.surface)
                    }
                  }
                  .width(22)
                  .height(22)
                  .borderRadius(11)
                  .backgroundColor(this._isSelected(user.userId) ? EmColors.brand : EmColors.surface)
                  .border({
                    width: 1.5,
                    color: this._isSelected(user.userId) ? EmColors.brand : EmColors.line,
                  })

                  Stack() {
                    Text(emAvatarInitial(this._displayName(user)))
                      .fontSize(15)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(EmColors.surface)
                  }
                  .width(38)
                  .height(38)
                  .borderRadius(10)
                  .backgroundColor(emAvatarColor(user.userId))

                  Column({ space: 2 }) {
                    Text(this._displayName(user))
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(EmColors.ink)
                    Text('@' + user.userId)
                      .fontSize(12)
                      .fontColor(EmColors.muted)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 10, bottom: 10 })
                .backgroundColor(this._isSelected(user.userId) ? EmColors.brandSoft : EmColors.surface)
                .onClick(() => {
                  this._toggleMember(user.userId);
                })
              }
            }, (u: User): string => u.userId)
          }
          .divider({ strokeWidth: 0.5, color: EmColors.line, startMargin: 50, endMargin: 14 })
          .width('100%')
          .layoutWeight(1)
          .backgroundColor(EmColors.surface)
          .borderRadius(12)
          .clip(true)
        }

        // 底部创建按钮
        Button(this._submitting ? '创建中…' : ('创建群聊' + (this._selectedIds.length > 0 ? ' (' + String(this._selectedIds.length) + ')' : '')))
          .width('100%')
          .height(46)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(EmColors.surface)
          .backgroundColor(EmColors.brand)
          .borderRadius(12)
          .enabled(!this._submitting)
          .onClick(() => {
            this._submitCreate();
          })
      }
      .width('100%')
      .height('100%')
      .padding(16)
      .backgroundColor(EmColors.bg)
    }
    .title('发起群聊')
    .backgroundColor(EmColors.bg)
    .onReady((ctx: NavDestinationContext) => {
      this._navStack = ctx.pathStack;
      const p = ctx.pathInfo.param as NavPageParam;
      if (p !== undefined && p !== null && p.handle !== undefined && p.sessionId !== undefined) {
        this._handle = p.handle;
        this._sessionId = p.sessionId;
        const session = emKit.sessions.get(p.sessionId);
        if (session !== null) {
          const d = session.data as GroupCreateFlowData;
          this._name = d.name ?? '';
          this._description = d.description ?? '';
          this._selectedIds = d.memberIds !== undefined ? d.memberIds.slice() : [];
        }
      }
    })
    .onBackPressed(() => {
      if (this._handle !== null) {
        this._handle.report({ kind: 'back', value: '' });
      }
      return false;
    })
  }
}

@Builder
export function GroupInfoFormPageBuilder() {
  GroupInfoFormPage()
}
