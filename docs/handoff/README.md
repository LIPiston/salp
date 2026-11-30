# 当前工作台交接入口

更新：2026-11-30。当前源码与Linux运行包以[工作台重整交接](2026-11-27-workspace-refresh.md)为准，已加入固定主页、组合标签、单侧导航、字体／背景、服务器探测和MCP标注，并落实后续批注。

```text
/home/lipiston/Documents/codes/salp/apps/salp/build/linux/x64/release/bundle/salp
```

保留整个bundle目录。这个输出路径会被后续构建覆盖；各批次记录的源码与运行包清单只描述当时构建，不能混用。

当前结果：335项常规通过、100项环境条件跳过，53项SSH／SFTP／MCP专项和14项独立取消检查通过，3个Linux原生场景及Wayland检查通过；Linux和Android arm64编译成功。视觉观感与跨平台边界见当前交接。

| 批次 | 记录 |
| --- | --- |
| 当前：工作台重整与新增批注 | [工作台重整交接](2026-11-27-workspace-refresh.md) |
| Flutter Linux GTK vsync 上游跟进 | [vsync 上游交接](2026-11-30-flutter-linux-gtk-vsync-upstream.md) |
| 分屏定位与设置返回焦点 | [分屏交接](2026-11-27-split-session.md) |
| 终端选择、剪贴板与shell控制键 | [终端输入交接](2026-11-27-terminal-input.md) |
| 主机编辑与复制配置 | [主机管理交接](2026-11-27-host-management.md) |
| 文件会话断线恢复 | [恢复交接](2026-11-27-sftp-reconnect.md) |
| 文件工作区状态与键盘操作 | [连续使用交接](2026-11-27-sftp-continuity.md) |
| 文件管理基础 | [文件管理交接](2026-11-27-sftp-browser.md) |
| 日常SSH操作 | [日常SSH交接](2026-11-27-daily-ssh-ux.md) |
| 设置工作区 | [设置交接](2026-11-27-settings-redesign.md) |
| 主机平铺与导航 | [主机总览交接](workbench-host-overview.md) |
| Wayland与显示倍率 | [显示适配交接](2026-11-26-wayland-scaling.md) |

[工作台路线](../ryugi/2026-11-27-workbench-roadmap.md)保留后续候选。用户已清除持续目标，本次按“完成手头工作然后commit”收尾，不自动启动下一批功能。
