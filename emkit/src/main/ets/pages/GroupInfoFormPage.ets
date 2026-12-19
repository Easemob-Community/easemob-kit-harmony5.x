// 建群信息填写页：步骤页面，草稿实时写回 session.data（支持返回后保留输入）

import { NavHandle, NavPageParam } from '../core/NavAdapter';
import { emKit } from '../core/EmKit';
import { GroupCreateFlowData } from '../catalog/Catalog';

/**
 * GroupInfoFormPage — 填写群名称与群简介（NavDestination）
 */
@Component
export struct GroupInfoFormPage {
  private _handle: NavHandle = new NavHandle();
  private _sessionId: string = '';
  @State private _name: string = '';
  @State private _description: string = '';

  build() {
    NavDestination() {
      Column({ space: 16 }) {
        Text('群名称')
          .fontSize(15)
          .fontColor('#374151')
          .alignSelf(ItemAlign.Start)
        TextInput({ placeholder: '请输入群名称', text: this._name })
          .width('100%')
          .onChange((v: string) => {
            this._name = v;
            const session = emKit.sessions.get(this._sessionId);
            if (session !== null) {
              (session.data as GroupCreateFlowData).name = v;
            }
          })

        Text('群简介（可选）')
          .fontSize(15)
          .fontColor('#374151')
          .alignSelf(ItemAlign.Start)
        TextInput({ placeholder: '请输入群简介', text: this._description })
          .width('100%')
          .onChange((v: string) => {
            this._description = v;
            const session = emKit.sessions.get(this._sessionId);
            if (session !== null) {
              (session.data as GroupCreateFlowData).description = v;
            }
          })

        Button('创建群聊')
          .width('100%')
          .margin({ top: 12 })
          .onClick(() => {
            this._handle.report({ kind: 'ok', value: this._name });
          })
      }
      .width('100%')
      .padding(20)
    }
    .title('新建群聊')
    .onReady((ctx: NavDestinationContext) => {
      const p = ctx.pathInfo.param as NavPageParam;
      if (p !== undefined && p !== null) {
        this._handle = p.handle;
        this._sessionId = p.sessionId;
        const session = emKit.sessions.get(p.sessionId);
        if (session !== null) {
          const d = session.data as GroupCreateFlowData;
          this._name = d.name ?? '';
          this._description = d.description ?? '';
        }
      }
    })
    .onBackPressed(() => {
      this._handle.report({ kind: 'back', value: '' });
      return false;
    })
  }
}

@Builder
export function GroupInfoFormPageBuilder() {
  GroupInfoFormPage()
}
