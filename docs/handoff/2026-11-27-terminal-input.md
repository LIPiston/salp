# 终端选择、剪贴板与焦点交接

2026-11-27。沿用现有工作台与三套MD3E主题；本轮未提交、推送或发布应用。

## 当前行为

- Linux／Windows使用Ctrl+Shift+C/V/A复制所选、粘贴和全选输出；普通Ctrl+A/C/V留给shell。Shift+Insert粘贴普通剪贴板，不是Linux Primary Selection。
- 键盘、工具栏、桌面与窄窗会话工具、右键菜单统一调用TerminalPane；菜单展示快捷键，无选择时禁用复制，断线时禁用粘贴。
- 全选包括当前buffer的滚动历史，结束于最后有内容的单元格；保留中文／emoji，排除未填充尾部。断线后仍可复制已有输出。
- 工具栏／菜单粘贴恢复所属终端焦点。异步读取绑定会话、输入generation及焦点generation；锁定、断线、关闭、弹窗或离开窗格使旧结果失效，离开再返回也不会恢复。并发读取合并。
- 空剪贴板、读写失败和复制完成均有文字反馈，不展示复制内容。保留bracketed paste，不把粘贴完成当作远端命令执行成功。
- 选区、前景、背景和光标使用SalpPalette；选区透明度沿用SalpTokens。原16个ANSI色保持不变，三套主题默认文字叠加选区后的计算对比度至少4.5:1。

## 验证与证据

静态分析无问题；完整常规测试297通过、100项按环境条件跳过；终端输入原生2场景与相邻SSH原生2场景通过。18项终端输入组件检查已计入297项，不重复累计。

原生检查使用临时仓库、独立Xvfb、无用户启动配置和命令历史的Bash，验证真实剪贴板、PTY行编辑、复制文本、工具栏与菜单焦点以及窄分屏目标。回环SSH连续3次重连确认保留一个标签、已有输出及拒绝旧输入。

构建后的原生Wayland运行包启动、窗口调整及正常关闭通过。独立显示探针依次验证1.5→1→1.25→2→1.5倍率、20次点击、5次按键与状态保持。探针不等于终端全部菜单已使用Wayland原生键鼠走通。

- 日志：`.artideck/sdd/2026-11-27-terminal-input/`。
- 截图、录屏与版本清单：`docs/verification/terminal-input/`。
- 画板：`.artideck/artifacts/artboard/verify-terminal-input/canvas.json`；本机地址：<http://localhost:27319/artboard/IczZ2Bn2IhVXll4vYDOmJ>。
- 报告：`.artideck/artifacts/verify/terminal-input/verify.xml`；本机地址：<http://localhost:27319/verify/y8gLlRGxT2EaKOzWiTMHv>。
- 画板与报告均Check CLEAN。浏览器已核对三页截图加载与6秒流程录屏播放到结尾；三组视觉效果仍待用户判断，未代为通过。云同步显示未完成，本机地址不是外网发布地址。

## 程序入口

```text
/home/lipiston/Documents/codes/salp/apps/salp/build/linux/x64/release/bundle/salp
```

保留同目录的`lib/`与`data/`。**此路径已被后续分屏批次构建覆盖，当前程序与版本见[分屏交接](2026-11-27-split-session.md)。**以下清单仅为终端输入批次的历史记录，当时在Wayland验证后再次逐项核对：

- 源码标识：`bda34bcfc7bfb7aaa3fed0300ee23d7a1626a9c99e7be4293de362c9c41e06b2`，256个产品源码／配置文件。
- 整包标识：`a1113bb71c952858d01dcbcb5cae909b4f1c55792fed685f78a940a8725b90ad`，20个文件。
- 启动器本身不反映Flutter业务版本，应使用完整运行包清单。

## 边界与后续

390×300是Linux逻辑窗口，不是Android实机。Windows、Android、Apple快捷键分支、多显示器跨倍率及真实中文输入法未在本轮实机验证。对比度结论限主题默认文字，不保证远端任意ANSI颜色。

后续分屏会话定位批次已完成实现与自动验证，涵盖次窗格标签与状态、缩窄窗口的会话归属、本地终端编号和设置返回焦点，详见[分屏交接](2026-11-27-split-session.md)。

计划：`docs/ryugi/specs/2026-11-27-terminal-input.md`。官方参考：`docs/ryugi/references/terminal-input/README.md`。持续路线：`docs/ryugi/2026-11-27-workbench-roadmap.md`。
