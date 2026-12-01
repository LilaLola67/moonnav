# 参考与许可

## Recast Navigation / Detour

- 原项目：https://github.com/recastnavigation/recastnavigation
- 官方文档：https://recastnav.com/
- 原项目许可证：zlib，原文保留于 `licenses/recastnavigation.txt`。
- MoonNav 许可证：Apache-2.0。

MoonNav 参考上游的导航网格生成、运行时查询、瓦片和群体导航分层。当前实现是 MoonBit 原生表面导入和基础查询，不链接上游 C++ 代码，也不提供上游导航数据格式兼容性。当前 A* 在三角形中心图上搜索，并通过共享边中点生成连续路径，尚未移植 Detour 的完整多边形查询和漏斗算法。

后续移植将使用 MoonBit 的值类型、错误类型、集合和测试方式重写相关能力，并记录参考版本、实现范围及差异。涉及原代码的改写时保留上游来源与许可要求。

## 与通用寻路库的关系

通用寻路库提供图结构上的搜索能力。MoonNav 的主要增量是从三维几何构建导航数据，以及提供与角色运动相关的几何查询、局部更新和导航服务。项目会复用现有生态中适合的基础能力，避免把相同图搜索算法数量作为主要功能目标。
