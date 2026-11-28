# salp 工作台导航与设置增量规格（2026-11-26）

- **状态**：已在本地工作树实现并通过本轮列出的检查；**未提交、未推送、未发布**。
- **性质**：在已接受的 2026-11-23 v1 设计之内做 UI/本地偏好增量，不改变协议、安全边界或 v1 验收范围。
- **设计稿**：`.ryugi/artifacts/artboard/salp-md3e-workbench/pages/system/next-plan.html`（仅作为设计/实施清单，不是源码；该目录被忽略，见 §8）。
- **验证证据**：`docs/verification/workbench-nav-settings/VERIFY.md` 及同目录 `logs/`、`screenshots/`。

## 1. 范围

### 1.1 本次要做

1. 桌面工作台把全局工具从主机树底部迁入最左侧可滚动 `NavigationRail`。
2. Android/移动端保留 Drawer，所有全局动作仍以 `ListTile` 可达。
3. 设置从单页扩为分组面板：通用、外观、终端、安全、同步。
4. 新增仅本机、加密保存的外观偏好：三套暗色预设、界面字体与字号、终端字体与字号。
5. 为以上行为补测试、桌面运行证据、交接文档。

### 1.2 明确不做

- 不新增/修改 SSH、Mosh、Telnet、SFTP、RDP、VNC、WebDAV、MCP、串口协议逻辑。
- 不改变锁定、主密码、启动认证、敏感操作再认证、自动锁定的既有语义。
- 不下载字体、不打包字体、不宣称用户输入的字体已安装或一定可解析。
- 不把外观偏好加入 `syncEntries()`，不上传 WebDAV。
- 不修改 `.ryugi/` 设计稿，不把设计稿当作已实现源码。
- 不实现或宣称完成 2026-11-23 v1 设计的三个平台验收项；本次只做工作台增量。

## 2. 桌面 NavigationRail

要求：

- 宽度 80dp；固定在最左侧。
- 恰好 3 个目的页：主机、密钥、脚本；标签全显示。
- `NavigationRail.scrollable = true`。
- 中部工具（仅桌面）：本地终端、串口终端、新建主机、导入配置、MCP 代理；每项只出现一次。
- 固定底部：设置、锁定应用、安全说明。
- 工具按钮 44dp 命中区、20dp 图标。
- 安全说明可键盘聚焦，聚焦后可显示 Tooltip：已保存主机与活动会话分开呈现；凭据由系统安全存储保护。
- 短窗口下中部工具随 rail 滚动，底部设置/锁定/安全说明仍可见。
- 主机树区域不再重复“新建主机”、导入、终端等全局动作。

实现落点：`apps/salp/lib/ui/workbench.dart` 的 `navigationRail()` 与 `showDrawerActions` 分支。

## 3. Android / 窄屏 Drawer

- 宽度 < 760 时无 NavigationRail，保留 Drawer。
- Drawer 保留全部全局动作：本地终端（仅非 Android）、串口（仅非 Android）、新建主机、导入、MCP（仅非 Android）、设置、锁定、安全说明。
- 现有 Android 底部三目的页导航不变。
- 桌面测试定位改用 rail tooltip；移动测试继续使用 `ListTile`/文本定位，不删除原有断言。

## 4. 设置面板

容器：

- 桌面标称 900×650；视口不足时减去 48dp 边距，不溢出。
- 宽度 < 600 时全屏。
- 固定头部（标题/当前分组）与固定底部（保存状态/关闭），中间内容独立滚动。
- 分组：通用、外观、终端、安全、同步；桌面为侧栏，窄屏为横向 ChoiceChip。

必须保留的既有设置入口/行为：

- 主密码设置与验证。
- 启动认证开关。
- 敏感操作再认证。
- 自动锁定。
- 终端高亮。
- WebDAV 加密同步。
- 许可证/第三方组件入口。

外观分组：

- 三套暗色预设：石墨青绿（graphite-teal）、深岩天青（slate-azure）、暗夜琥珀（nocturne-amber）。
- 界面字体族（可空）与字号 12–18，默认 14。
- 终端字体族（可空）与字号 10–24，默认 14。
- 选择/步进后立即在运行中的界面与终端预览生效。
- 保存状态：已保存、正在保存、失败回退；失败时明确提示“未保存，已恢复上一值”。
- 重置只重置主题预设和两组字体/字号，不动安全、同步、主机、凭据。
- 自定义字体只作为请求值保存；界面明确写“无法确认系统能否解析；不可用则回退”，不得写“已安装/已生效”。

