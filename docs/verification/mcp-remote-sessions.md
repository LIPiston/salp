# MCP 远程会话交付验证记录

本轮已经实际实现并验证新增会话诊断、复用、短命令和请求查询/取消接口。完整接口、状态、错误码、`exec_run` schema、兼容性和升级说明见 [MCP 接口文档](../mcp-remote-sessions.md)。

## 环境与证据范围

- 验证时使用 Linux 工作区 `/home/lipiston/Documents/codes/salp`，基于 `1520c0890b643d1ed55b9ef6423f522260b58211` 的未提交改动；当时没有提交、推送、安装或发布。
- 项目隔离工具链 Flutter 3.50.1 / Dart 3.14.0。
- 使用生产 HTTP JSON-RPC MCP server、生产 SSH 连接和命令实现，连接一次性回环 OpenSSH fixture；会话复用及审批等纯状态场景另用内存终端。fixture 使用临时密钥和认证文件，不改个人 SSH 配置。
- 检查时间为 2026-12-12（本机日期）；行为证据的 UTC 捕获时间记录在验证页面。验证针对 Linux 源码及调试构建，不是已安装应用或生产远端主机的上线证明，也不包含 Windows/macOS/Android 构建和新的 UI 截图判断。

## 检查命令与真实结果

命令工作目录均为 `apps/salp`，最后一项除外。

| 检查 | 命令 | 结果 |
| --- | --- | --- |
| 完整测试目录，启用真实 SSH | `python3 tool/verify_ssh.py test --reporter expanded` | `+1108 ~39: All tests passed!`，1108 通过、39 条件跳过、0 失败 |
| 新旧 MCP、SFTP、身份/权限及重连回归 | `python3 tool/verify_ssh.py test/mcp_remote_test.dart test/mcp_operations_test.dart test/mcp_test.dart test/mcp_scope_test.dart test/mcp_client_identity_test.dart test/ssh_reconnect_test.dart --reporter expanded` | `+41: All tests passed!`，包括 20 次真实 SSH 断线重建 |
| 新增 MCP 行为，保留逐项名称 | `python3 tool/verify_ssh.py test/mcp_remote_test.dart --reporter expanded` | 17 项通过，含远程退出信号 TERM 透传 |
| 单独运行连接取消测试，避免 agent socket spy 与其他测试并发 | `python3 tool/verify_ssh.py test/ssh_connection_cancel_test.dart --reporter expanded` | `+14: All tests passed!` |
| 静态分析 | `python3 tool/run.py flutter analyze --no-pub` | `No issues found!` |
| Linux 调试构建 | `python3 tool/run.py flutter build linux --debug --no-pub` | `✓ Built build/linux/x64/debug/bundle/salp` |
| 工作区差异检查 | 仓库根目录 `git diff --check` | 退出码 0，无输出 |

原始输出由命令直接写入 `.artideck/artifacts/verify/mcp-remote-sessions/evidence/`，验证页面提供行为证据展开：`mcp-remote.txt`、`mcp-ssh.txt`、`ssh-cancellation.txt`。例行检查原始输出另保留为 `full-suite.txt`、`analyze.txt`、`linux-build.txt`。证据没有改写为模拟结果。

39 个跳过用例均为仓库已有的环境条件：PTY 1、RDP 2、WebDAV 25、VNC 1、Windows agent 6、WinBoat RDP 4。本轮新增 MCP 的真实 SSH 测试在 fixture 下实际执行，没有因缺少 SSH 环境删除或跳过。

## 已验证的行为

