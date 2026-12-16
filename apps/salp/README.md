# salp · Flutter/Dart

## 工作台和仪表盘

使用标签栏中的仪表盘查看主机树、最近连接、会话和资源采样，也可进入分组轮播大屏。未启用采样、尚无数据的主机会显示状态未知。窗口较窄时可从仪表盘标题旁打开主机树，横向滚动标签栏可找到工作区菜单。

工作区菜单提供经典、主机优先、专注和极简布局。多层分屏可放大单个窗格，也可保存并手动恢复布局。恢复时连接保持断开。设置页可切换 Nord、Dracula、Gruvbox、Tokyo Night、Catppuccin 等配色。

- 主机库支持全局和分组默认值，主机可逐项继承或覆盖协议、端口和用户名。批量移动、调整标签和 JSON 导入都可以先预览。主机配置导出不包含密码和私钥。
- 脚本库支持分组、说明、参数、导入和导出。终端片段里的宏只录制专用编辑框的输入。回放前可查看编辑键与回车，确认后发送给当前会话。
- SSH 会话的状态面板提供历史曲线、磁盘读写、温度和 NVIDIA GPU 使用率，具体取决于远端可用指标。阈值告警依赖可见面板的采样。告警中心可配置主机、桌面通知、Webhook 和冷却时间。容器页使用远端账户已有的 Docker 或 Podman 权限查看日志、统计和控制启停。已有 `io.salp.owner` 标签时还会核对远端 UID。
- SFTP 支持文本编辑、冲突检查、回收站和跨会话传输。文本编辑上限为 1 MiB，保存需要服务器支持原子替换。任务中心汇总打开的 SFTP 队列，可跳转和取消任务。
- 本地与 SFTP 的 PDF、音视频预览上限为 32 MiB。Linux 使用 `pdftoppm` 和 `ffplay`，macOS 使用 Quick Look。远程文件窗口通过 `curl` 访问 FTP 和 WebDAV，通过 POSIX 系统上的 `smbclient` 访问 SMB。


正式重建入口为此目录，目标是 Linux、Windows、Android。旧 Rust 源码保留作历史参考，不参与这里的构建。当前仍在开发，平台编译、真实协议测试和设备运行是不同层级的证据；完整状态见 [PROGRESS](../../docs/verification/flutter-spike/PROGRESS.md)。

## 环境与运行

当前验证版本：Flutter 3.50.1、Dart 3.14.0。`tool/run.py` 默认复用 `~/.local/share/salp-flutter-spike` 中的隔离工具与 pub 缓存，可通过 `SALP_TOOLCHAIN` 指定；没有隔离工具时使用 PATH 中的 Flutter。Linux 需要 GTK3、Wayland client、libsecret、CMake、Ninja、C/C++ 编译器，RDP 使用 FreeRDP 3 / WinPR 3，串口使用 libserialport。运行时需要解锁的 Secret Service；无法取得保险库密钥时不会创建明文替代文件。

在仓库根目录运行：

```sh
python3 apps/salp/tool/run.py flutter pub get
python3 apps/salp/tool/run.py flutter run -d linux
python3 apps/salp/tool/run.py flutter analyze --no-pub
python3 apps/salp/tool/run.py flutter test --no-pub
python3 apps/salp/tool/verify_ssh.py
dbus-run-session -- xvfb-run -a -s "-screen 0 1280x844x24" python3 apps/salp/tool/verify_desktop.py
python3 apps/salp/tool/measure.py linux-release python3 tool/run.py flutter build linux --release
```

Linux 产物 `build/linux/x64/release/bundle/` 需要整个目录。它动态链接本机 GTK、Secret Service 和 FreeRDP 依赖，并非独立静态可执行文件。

## 日常工作台与文件管理

主机库支持分组与组合搜索。单击主机选择并查看详情，双击、Enter 或“连接”建立会话；编辑和菜单不会触发连接。主页的新建连接把地址预填入未保存草稿，保存或保存并连接前不会联网。`Ctrl+Shift+K` 切换会话／主机，终端内 `Ctrl+Shift+F` 查找缓冲区文字，`Ctrl+PageUp/PageDown` 切换工作区标签。断线后点“重新连接”在原标签恢复，保留纯文本记录，不自动重放输入。

分屏中，标签和状态栏跟随当前操作窗格，点击已显示的标签只切换焦点，不交换两侧位置。缩窄窗口临时保留当前会话，放宽恢复原布局；手动收起分屏、关闭另一侧或关闭设置后可继续原会话。本地终端按本次工作台递增编号，关闭后不重新编号。说明见 [分屏与会话定位](../../docs/ryugi/specs/2026-11-27-split-session.md)，验证与运行包见 [分屏交接](../../docs/handoff/2026-11-27-split-session.md)。回归入口：`flutter test test/split_session_test.dart`；Linux原生入口：`python3 tool/verify_terminal_input.py integration_test/split_session_visual_test.dart`。

