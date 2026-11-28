# 终端输入参考

2026-11-27。网页工具未返回可引用正文，改为直接读取官方页面，正文快照保存在同目录。PuTTY的latest入口实际重定向至0.85手册，记录实际来源，不据此推断其他版本。

| 官方来源 | 可核对的行为 | 本轮取舍 |
| --- | --- | --- |
| [PuTTY 0.85：Using PuTTY](https://the.earth.li/~sgtatham/putty/0.85/htmldoc/Chapter3.html) | 鼠标选择后自动复制；Ctrl+C仍发送控制字符；Shift+Insert粘贴；Copy All包含屏幕和滚动历史 | 保留shell控制键与Shift+Insert；选择与复制仍分开，避免改变用户剪贴板的时机 |
| [Windows Terminal：Actions](https://learn.microsoft.com/en-us/windows/terminal/customize-settings/actions) | copy和paste是独立动作，默认包括Ctrl+Shift+C/V；支持选择全部文本及移动窗格焦点 | 入口共用动作、菜单说明快捷键；本轮不照搬Ctrl+C兼作复制的规则 |
| [WezTerm：Default key assignments](https://wezterm.org/config/default-keys.html) | Ctrl+Shift+C/V分别操作Clipboard；Shift+Insert默认使用PrimarySelection | 采用Ctrl+Shift+C/V；Salp现有跨平台剪贴板没有PrimarySelection通道，Shift+Insert使用普通剪贴板，并在文档中明确 |

全选输出选用Ctrl+Shift+A是本轮Salp选择，并非声称上述所有客户端都使用这一组合。多行粘贴预览、窗格方向切换和会话命名暂未加入本轮；后续结合真实场景复现决定。

视觉继续沿用现有MD3E菜单、tonal动作和Snackbar。快捷键、工具栏、右键菜单共用TerminalPane的操作入口，不修改xterm库的全局默认行为。
