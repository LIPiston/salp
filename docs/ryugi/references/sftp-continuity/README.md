# 文件工作区连续使用参考

2026-11-27。搜索工具没有返回正文；通过官方 HTTPS 页面读取并保存同目录文本。仅取交互原则，不复制产品界面或声称完整兼容。

| 来源 | 官方资料所述 | 本轮判断 |
| --- | --- | --- |
| [WinSCP Explorer 键盘操作](https://winscp.net/eng/docs/ui_explorer_key) | F5 刷新、Alt+左右历史导航、Alt+上上级；Ctrl+F 增量查找 | 采用这些常见导航组合；Salp 的 Ctrl+F 为当前目录名称筛选，Ctrl+L 直接打开已有路径弹窗 |
| [WinSCP Endurance 设置](https://winscp.net/eng/docs/ui_pref_resume) | 区分空闲、后台及传输中断后的重连；需要交互的后台重连等到会话激活 | 后续手动恢复应在当前标签完成认证。会话恢复与文件任务重放必须分开设计 |
| [SecureFX 功能](https://www.vandyke.com/products/securefx/features.html) | 断线恢复、传输队列、暂停恢复、过滤工具栏 | 优先保证浏览上下文可恢复和错误反馈；暂停续传不是本轮已有功能 |

本轮保留 MD3E 主题与现有组件，只在“浏览选项”添加可发现的快捷键说明。浏览状态存在当前会话内存，关闭和锁定清理，不新增设置页或永久保存远端浏览痕迹。
