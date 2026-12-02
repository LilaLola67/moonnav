# 固定上游对照与独立几何检查

参考实现固定为 Recast Navigation / Detour **v1.6.0**，提交 `6dc1667f580357e8a2154c28b7867bea7e8ad3a7`。`validation/reference` 只调用固定版本的 C++ API 生成开发对照数据；MoonNav 的运行时导航实现为 MoonBit。

## 复现

需要 Git、CMake、C++17 编译器、Python 3 以及 README 记录的 MoonBit 工具链。在仓库根目录运行：

```sh
git clone https://github.com/recastnavigation/recastnavigation.git _build/recast-reference
git -C _build/recast-reference checkout 6dc1667f580357e8a2154c28b7867bea7e8ad3a7
cmake -S validation/reference -B _build/reference-runner -DRECAST_SOURCE="$PWD/_build/recast-reference" -DCMAKE_BUILD_TYPE=Release
cmake --build _build/reference-runner --config Release --target moonnav_reference -j 2
python3 scripts/check_reference.py --reference _build/reference-runner/moonnav_reference --upstream _build/recast-reference
```

Windows 的 Visual Studio 多配置构建将程序放在 `_build/reference-runner/Release/moonnav_reference.exe`，把最后一条命令的 `--reference` 参数改为该路径；PowerShell 的 `python3` 可换成 `python`。CI 会从固定提交构建并运行同一套脚本。

## 输入和自动断言

`validation/fixtures/fixtures.mbt` 是几何、角色设置、区域框、连接与查询的确定性生成器。`cmd/verify` 在 wasm-gc、JavaScript、native 分别输出原始实体跨度、紧凑跨度及邻接、完整导航数据和查询结果。脚本比较三个后端，再把同一份几何和全部有效构建参数转为 C++ 输入；每个输入的 SHA256 保存在[机器可读报告](validation/recast-comparison.json)。完整中间产物位于忽略的 `_build/validation/`，可以重新生成。

20 组场景包含 27 个查询：平地、洞、30°/60° 坡道、0.20/0.60 米台阶、1.40/2.40 米净空、0.40/1.20 米门洞、双层地面、无连接/单向/双向平台、区域禁行/代价以及墙面和悬崖。每个查询同时检查预先声明的预期与上游可达性；上游的部分路径不能冒充成功抵达目标。

G05 保留标准 `cell_size=0.10` 和半径 `0.30` 的正反例。另检查 `radius=0.05` 在该粗网格下仍不能通过窄门；增加 **相同 `cell_size=0.05`** 下半径 `0.30` 阻断、半径 `0.05` 可通的配对场景。这样可分别检查分辨率与角色半径的影响，避免只修改查询过滤。

独立 Python 检查覆盖：

- 路径端点的投影距离、有限数值、长度、走廊门户邻接与区域禁行。
- 每个普通路段按不大于 0.05 米的间隔采样，检查属于所返回走廊的细节面，并检查源几何表面高度；共检查 2,936 个采样点。
- 明确的台阶高度/水平位置和有向离网端点，离网段不混入普通地面采样。
- 与实现分开的 Dijkstra，对每条成功路径检查声明的多边形图代价。
- 洞边和墙面的解析距离约束，以及上游返回点相对 **Detour 实际存储的细节面** 的高度。

非法输入、损坏文件和预算语义由 `numerics_test.mbt`、`voxel_test.mbt`、`mesh_format_test.mbt`、`budget_boundary_test.mbt` 等覆盖；这些是 MoonNav 的接口契约，不向不接受同类输入的上游 C++ API 传递非法内存引用。

## 精度、归一化和已解释差异

参考程序同样在最低 Y 以下保留一个垂直体素；默认可行走类型归一为 1。角色尺寸先以双精度比值和 `1e-9` 整数吸附量化，再写入 Recast 的整数配置，避免 float 除法在整除阈值改变角色尺寸。轮廓误差由世界单位换算为 Recast 的水平体素单位；区域面积直接使用跨度数，不再次平方。

三个 MoonBit 后端的离散结构及状态一致，坐标按 `1e-6` 相对/绝对误差比较。上游内部区域编号、多边形剖分和漏斗点数不同，不要求逐项相等。

- 紧凑跨度按 X/Z 列和不超过一个垂直体素的楼面差配对。高阶和叠层场景出现一个垂直体素的取整差，配对后邻接一致；记录原始实体跨度差异，不将浮点跨度记录误当作二进制相等。
- 薄墙端点的 Recast 逐行 float 裁剪与 MoonNav 逐格 double 裁剪不同：G09 上游多一个紧凑跨度，保留区域相差七格，最大水平边界差为一格；查询通行关系一致。垂直线投影与墙边路径另有回归。
- MoonNav 按原始三角形恢复细节高度；Recast 由体素场建立细节面，包含采样高度偏置。记录到的查询端点高度差最大约 0.073 米，来自不同细节面；各自路径点相对各自细节面的误差满足几何检查容差。该差异不能用来放宽 MoonNav 路径对源表面和走廊的检查。
- 半径侵蚀采用栅格和倒角距离，拐角的连续圆柱距离存在一个水平格内的近似误差。检查并报告栅格边界，不声明连续碰撞保证；需要更精细边界时应减小 `cell_size`。

当前报告未解释的可达性差异为 **0**。这只证明固定场景通过，不代表覆盖 Recast/Detour 全部算法或所有可能输入。
