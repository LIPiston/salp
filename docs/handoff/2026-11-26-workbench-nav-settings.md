# 会话交接：工作台导航与设置增量（2026-11-26）

> 2026-11-27后续状态：用户已授权持续迭代，并明确要求“完成你手头的工作然后commit”。当前范围、验证与运行入口见[交接索引](README.md)。下文的禁止提交及未验收说明是当时的历史记录，不替代后续明确授权。

> ## 后续授权与续作（2026-11-26 晚间）
>
> 用户在新会话读取本文后明确要求：“你先进行完善和操作，我待会去晚自习了”。该指令授权了此后的本地完善；下方“只写交接”校正仍是上次会话的历史范围记录，不再阻止本次续作，也不等同于验收或提交授权。
>
> 本次已修复字体保存/重置失败时输入框未回退、键盘安全说明不显示、空主机树重复全局入口三处问题。最终 analyze EXIT 0；全量 `+205 ~79` EXIT 0；Linux/Xvfb 视觉 `+5` EXIT 0（17 张截图）；桌面 `+1` EXIT 0；diff 检查 EXIT 0。有一次组合验证进程被终止（143），日志保留，桌面单独复跑通过。
>
> **最新记录：[followup/VERIFY.md](../verification/workbench-nav-settings/followup/VERIFY.md)**。包含仅本次产品 diff、失败复现、前后截图、自审范围与未验证项。未提交、未推送、未发布；既有 dirty 文件仍保留。旧截图目录中 11 张图已在本次修复前基线复跑中刷新，其余旧日志仍按历史记录解释。
>
> Windows、真实 Android/Wayland/硬件与远端验收、设计稿完整浏览器 Check、完整历史 dirty diff 的独立审查仍不能据此宣称完成。

> ## ⚠ 本轮范围校正（2026-11-26）
>
> **用户本轮只要求写交接文档**，原话：“你只是需要写一个交接文档，待会我让别的agent干活”。产品实现由用户之后另行安排的 agent 执行。
>
> - 此前执行器在用户澄清前**已超出本轮范围**改动了产品源码、测试，并生成了规格、`VERIFY.md`、日志与截图；这些改动**未提交、未推送**，**用户并未要求、确认或验收**这些实现。
> - 本轮**没有回滚代码**：所有 dirty 变更原样保留在工作树，供后续 agent 审阅。现在**停止产品实现**。
> - 新 agent **不得**仅凭本 handoff 或 `VERIFY.md` 声称代码已获用户批准、已交付或已独立验证。应先读当前完整 dirty diff 与原始需求/截图，再由用户决定接着改、重做还是放弃；期间**保护原有 dirty changes**，不 reset/checkout/stage/commit/push/删除。
> - **独立 verifier 实际已运行并结束**，返回：`flutter analyze` EXIT 0；全量测试 EXIT 0（`+201`，79 跳过）；定向测试 EXIT 0（`+44`）；`git diff --check` EXIT 0；git tracking 检查 EXIT 1，原因是存在新建的未跟踪文件。
> - 上述独立结果**只证明运行时这组本地检查通过**，**不改变用户本轮只要交接文档的范围**，也**不表示用户批准实现或验收交付**。`VERIFY.md`、日志与截图中的其余命令输出仍是此前执行器自报并保留的记录。
> - 设计稿的浏览器级完整 Check 仍**未完成**（见 §6）。
> - 下文的“实现/验证”描述仅作为“执行器已尝试”的记录保留，**不代表用户认可的交付完成**。

## 1. 结论

执行器已尝试实现本次工作台增量；工作树存在未提交变更。**用户本轮只要求交接，暂勿将其视为交付完成。** 定向测试、全量测试、静态分析、Linux 桌面视觉运行均有此前执行器本轮自报并保留的输出（见 `docs/verification/workbench-nav-settings/VERIFY.md`）；其中 analyze、全量、定向与 `git diff --check` 已由独立 verifier 运行并返回结果（见文首校正段），视觉/桌面运行记录仍来自执行器自报。

- **未提交、未推送、未发布。**
- 工作树包含大量此前已有的未提交/未跟踪改动；**不要 reset/checkout/stage/commit/push/删除**。
- 本轮只新增/修改与导航、设置、外观直接相关的源码、测试和文档；未修改 `.ryugi/` 设计稿。
- 桌面 `verify_desktop.py` 出现一次原生 xdotool 输入超时失败，原样保留；同一命令随后复跑通过。该失败属于原生键盘注入时序波动，不是已证实的代码回归，见 VERIFY §5。