终端使用 `Ctrl+Shift+C` 复制所选、`Ctrl+Shift+V` 粘贴、`Ctrl+Shift+A` 全选当前输出和滚动历史；普通 `Ctrl+A/C/V` 交给shell。`Shift+Insert` 也可粘贴普通剪贴板（不是Linux Primary Selection）。右键菜单与会话工具提供相同入口。工具栏或菜单粘贴后恢复对应终端焦点；锁定、断线、关闭、打开弹窗或切换窗格会取消尚未返回的剪贴板读取，全选不包含末尾未填充的空单元格。

终端输入回归入口为 `flutter test test/terminal_input_test.dart`；真实剪贴板与独立Bash的Linux原生检查为 `python3 tool/verify_terminal_input.py`。范围与官方参考见 [终端选择、剪贴板和焦点](../../docs/ryugi/specs/2026-11-27-terminal-input.md)，运行包与验证见 [终端输入交接](../../docs/handoff/2026-11-27-terminal-input.md)。

主机菜单的“复制配置”先打开草稿，复用连接与认证信息，保存后生成独立主机；复制与编辑遵循同一敏感凭据认证设置。分组既能手动填写，也能选择已有分组。协议切换会更新默认端口，保留自定义端口；无效字段在输入框旁提示，有修改的草稿关闭前会确认。失效跳板可以移除，跳板候选仅包含 SSH／Mosh 主机。

分组用 `/` 表示层级，例如 `生产/Web/API`。主机库展示子分组入口与包含下级主机的总数，点击父组同时查看直属及所有下级主机，使用面包屑返回上级或“全部分组”返回全库。可从空保险库或任意有效路径创建空分组；当前分组可改名或移动到其他父组，保存时在同一加密事务中更新其所有子分组及后代主机路径，不会改动相邻前缀分组或主机凭据。名称区分大小写，按完整路径段匹配，禁止空段、首尾空格、`.`、`..` 和控制字符；编辑器可选择已有或空分组。已有 `Host.group` 字符串继续原样读写；新建的独立分组路径作为可选保险库字段加密保存并纳入同步，旧版缺少此字段时按空分组清单读取，无需迁移。含空路径段、首尾空格段、`.` 或 `..` 的旧标签仍作为完整字面名称显示，不自动改名，也不显示不可用的路径编辑入口。空字符串仍代表“未分组”，与可保存的空分组不同。当前不支持删除分组、一次选择多个不相关分组批量改名或凭据继承。回归入口：`flutter test test/host_group_management_test.dart test/host_groups_test.dart test/host_overview_test.dart test/host_editor_test.dart`；Linux 原生入口：`flutter test -d linux integration_test/host_groups_visual_test.dart integration_test/host_tags_visual_test.dart`。原生流程覆盖本机同步记录应用，不替代远端 WebDAV 传输验证。

主机可添加跨分组标签（编辑器中用中英文逗号分隔，或选择已有标签）。标签去除首尾空格、忽略大小写重复，每台主机最多20个、每个40个Unicode码点；旧保险库没有标签时按空列表读取。主机卡片和详情展示标签，搜索、快速切换及SFTP主机选择均可按标签定位。标签筛选支持多选且同时匹配，可与分组和搜索叠加；“清除筛选”清除标签和搜索并保留当前分组，“全部分组”只改变浏览范围并保留标签与搜索。窄窗口横向滚动标签行，不会因筛选建立连接。标签随主机配置加密保存、备份和同步，复制主机时保留。标签原生检查入口：`flutter test -d linux integration_test/host_tags_visual_test.dart`；只验证本机同步记录应用与重载，不替代远端WebDAV传输验证。

主机编辑回归入口为 `flutter test test/host_editor_test.dart test/sensitive_authentication_test.dart`；原生界面入口为 `integration_test/host_management_visual_test.dart`。范围见 [主机编辑与复制配置](../../docs/ryugi/specs/2026-11-27-host-management.md)，运行包与验证结果见 [主机管理交接](../../docs/handoff/2026-11-27-host-management.md)。

从主机菜单选择“打开文件传输”，或在 SSH 终端工具栏打开独立 SFTP 标签。桌面使用本地／远端双栏，窄窗口切换单面板；Android 继续使用系统文档选择器。本地目录异步读取、不跟随符号链接；上传和下载使用操作开始时的目标目录。点击路径可输入绝对／相对目录；支持历史前后导航、上级、初始目录、刷新。单击选择、双击目录进入，目录和符号链接不加入传输选择；换目录清空选择，刷新保留仍存在的已选文件。

传输队列显示容量和状态，失败项可查看原因并手动重试，“清除已完成记录”只整理界面记录。重名文件保留原文件，可选跳过或保留双方。短窗口将操作收进浏览菜单，完整错误信息仍可展开查看。

文件会话保留筛选、排序、隐藏文件选项、勾选、列表滚动及队列收起状态，切换总览、设置和其他标签后可继续浏览。刷新核对选择，换目录回到顶部；锁定和关闭会话清理临时浏览状态，这些内容不写入磁盘设置。