| 行为 | 证明 |
| --- | --- |
| 同 agent/host 的有效会话复用；不同主机隔离；失效重建返回新 ID；显式替换释放旧会话 | `sessions reuse per host and rebuild only stale context`、`explicit replacement releases the previous host session` |
| 主机密钥待确认、认证失败、网络拒绝、锁定、hostId/sessionId 混用均有稳定安全诊断 | `host-key waiting is observable and does not reconnect in a loop`、`authentication failure persists as a safe diagnostic`、`network refusal has stable diagnostics and never submits a command`、`locked and missing hosts return stable actionable errors` |
| 新接口不能绕过审批；取消、拒绝、主机编辑、人工输入、epoch 重置及主机范围收窄阻止原操作 | `pending approval returns promptly and can cancel without opening`、`approval binds existing session and host before awaiting a decision`、`denied requests do not open channels and request IDs never replay`、`approval cannot survive host edits or a lock/unlock context reset`、`pending requests recheck the current host scope`、`smart exec_run waits for approval and submits exactly once` |
| UTF-8 stdout/stderr、非零退出码、TERM 信号结束、二进制显式 Base64、大输出分页、输出上限、长任务移交及共享通道上限 | `real SSH short, failed, binary, paged, limited and long commands` |
| `exec_read` v2 UTF-8 页边界及版本校验；命令运行和保留输出是否读完相互独立 | `exec_read validates its version and preserves UTF-8 page boundaries` 及上述长任务测试 |
| 超时不重放写命令；查询同一 requestId 不再执行；断线状态未知且释放通道 | `timeout polling never replays a submitted write command`（实际文件只出现一次写入）、`transport loss reports unknown and releases the command channel` |
| 旧 JSON text、旧默认 Base64、旧工具 schema/审批策略、SFTP、审计、client identity 与权限仍可用 | 原有 MCP、scope、identity、operations 测试；新增 HTTP helper 对对象结果核对 structuredContent 与原 text JSON 一致 |
| 连接中撤销/停止/锁定/关闭后不能继续签名或保存旧主机信任 | 独立 `ssh_connection_cancel_test.dart` 14 项及 `ssh_reconnect_test.dart` 20 次故障循环 |

## 测试先失败的记录与修复

新增测试首先在原实现上因缺少工具和结构化结果失败，随后实现。后续边界测试也实际观察到失败，再修改生产代码：审批前会话交互绑定、失败诊断保留、当前主机 scope 再检查、分页版本校验、`hasMore` 与 `running` 分离、显式替换释放旧会话、认证失败的用户操作标志、等待中的命令状态。

第一次完整回归结果是 1104 通过、39 跳过、1 失败：新测试 `real SSH short, failed, binary, paged, limited and long commands` 发现长任务移交错误地报告 `hasMore:true`。根因是把“进程仍运行”当成“保留缓冲仍有未读页”。后续新增远程 `kill -TERM $$` 断言发现高层遗漏底层已获得的 exitSignal；已在聚合结果中透传。该测试初次编写时的 Dart `$` 转义编译错误也已纠正。早期静态分析曾报告括号风格信息，已修复并重新运行至无问题。测试 fixture 的 HTTP 中文编码及显式锁定后旧 session 重用假设也已按实际协议修正。

## 偏差与限制

- 为了快速返回审批和主机密钥状态，增加 `request_status` / `request_cancel`，调用方查询同一 requestId，不能通过重复 exec_run 续查。旧工具继续原有审批等待语义。
- 高层工具命名为 `session_ensure`，内部统一入口为 `_ensureRemoteSession`；使用现有 Dart 命名风格。状态额外覆盖 `WAITING_AUTHENTICATION`。
- 保留旧 JSON text 和默认 Base64，用 structuredContent 与显式 `exec_read version:2` 增量提供新协议。
- 新增 `waitMs` 以便把长任务交给旧接口。移交后的通道由调用方关闭；timeoutMs 不会在后台继续杀进程。超时无法证明远程停止时返回 UNKNOWN；未编造“进程已停止”的 TIMEOUT 结果。
- 主机密钥保存会按原流程结束第一次握手。处理完原请求后显式 `session_ensure(reuseSession:false)`，不会自动重试或重放命令。
- 输出截断释放高层通道，已丢弃输出无法补读；需要完整分页时从开始使用低层接口。256 KiB 内存保护保留。
- 取消请求会阻止后续执行和释放资源；现有 Salp 审批/主机密钥对话框仍需用户在窗口内关闭。后续同意不能复活已取消请求。
- MCP 没有监听时无法自答状态；客户端需诊断 MCP_UNAVAILABLE 并检查 Salp/托盘进程、MCP 设置和监听地址。

## 迁移与工作区状态

无数据库、凭据库格式、依赖或远端服务迁移，无 Token 轮换要求。使用新源码构建/更新应用后重启 MCP，客户端重新 initialize、刷新工具 schema，丢弃旧 sessionId/requestId。本轮没有操作用户正在运行的应用。

验证在 `main` 工作区的未提交改动上完成，后续提交状态以 Git 记录为准；完整文件列表见接口文档。`.artideck` 中的本地勘察/验证页面与原始证据按仓库既有规则被忽略。