## 2. 来源优先级

1. **当前源码、本次增量规格、`docs/verification/workbench-nav-settings/VERIFY.md`**：本增量的最新事实。
2. `docs/verification/flutter-spike/PROGRESS.md`、`RESUME-2026-11-25.md`、`MANUAL-ACCEPTANCE.md`：最近一次 Flutter 全量证据，但多数早于本次未提交 diff；其中 132/79、127/68、129/68 等为历史值，**不是本轮结果**。
3. `docs/ryugi/specs/2026-11-23-salp-design.md`：已接受的 v1 范围、平台与安全约束，优先级高于旧实现稿。
4. 旧 Rust `.artideck/sdd/*`、旧 Rust 任务文档、旧 Codex Rust 交接：**历史路线，已被 Flutter 实现取代**，不得作为当前实现依据。
5. `.artideck/artifacts/artboard/.../next-plan.html`：设计/实施清单，仅作设计来源，不是源码。

## 3. 执行器本轮已尝试的变更（未提交、未经用户确认）

- `apps/salp/lib/core/appearance.dart`（新增）：外观预设与安全反序列化。
- `apps/salp/lib/core/repository.dart`：`appearance` notifier；加密 `_snapshot`/`_restore`；`syncEntries()` 未改。
- `apps/salp/lib/ui/app_theme.dart`（新增）：三套暗色 palette、UI 字号缩放与字体 fallback、共享终端样式。
- `apps/salp/lib/main.dart`：`SalpRepositoryApp` 单 `MaterialApp` + `ValueListenableBuilder`，保留 Workbench/会话身份。
- `apps/salp/lib/ui/workbench.dart`：80dp 可滚动 rail、桌面工具迁移、固定底部、安全说明 Focus、Drawer 保留、分组设置、外观/终端控件、epoch 保存守卫。
- `apps/salp/lib/ui/highlight_dialog.dart`：共用终端样式。
- 测试：新增 `appearance_repository_test.dart`、`appearance_theme_test.dart`、`settings_appearance_test.dart`；扩展 `workbench_md3e_test.dart`；桌面集成定位迁移到 rail tooltip。
- 证据：`docs/verification/workbench-nav-settings/{VERIFY.md,logs/,screenshots/}`。
- 规格：`docs/ryugi/specs/2026-11-26-workbench-nav-settings-delta.md`。

关键源码索引（优先读这些）：

| 文件 | 角色 |
|---|---|
| `apps/salp/lib/core/appearance.dart` | 预设、范围校验、JSON、等值 |
| `apps/salp/lib/core/repository.dart:51-52,107-119,169` | notifier、加密快照/恢复、`syncEntries()` 不变 |
| `apps/salp/lib/main.dart:31-48` | 单 `MaterialApp` + 主题 notifier |
| `apps/salp/lib/ui/app_theme.dart` | palette、TextTheme、终端样式 |
| `apps/salp/lib/ui/workbench.dart:875-1001` | 80dp rail、工具、固定底部、安全说明 |
| `apps/salp/lib/ui/workbench.dart:1743-2320` | 分组设置、外观/终端、epoch 保存守卫 |
| `apps/salp/test/settings_appearance_test.dart` | 边界、持久化、回滚、epoch |
| `apps/salp/test/workbench_md3e_test.dart` | rail/树/Drawer/短窗口/textScale |

## 4. 当前验证摘要（执行器自报；独立 verifier 结果见文首校正段）

下表命令与数字为执行器自报；独立 verifier 的定向测试计数为 `+44`，与本表定向集合的 `+17` 不同，二者以各自命令为准。

| 检查 | 结果 |
|---|---|
| `flutter analyze --no-pub` | EXIT 0，No issues found |
| 定向 `settings_appearance_test.dart` + `workbench_md3e_test.dart` | EXIT 0，`+17: All tests passed!` |
| 全量 `flutter test --no-pub --reporter expanded` | EXIT 0，`+201 ~79: All tests passed!` |
| `integration_test/md3e_visual_test.dart`（Linux/Xvfb） | EXIT 0，`+2: All tests passed!`，11 张截图 |
| `tool/verify_desktop.py` 首次 | EXIT 1，原生键盘注入未产生 marker（详见 VERIFY） |
| `tool/verify_desktop.py` 复跑 | EXIT 0，`+1: All tests passed!` |

