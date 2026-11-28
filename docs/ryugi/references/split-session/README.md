# 分屏与会话定位参考

2026-11-27读取官方正文；网页搜索工具没有返回可引用正文，因此通过直接HTTP读取并保存。正文快照与抓取结果在同目录，抓取时间、解析地址和原始响应SHA-256见`sources.json`。

| 来源 | 可核对的行为 | 本轮采用 |
| --- | --- | --- |
| [Windows Terminal：Panes](https://learn.microsoft.com/en-us/windows/terminal/panes) | 在窗格间移动焦点，以强调色边框标识当前窗格 | 区分布局位置与当前操作会话；用现有主题边框标识活动窗格 |
| [WezTerm：ActivatePaneDirection](https://wezterm.org/config/lua/keyassignment/ActivatePaneDirection.html) | 激活邻接窗格，支持按窗格顺序前后移动；与调整布局为不同动作 | 点击已有分屏标签只激活所属窗格，保持两侧位置；本批不照搬快捷键 |

尝试的Termius旧split-view地址返回404，不作为已证实来源。未依据宣传印象声称其行为。

Salp仍是两个已有工作区标签组成的分屏，不改为Windows Terminal式“单标签内的窗格树”，不增加广播输入、复杂布局或会话恢复。关闭分屏保留当前操作会话、窄窗口保留当前操作会话和稳定本地序号是本轮选择，不宣称与上述产品完全相同。
