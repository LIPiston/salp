# salp · Flutter/Dart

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

主机编辑回归入口为 `flutter test test/host_editor_test.dart test/sensitive_authentication_test.dart`；原生界面入口为 `integration_test/host_management_visual_test.dart`。范围见 [主机编辑与复制配置](../../docs/ryugi/specs/2026-11-27-host-management.md)，运行包与验证结果见 [主机管理交接](../../docs/handoff/2026-11-27-host-management.md)。

从主机菜单选择“打开文件传输”，或在 SSH 终端工具栏打开独立 SFTP 标签。桌面使用本地／远端双栏，窄窗口切换单面板；Android 继续使用系统文档选择器。本地目录异步读取、不跟随符号链接；上传和下载使用操作开始时的目标目录。点击路径可输入绝对／相对目录；支持历史前后导航、上级、初始目录、刷新。单击选择、双击目录进入，目录和符号链接不加入传输选择；换目录清空选择，刷新保留仍存在的已选文件。

传输队列显示容量和状态，失败项可查看原因并手动重试，“清除已完成记录”只整理界面记录。重名文件保留原文件，可选跳过或保留双方。短窗口将操作收进浏览菜单，完整错误信息仍可展开查看。

文件会话保留筛选、排序、隐藏文件选项、勾选、列表滚动及队列收起状态，切换总览、设置和其他标签后可继续浏览。刷新核对选择，换目录回到顶部；锁定和关闭会话清理临时浏览状态，这些内容不写入磁盘设置。

文件页内：`Ctrl+L` 转到目录，`Ctrl+F` 筛选，`F5` / `Ctrl+R` 刷新，`Alt+←/→` 后退／前进，`Alt+↑` 上级目录。`Esc` 清空筛选，再按一次返回文件区。短窗口用筛选弹窗；弹窗打开时不会触发后台目录操作，输入框保留文字编辑快捷键。浏览菜单提供完整说明。

持续迭代计划见 [工作台路线](../../docs/ryugi/2026-11-27-workbench-roadmap.md)，本轮功能与验证见 [文件管理交接](../../docs/handoff/2026-11-27-sftp-browser.md)。原生界面验证入口为 `integration_test/sftp_browser_visual_test.dart`，使用 `tool/verify_ssh.py -d linux` 提供临时回环服务；不要将验证程序指向真实保险库。

状态保持与键盘操作另见 [连续使用交接](../../docs/handoff/2026-11-27-sftp-continuity.md)，原生验证入口为 `integration_test/sftp_continuity_visual_test.dart`。

SFTP 断线后保留原目录快照，在当前标签点击“重新连接”可恢复连接并重新读取目录。恢复期间禁用文件操作；原目录不可读时，可用路径输入或初始目录继续导航。未完成的传输保留为失败记录，只有手动重试才会重新开始，不提供断点续传。旧文件选择器和冲突弹窗不会跨连接继续执行。主机连接目标或跳板链改变后，需要从主机总览重新打开文件传输。

恢复检查入口为 `tool/verify_ssh.py test/sftp_reconnect_test.dart test/sftp_lifecycle_test.dart`；原生界面入口为 `integration_test/sftp_reconnect_visual_test.dart`。本轮记录见 [文件连接恢复交接](../../docs/handoff/2026-11-27-sftp-reconnect.md)。

## 工作台重整

“主机库”和“主页”固定在全宽标签条前端且不可关闭，启动进入主机库；两个分屏会话共用一个标签。资源导航只在主机库显示，终端、SFTP 和设置不占用这列空间。主机库包含主机、密钥引用、运行中的端口转发、脚本、本机已知主机和加密日志；导入在主机页，本地终端与串口在主页。设置保留自己的分类栏和搜索，MCP 服务与客户端管理位于设置。主机编辑草稿跨标签和宽窄布局保持，取消或更换脏草稿前确认。

新增“Termius 蓝灰”深色预设，新建保险库默认使用；已有保险库的主题、字体和背景不覆盖。完整范围见 [Termius × Material 3 实施设计](../../docs/ryugi/specs/2026-11-30-termius-ui-design.md)。

界面提供中文和英文，默认跟随系统语言（其他语言回退英文）；可在“设置 → 外观”手动选择。语言偏好仅保存在本机，切换语言保留已连接会话和未保存草稿。用户数据、终端及远端原始输出保持原样。

外观支持系统字体列表、本机图片及HTTP/HTTPS背景URL；图片明确应用后下载到本机缓存。主机探测默认关闭，启用后底栏跟随当前窗格显示CPU、内存、网络；默认5分钟，低于60秒保持SSH，失败暂停等手动重试。MCP执行记录使用带客户端名称的字符框，原始协议输出保持独立。