历史基线（改动前本轮实测）为 `+186 ~79: All tests passed!`；**不要把历史 132/79 或 186/79 当作当前 diff 的证明**。

## 5. 证据边界

- 截图来自 Xvfb 下的真实 Flutter Linux 进程，但不是 Wayland、不是真实显示器；不能据此声称 Wayland 修复或真实桌面验收完成。
- `08/09` SFTP 截图是**断线 fixture / mock metadata**，不是真实远端会话。
- `desktop_flow` 使用 `fixture.invalid`、`/dev/salp-fixture-only`、本地 PTY 等 fixture；**协议 fixture 不等于真机/真实服务器**。
- **用户口述**其本机 SSH/SFTP 已通过；这是用户报告，不是本轮独立验证。本机历史日志另有 SSH/SFTP fixture/受控集成证据，但本轮未连接真实远端，二者必须分开表述。
- 串口实体设备、Windows、真实 Android 设备、login1/niri Wayland 锁屏仍未由本轮验证。
- 外部/此前 dirty 数据（如 `sftp_view.dart`、`key_inventory.dart`、`scripts_panel.dart`、既有 verification 产物）保持原样，未作为本轮成果认领。

## 6. 设计稿验证缺口

上轮独立 artifacts verifier 报告：

- 17 个 artboard 页面处于 ignored 状态；
- 结构检查 0 引用问题；
- 完整 Check 退出码 4，原因是浏览器未运行与 `W_MODULES`。

本轮未重跑该 Check，也未修改任何 artboard。**设计稿的浏览器级完整验收仍未完成**；设计样机通过不等于运行时通过。

## 7. 优先级与后续

P0（人类确认前不要合并/发布）：

1. 人工审阅完整 dirty diff，确认本增量没有夹带无关文件。
2. 在真实桌面窗口目视确认 rail、设置分组、三套预设、字体回退、键盘 tooltip。
3. 决定是否提交；提交/推送/发布均为人类独占授权。

P1：

1. 真实 Linux 桌面（非 Xvfb）复验 800×480、键盘遍历、系统字体差异。
2. Windows 与 Android 的对应外观/Drawer 复验；当前无本轮 Windows/Android 运行证据。
3. 复跑桌面集成时留意原生 xdotool 输入偶发超时；失败先保留原始日志再复跑，不要直接改断言。

P2：

1. 设计稿浏览器 Check 的浏览器/`W_MODULES` 阻塞。
2. 字体解析跨平台记录；不要宣称“已安装”。

人类独占授权：提交、推送、发布、签名、删除数据、修改许可证范围、外部 CI 写入、真实远端/硬件验收。

## 8. v1 接受项提醒

2026-11-23 设计仍是 v1 范围的权威来源。其已接受项包括：

- **Linux、Windows、Android 三个 v1 平台必须通过**；macOS/iOS 不阻塞也不得宣称支持。
- 主机密钥首次显式信任、密钥变更阻断；多跳逐跳校验；MCP/YOLO/自动重连不得绕过。
- 锁定/启动认证/敏感再认证/主密码恢复等安全边界。

本次工作台增量**没有实现、也没有验证**上述平台与协议验收项；不要把它扩展成 v1 完成声明。

## 9. 新会话提示（可直接使用）

> **先读文首“本轮范围校正”。** 用户本轮只要求交接，源码改动是执行器超出范围的尝试，用户未要求/确认/验收；是否继续实现由用户决定，不得把本 handoff 当作实现授权或验收结论。
>
> 先读 `docs/verification/workbench-nav-settings/VERIFY.md`（执行器自报；独立复核结果见文首）与 `docs/ryugi/specs/2026-11-26-workbench-nav-settings-delta.md`，再读当前源码 diff。保留所有未提交/未跟踪文件，不 reset/stage/commit/push，不改 `.ryugi/`。先复跑 `flutter analyze --no-pub` 与定向测试，再做真实桌面人工验收；若桌面原生输入超时，保留原始失败日志后复跑，不得删断言。历史 132/79、186/79 只能称 checkpoint 历史。
