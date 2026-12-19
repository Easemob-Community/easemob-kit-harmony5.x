// 目录基础类型桥梁：供生成的 Catalog.ets 引用 Op 与 Intent
// 实体类型已统一由 Catalog.ets 定义并导出，避免跨端字段漂移。

export { Op } from '../core/Op';
export { Intent } from '../core/Intent';