桌面 SFTP 的浏览菜单提供“文件关联”，按扩展名配置本地应用路径和启动参数，支持大小写无关及 `.tar.gz` 等最长复合扩展名。参数每行一个，独立一行的 `{file}` 替换为文件路径，未填写则追加路径；空格按字面保留，无需 Shell 引号。规则保存在本机加密保险库，不参加同步。文件的“打开”、双击及 Enter 使用匹配应用；没有匹配规则时继续文本预览，菜单也保留显式“文本预览”。

打开关联的远端文件会先完整下载到当前本地目录，重名时继续选择跳过或保留双方，再将实际保存路径交给应用。应用启动失败会单独提示，已下载文件保留，传输仍显示已完成；外部编辑不会自动上传。程序启动最多等待一秒以捕获即时失败，不持续监测编辑器后续退出。Android 不提供本地程序关联。回归入口为 `test/file_association_test.dart`、`test/file_association_dialog_test.dart`、`test/sftp_file_association_test.dart`；真实 SSH 下载回调入口为 `tool/verify_ssh.py test/sftp_browser_test.dart`，Linux 原生界面与实际程序启动入口为 `tool/verify_ssh.py -d linux integration_test/file_associations_visual_test.dart`。

文件页内：`Ctrl+L` 转到目录，`Ctrl+F` 筛选，`F5` / `Ctrl+R` 刷新，`Alt+←/→` 后退／前进，`Alt+↑` 上级目录。`Esc` 清空筛选，再按一次返回文件区。短窗口用筛选弹窗；弹窗打开时不会触发后台目录操作，输入框保留文字编辑快捷键。浏览菜单提供完整说明。

持续迭代计划见 [工作台路线](../../docs/ryugi/2026-11-27-workbench-roadmap.md)，本轮功能与验证见 [文件管理交接](../../docs/handoff/2026-11-27-sftp-browser.md)。原生界面验证入口为 `integration_test/sftp_browser_visual_test.dart`，使用 `tool/verify_ssh.py -d linux` 提供临时回环服务；不要将验证程序指向真实保险库。

状态保持与键盘操作另见 [连续使用交接](../../docs/handoff/2026-11-27-sftp-continuity.md)，原生验证入口为 `integration_test/sftp_continuity_visual_test.dart`。

SFTP 断线后保留原目录快照，在当前标签点击“重新连接”可恢复连接并重新读取目录。恢复期间禁用文件操作；原目录不可读时，可用路径输入或初始目录继续导航。未完成的传输保留为失败记录，只有手动重试才会重新开始，不提供断点续传。旧文件选择器和冲突弹窗不会跨连接继续执行。主机连接目标或跳板链改变后，需要从主机总览重新打开文件传输。

恢复检查入口为 `tool/verify_ssh.py test/sftp_reconnect_test.dart test/sftp_lifecycle_test.dart`；原生界面入口为 `integration_test/sftp_reconnect_visual_test.dart`。本轮记录见 [文件连接恢复交接](../../docs/handoff/2026-11-27-sftp-reconnect.md)。

## 工作台重整

“主机库”和“主页”固定在全宽标签条前端且不可关闭，启动进入主机库；同一分屏组共用一个标签。经典布局的资源导航只在主机库显示，终端、SFTP 和设置不占用这列空间。主机库包含主机、密钥引用、已保存和运行中的端口转发、脚本、本机已知主机和加密日志；导入在主机页，本地终端与串口在主页。设置保留自己的分类栏和搜索，MCP 服务与客户端管理位于设置。主机编辑草稿跨标签和宽窄布局保持，取消或更换脏草稿前确认。

保留“Termius 蓝灰”预设，已有保险库的主题、字体和背景不覆盖。完整范围见 [Termius × Material 3 实施设计](../../docs/ryugi/specs/2026-11-30-termius-ui-design.md)。

“设置 → 外观 → 界面主题”支持浅色、深色和跟随系统，内置预设提供对应明暗界面配色，可导入和导出 JSON 配色，新建保险库默认使用炭黑橙。模式保存在本机加密保险库，不参加同步；旧配置继续使用深色。切换即时生效并保留工作区和已连接会话，终端保持独立深色预设及 ANSI 色。回归入口为 `flutter test test/theme_mode_test.dart test/appearance_theme_test.dart test/appearance_repository_test.dart`；Linux 原生入口为 `dbus-run-session -- python3 tool/verify_terminal_input.py integration_test/theme_mode_visual_test.dart`。系统亮度验证使用测试接口注入，尚未驱动真实桌面系统设置。

界面提供中文和英文，默认跟随系统语言（其他语言回退英文）；可在“设置 → 外观”手动选择。语言偏好仅保存在本机，切换语言保留已连接会话和未保存草稿。用户数据、终端及远端原始输出保持原样。

语言资源独立存放在本应用的 `l10n/` 目录：`app_en.arb` 是英文模板，`app_zh.arb` 是中文翻译。修改文案时编辑对应 ARB 文件，并保持消息键、占位符和复数规则一致；在仓库根目录运行 `python3 apps/salp/tool/run.py flutter gen-l10n`，按 `l10n.yaml` 配置重新生成 `lib/l10n/app_localizations*.dart`，连同资源修改一起提交。`lib/l10n/localization.dart` 提供界面和核心代码使用的统一入口，生成的 Dart 文件不应手动编辑。语言切换与回退的回归入口为 `python3 apps/salp/tool/run.py flutter test --no-pub test/localization_test.dart`。

