# 0.1.9 基础版工具链、安装与交付记录

当前源码版本为 **0.1.9**。本文的包与消费记录是基础版证据；[修订 2](ACCEPTANCE.md) 的 A13-A19 尚未实现，增强版的最终包还须验证新增查询、分块、动态更新及多角色 API。mooncakes.io 发布暂缓；尚未创建注册表版本，也未执行从注册表安装的验收。源码、本地发布包和独立消费验证均已准备，A12 的注册表部分保留为待发布。

## 固定环境

- MoonBit 编译器及 Core：`1.0.0-rc1+3c0520448`，编译器日期 2026-11-26。
- 对应 `moon` / `moonrun`：`0.1.20261126`。
- Python 3.9 或更新版本用于开发验证与查看器服务；Node.js 18 或更新版本用于浏览器导航模块检查。
- native 需要系统 C 编译环境。上游对照额外需要 CMake 与 C++17 编译器，不是库的运行时依赖。

CI 使用 `hustcer/setup-moonbit@v1`，同时固定 `version` 与 `core-version`，避免仅固定编译器却继续使用变化中的标准库。安装渠道和操作见 [MoonBit 下载](https://www.moonbitlang.com/download) 与 [setup-moonbit](https://github.com/hustcer/setup-moonbit)。

## 源码与本地包消费

```sh
git clone https://github.com/LilaLola67/moonnav.git
cd moonnav
moon check --target wasm-gc --deny-warn
moon test --target wasm-gc --deny-warn
moon run cmd/scenarios --target wasm-gc
python3 scripts/check_package.py
```

Windows 可将 `python3` 替换为 `python`。`check_package.py` 执行 `moon package`，检查文件清单，将生成的 zip 解压到全新临时 workspace，再用 `integration/consumer` 仅依赖解压后的模块，在 wasm-gc、JavaScript、native 上检查、构建和运行。该消费项目通过公开 API 完成烘焙、存档往返、查询及单向连接验证。

构建中使用 `moon.work` 指向解压的发布包，**不指向原仓库源码**。这是本地包自包含性检查；不能替代注册表安装验证。结果见[消费报告](validation/package-consumer.json)。

本地包位于 `_build/publish/LilaLola67-moonnav-0.1.9.zip`，不会自动上传。`.moonignore` 排除生成文件、本地材料和工具说明；消费报告自身也不进入包，避免报告里的 zip 摘要反过来改变同一个 zip。包清单和摘要可以复核。

## 发布后的消费步骤

模块名为 `LilaLola67/moonnav`，最终增强版使用实际通过修订 2 验收的版本号。下面的 `0.1.9` 命令仅展示基础消费方式；增强版消费项目须固定为其真实发布版本，并补充分块、一次动态更新及多角色 smoke 检查。完成发布后，在独立消费目录移除本地 workspace 解析，再执行对应版本的命令：

```sh
moon add LilaLola67/moonnav@0.1.9
moon check --target wasm-gc --deny-warn
moon build --target wasm-gc --deny-warn
moon run . --target wasm-gc
```

随后对 js/native 重复检查、构建和运行，并记录注册表版本与结果。上述注册表命令当前不作为已执行步骤。

## 工程证据

- [验收对照表](ACCEPTANCE_REPORT.md)：A01-A12、G01-G13 的入口和结果。
- [固定上游对照](REFERENCE_VALIDATION.md)、[规模基准](BENCHMARKS.md)、[数据互读](DATA_FORMAT.md)。
- [本地查看器](VIEWER.md)与[三个应用场景](SCENARIOS.md)。
- [GitHub Actions](https://github.com/LilaLola67/moonnav/actions)：三个后端检查、构建、测试、示例，以及独立的互读、上游、查看器和包消费任务。
