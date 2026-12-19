// Kit 配置接口

/** kit.setup 的配置参数 */
export interface KitConfig {
  /** 根据 userId 获取 token 的函数（由宿主/测试代码实现，调用 server-demo /api/login） */
  tokenProvider: (userId: string) => Promise<string>;
}
