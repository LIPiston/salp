# 分屏与会话定位交接

2026-11-27。实现、自动验证与Linux运行包已完成。沿用现有MD3E主题；三组新增视觉证据仍待用户判断。

## 当前行为

- 标签、状态栏和活动边框跟随当前操作窗格，点击第二窗格不会交换左右／上下位置。
- 点击已显示窗格对应的标签只切换焦点；点击其他会话标签替换第一个窗格。
- 窗口宽度小于760时临时显示当前操作会话，放宽恢复原分屏。手动收起分屏保留当前操作会话。
- 关闭分屏一侧优先留下另一侧；关闭后台标签不跳转。关闭设置恢复原分屏位置和输入焦点。
- 每个会话保持稳定窗格身份和焦点作用域，重排保留终端选区；重连替换会话对象时同步当前操作身份。
- 本地会话按本次工作台递增编号，关闭后不重新编号、不复用序号；Linux显示“本地终端”，Windows显示“PowerShell”。
- 活动窗格使用现有主题主色细边框和语义选择状态，没有增加常驻工具栏。本轮未加入广播输入、窗格树、分屏快捷键或会话持久化。

## 验证

静态分析无问题；完整常规测试306通过、100项按环境条件跳过。9项分屏组件检查已计入306项。

6个Linux原生场景通过：分屏1个、终端输入2个、相邻SSH2个、文件工作区1个。使用临时仓库、独立显示、无用户启动配置和历史记录的Bash，以及回环SSH服务。

- 真实剪贴板粘贴只进入目标PTY；缩窄、纵向分屏、关闭另一侧及设置返回后保持原会话与输入焦点。
- 终端输入回归覆盖shell控制键、滚动历史复制、右键菜单、工具栏和窄分屏工具。
- 回环SSH连续3次原标签重连，保留记录并拒绝旧输入；文件页返回保留筛选、选择与目录操作。
- 三套主题及390×300大字号窗口完成原生渲染检查；录屏为4fps采样，不用于证明动画帧率。
- 最终release在原生Wayland中启动、调整窗口并正常关闭。独立显示探针按1.5→1→1.25→2→1.5验证5个检查点、20次点击、5次按键和状态保持。

分屏操作流程在独立X11显示中执行，不能据此称所有分屏交互已用Wayland原生键鼠走通。Windows、Android、多显示器跨倍率及真实中文输入法未实机验证；RDP／VNC未新增原生验证。

## 当前程序与版本

```text
/home/lipiston/Documents/codes/salp/apps/salp/build/linux/x64/release/bundle/salp
```

运行时保留同目录的`lib/`与`data/`。共享bundle已包含前序工作台、设置、SFTP、主机管理及终端输入改动；历史批次的bundle清单不再描述此路径当前内容。

| 清单 | 文件数 | SHA-256 |
| --- | --- | --- |
| 产品源码／配置 | 256 | `e04c729edf086fff7815d53e9fd497b34213a3b7b07b42cdf3090ea1c707345c` |
| 完整运行包 | 20 | `9cacf60de4395e038bb35cd3cd62410a6eda02257bc81de0cf69faf167b7ef69` |

完整清单和Wayland检查后的逐项核对记录在`docs/verification/split-session/`。提交前再次核对一致；文档整理没有改变产品源码。源码标识按清单覆盖范围计算，不是Git commit；启动器本身的hash也不能代表Flutter业务版本。

## 证据与文档

- 最初修改前：`docs/verification/split-session/before/`，源码`bda34bcfc7bf`，证明标签不跟随和缩窄隐藏输入目标。
- 设置返回修改前：`docs/verification/split-session/before-settings/`，中间源码`e227671f8460`，独立清单证明设置关闭后焦点未恢复。
- 修改后：`docs/verification/split-session/after/`，全部对应最终源码`e04c729edf08`。
- 执行日志：`.artideck/sdd/2026-11-27-split-session/`；可保存的流程输出在报告的`evidence/`目录。
- 画板：`.artideck/artifacts/artboard/verify-split-session/canvas.json`，本机地址：<http://localhost:27319/artboard/grYrQgM1mi0id7nV4e4my>。
- 报告：`.artideck/artifacts/verify/split-session/verify.xml`，本机地址：<http://localhost:27319/verify/JzDBJL7jbRnZBZ9h4S7E8>。

画板与报告最终Check CLEAN。已在浏览器核对三页截图与流程录屏播放到结尾；三组视觉判断保持待验收，不代用户通过。云端同步未完成，本机地址不是外网发布地址。提交保存原生画板／报告与证据，机器缓存、评论和验收状态留在本地。

范围与取舍见[实施说明](../ryugi/specs/2026-11-27-split-session.md)，官方参考见[参考记录](../ryugi/references/split-session/README.md)，后续候选见[工作台路线](../ryugi/2026-11-27-workbench-roadmap.md)。
