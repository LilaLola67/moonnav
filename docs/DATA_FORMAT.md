# 导航数据格式 v1（0.1.5）

`mesh.encode()` 返回自有 JSON 导航数据，`decode_navmesh(text)` 加载为独立 `PolygonNavMesh`。不读写 Recast/Detour 二进制格式；格式版本与库版本分开。核心编码、解码、校验均在 MoonBit 内实现，文件、网络或浏览器持久化由宿主处理。

```moonbit
let text = mesh.encode()
let loaded = @nav.decode_navmesh(text)
let path = loaded.find_path(start, goal, 0.2)
```

调用需在允许 `raise NavError` 的上下文中。`encode_with_limits` 和 `decode_navmesh_with_limits` 可以提供 `DataLimits`。

## 格式内容

顶层固定 18 个字段，不接受遗漏或额外字段。`format` 必须为 `MoonNav`，`schema_version` 必须为整数 1，`coordinates` 必须为 `right-handed-y-up/world-units`。

| 字段 | 内容 |
| --- | --- |
| `bake_config` / `area_boxes` | 四阶段构建参数、区域框；低级格网格入口没有完整烘焙参数时显式为 null |
| `grid` | 原点、宽深、分辨率、量化角色身高及台阶高度 |
| `region_config` / `region_stats` | 半径、区域参数与统计 |
| `poly_config` | 轮廓、多边形及资源参数 |
| `spans` / `span_links` | 紧凑跨度与四邻格引用 |
| `region_ids` / `area_ids` / `distances` | 每个跨度的区域、类型及距离场 |
| `polygons` / `portals` | 凸面所有权与门户，含有向离网端点 |
| `contours` / `details` | 外边界/洞与细节三角形 |

数值使用 JSON 的有限数字表达，保持 Double 数值往返，零的符号不作区别。索引与计数必须可表示为 32 位整数，不能根据未验证的声明计数直接分配空间。

## 加载校验

加载前检查文本长度和最大 16 层嵌套（字符串中的括号不计），解析时拒绝重复键，随后验证字段、数字类型与数组预算。超限返回 `BudgetExceeded`，损坏、版本不支持和非法结构返回 `InvalidMesh`；无效的调用方资源配置返回 `InvalidConfig`。

紧凑跨度必须在格内，有有效净空，引用相邻格且满足台阶/公共净空约束，邻接须对称。区域编号、区域类型、投影楼层约束及统计保持一致。加载器从这些基础数据重新构建规范轮廓、凸面和普通门户，比较存储结果，拒绝错误所有权、穿洞填面、缺失连接或伪造门户。

v1 的细节布局支持整凸矩形的两三角形共面压缩，或按源跨度顺序存储的每格 1-16 份均匀细分。校验完整覆盖模板、非退化朝向、坐标范围、楼层高度范围和接缝台阶，不能用重复三角形凑总面积。离网端点须位于相应细节面；普通门户的细节高度必须满足台阶约定。校验完成后才返回新对象，不向调用方暴露部分加载状态。

校验针对导航数据内部一致性，不提供内容签名，也不能从导航文件反推出原场景碰撞体的真实性。

## 资源上限

| DataLimits 字段 | 默认 | 最大支持值 |
| --- | --- | --- |
| `max_code_units` | 64000000 | 128000000 |
| `max_spans` | 2000000 | 4000000 |
| `max_polygons` | 1000000 | 1000000 |
| `max_detail_triangles` | 2000000 | 8000000 |
| `max_contours` | 1000000 | 4000000 |
| `max_links` | 8000000 | 16000000（紧凑/多边形连接各自计数） |
| `max_work` | 100000000 | 1000000000 |

每项必须大于零。文本扫描、JSON 节点、拓扑及细节检查执行工作计数；规范轮廓/多边形重建还单独受 `min(poly_config.max_work, max_work)` 限制。预算不是精确内存字节上限。编码前先检查已有数组规模，再构造 JSON；输出文本长度还会在返回前检查。

## 三个后端互读证据

运行 `python3 scripts/check_codec_backends.py`。程序在 wasm-gc、JavaScript、native 各生成相同的折面+叠层+单向连接场景，再完成 3×3 次跨后端加载，验证完整数据相等、非二进制小数细分坐标、正向连接、反向拒绝及区域禁行。

提交的 [codec.nav.json](../examples/data/codec.nav.json) 为可重新生成的样例，结果见 [互读报告](validation/codec-cross-backend.json)。只有有意更新格式/生成器并检查差异时，使用 `--update-fixture` 更新样例。大数据通过调用方字符串/文件接口传输；互读脚本的小样例使用环境变量传输以兼容所有后端，不将该传输限制作为库格式大小限制。

0.1.5 同时修正源细节采样：在已确定的可行走跨度内选取对应实体层的最高源面，包括被低障碍过滤提升的实体顶面；无源面覆盖处保留保守格顶面，避免将路线降低到障碍下方。朝下几何仍不能独立生成可行走区域。