外观支持系统字体列表、本机图片及HTTP/HTTPS背景URL；图片明确应用后下载到本机缓存。主机探测默认关闭，启用后底栏跟随当前窗格显示CPU、内存、网络；默认5分钟，低于60秒保持SSH，失败暂停等手动重试。MCP执行记录使用带客户端名称的字符框，原始协议输出保持独立。

完整行为、批注处理、测试与平台边界见[工作台重整交接](../../docs/handoff/2026-11-27-workspace-refresh.md)。Linux隔离原生验证入口：`python3 tool/verify_workspace_refresh.py`。

“设置 → 快捷键”集中列出当前实现的工作区、终端、文件页、主机页和命令面板键位，可按操作、按键、平台及生效界面搜索/筛选。PC 与 Apple 键位分开展示；可重映射的操作支持录制、冲突检测和恢复默认值。终端和文字输入框保留自身按键规则，普通 `Ctrl+A/C/V` 不被工作区拦截。回归入口为 `flutter test test/settings_shortcuts_test.dart test/terminal_input_test.dart test/terminal_search_test.dart test/sftp_keyboard_test.dart`；真实 Linux 设置与终端键盘流程为 `flutter test -d linux integration_test/shortcuts_visual_test.dart`。

“设置 → 终端”提供本机 Shell History 导入与可选补全。选择 Bash 或 Zsh 历史文件后，最多读取 2 MiB、保留最近 1,000 条唯一命令；历史保存在本机加密保险库，不会读取远端 shell 文件，也不会同步。启用后在已连接终端按 `Ctrl+Space`，输入前缀并明确选择候选，只补入候选剩余部分、不发送回车。自动重连默认关闭，仅适用于曾成功连接的 SSH/Mosh，会按 2/4/8/16/30 秒退避、最多尝试 5 次；锁定或关闭会话会取消重试。SSH 与 Mosh 自动重连均已通过临时 OpenSSH 服务的真实 Linux 流程；SSH 使用 TCP gate 断线，Mosh 使用服务端协议关闭来模拟会话中断，Mosh 网络漫游仍未验证。终端仿真类型目前配置 SSH PTY；复制所选、右键粘贴、响铃和粗体亮色也可分别设置。回归入口为 `flutter test test/terminal_settings_test.dart test/shell_history_test.dart test/auto_reconnect_policy_test.dart test/terminal_input_test.dart test/workbench_test.dart`；Linux 原生设置与本地终端流程为 `dbus-run-session -- python3 tool/verify_terminal_input.py integration_test/terminal_settings_visual_test.dart`，真实 SSH/Mosh 自动重连流程为 `tool/verify_ssh.py -d linux integration_test/auto_reconnect_visual_test.dart`。两种原生流程均使用临时保险库和测试服务，不连接用户主机。

## 已保存的端口转发

主机库 → 端口转发 → 新建转发，按“类型 → 名称与 SSH 主机 → 端口与目标 → 确认”四步创建本地、远程或动态 SOCKS5 规则。每步校验当前字段，返回上一步、切换资源或窗口宽度保留草稿；也可“跳过向导”使用完整表单，并从表单重新打开向导。已有规则默认直接编辑，运行中需先停止。

本地转发的目标从 SSH 主机访问，远程转发的目标从本机访问；动态 SOCKS5 不需要固定目标。确认页显示实际选择的主机与端点。规则加密写入本机保险库，不包含凭据副本，也不参加 WebDAV 同步。保存和重新加载都不会自动建立连接；点击卡片的启动按钮才运行。监听端口可用 `0` 自动分配，运行时卡片显示实际端口；监听地址保持 `127.0.0.1`（远程模式监听在 SSH 主机上）。

启动时复用同一配置的已连接 SSH 标签；没有可用会话时新建 SSH 标签，沿用原有主机密钥验证、认证及跳板链。停止后可编辑并再次启动；关闭来源标签或 SSH 会话退出会停止其规则隧道。运行中的规则需先停止再编辑或删除。删除主机不会删除规则，需重新选择有效的 SSH 主机。旧的临时隧道工具保留在“运行中的隧道”入口中。

回归测试：`test/forwarding_rule_test.dart`、`test/forwarding_editor_test.dart`、`test/forwarding_starter_test.dart`。原生界面与真实 SSH 三种转发验证：`tool/verify_ssh.py -d linux integration_test/forwarding_rules_visual_test.dart`（Linux 无桌面环境时用 `dbus-run-session -- xvfb-run -a` 包装）。测试使用临时保险库和回环 SSH 服务，不连接用户主机。

## 独立 SSH 密钥库

