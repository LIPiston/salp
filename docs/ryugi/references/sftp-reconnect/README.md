# 连接恢复的参考与取舍

2026-11-27。搜索工具未返回结果，直接读取OpenBSD发布的OpenSSH官方手册；WinSCP与SecureFX官方正文已在上一轮读取并保留。

- [OpenSSH sftp手册](https://man.openbsd.org/sftp)：续传假定已有部分内容与源文件一致，内容不匹配会损坏结果。Salp本轮只恢复连接，失败传输由用户手动重试，仍使用临时文件及不覆盖提交，不假装实现断点续传。
- [WinSCP恢复设置](https://winscp.net/eng/docs/ui_pref_resume)：分别处理空闲、后台和传输时中断，需要交互的后台连接等会话激活。Salp采用当前标签内明确的重连按钮，不在后台悄悄弹认证窗口。
- [SecureFX功能](https://www.vandyke.com/products/securefx/features.html)：队列和断线恢复是文件管理的重要反馈。Salp保持失败任务及结果说明，连接恢复本身不启动任务。

视觉延续现有MD3E主题：错误容器说明状态，主要动作使用tonal按钮；短窗口缩为有文字说明的提示和带tooltip的重连按钮，旧列表保留且禁用文件操作。
