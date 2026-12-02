# 0.1.9 基础版本实现与验证对照表

本表对应 [验收边界修订 1](ACCEPTANCE_V1.md)，仅记录 0.1.9 已有基础。当前正式范围已扩展为[修订 2](ACCEPTANCE.md)；A13-A19 均尚未实现，不能由本表判为完成。A01-A11 的实现与验证已完成；A12 的源码、CI、许可证、本地包和三后端消费已准备，**mooncakes.io 发布及注册表安装仍待执行**。因此不将赛事要求的注册表端到端交付记为通过。

## 功能项

| 项目 | 实现入口与证据 | 结果 |
| --- | --- | --- |
| A01 输入与参数 | `bake.mbt`、`obj_scene.mbt`、`voxel_raster.mbt`；`voxel_test.mbt`、`numerics_test.mbt`、`obj_test.mbt` | 索引/三角形/OBJ 烘焙及非法输入、预算测试通过 |
| A02 高度场 | `voxel_raster.mbt`、`voxel_compact.mbt`；`cmd/verify` 导出实体与紧凑跨度，固定上游报告 | 多层跨度、过滤、净空和连接通过；float 量化差异已记录 |
| A03 角色与区域 | `region_distance.mbt`、`region_build.mbt`；`region_test.mbt` 与 G03-G05 | 半径侵蚀、距离、分水岭、小区域合并及尺寸变化通过 |
| A04 轮廓与凸面 | `poly_contour.mbt`、`poly_build.mbt`；`poly_test.mbt`、`poly_wbtest.mbt` | 洞、区域所有权、面积、凸性、T 形门户及楼层隔离通过 |
| A05 细节高度 | `bake_detail.mbt`、`poly_surface.mbt`；`bake_test.mbt` 与独立源面采样 | 坡面、台阶、格内折面及低障碍顶面通过 |
| A06 多边形查询 | `poly_query.mbt`、`poly_funnel.mbt`；`poly_query_test.mbt`、`scripts/check_reference.py` | 投影、A*、漏斗、过滤、预算、走廊几何及独立 Dijkstra 通过 |
| A07 离网连接 | `with_connections`、`NavPath.off_mesh_segments`；G07、`cmd/scenarios` | 单向/双向、反向拒绝、吸附失败及转移标记通过 |
| A08 保存与加载 | `mesh_format.mbt`、`mesh_validate.mbt`、`mesh_detail_validate.mbt`；格式测试和互读报告 | schema v1、损坏拒绝、9 组后端互读及方向/过滤语义通过 |
| A09 应用与查看器 | `examples/scenes`、`cmd/scenarios`、`web/api`、`viewer`；[查看器记录](VIEWER.md) | 三个完整场景、自动接口/HTTP 检查和实际浏览器交互通过 |
| A10 对照 | `validation/fixtures`、`validation/reference`、`scripts/check_reference.py` | 固定 v1.6.0；20 场景、27 查询、2,936 个独立路径样本通过；未解释可达性差异 0 |
| A11 规模与资源 | `cmd/benchmark`、`scripts/run_benchmarks.py`、`budget_boundary_test.mbt` | 10k/100k 三角形 ×5 构建，1,024/10,404 多边形各 1,000 查询通过；时间/峰值与预算边界已有报告 |
| A12 工程交付 | 固定工具链、README、Apache-2.0/zlib、Actions、本地包、`integration/consumer` | 本地包三后端消费通过；注册表发布/安装暂缓 |

## 固定场景

