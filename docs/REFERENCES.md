# 参考与许可

## Recast Navigation / Detour

- 原项目：https://github.com/recastnavigation/recastnavigation
- 官方文档：https://recastnav.com/
- 原项目许可证：zlib，原文保留于 `licenses/recastnavigation.txt`。
- MoonNav 许可证：Apache-2.0。

MoonNav 参考上游的静态导航网格生成和运行时查询；当前流程见 [STATIC_NAVIGATION.md](STATIC_NAVIGATION.md)，后续功能见 [FEATURES.md](FEATURES.md)。对照基线固定为 [v1.6.0 提交](https://github.com/recastnavigation/recastnavigation/tree/6dc1667f580357e8a2154c28b7867bea7e8ad3a7) `6dc1667f580357e8a2154c28b7867bea7e8ad3a7`。0.1.9 尚未实现分块加载、动态局部重建和多角色运动。

MoonNav 的烘焙与多边形查询在 MoonBit 中实现，包含 A*、门户漏斗与细节高度恢复。原有三角表面查询仍使用独立的中心图与共享边中点。运行时不链接上游 C++，不提供上游二进制格式兼容。

0.1.1 另提供修改后的 MoonBit 高度场/紧凑跨度流程，参考上游 `RecastRasterization.cpp`、`RecastFilter.cpp` 与 `Recast.cpp`。源文件中的 Copyright 2009-2010 及许可原文另保留于 [licenses/recast-source.txt](../licenses/recast-source.txt)，相关实现文件注明改写来源。存储、预算、水平格数、标记合并及边界判定差异见 [VOXELIZATION.md](VOXELIZATION.md)；固定场景的上游差分已完成，结果和数值差异见 [上游验证](REFERENCE_VALIDATION.md)。

0.1.2 的距离场/分水岭参考 `RecastArea.cpp`、`RecastRegion.cpp`，0.1.4 的门户漏斗参考 `DetourNavMeshQuery.cpp`，均为修改后的 MoonBit 实现，并沿用上述源文件许可声明。源几何细节采样与三维路径分段恢复使用本项目的数据结构和资源边界；具体约定见 [BAKING_AND_QUERIES.md](BAKING_AND_QUERIES.md)。

实现使用 MoonBit 的类型、错误、集合和测试方式组织；参考版本、实现范围与差异均有记录。涉及原算法的改写保留上游来源与许可声明。

## 与通用寻路库的关系

通用寻路库提供图结构上的搜索能力。MoonNav 本版本的主要增量是从三维场景几何和角色参数构建导航数据，以及提供多边形路径查询、数据交换与调试。项目会复用现有生态中适合的基础能力，避免把相同图搜索算法数量作为主要功能目标。
