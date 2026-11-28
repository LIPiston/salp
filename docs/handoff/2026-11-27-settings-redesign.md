# 设置改版交接 · 2026-11-27

已按用户“做吧”的批准完成本轮设置改版，并生成 Linux release。继续在原工作区实施，保留先前 Wayland、主机平铺、侧栏和终端动画改动；没有暂存、提交或推送。

## 试用入口

主程序：`/home/lipiston/Documents/codes/salp/apps/salp/build/linux/x64/release/bundle/salp`

直接运行即可。移动程序时需保留整个 `bundle` 目录中的依赖文件。

SHA-256：`da026f56f55fef2d03abc25c0f7ae6c1fb576b9e2194f3c5ab9f120f1f6a9c15`

## 实现内容

- 设置为唯一工作区标签，记住分类，往返保留连接、终端输出、分屏和字体草稿。关闭后返回之前的位置；原会话已关闭则回到全部主机。
- 外观、终端、安全、同步、关于五类内容；三套主题小预览、字体保存按钮、真实终端预览和安全分组。
- 字体输入显示“尚未保存”；关闭提供保存、放弃和继续编辑。等待正在写入的操作，失败留在设置页；回退不会覆盖保存期间新输入的文本。
- 没有主密码时禁用应用锁定相关配置，说明系统锁屏保护和本机加密仍有效。高亮规则保存后立即更新已有终端。
- 同步配置、预览、多分支冲突、提交和备份恢复在同一页。切换分类保留进度；关闭未提交连接信息不联网；锁定清除密码及预览，并使旧授权失效。
- 按设置区实际宽度调整布局：宽窗口侧栏分类，窄窗口顶部选择器；设置行可以上下排列，页脚随文字增长，控件保持可点击尺寸。

实现主要位于 `settings_page.dart`、`settings_components.dart`、`sync_dialog.dart` 和 `workbench.dart`。

## 本轮验证

| 范围 | 结果 |
| --- | --- |
| 静态检查 | 无问题 |
| 完整测试 | 224 通过，79 因既有外部服务或平台条件跳过 |
| Linux 实际窗口 | 7 个场景通过，包括五类设置、三套主题、失败回退及旧工作台回归 |
| 设置布局 | 390×844、800×600、1440×900；字号18叠加系统文字130% |
| 生命周期 | 唯一标签、会话/分屏保留、后台终端焦点隔离、原会话关闭后的返回、锁定销毁 |
| 同步 | 隔离本地 WebDAV 服务，实际预览/冲突/提交/备份；多分支、配额迁移、敏感信息再认证、锁定中断 |
| Wayland 显示链路 | 隔离 niri 原生协议；150%→100%→125%→200%→150%；20次点击、5次键盘输入、Dart状态保留 |
| Linux release | 构建完成，散列与 Wayland 结果一致 |

真实窗口截图：[外观](../verification/settings-redesign/screenshots/new-settings-1440-appearance.png)、[安全](../verification/settings-redesign/screenshots/new-settings-1440-security.png)、[同步](../verification/settings-redesign/screenshots/new-settings-1440-sync.png)、[窄窗口](../verification/settings-redesign/screenshots/new-settings-390-appearance.png)、[放大文字](../verification/settings-redesign/screenshots/new-settings-800-text130.png)。

验证材料：[Wayland 结果](../verification/settings-redesign/wayland/result.json)、[构建来源散列](../verification/settings-redesign/source-manifest.json)。完整命令日志保存在 `.artideck/sdd/2026-11-27-settings-redesign-plan/`；可视报告与实际界面画板分别为 `verify/salp-settings-redesign` 和 `artboard/verify-salp-settings`。

## 尚未验证

本轮没有运行 Windows / Android 实机、跨不同倍率显示器移动、真实中文输入法候选框检查。中文显示、文本输入焦点和窄窗口布局已有覆盖，但不能代替上述设备检查。

Wayland 验证沿用整数缓冲区再由合成器缩放的现有实现；此次未修改 Flutter 引擎来提供原生分数倍率渲染。四档倍率的指针/键盘验证由原生显示探针完成，设置页布局则由实际 Linux 应用在上述逻辑尺寸渲染验证。

本轮未新增自动同步、S3、AI、翻译、监控、可配置快捷键或传输并发等功能。