主机库 → 密钥 → 生成密钥对，在侧栏填写名称、选择 Ed25519（默认）或 RSA 3072，并可填写私钥加密口令，点击“生成并保存”。密钥在本机后台生成并加密写入保险库；填写口令时，OpenSSH 私钥文件本身也使用该口令加密。保存后可直接“复制公钥”，再将其添加到服务器的 `authorized_keys`；不会自动修改服务器。当前没有证书或 FIDO2 注册功能。

已有私钥仍可通过“新建密钥”粘贴或“从文件导入密钥”读取，并填写其解密口令。单个 UTF-8 文件最多 1 MiB；保存前在后台解析验证，卡片只显示名称、类型、公钥指纹和引用数。保存的私钥与口令不自动回填到编辑框：仅改名称可直接保存，填写替换私钥时需同时填写新私钥的口令。

在主机编辑页的“已保存的 SSH 密钥”中选择密钥，多个 SSH/Mosh 主机可引用同一密钥 ID，不保存私钥副本。SSH 连接、跳板链、SFTP、探测及转发连接复用此解析入口。仍被主机引用的密钥不能删除，需先在各主机中取消或更换引用；替换密钥只影响之后的认证，不会修改已经连接的会话。原有内嵌私钥/Agent 保留在“主机凭据”兼容入口，不自动迁移。

密钥在本机保险库中加密保存；启用 WebDAV 保险库同步时，同步快照包含 `key:<id>` 记录和主机引用，合并及恢复拒绝悬空引用。旧版本不认识密钥记录，请先更新所有同步客户端。删除仅移除当前记录，同步历史与备份仍可能保留旧版本。敏感编辑沿用凭据编辑授权；锁定、授权策略变更和过期编辑会阻止提交。

检查入口：`test/ssh_key_library_test.dart`、`test/key_library_ui_test.dart`；原生真实密钥认证：`tool/verify_ssh.py -d linux integration_test/key_library_visual_test.dart`。测试仅提供文件选择器的选中文件结果；实际读取、加密 PEM 解析、保险库持久化及两个主机的 SSH 认证均使用临时文件与回环服务。

密钥生成的原生流程：`tool/verify_ssh.py -d linux integration_test/key_generation_visual_test.dart`，通过实际界面生成两种密钥、读取系统剪贴板、由 OpenSSH 检查口令/公钥/指纹，再重载保险库并通过主机引用连接回环 SSH 服务。测试仅将公钥添加到临时服务，不访问用户主机或保险库。

## 已知主机信任导入与导出

主机库 → 已知主机 → 导入，选择 UTF-8 OpenSSH `known_hosts` 文件。文件最多 2 MiB、20,000 行和 10,000 个候选密钥；预览显示可识别的字面主机名/IP、端口、算法和 SHA256 指纹。注释、重复项、哈希主机名、通配/否定模式、证书授权行及无效密钥会列出跳过原因，不会被改写成字面信任。每个端点一次只能选择一个密钥；已有不同指纹时，必须在单独确认中明确替换。预览期间如果信任记录或授权状态变化，整批写入会拒绝且不会部分导入。

列表的“导出 known_hosts”导出本机全部记录；搜索后改为“导出筛选结果”，详情页可单独导出当前主机。导出沿用凭据编辑敏感授权，预览显示可导出与跳过的数量，保存前再次检查授权和受信记录是否变化。文件为 OpenSSH 可读取的主机名、端口和完整公钥，不含私钥；没有可用公钥时不允许保存空文件。保存取消不修改信任，失败后可重试。

信任指纹和公钥保存在当前本机加密保险库中，不参加同步，也不会更改已建立的 SSH 会话。新导入的公钥直接保留；旧版仅有指纹的记录会在成功 SSH 连接、确认公钥仍匹配当前受信指纹后补存。导出会跳过缺失、损坏或与受信指纹不符的公钥，并提示重新连接验证或导入已核验的公钥。导入仅固定服务器公钥，不会自动验证网络上的服务器身份；确认前请通过可信渠道核对指纹。实现限制：目前不支持哈希主机名匹配、证书/FIDO2 密钥或一个端点并存多个受信公钥。

目标测试：`test/known_hosts_import_test.dart`、`test/known_hosts_repository_test.dart`、`test/known_hosts_page_test.dart`、`test/host_keys_test.dart`；Linux 原生流程：`tool/verify_ssh.py -d linux integration_test/known_hosts_visual_test.dart`，覆盖真实文件导入、替换确认、加密重载、Ed25519/RSA-SHA2 SSH 信任、三种算法公钥导出后的 OpenSSH 核验、重新导入连接、旧记录重连补存，以及中英文 390/1280 宽度。原生测试替代文件选择器的选中文件结果和保存目标；临时文件字节读写、指纹核验、加密保险库和 SSH 连接均真实执行，未驱动真实系统保存窗口。

## 脚本卡片与编辑

主机库 → 脚本可按名称搜索，点击卡片打开编辑；“新建脚本”打开空白草稿。宽窗口使用 340px 侧栏，窄窗口使用全页编辑；切换资源页、语言和窗口宽度会保留当前草稿。关闭、返回、新建或切换另一脚本前，未保存内容会要求确认丢弃。

