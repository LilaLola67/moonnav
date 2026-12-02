# 验证与复现

功能语义与验证方法见 [FEATURES.md](FEATURES.md)，当前结果见 [TEST_RESULTS.md](TEST_RESULTS.md)。以下已通过记录对应 0.1.9 的[静态导航](STATIC_NAVIGATION.md)。A13-A19、G14-G20 与 B01-B05 尚待实现和验证；注册表发布与安装仍待执行。

## 常规验证

固定编译器和 Core 为 `1.0.0-rc1+3c0520448`，在仓库根目录执行：

```sh
moon fmt --check
moon check --target wasm-gc --deny-warn
moon build --target wasm-gc --deny-warn
moon test --target wasm-gc --deny-warn
moon run cmd/main --target wasm-gc
moon run cmd/scenarios --target wasm-gc
moon run cmd/voxel --target wasm-gc
moon run cmd/bake --target wasm-gc
```

将目标替换为 js/native 复核另两个后端。当前各后端 122 项核心测试通过，覆盖完整烘焙、几何与数值、尺寸过滤、多层与洞、多边形查询、路径表面、连接方向、数据损坏及预算。精确边界测试检查最小可完成预算和少一个单位的明确失败。

## 专项验证

| 内容 | 命令或指南 | 结果 |
| --- | --- | --- |
| 数据互读 | `python3 scripts/check_codec_backends.py` | 3×3 组合通过，完整数据及方向/过滤相同 |
| 查看器核心 | `python3 scripts/build_viewer.py`、`node scripts/check_viewer.mjs` | 三场景、过滤、错误恢复和数据接口通过 |
| 查看器 HTTP | `python3 scripts/check_viewer_server.py` | 包含错误系统 MIME 关联的模块加载回归通过 |
| 固定上游 | [REFERENCE_VALIDATION.md](REFERENCE_VALIDATION.md) | 20 场景、27 查询、2,936 个独立路径样本通过 |
| native 规模 | `python3 scripts/run_benchmarks.py`、[BENCHMARKS.md](BENCHMARKS.md) | 两档构建 ×5，两档各 1,000 查询；记录时间、峰值和状态 |
| 本地包消费 | `python3 scripts/check_package.py` | 新包解压后的独立 workspace，三个后端检查/构建/运行通过 |

Python 脚本需要 3.9 或更新版本。Windows 可使用 `python` 命令；native 和 C++ 对照需要各自编译环境。实际浏览器查看器还已检查端点选择、图层、重烘焙、方向限制、播放及文件导入导出，见 [VIEWER.md](VIEWER.md)。

## 证据与限制

`docs/validation/` 保存摘要和原始耗时报告；大型中间几何、引用输出及临时消费目录由脚本生成到 `_build/`，不纳入 Git。输入生成器、全部有效参数、预期通行关系和摘要可复核。

上游采用分辨率约束下的几何比较，不强制内部编号和剖分相同；已经解释的量化/边界/细节高度差单独记录。MoonNav 的普通路径另外检查自身走廊、原始源面及独立图目标，不能通过只比较上游成功状态来掩盖错误。

性能数据来自记录的桌面环境，衡量固定工作负载，不作为通用耗时承诺。注册表消费尚未执行，本地包消费不能冒充该步骤；状态见 [INSTALLATION.md](INSTALLATION.md)。

## 后续功能的验证计划

先提交 G14-G20 的确定性几何、全部参数、固定种子、预期状态及独立 oracle，再提交相应算法实现。当前尚无这些新增项的通过报告。

- A13：边界误差、孔洞、凸性、覆盖及接缝，G14 面数至少减少 30%。
- A14-A15：索引对独立穷举，射线/贴面/墙距几何，随机点面积权重、楼层及范围；B02 同网格、同次环境比较。
- A16：每次 1/8/64 展开与同步图目标一致，单次配额/总预算/取消/失效状态分别验证，200 次走廊位置更新及全局重规划计数。
- A17-A18：跨块/多层/缺块/旧引用，动态原语上游与独立全量重建，原子提交、脏块集合和未影响载荷稳定。
- A19：固定 32 代理的限时到达、逐步几何/速度/重叠检查，128 代理预算与性能，三后端重放。

新增功能接入后，使用同一源码版本重跑原有回归和新增检查；对照矩阵、指标及例外以 [FEATURES.md](FEATURES.md) 为准，不能只用截图、固定脚本动画或原有测试数作为完成依据。
