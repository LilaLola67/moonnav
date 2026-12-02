# MoonNav

**MoonBit 原生三维导航网格、运行时查询与动态维护工具库。**

MoonNav 面向游戏、三维编辑器和仿真程序，本次作品的目标是导航网格生成、运行时查询、分块动态维护与多角色运动工具库。当前 0.1.9 已提供静态烘焙、多边形路径查询、整场景存档和可视化基础；增强版承诺与当前实现状态分开记录。项目参考 [Recast Navigation / Detour](https://github.com/recastnavigation/recastnavigation) 的功能分层，采用 MoonBit 原生类型、包结构和测试工具组织实现。

[验收边界修订 2](docs/ACCEPTANCE.md) 保留原有 A01-A12，并将通用凸面、空间索引、运行时空间查询、分帧搜索/走廊维护、分块加载、三类动态阻挡体局部重建及多角色局部避让列为新增必交 A13-A19。**这七项尚未实现，增强版尚未完成。**上游 ABI/二进制兼容和完整物理控制器继续排除。0.1.9 原边界与基础证据见[修订 1 存档](docs/ACCEPTANCE_V1.md)和[基础验收报告](docs/ACCEPTANCE_REPORT.md)。

## 当前进度

当前版本为 **0.1.9**，版本编号按 `0.1.1 -> 0.1.2 -> ... -> 0.1.9 -> 0.2.0` 递增，记录见 [CHANGELOG](CHANGELOG.md)。

`bake_navmesh`、`bake_triangles` 和 `bake_obj` 已接通完整静态烘焙、源几何细节高度、多边形 A*、漏斗及三维路径恢复。完整入口和查询参数见[烘焙与查询指南](docs/BAKING_AND_QUERIES.md)，可运行 `moon run cmd/bake --target wasm-gc`。`mesh.encode()` 与 `decode_navmesh()` 保存/加载版本化数据，含跨三个后端互读验证，见[数据格式](docs/DATA_FORMAT.md)。三个最终场景与本地查看器已接入，见[查看器](docs/VIEWER.md)；固定上游对照已通过，见[上游验证](docs/REFERENCE_VALIDATION.md)；规模基准已完成，见[基准报告](docs/BENCHMARKS.md)。

静态场景体素化入口：

```text
原始三角几何 / OBJ（保留墙面与屋顶）
  -> 按朝向和坡度标记顶面、逐格裁剪、实体跨度合并
  -> 低障碍、悬崖和角色净空过滤
  -> 紧凑高度场与台阶约束连接
```

使用 `voxelize`、`VoxelHeightfield::from_triangles` 或 `voxelize_obj` 构建，再调用 `compact()` 检查开放跨度和邻接。`compact.build_regions(config, areas)` 执行半径侵蚀、距离场、分水岭与小区域合并；见[区域指南](docs/REGIONS.md)。`regions.build_mesh(config)` 继续生成带洞轮廓、凸多边形和门户；见[多边形指南](docs/POLYGONS.md)。完整烘焙入口进一步接入源几何细节与多边形查询。体素参数、预算和精度约定见[体素化指南](docs/VOXELIZATION.md)。

当前已经实现一条可运行的基础流程：

```text
索引三角网格 / 三角形集合
  -> 输入校验与顶点焊接
  -> 退化三角形、陡坡过滤
  -> 共享边邻接图
  -> 最近表面点投影
  -> A* 三角形走廊
  -> 经过共享边中点的连续表面路径
```

本库不声明 Recast/Detour 完整功能或二进制兼容。原有 `NavMesh` 表面入口使用三角形走廊和共享边中点，可按可见性简化；新的 `PolygonNavMesh` 烘焙入口使用多边形走廊、漏斗和细节高度恢复。两者均不承诺全局加权最短曲面路径。离网连接使用独立路段标记，不把跨平台间隙视为可行走表面。

| 能力 | 状态 |
| --- | --- |
| 索引网格及三角形集合导入、顶点焊接 | 已实现 |
| 坡度过滤、退化过滤、共享边连接与拓扑错误检查 | 已实现 |
| 三维最近点投影、A* 走廊和连续表面路径 | 已实现 |
| 查询封路与代价配置、优先队列和查询预算 | 已实现 |
| 三角化 OBJ 导入、网格诊断、连通性查询 | 已实现 |
| 表面直线检测、走廊内路径简化、单向和双向离网连接 | 已实现 |
| 体素化、实体跨度合并、低障碍/悬崖/净空过滤、紧凑连接与预算 | 0.1.1 已实现，固定上游场景已验证 |
| 角色半径侵蚀、距离场、分水岭区域与合并 | 0.1.2 已实现，固定上游场景已验证 |
| 轮廓、洞与共线简化、凸多边形与部分共享边门户 | 0.1.3 已实现，完整场景已验证 |
| 源几何细节网格、多边形 A*、漏斗与表面高度恢复 | 0.1.4 已实现，最终场景与固定上游对照已验证 |
| 自有版本化数据读写与三个后端互读 | 0.1.5 已实现，9 组互读通过 |
| 三个最终应用场景与本地可视化查看器 | 0.1.6 已接入，提供接口自动检查 |
| 固定上游对照与独立几何检查 | 0.1.7 已通过 20 组场景、27 个查询 |
| 固定规模构建、查询与峰值内存 | 0.1.8 已测量，见基准报告 |
| 本地包与独立消费 | 0.1.9 三个后端通过；注册表发布暂缓 |
| A13 通用轮廓三角化、凸合并与误差受限简化 | 新增必交，尚未实现 |
| A14 BVH 或等效空间索引及固定性能收益 | 新增必交，尚未实现 |
| A15 烘焙网格的射线、贴面移动、墙距、范围及随机点 | 新增必交，尚未实现 |
| A16 分帧搜索、取消/失效与走廊维护 | 新增必交，尚未实现 |
| A17 分块构建、跨块查询、加载/卸载与分块存档 | 新增必交，尚未实现 |
| A18 圆柱/盒状动态阻挡及局部重建 | 新增必交，尚未实现 |
| A19 多角色跟随、局部避让与有界重规划 | 新增必交，尚未实现 |

## 环境与运行

需要 **MoonBit 1.0.0-rc1 或更新版本**。当前开发基线为 `moonc v1.0.0-rc1+3c0520448`。库的算法不依赖 C/C++、JavaScript 库或系统导航服务。

```sh
git clone https://github.com/LilaLola67/moonnav.git
cd moonnav
moon check --target wasm-gc --deny-warn
moon test --target wasm-gc --deny-warn
moon run cmd/main --target wasm-gc
moon run cmd/scenarios --target wasm-gc
moon run cmd/voxel --target wasm-gc
moon run cmd/bake --target wasm-gc
```

示例在一个中心方块缺失的 3 x 3 地面上查找路径，输出可行走三角形数量、走廊长度及路径坐标。路径需要绕开中心缺口。

`cmd/scenarios` 演示游戏封路重规划、编辑器 OBJ 导入与诊断、仿真平台单向转移，包含可自动验证的结果断言。完整输入、处理过程和输出用途见[应用场景](docs/SCENARIOS.md)。

`cmd/voxel` 展示 1.4/2.4 高的房间对 1.8 高角色的净空过滤，以及改用 1.0 高角色后重新构建的结果。

当前通过源码或本地打包产物使用，模块名为 `LilaLola67/moonnav`。mooncakes.io 发布暂缓，从注册表安装尚未验收；固定环境、本地包消费和发布后的操作见[安装与交付](docs/DELIVERY.md)。查看器运行 `python3 scripts/build_viewer.py --serve`，再打开 `http://127.0.0.1:8765`。

## 库接口

```moonbit
let mesh = @nav.bake_navmesh(
  [
    @nav.vec3(0.0, 0.0, 0.0),
    @nav.vec3(0.0, 0.0, 8.0),
    @nav.vec3(8.0, 0.0, 8.0),
    @nav.vec3(8.0, 0.0, 0.0),
  ],
  [0, 1, 2, 0, 2, 3],
  @nav.default_bake_config(),
  [],
)
let path = mesh.find_path(
  @nav.vec3(2.0, 0.0, 2.0),
  @nav.vec3(6.0, 0.0, 6.0),
  0.1,
)
```

将根包导入为 `@nav`，在允许 `raise NavError` 的上下文中运行。原有已知表面导入仍可使用 `build_navmesh` 和 `NavMesh::from_triangles`。这些入口均通过 `NavError` 返回无效输入、错误拓扑、预算和不可达等情况。

原有 `NavMesh` 表面接口的扩展入口包括 `import_obj`、`diagnostics`、`find_path_with_options`、`find_path_limited`、`has_surface_line`、`simplify_path` 和 `with_connections`。完整签名见 [公开接口](pkg.generated.mbti)，组合调用见 [场景代码](cmd/scenarios/main.mbt)。查询预算耗尽返回 `BudgetExceeded`；带离网连接的路径不能直接传给表面路径简化器。

### 原有表面导入约定

以下约定描述 `build_navmesh`/`import_obj`；完整烘焙的角色尺寸、朝向及误差约定见[烘焙指南](docs/BAKING_AND_QUERIES.md)。

- 使用 Y 向上的三维坐标，所有距离沿用输入的世界单位。
- 输入代表已知表面；当前导入器不判断封闭几何体内外，也不从碰撞体生成可行走区域。
- 坡度判断忽略三角形绕序；顶点焊接使用可配置距离，默认 `0.000001`。
- 只有完整共享边能够连接两个三角形；接触一个顶点不会建立连接。非流形边和重复三角形会被拒绝。
- 此表面入口使用点代理；角色半径、净空和台阶处理由完整 `bake_*` / `PolygonNavMesh` 入口提供。
- 最近点投影具有显式距离上限；起终点分别投影到最近表面，不会自动寻找其他可达楼层。
- 坐标范围为 `[-1e9, 1e9]`，输入必须是有限数值。焊接和查询目前使用简单线性扫描，尚未针对大型场景优化。

## 开发与验证

```sh
moon fmt --check
moon check --target wasm-gc --deny-warn
moon build --target wasm-gc --deny-warn
moon test --target wasm-gc --deny-warn
moon info
```

当前三个后端均通过 122 项测试，另外有 20 组固定上游场景、9 组数据互读、四档 native 基准和独立包消费。逐项证据见[验收对照表](docs/ACCEPTANCE_REPORT.md)。

回归测试覆盖共享边连接、断开表面、叠层楼面、最近点投影、坡度过滤、顶点焊接、错误拓扑和绕洞路径；绕洞用例还对路径段采样，检查路径持续位于可行走表面。CI 配置包含 wasm-gc、JavaScript 和 native 后端的检查、构建、测试及示例运行。

新增测试覆盖连通分量、封路重规划、区域代价、优先队列、预算耗尽、OBJ 错误输入、诊断指标、表面直线检测、路径简化与离网连接方向性。

- [验收对照表](docs/ACCEPTANCE_REPORT.md)
- [安装与交付](docs/DELIVERY.md)
- [查看器](docs/VIEWER.md)
- [固定上游验证](docs/REFERENCE_VALIDATION.md)
- [规模基准](docs/BENCHMARKS.md)
- [开发路线](docs/ROADMAP.md)
- [最终验收边界](docs/ACCEPTANCE.md)
- [体素高度场与紧凑连接](docs/VOXELIZATION.md)
- [验证策略](docs/VALIDATION.md)
- [参考与许可说明](docs/REFERENCES.md)

## 许可证

MoonNav 使用 [Apache-2.0](LICENSE) 许可证。参考项目及其 zlib 许可原文保留在 [NOTICE](NOTICE) 和 [licenses/recastnavigation.txt](licenses/recastnavigation.txt)。
