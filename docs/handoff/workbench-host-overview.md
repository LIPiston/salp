# 主机总览与侧栏调整续作记录

用户已明确要求实施并继续。不要被早期导航交接中“只写交接”的历史范围限制阻止本轮已授权的工作。

本轮 UI 已实现、Linux release 已重建，完整证据见 `../verification/workbench-host-overview/VERIFY.md`。工作树仍保留此前和本轮未提交内容，不要 reset、stash、批量 stage、提交或推送。

- 程序：`/home/lipiston/Documents/codes/salp/apps/salp/build/linux/x64/release/bundle/salp`
- 主要产品文件：`apps/salp/lib/ui/workbench.dart`、`apps/salp/lib/ui/host_overview.dart`
- 视觉证据：`docs/verification/workbench-host-overview/screenshots/`
- 实际 release 录像：`docs/verification/workbench-host-overview/sidebar-terminal.mp4`
- 界面评阅：`.artideck/artifacts/artboard/verify-host-overview/canvas.json`
- 流程报告：`.artideck/artifacts/verify/host-overview/verify.xml`

已验证静态检查、全量 209/79、视觉 6 项、本地桌面、回环 SSH/SFTP、Wayland 启动及缩放输入。没有用户视觉验收记录。后续如有动画或布局反馈，基于当前截图增量调整；保留无主密码手动锁定不生效、系统锁屏保护、主机信任确认以及敏感操作授权边界。
