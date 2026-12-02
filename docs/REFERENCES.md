# 参考与许可

## Recast Navigation / Detour

- 原项目：https://github.com/recastnavigation/recastnavigation
- 官方文档：https://recastnav.com/
- 原项目许可证：zlib，原文保留于 `licenses/recastnavigation.txt`。
- MoonNav 许可证：Apache-2.0。

MoonNav 首个参赛版本参考上游的静态导航网格生成和运行时查询，具体范围见 [ACCEPTANCE.md](ACCEPTANCE.md)。对照基线固定为 [v1.6.0 提交](https://github.com/recastnavigation/recastnavigation/tree/6dc1667f580357e8a2154c28b7867bea7e8ad3a7) `6dc1667f580357e8a2154c28b7867bea7e8ad3a7`。瓦片流式加载、动态局部重建和群体导航不在本版本范围。

当前实现是 MoonBit 原生表面导入和基础查询，不链接上游 C++ 代码，也不提供上游导航数据格式兼容性。当前 A* 在三角形中心图上搜索，并通过共享边中点生成连续路径，尚未移植 Detour 的完整多边形查询和漏斗算法。

0.1.1 另提供修改后的 MoonBit 高度场/紧凑跨度流程，参考上游 `RecastRasterization.cpp`、`RecastFilter.cpp` 与 `Recast.cpp`。源文件中的 Copyright 2009-2010 及许可原文另保留于 [licenses/recast-source.txt](../licenses/recast-source.txt)，相关实现文件注明改写来源。存储、预算、水平格数、标记合并及边界判定差异见 [VOXELIZATION.md](VOXELIZATION.md)；尚未完成完整差分验证。

0.1.2 的距离场/分水岭参考 `RecastArea.cpp`、`RecastRegion.cpp`，0.1.4 的门户漏斗参考 `DetourNavMeshQuery.cpp`，均为修改后的 MoonBit 实现，并沿用上述源文件许可声明。源几何细节采样与三维路径分段恢复使用本项目的数据结构和资源边界；具体约定见 [BAKING_AND_QUERIES.md](BAKING_AND_QUERIES.md)。

后续移植将使用 MoonBit 的值类型、错误类型、集合和测试方式重写相关能力，并记录参考版本、实现范围及差异。涉及原代码的改写时保留上游来源与许可要求。

## 与通用寻路库的关系

通用寻路库提供图结构上的搜索能力。MoonNav 本版本的主要增量是从三维场景几何和角色参数构建导航数据，以及提供多边形路径查询、数据交换与调试。项目会复用现有生态中适合的基础能力，避免把相同图搜索算法数量作为主要功能目标。
