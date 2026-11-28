# SSH / SFTP 文件管理参考

2026-11-27 查阅。网页搜索工具未返回可用正文，使用官方站点直接读取以下资料，正文摘取保存在同目录，仅用于设计研究。

| 官方来源 | 观察到的交互 | 本轮采用 |
| --- | --- | --- |
| [WinSCP：目录导航](https://winscp.net/eng/docs/task_navigate) | 上级、初始目录、历史前进后退；直接指定路径 | 成功访问才入历史，失败保留原列表；路径支持相对与绝对输入 |
| [WinSCP：文件面板](https://winscp.net/eng/docs/ui_file_panel) | 排序、筛选、隐藏文件、选择操作 | 目录内名称筛选；名称／大小／时间排序；隐藏文件开关 |
| [MobaXterm：功能](https://mobaxterm.mobatek.net/features.html) | SSH 会话旁的图形 SFTP 浏览 | 保留独立 SFTP 标签与 SSH 入口，不挤占终端视图 |
| [SecureFX：功能](https://www.vandyke.com/products/securefx/features.html) | 传输队列、文件处理、同步浏览 | 本轮先明确结果和失败原因，整理完成记录；不声称具备暂停续传或同步浏览 |

MD3E 沿用项目 `SalpTokens`、`salpTheme`、三套主题及既有用户验收方向：tonal 表面、4dp 间距、按组件层级分配圆角、低饱和选中背景、48dp 触摸控件。官方 Material Expressive 页面返回必须 JavaScript 的占位正文，未将其当作已读设计依据。

本轮不是功能清单照搬：默认显示隐藏文件，目录不递归下载，完成记录清理只影响界面。路径显示与真实字节路径始终分离。
