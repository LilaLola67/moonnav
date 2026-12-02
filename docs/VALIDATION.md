# 验证与复现

完整通过条件见 [ACCEPTANCE.md](ACCEPTANCE.md)，结果映射见 [ACCEPTANCE_REPORT.md](ACCEPTANCE_REPORT.md)。当前版本为 0.1.9；注册表发布与安装仍待执行。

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

性能数据来自记录的桌面环境，衡量固定工作负载，不作为通用耗时承诺。注册表消费尚未执行，本地包消费不能冒充该步骤；状态见 [DELIVERY.md](DELIVERY.md)。
