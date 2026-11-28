# salp 工作台重整

统一单侧导航、主页和组合会话标签，增加系统字体、图片背景、服务器资源及 MCP 执行标注。

- Design: `.artideck/artifacts/document/salp-workspace-refresh/doc.xml`
- Read: `node /home/lipiston/.codex/plugins/cache/ryugi-dev/ryugi/1.112.0/skills/artifacts/app/adeck.cjs get --artifact document/salp-workspace-refresh --detail --project-dir /home/lipiston/Documents/codes/salp`
- Boards: `artboard/salp-workspace-refresh`
- Approved: 2026-11-27，用户在聊天及文档中选择“按规格实施”。
- 后续用户批注同属实施范围：标签小圆角；保留 `s_` 标记；宽屏设置分类侧栏与右上搜索；主机默认关闭的定时探测，短间隔使用持续 SSH，断线需手动重试。
- 最新导航批注：由 `s_` Logo 展开／收起同一侧栏，移除独立展开按钮；收起时隐藏导航文字，切换保留当前页面。
- 当前状态：代码与本轮自动验证完成；原画板增加真实界面对照，见 `docs/handoff/2026-11-27-workspace-refresh.md`。Windows／Android 新界面尚未实机验收，不把设计示意或 Linux 窄窗口视为跨平台运行证据。
