# 会话交接：Flutter Linux GTK vsync 与高刷新率上游问题（2026-11-30）

本轮只整理上游问题、既有实测证据和后续升级条件，没有修改 Salp 源码、没有自编 Flutter engine、没有替换预编译 `libflutter_linux_gtk.so`。上游 issue/PR 状态是截至 2026-11-24 的查询记录，本轮没有重新查询。

## 范围

- 关注平台：Flutter Linux GTK embedder（当前运行在 niri/Wayland 会话）。
- 关注问题：高刷新率输出下，Flutter 是否收到与显示器刷新率匹配的 vsync 节拍。
- 不在本轮范围：自编 engine、替换预编译 GTK embedder 动态库、修改 Dart/Flutter framework、调整 Salp 业务渲染代码。

## 现象

- 当前 niri 输出为 2560×1600@240Hz，但 Salp 在 profile 模式下实测 `FrameTiming` 的 `vsyncStart` 间隔约为 16.667ms，即约 60Hz 的调度节拍，240Hz 没有生效。
- Linux GTK embedder 没有接入高刷新率 vsync callback，回退到约 60Hz 的帧间隔。
- Dart/Flutter framework 没有通用的 60Hz 上限；限速点在 Linux GTK embedder/engine 的 vsync 提供路径，不在 Salp 的 widget、动画或业务代码。

## 既有证据

| 项目 | 记录 |
| --- | --- |
| niri 输出 | `2560x1600@240Hz` |
| Flutter `FrameTiming` | `vsyncStart` 间隔约 `16.667ms`，约 60Hz 节拍 |
| GPU 环境 | 真实 AMD `renderD128` profile；该 profile 下无法取得 240Hz |
| 复测入口 | `apps/salp/integration_test/profile_frame_probe_test.dart` |
| 复测工具 | `apps/salp/tool/profile_frame_benchmark.py` |

`FrameTiming` 的测量边界需要单独说明：它记录 engine 调度侧的 vsync 时间戳和 build/raster 耗时，可以用来说明“engine 以约 60Hz 节拍调度”，但不能直接等同于合成器 presentation/scanout 的实际上屏率。也就是说，16.667ms 说明当前没有按 240Hz 产出 vsync 节拍，不能单凭该数字断言屏幕物理上屏一定是 60Hz；本轮没有独立的 presentation 计数或合成器上屏时间戳来证明后者。

## 上游 issue 与 PR

以下状态为截至 2026-11-24 的查询记录，本轮没有重新查询，也未把未提供的合入日期或状态补成确定事实。

| 编号 | 类型 | 主题 | 截至 2026-11-24 的记录 |
| --- | --- | --- | --- |
| [#49757](https://github.com/flutter/flutter/issues/49757) | Issue | Linux 高刷新率/vsync 相关上游问题 | 记录为上游问题 |
| [#183703](https://github.com/flutter/flutter/issues/183703) | Issue | Linux 高刷新率/vsync 相关上游问题 | 记录为上游问题 |
| [#195287](https://github.com/flutter/flutter/pull/195287) | PR | Wayland subsurface 异步处理 | 已合入 master |
| [#196776](https://github.com/flutter/flutter/pull/196776) | PR | 使用 `GdkMonitor` 刷新率设置帧间隔 | 仍在 review |
| [#192342](https://github.com/flutter/flutter/pull/192342) | PR | 相关 vsync/帧间隔改动 | 已关闭 |

## 当前 Salp 版本与 engine

- Flutter：3.50.1，stable 通道。
- Framework revision：`ae9b586f34`。
- Engine：`51379e6df48ea8ee7205623b90fe66491cad8df3`。
- Salp 当前使用该 Flutter stable 自带的 Linux GTK embedder，不维护 engine 补丁。

## 决策与升级触发条件

当前决策：

- 不自编 Flutter engine。
- 不替换与当前 Flutter 版本不匹配的预编译 `libflutter_linux_gtk.so`，避免 ABI/engine/framework 不一致带来的隐性故障。
- 等待上游修复进入 stable 后，升级 Flutter 再复测。

升级触发条件（满足后再动作）：

- PR #196776（或等价上游修复）合入 Flutter master，并进入 Salp 将采用的 stable 版本；或
- 上游以其他方式在 stable 中提供 Linux GTK 高刷新率 vsync 支持，且 release notes/变更记录可确认。

升级后先跑本文复测命令；若 240Hz 输出下 `vsyncStart` 间隔从约 16.667ms 下降到约 4.167ms（240Hz），并能在不同刷新率输出间随刷新率变化，再考虑对外说明高刷新率已支持。若时间隔仍固定在约 16.667ms，则视为修复未生效，继续等待上游。

## 复测命令与指标

在真实桌面会话中直接运行 profile 探针（推荐用于判断刷新率节拍）：

```sh
cd apps/salp
SALP_UI_EVIDENCE=/tmp/salp-frame-evidence \
SALP_BENCH_LABEL=gtk-vsync-probe \
flutter drive --profile --no-pub -d linux \
  --driver=test_driver/profile_benchmark_driver.dart \
  --target=integration_test/profile_frame_probe_test.dart
```

需要可复现、离线的时间分布时，使用隔离脚本。该脚本在 Xvfb 中运行，不接触真实 Wayland 会话：

```sh
cd apps/salp
python3 tool/profile_frame_benchmark.py prepare current /tmp/salp-vsync-snapshot
python3 tool/profile_frame_benchmark.py run \
  --app-dir /tmp/salp-vsync-snapshot \
  --evidence /tmp/salp-vsync-evidence \
  --label gtk-vsync-probe \
  --target integration_test/profile_frame_probe_test.dart
```

关注指标：

- `vsyncStart` 相邻帧间隔的 p50/p95：当前约 16.667ms；240Hz 修复后目标约 4.167ms。
- `buildMs`、`rasterMs`、`totalSpanMs` 的 p50/p95/p99，确认提速后没有引入构建或光栅回退。
- 汇总中的 `buildOver16_67`、`rasterOver16_67`、`totalSpanOver16_67` 以及对应 `4_17` 比例。
- 切换 60/120/240Hz 输出时，间隔应随之变化，而不是固定 60Hz。

## 限制

- `FrameTiming` 不是 presentation 计数，不能把约 60Hz 的 vsync 节拍直接等同于实际上屏率。
- `tool/profile_frame_benchmark.py` 使用 Xvfb（`1280x900x24`）和隔离环境，适合比较时间分布与回归，不能复现真实 240Hz niri 输出。
- 真实 AMD `renderD128` profile 下无法取得 240Hz，因此“240Hz 已生效”的结论目前只来自 niri 输出配置与 `FrameTiming` 节拍推断，缺少独立的上屏测量。
- 上游状态截至 2026-11-24，本轮没有重新查询；issue/PR 后续状态和链接内容可能变化。
- 本轮没有验证自编 engine 或替换预编译动态库的路径，这两条被明确排除在当前决策之外。