| 场景 | 生成器、测试或报告 | 通过条件与实际结果 |
| --- | --- | --- |
| G01 平地/洞 | `G01-flat`、`G01-hole`，多边形几何测试 | 平地可达，绕洞存在，普通路径在走廊和源面上，投影有界 |
| G02 坡度 | `G02-slope-30/60`、`bake_test.mbt` | 30° 通行，60° 阻断；坡面高度恢复通过 |
| G03 台阶 | `G03-stairs/high-step`、三维路段测试 | 0.20 米阶梯通过，0.60 米断阶阻断；台阶单独标记 |
| G04 净空 | `G04-low/short/high` | 1.40 米低顶阻断、2.40 米高顶通行；降低身高并重新烘焙后通过 |
| G05 门洞 | `G05-narrow/wide/subcell/fine-large/small` | 标准角色窄门阻断、宽门通行；同一细网格下大小角色结果不同，粗网格量化也单独验证 |
| G06 双层 | `G06-two-floors`、投影/叠层测试 | 两层各自可达、跨层不可达，不错误投影到另一楼层 |
| G07 岛与连接 | `G07-islands/one-way/two-way` | 无连接阻断、单向正向通过反向拒绝、双向允许往返 |
| G08 过滤/代价 | `G08-costs`、独立 Dijkstra | 禁行不入走廊、代价匹配图目标、共享网格保持不变 |
| G09 墙/悬崖 | `G09-wall-cliff`、洞边采样及垂直墙回归 | 路线绕墙且不离开侵蚀后表面；上游局部边界差不超过一格 |
| G10 数值/非法输入 | `numerics_test.mbt`、`voxel_test.mbt`、`obj_test.mbt`、空场回归 | 退化/窄长/错误索引/非法参数有有限结果或明确错误，无 NaN 路点 |
| G11 数据/损坏 | `mesh_format_test.mbt`、`cmd/codec`、`scripts/check_codec_backends.py` | 3×3 互读，完整数据、方向及过滤不变；损坏拒绝，原对象保持有效 |
| G12 精确预算 | `budget_boundary_test.mbt` 及各阶段资源测试 | 最小成功预算完成，少一个单位返回 `BudgetExceeded`，与 `NoPath` 区分 |
| G13 稳定性/后端 | 区域/网格重复测试、20 场景三后端数据比较、互读报告 | 离散结构和状态一致，浮点遵守既定容差 |

G01-G09 的具体变体名称以生成器为准，全部输入、构建参数、查询点和预期状态由生成器声明；不会把脚本运行时的上游输出当作唯一预期。

## 复核命令和产物

```sh
moon fmt --check
moon check --target wasm-gc --deny-warn
moon build --target wasm-gc --deny-warn
moon test --target wasm-gc --deny-warn
moon run cmd/scenarios --target wasm-gc
python3 scripts/check_codec_backends.py
python3 scripts/build_viewer.py
node scripts/check_viewer.mjs
python3 scripts/check_viewer_server.py
python3 scripts/check_package.py
```

常规命令将目标依次替换为 js/native。当前核心测试在三个后端均为 **122/122**。上游完整构建/运行命令见 [REFERENCE_VALIDATION.md](REFERENCE_VALIDATION.md)，完整规模测量命令见 [BENCHMARKS.md](BENCHMARKS.md)。

机器可读报告位于 `docs/validation/`：`recast-comparison.json`、`codec-cross-backend.json`、`native-benchmarks.json`、`package-consumer.json`。完整大型中间数据由脚本生成到 `_build/`，不要求把构建缓存纳入仓库。

## 增强版状态

| 新增必交 | 当前实现/验收状态 |
| --- | --- |
| A13 通用凸多边形构建 | 尚未实现、尚未验收 |
| A14 空间索引与规模收益 | 尚未实现、尚未验收 |
| A15 运行时空间/移动查询 | 尚未实现、尚未验收 |
| A16 分帧寻路与走廊维护 | 尚未实现、尚未验收 |
| A17 分块构建、加载和跨块查询 | 尚未实现、尚未验收 |
| A18 动态阻挡与局部重建 | 尚未实现、尚未验收 |
| A19 多角色跟随与局部避让 | 尚未实现、尚未验收 |

G14-G20 的确定性生成器与自动断言、B01-B05 的新指标报告均待实现。已有 122 项测试、上游对照、互读和规模报告继续作为回归基线，不作为新增能力已通过的证据。
