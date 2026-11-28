# 会话交接：Wayland 与系统缩放适配（2026-11-26）

本轮在保留工作树原有 dirty 改动的前提下，完成了 Linux Flutter runner 的原生 Wayland 启动和系统缩放切换适配。没有 reset、stage、commit、push 或删除既有文件。

## 已实现

- [wayland_window.cc](../../apps/salp/linux/runner/wayland_window.cc)：Wayland 下先让 GTK 父窗口提交首个 buffer，再创建 Flutter view，解决 Flutter subsurface 先提交导致的无窗口/渲染锁等待。
- 同一文件在 GTK `scale-factor` 改变后重新映射窗口，使 Flutter 3.50 的 Wayland EGL surface 重新绑定正确的整数 buffer scale；Dart engine 和 widget 状态保留。
- 增加父容器的 Wayland 提交顺序处理，避免 resize 时 GTK 尺寸分配和 Flutter EGL buffer release 互相等待。
- [my_application.cc](../../apps/salp/linux/runner/my_application.cc) 保留 X11 路径，Wayland 使用新的启动入口。
- [CMakeLists.txt](../../apps/salp/linux/runner/CMakeLists.txt) 加入 Wayland runner 源文件和 `wayland-client` 链接。
- 新增 [linux_display_test.dart](../../apps/salp/integration_test/linux_display_test.dart) 和 [verify_wayland.py](../../apps/salp/tool/verify_wayland.py)，验证真实 Wayland 协议窗口、画面、resize、缩放、点击坐标、键盘输入和 Dart 状态。
- [verify_wayland_live.py](../../apps/salp/tool/verify_wayland_live.py) 用于当前真实 niri 会话的只读启动/线程响应检查。

## 验证结果

验证报告：[verify/wayland-scaling](../../.artideck/artifacts/verify/wayland-scaling/verify.xml)。

- 当前 niri 输出 `eDP-1`：2560×1600，逻辑 1706×1066，系统缩放 1.5。
- 隔离 niri 原生 Wayland：启动时锁屏父窗口可映射，解锁后 Flutter 正常出图；窗口 resize `600→1000→800` 成功并正常退出。
- 隔离 niri 缩放序列 `1.5→1→1.25→2→1.5` 通过；每个倍率都保持整窗画面，20 次原生 Wayland 点击、5 次键盘输入通过，Dart 状态未丢失。
- 真实 niri 150% 会话连续启动 3 次，窗口均映射，GTK 主线程均处于正常事件循环等待状态。
- X11 `desktop_flow_test.dart` 通过。
- `flutter analyze --no-pub` 无问题；全量测试 `205` 项通过、`79` 项跳过；Linux release 构建成功。

## 缩放边界

当前 Flutter 3.50 GTK3/Wayland renderer 使用整数 buffer scale，因此 niri 的 1.25/1.5 倍会采用 Flutter 的 2 倍 buffer，再由合成器按系统逻辑尺寸显示。验证确认了窗口几何、DPR、点击坐标和键盘输入一致；这轮没有改 Flutter engine 来实现引擎级的直接分数倍率渲染。

真实桌面只有一个 eDP-1 输出，尚未验证跨两个不同倍率显示器移动窗口，也没有在当前真实桌面注入实体鼠标键盘。隔离 niri 的 Wayland 协议输入验证已覆盖点击和键盘路径。

## 相关证据

- [resumed/native/result.json](../verification/wayland-scaling/resumed/native/result.json)
- [resumed/live/result.json](../verification/wayland-scaling/resumed/live/result.json)
- [resumed/x11.log](../verification/wayland-scaling/resumed/x11.log)
- [resumed/analyze.log](../verification/wayland-scaling/resumed/analyze.log)
- [resumed/unit.log](../verification/wayland-scaling/resumed/unit.log)