名称不可为空，正文按 UTF-8 计算最多 64 KiB。保存沿用加密保险库事务；改名会移动原记录，同名目标拒绝覆盖。预览后记录已变更、锁定代次变化或磁盘写入失败时，保留草稿及最后提交的数据。删除需要确认，始终删除当前选中的原记录。脚本继续以 `snippet:<名称>` 参加既有加密同步快照。

粘贴前必须明确选择一个仍然可用的已连接终端，不根据标签顺序自动选择，也不会自动追加回车。**正文自带换行仍可能触发 Shell 执行**，请先核对内容与目标。当前没有多主机批量执行、计划任务或独立说明字段。

验证入口：`test/scripts_panel_test.dart`、`test/workbench_test.dart`；Linux 真实界面与两个 SSH 终端：`tool/verify_ssh.py -d linux integration_test/scripts_visual_test.dart`。原生流程验证草稿、加密重载、改名和删除，以及只向所选终端粘贴；无换行命令须另行发送回车后才产生远端文件。

## 会话日志列表

主机库 → 日志按时间、SSH 用户、主机/会话及记录状态展示本机日志，可搜索名称、地址、用户名、文件名或本地备注，并按今天、最近 7 天、最近 30 天筛选。切换资源页或窗口宽度保留当前筛选；“刷新日志”重新读取文件与记录状态。宽窗口使用紧凑表格，窄窗口使用分行记录；“日志设置”继续控制自动记录、保留期、容量和正文脱敏。日志可用书签标记为 Saved，并通过“仅已保存”筛选；打开日志默认进入可读终端文本视图，处理 ANSI 颜色/光标控制、进度覆盖和非显示控制字符串；可切换“原始记录”核对原文，或“时间回放”按加密记录中的时间戳查看输出。导出仍为解密原始正文，不包含界面显示的时间戳。

时间回放支持播放／暂停、拖动定位、回到开头以及 0.5×、1×、2×、4× 速度；切换到终端或应用进入后台时暂停，切换视图后从开头重新打开。每个文件从首条记录计时（旧日志为首条输出，新日志可能为尺寸事件），系统时钟倒退时保留原记录顺序并钳在上一帧时间，不排序、不改写历史日志。空日志或缺少有效时间戳时提示使用静态视图；只有一个时刻的日志可阅读，但禁用播放和定位。正文脱敏可能在完整行或刷新时才生成记录，因此回放依据保存时刻，不保证原始网络分块时间。

时间回放使用只读终端呈现 ANSI 16 色、256 色及 RGB 前景／背景样式，沿用当前终端配色和字体；新记录将终端列数、行数及尺寸变化保存在加密日志中。向后定位会重建当时的颜色和尺寸，空间不足时横纵滚动而不改变记录的列数与行数。每个滚动文件的输出都携带尺寸，可独立回放；尺寸事件不刷新尚未完成的正文脱敏缓冲，不进入原始正文视图或导出。有效尺寸范围为 2–1,000 列、1–500 行；无效尺寸忽略，旧日志默认 120 × 40。可读文本视图仍采用 120 列的纯文本快照；两种视图均只保留最近 10,000 屏幕行，不记录键盘输入事件。日志中的标题、剪贴板等非显示控制字符串不会执行或显示，原始记录和导出保留原字节。

新日志将开始记录时的会话标题、主机、SSH 用户、端点和时间写入加密首记录，每个滚动文件都携带相同快照；没有明文索引，也不参加同步。后续编辑主机不会改写历史信息。旧日志没有这些字段，显示为“历史日志”，日期沿用文件修改时间。损坏的首记录显示“信息不可读”，不隐藏其余日志；正文读取仍会报告截断或解密错误。

查看、书签、备注和导出沿用日志敏感授权，删除需确认，正在记录的文件不可删除。本地备注最多 2,000 个字符，支持编辑、取消、清空、搜索和删除时清理；备注只保存在当前本机加密保险库，不参加同步，不改写原始日志或导出正文。Saved 书签仅保存在当前本机加密保险库，不参加同步；删除日志会同时移除对应书签和备注。导出的文件由用户在系统保存位置选择，正文可能含原始机密；正文脱敏规则不会回写旧文件，连接信息快照也不经过正文正则替换。账户归属和跨设备协作备注仍未实现。

验证入口：`test/session_log_test.dart`、`test/session_log_failure_test.dart`、`test/log_text_test.dart`、`test/log_replay_test.dart`、`test/log_replay_view_test.dart`、`test/logs_panel_test.dart`、`test/log_comments_test.dart`、`test/log_settings_test.dart`。Linux 真实 SSH 与界面流程 `tool/verify_ssh.py -d linux integration_test/logs_visual_test.dart` 覆盖可读/原始切换、书签、筛选和备注；`tool/verify_ssh.py -d linux integration_test/log_replay_visual_test.dart` 录制真实分时 SSH 输出，覆盖 ANSI 颜色、尺寸变化与向后恢复、加密重读、播放暂停、定位、倍速、末尾、重置、隐藏暂停、中英文宽窄窗口，以及精确导出和原文件不变。Saved/导出/备注组件回归覆盖本机加密持久化、同步排除、精确原始正文/文件名/MIME、导出失败提示和写入失败后的输入保留；日志解析回归覆盖控制序列和任意加密记录分块边界。可读预览跳过颜色样式指令；两种预览均跳过参数超过 10,000 的异常终端操作，彩色回放还跳过不完整或越界的扩展颜色参数。原始记录和导出保留这些字节。真实系统保存窗口未在这些测试中驱动。MCP 审计继续采用原格式，不包含命令正文、文件路径、输出或密钥，且不提供会话备注或回放入口。

