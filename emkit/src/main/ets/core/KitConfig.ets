// Kit 集中配置接口（在 setup 时一次性注入，不散落静态全局变量）

import { User } from '../catalog/Catalog';
import { NavAdapter } from './NavAdapter';
import { EmKitPlugin } from './Plugin';
import { EmKit } from './EmKit';

/** kit.setup 的配置参数 */
export interface KitConfig {
  /** 根据 userId 获取环信登录 token 的回调（由宿主实现，如调用 server-demo） */
  tokenProvider: (userId: string) => Promise<string>;
  /** 宿主异步提供用户昵称与头像资料的回调（按需批量请求） */
  userInfoProvider?: (userIds: string[]) => Promise<User[]>;
  /** 显式注入的宿主插件列表（在内置插件之后、宿主配置之前加载） */
  plugins?: EmKitPlugin[];
  /** 平台导航适配层（HarmonyNavAdapter） */
  navAdapter?: NavAdapter;
  /** 宿主最终配置回调（在所有插件安装完毕后执行，优先级最高） */
  onSetup?: (kit: EmKit) => void;
  /** 是否加载一期内置插件（默认 true） */
  enableBuiltinPlugins?: boolean;
}