实现落点：`_SettingsState`、`_appearanceSection()`、`_terminalSection()`、`_fallbackNote`。

## 5. 外观数据与主题

- `apps/salp/lib/core/appearance.dart`：`AppearancePreset`、`AppearanceSettings`。
- 未知预设回退 graphite-teal；缺失/非数字/越界字号回退默认并夹在范围内；空白字体族视为未设置。
- `apps/salp/lib/core/repository.dart`：
  - `appearance` 为 `ValueNotifier<AppearanceSettings>`。
  - 仅真实 Repository 的 `_restore()` 在加密保险库读取/提交后发布。
  - `_snapshot()` 写入 `appearance`，随 `vault.salp` 加密保存。
  - `syncEntries()` **不变**，外观不进入同步条目。
  - 旧保险库缺少或含畸形 `appearance` 时安全回退。
- `apps/salp/lib/main.dart`：`SalpRepositoryApp` 用一个 `ValueListenableBuilder` 包住单个 `MaterialApp`，主题变化不重建 `Workbench`/会话/Navigator 身份。
- `apps/salp/lib/ui/app_theme.dart`：三套 `SalpPalette`；`salpTheme(appearance:)` 生成 dark `ColorScheme` 与 UI TextTheme；字体族配 fallback；`salpTerminalStyle` 给终端与高亮预览共用。
- `apps/salp/lib/ui/highlight_dialog.dart` 使用同一终端样式。

## 6. 保存与锁语义

- 设置对话框打开时捕获一次 `repository.epoch`。
- 每次外观保存携带该 authority；`Repository.update`/`checkAuthority` 在锁定或代次变化后拒绝。
- 被拒绝时：不写盘、不发布 notifier、不回写新偏好；界面回退到 Repository 最后已提交值并显示未保存。
- 只有真实加密提交完成，Repository 才更新 `appearance.value`；更新草稿不得通知监听者。
- 连续快速修改由 Repository 既有写队列串行化；过期保存不得覆盖更新保存的状态。
- 手动锁定、OS 锁、主密码流程沿用既有实现与测试。

## 7. 测试映射

- `test/appearance_repository_test.dart`：畸形/旧数据默认、加密持久化、`syncEntries` 排除、提交后才通知。
- `test/appearance_theme_test.dart`：三预设 token 差异、文本/输入边框可读性、UI 字体/字号缩放、终端样式与 fallback。
- `test/settings_appearance_test.dart`：900×650 边界、真实临时 Vault 中即时主题/持久化重开、800×600 无溢出、<600 全屏、字体 fallback 披露、写失败回滚、epoch 变化拒绝且零通知。
- `test/workbench_md3e_test.dart`：80dp/3 destinations、桌面工具唯一且树底部无重复、短窗口滚动与固定底部、安全说明可聚焦、390/窄屏 Drawer 与底部导航、textScale 1.3。
- 桌面/集成定位：`desktop_flow_test.dart`、`rdp_ui_flow_test.dart`、`vnc_ui_flow_test.dart`、`workbench_test.dart`、`sensitive_authentication_test.dart` 等改用 rail tooltip；移动用例保留 ListTile 定位。

## 8. 已知设计验证缺口

- `.ryugi/artifacts/` 被忽略，未纳入版本控制；本轮未修改其中任何文件。
- 上轮独立 verifier 记录：17 个 artboard 页面被忽略；结构检查 0 引用问题；完整 Check 退出码 4，原因是浏览器未运行与 `W_MODULES`。
- 因此设计稿的浏览器级完整校验仍未完成；本规格只引用其为设计来源，不声称已通过设计验收。

## 9. 优先级与人类独占事项

P0（合并/发布前必须）：

- 保持 `flutter analyze` 0 问题、普通测试 0 失败。
- 人工确认桌面 rail、设置分组、三套预设与字体回退在真实窗口中的观感。
- 提交前由人类审阅完整 dirty diff，区分本增量与既有未提交工作。

P1：

- 在真实 Linux 桌面（非 Xvfb）复验短窗口、键盘遍历、tooltip。
- 复验 Windows/Android 外观与 Drawer；当前只有 Linux 桌面运行截图和 Android 既有历史证据。

P2：

- 设计稿浏览器 Check 的 `W_MODULES`/浏览器未运行缺口。
- 字体解析的真实平台差异记录。

人类独占授权：提交、推送、发布、签名、删除数据、修改许可证范围、外部 CI 写入、真实远端/硬件验收。