## Android arm64

复用 Android SDK 36、NDK 28.2.13676358，最低 Android API 24。原生 FreeRDP/OpenSSL 构建需要现有 CMake、Ninja、Make、Perl，脚本不会安装系统包：

```sh
python3 apps/salp/tool/build_android_rdp.py
python3 apps/salp/tool/measure.py android-arm64 python3 tool/run.py flutter build apk --release --target-platform android-arm64
python3 apps/salp/tool/storage.py
# 已启动独立模拟器时，可运行：
python3 apps/salp/tool/verify_android.py --serial emulator-5580
python3 apps/salp/tool/verify_android_saf.py --serial emulator-5580
python3 apps/salp/tool/verify_android_lock.py --serial emulator-5580
```

原生脚本下载固定版本、验证 SHA-256、用两个作业编译并裁剪动态库，输出 `android/app/src/main/jniLibs/arm64-v8a/`。编译缓存、源码与压缩包均复用隔离目录；脚本支持 `--jobs` 和 `--rebuild-openssl`。源码哈希及产物清单见 [native/android-sources.json](native/android-sources.json)。三个库按 16 KiB 页面对齐，OpenSSL 静态链接，未启用设备/音视频重定向。

APK 为 `build/app/outputs/flutter-apk/app-release.apk`，当前使用开发签名。已在 Android36 模拟器通过 arm64转译验证凭据重启保存、RDP证书/画面/键盘/触控、SAF实际文档流与进程死亡恢复、系统锁屏。真实Android设备、第三方文档提供器和Windows/xrdp认证仍待完成，不能当成发布验收。Windows CI 已完成原生构建和运行检查，下载见下节。

## Windows x64（GitHub Actions）

仓库推送到 GitHub 后，`.github/workflows/windows.yml` 会在 Flutter 项目变更时运行，也可在 Actions 手动触发。使用 windows-2022 runner，固定 Flutter 3.50.1、vcpkg 提交及原生源码哈希，不需要在你的 Windows 系统安装开发环境。工作流先跑静态分析/测试，再进行原生凭据与PowerShell终端流程，最后构建正式入口并检查便携目录的 DLL 加载和首帧窗口。