完整行为、批注处理、测试与平台边界见[工作台重整交接](../../docs/handoff/2026-11-27-workspace-refresh.md)。Linux隔离原生验证入口：`python3 tool/verify_workspace_refresh.py`。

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

自动启动和手动启动遇到监听或审计文件 I/O 失败时，会在1、2、4秒后自动重试（最多共4次尝试），耗尽后保留启用意图并显示失败，可手动重试。配置或授权错误不重试；关闭服务或退出会取消等待中的重试，锁定或授权上下文变化会阻止后续尝试。重试仅针对服务启动，不会重放 MCP 命令或文件操作。

权限等级全局只有一个：每次审批（默认）、智能或YOLO，agent不再携带各自的权限等级。agent只有名称、随机密钥和主机范围，密钥仅在创建时显示一次。主机范围中["ALL"]表示所有主机（含以后新增），列出ID表示仅这些主机，空列表表示无权限，ALL必须单独出现；主机删除后其ID失效，不会变成全部。范围对hosts_list、terminal_open、exec、SFTP等所有工具统一生效，范围外操作被拒绝并写审计。创建后范围可修改，修改前需先解锁管理。

专用终端支持SSH/Mosh；SSH另有exec命令和SFTP文件工具。智能等级仅结构化读取自动通过，所有通用命令/原始输入/文件变更需逐次审批。命令输出有界分页且不可信；文件工具只处理远端路径，读写单次64KiB、拒绝覆盖。锁定/撤销/上下文变化后未发送动作失效，已发送操作不保证撤回，也不自动重试。

审计仅含操作元数据，本机加密保留7天、总量约20MiB；每轮上限1MiB，达到上限或写入不可用时拒绝新动作。审计入口可查看；有开始记录而无结果意味着操作结果未知。批量移动/删除一次审批最多100项，首个失败后停止；分块上传最多64MiB，固定目标/长度/SHA-256、严格顺序，读回校验后提交；锁定后旧上传失效。显式覆盖可用于写入、移动、批量移动和分块上传；默认关闭，智能模式仍需精确审批。覆盖仅通过服务器声明的 posix-rename 原子扩展提交，不支持时明确失败；不先删除目标，不自动重试。

桌面串口参数可在串口对话框命名保存、载入和删除；配置仅本机加密保存，设备路径不参与同步。

## 数据与许可证

凭据随本地保险库加密保存，密钥保存在系统安全存储中；`SALP_DATA_DIR` 只供隔离验证使用。正常编辑通过串行事务：落盘成功后才更新可见配置。WebDAV 额外使用主密码保护数据密钥；连接密码不明文上传。终端日志需显式开启且仅在本地加密保存。同步界面可预览并恢复上次同步前的双方备份，验证主密码后仅替换本地同步记录；恢复前版本保留用于撤销，远端修改仍需下一次同步预览。

salp 使用 GPL-3.0-or-later，见仓库根目录 LICENSE。Flutter 自动收集 Dart 包许可证，原生 FreeRDP/WinPR 与 OpenSSL 许可证也随应用提供，可从设置的“第三方许可证”查看。[THIRD-PARTY.md](THIRD-PARTY.md) 记录原生来源和已修改的 Dart 依赖。分发完整应用仍须提供对应源码及构建说明；目前未执行发布。

验证WsgiDAV产品端（仅测试依赖，不进入应用）：在隔离工具目录创建webdav-verify虚拟环境，安装tool/webdav-requirements.txt，运行 `python3 apps/salp/tool/verify_webdav.py`。该流程验证认证、条件写入、加密合并、分叉恢复、密码轮换及截断上传/提交中断/首次迁移重试。新版本只发布不可变版本对象与完整提交记录，原保险库文件不改写；半写历史保留并计入配额，达到上限通过同步界面迁移新地址。

真实VNC验证：`python3 apps/salp/tool/verify_vnc.py` 复用隔离工具目录中的TigerVNC，创建临时loopback服务、GTK桌面与OpenSSH跳板，验证错误密码、精确像素、键鼠及锁定阻断。工具要求已有GTK Python绑定、xdotool、xauth与OpenSSH；未安装系统包，未启动公网监听。

独立连接取消回归：`python3 apps/salp/tool/verify_ssh.py test/ssh_connection_cancel_test.dart`。此文件会临时代理一次性 fixture 的 agent socket，应单独运行。断网重连验收：`python3 apps/salp/tool/verify_ssh.py test/ssh_reconnect_test.dart`，使用回环 TCP gate 主动断开 20 次，不代表静默黑洞或全部平台网络故障。显式覆盖回归：`python3 apps/salp/tool/verify_ssh.py test/mcp_overwrite_test.dart`。