已验证的[第11次构建及产物](https://github.com/LIPiston/salp/actions/runs/45573103317)提供约19.2MB ZIP、解压约45.3MB（包括许可和源码），包含 Windows OpenSSH agent 支持。

成功后下载 `salp-windows-x64-<运行编号>` artifact，解压其中 ZIP 并保留整个目录，运行 `salp.exe`。开发包未签名；`build-info.json` 记录工具/依赖版本与目录体积，`windows-smoke.json` 记录原生加载和启动检查。日志 artifact 保留14天。Windows OpenSSH agent 使用本机命名管道，真实系统签名及超时/锁定取消检查已通过；系统锁屏、实际RDP服务端和硬件仍需后续运行验证。

`tool/build_windows.ps1` 是同一构建入口：Windows 本机构建需要 Visual Studio 2022 C++ 桌面组件、Flutter、Git、Python 和固定版本 vcpkg；工作流提供这些依赖。FreeRDP/WinPR 使用 vcpkg 的3.32.2版本，与Linux/Android当前3.33.1不同，核心API相同但Windows互通仍待CI与实机证明。串口库0.1.2源码和所有原生许可、当前应用源码归档随开发包分发。

工作流已通过 actionlint 和 PowerShell 解析检查，Windows的最新构建结果以仓库Actions为准。已验证构建b8d310c：74普通测试通过/29条件跳过，随后独立Windows agent6项通过；原生凭据与PowerShell流程、Release便携DLL加载和窗口首帧通过。系统锁屏、实体串口、实际Windows/xrdp远端认证仍待验证。

## 桌面 MCP

从“设置 → MCP”启动代理，默认监听127.0.0.1:7789，端口填0为系统随机分配；非回环监听需确认明文风险，通配绑定必须填写实际访问主机名/IP。Host头由监听地址与实际端口自动推导；请求带Origin时须精确匹配由同一推导得到的允许来源，不再单独配置Origin允许列表。密钥仅放Authorization请求头。

“设置 → MCP → 系统锁屏时保持 MCP 可用”默认关闭，变更时按 MCP 配置策略验证。开启后，已授权客户端在系统锁屏期间仍可按权限执行远程 SSH 命令并读取结果，回环地址自启动和现有 MCP 会话可继续。需要审批、确认主机密钥或交互认证时，请解锁后处理。本地窗口、交互式终端和文件操作仍保持锁定。手动锁定、空闲自动锁定和主密码验证仍会暂停 MCP。切换此项后，客户端需重新初始化。

自动启动和手动启动遇到监听或审计文件 I/O 失败时，会在1、2、4秒后自动重试（最多共4次尝试），耗尽后保留启用意图并显示失败，可手动重试。配置或授权错误不重试；关闭服务或退出会取消等待中的重试，MCP 被锁定或授权上下文变化会阻止后续尝试。重试仅针对服务启动，不会重放 MCP 命令或文件操作。

权限等级全局只有一个：每次审批（默认）、智能或YOLO，agent不再携带各自的权限等级。agent只有名称、随机密钥和主机范围，密钥仅在创建时显示一次。主机范围中["ALL"]表示所有主机（含以后新增），列出ID表示仅这些主机，空列表表示无权限，ALL必须单独出现；主机删除后其ID失效，不会变成全部。范围对hosts_list、terminal_open、exec、SFTP等所有工具统一生效，范围外操作被拒绝并写审计。创建后范围可修改，修改前需先解锁管理。

专用终端支持SSH/Mosh；SSH另有exec命令和SFTP文件工具。智能等级仅结构化读取自动通过，所有通用命令/原始输入/文件变更需逐次审批。命令输出有界分页且不可信；文件工具只处理远端路径，读写单次64KiB、拒绝覆盖。MCP 被锁定、授权撤销或上下文变化后未发送动作失效，已发送操作不保证撤回，也不自动重试。

新增 `session_status`、`session_ensure`、`exec_run` 和请求查询/取消，短命令自动收集 UTF-8 输出并释放通道；待审批、待密钥确认和锁定有稳定状态及错误码。旧工具和 Base64 分页继续可用，`exec_read(version:2)` 显式选择文本输出。完整 schema、状态、恢复流程和兼容说明见[远程会话与短命令接口](../../docs/mcp-remote-sessions.md)。

审计仅含操作元数据，本机加密保留7天、总量约20MiB；每轮上限1MiB，达到上限或写入不可用时拒绝新动作。审计入口可查看；有开始记录而无结果意味着操作结果未知。批量移动/删除一次审批最多100项，首个失败后停止；分块上传最多64MiB，固定目标/长度/SHA-256、严格顺序，读回校验后提交；锁定后旧上传失效。显式覆盖可用于写入、移动、批量移动和分块上传；默认关闭，智能模式仍需精确审批。覆盖仅通过服务器声明的 posix-rename 原子扩展提交，不支持时明确失败；不先删除目标，不自动重试。

桌面串口参数可在串口对话框命名保存、载入和删除；配置仅本机加密保存，设备路径不参与同步。

## 数据与许可证

凭据随本地保险库加密保存，密钥保存在系统安全存储中；`SALP_DATA_DIR` 只供隔离验证使用。正常编辑通过串行事务：落盘成功后才更新可见配置。WebDAV 额外使用主密码保护数据密钥；连接密码不明文上传。终端日志需显式开启且仅在本地加密保存。同步界面可预览并恢复上次同步前的双方备份，验证主密码后仅替换本地同步记录；恢复前版本保留用于撤销，远端修改仍需下一次同步预览。

salp 使用 GPL-3.0-or-later，见仓库根目录 LICENSE。Flutter 自动收集 Dart 包许可证，原生 FreeRDP/WinPR 与 OpenSSL 许可证也随应用提供，可从设置的“第三方许可证”查看。[THIRD-PARTY.md](THIRD-PARTY.md) 记录原生来源和已修改的 Dart 依赖。分发完整应用仍须提供对应源码及构建说明；目前未执行发布。

验证WsgiDAV产品端（仅测试依赖，不进入应用）：在隔离工具目录创建webdav-verify虚拟环境，安装tool/webdav-requirements.txt，运行 `python3 apps/salp/tool/verify_webdav.py`。该流程验证认证、条件写入、加密合并、分叉恢复、密码轮换及截断上传/提交中断/首次迁移重试。新版本只发布不可变版本对象与完整提交记录，原保险库文件不改写；半写历史保留并计入配额，达到上限通过同步界面迁移新地址。

真实VNC验证：`python3 apps/salp/tool/verify_vnc.py` 复用隔离工具目录中的TigerVNC，创建临时loopback服务、GTK桌面与OpenSSH跳板，验证错误密码、精确像素、键鼠及锁定阻断。工具要求已有GTK Python绑定、xdotool、xauth与OpenSSH；未安装系统包，未启动公网监听。

独立连接取消回归：`python3 apps/salp/tool/verify_ssh.py test/ssh_connection_cancel_test.dart`。此文件会临时代理一次性 fixture 的 agent socket，应单独运行。断网重连验收：`python3 apps/salp/tool/verify_ssh.py test/ssh_reconnect_test.dart`，使用回环 TCP gate 主动断开 20 次，不代表静默黑洞或全部平台网络故障。显式覆盖回归：`python3 apps/salp/tool/verify_ssh.py test/mcp_overwrite_test.dart`。
