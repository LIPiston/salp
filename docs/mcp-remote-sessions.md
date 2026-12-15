# MCP 远程会话与短命令接口

本轮在现有 Flutter/Dart 桌面内嵌 HTTP MCP 服务上增加会话诊断、会话复用与短命令接口。沿用现有 SSH 库、agent 主机范围、全局审批策略、主机密钥确认、凭据库锁定和加密审计，不需要数据库迁移，不增加远端服务。

## 工具与标识

| 工具 | 参数 | 行为 |
| --- | --- | --- |
| `session_status` | `hostId`, `sessionId?` | 只查询；不连接、不弹审批。可查看通道占用及可清理的 commandId。 |
| `session_ensure` | `hostId`, `reuseSession?` | 复用当前 agent 的有效专用 SSH 会话；失效时清理并新建。需要审批或交互时返回 requestId。 |
| `exec_run` | 见下方完整 schema | 执行一次短命令；完成后自动释放通道；长任务移交旧接口。 |
| `request_status` | `requestId` | 查询同一操作；绝不会重新执行。 |
| `request_cancel` | `requestId` | 取消仍待处理的自有请求；禁止后续发送并清理本地资源，不能证明远程进程停止。 |

原有 `hosts_list`、`terminal_open/read/write/close`、`exec_start/read/close` 及所有 SFTP 工具继续存在。新的高层接口限 SSH；旧 terminal 接口继续支持 SSH/Mosh。

四种标识不能混用：`hostId` 定位凭据库主机；工具参数 `sessionId` 定位专用 SSH 终端；`commandId` 定位该终端内的命令通道；HTTP 头 `Mcp-Session-Id` 是 initialize 得到的 MCP 客户端上下文。新增 `requestId` 只用于查询/取消同一次高层调用，不是会话或命令标识。

## 结构化返回与兼容

工具对象结果增加 `result.structuredContent`，可直接读取对象；保留内容相同的 `result.content[0].text` JSON，旧客户端继续按原方式解析。`hosts_list` 原先返回列表，继续保留列表的 text 表示。initialize 请求 `2025-06-18` 时响应相同协议版本，其余请求保持原来的 `2025-03-26` 回退。未增加强制 outputSchema。

新工具及新分页格式带 `version: 2`。`exec_read` 默认 `version: 1`，stdout/stderr 仍为 Base64；显式传 `version: 2` 时优先 UTF-8，不能严格解码的字节用 Base64，并分别提供 `stdoutEncoding` / `stderrEncoding`。偏移始终是字节数。旧字段保持，新增字段只提供诊断。

高层业务错误位于结构化结果的 `error`；旧工具仍使用 JSON-RPC `error`，在原有 `code: -32000`、本地化 message 外增加 `error.data` 业务诊断。客户端应根据业务 code 判断，不匹配中文文本。

## 系统锁屏期间使用 MCP

“设置 → MCP → 系统锁屏时保持 MCP 可用”默认关闭，仅保存在本机。开启和关闭都需要通过 MCP 配置授权。关闭时锁屏会阻止远程操作，返回 `SALP_LOCKED`，自启动等待解锁。

开启后，若 Salp 在系统锁屏前已解锁，HTTP 监听、客户端上下文和专用 SSH 会话可继续使用，回环地址自启动也可继续。**已授权客户端可以在你离开电脑时执行远程命令并读取结果。** 主机范围、审批等级和审计仍然生效。`session_status`、`session_ensure`、`exec_run`、命令通道及请求查询和取消均可用。锁屏时本地窗口不显示命令输出，交互输入、`terminal_*`、`sftp_*` 和本地文件及远程桌面操作仍被锁定。

遇到 `WAITING_APPROVAL`、`WAITING_HOST_KEY_CONFIRMATION` 或 `WAITING_AUTHENTICATION` 时，用原 `requestId` 查询 `request_status` 或取消。解锁后，尚未过期的提示需要本人确认。锁屏前的弹窗结果作废，原有审批和 SSH 超时仍生效。不要重复提交命令。

手动锁定、空闲自动锁定、启动验证和系统解锁后仍需输入主密码的情形都会阻止 MCP。切换此选项、应用锁定或重启服务后，客户端需重新 `initialize` 并取得新会话。已提交命令的远程结果可能未知，Salp 不会自动重放。

## 会话状态与恢复

| state | 含义与调用方动作 |
| --- | --- |
| `DISCONNECTED` | 尚无专用会话。调用 session_ensure 或 exec_run。 |
| `CONNECTING` | 一次连接正在进行；查询 request_status。 |
| `WAITING_HOST_KEY_CONFIRMATION` | 在 Salp 窗口确认主机密钥。不能自动信任。 |
| `WAITING_APPROVAL` | 在 Salp 窗口审批；返回 agent、主机、命令、审批类型和可取消标志。 |
| `WAITING_AUTHENTICATION` | 在 Salp 窗口完成交互认证；这是为现有 keyboard-interactive 流程增加的状态。 |
| `CONNECTED` | 当前会话上下文有效，可复用。 |
| `STALE` | 会话不存在、断开或创建上下文发生变化；新建会话会得到新 sessionId。 |
| `LOCKED` | 解锁 Salp；不自动重试。 |
| `AUTH_FAILED` | 检查 Salp 中的主机认证配置；不自动重复连接。 |
| `NETWORK_ERROR` | 检查网络/地址；一次调用只进行一次连接尝试。 |
| `CLOSED` | 会话已关闭；重建会话。已从注册表移除的 ID 返回 SESSION_NOT_FOUND。 |

session_status 返回 `hostId`、`sessionId`、`state`、`hostName`、`username`、`protocol`、UTC `createdAt` / `lastUsedAt`、`lastError`、`requiresUserAction`、`userAction`、`reusable`、`commandLimit`、`commandCount` 和 `commandIds`。未建立的会话时间字段为空。待处理请求会增加 requestId/pending/approval 等字段。

有效性绑定 agent、host、MCP 授权代次、会话代次、SSH 对象身份以及目标和跳板的协议/地址/端口/用户名。MCP 被锁定、主机路由变化或 SSH 对象变化都会使旧会话失效。审批还绑定审批前的人工交互 epoch，审批期间的人工输入会拒绝原操作。

复用只发生在同一 agent、同一 host。失效资源仅清理该主机的自有会话。`reuseSession: false` 明确替换该主机的旧会话；exec_run 的临时新会话在完成/失败后也关闭，RUNNING 移交时保留供旧接口读取。重建永远不重放旧命令。

现有主机密钥流程在“保存信任”后主动终止本次握手。因此先等待原 requestId 结束，在 Salp 中处理完密钥或认证后，再显式 `session_ensure({hostId, reuseSession:false})`；不要重新提交原写命令。默认 session_ensure 遇到保留的待确认/认证失败诊断不会反复握手。网络失败诊断保留至同上下文成功连接或服务重启。

## exec_run 完整输入 schema

以下为 tools/list 暴露的 inputSchema。command 还在服务端按 UTF-8 验证为 1–32768 字节并拒绝 NUL；JSON Schema 的字符长度不能表达这个字节上限。

```json
{
  "type": "object",
  "additionalProperties": false,
  "properties": {
    "hostId": {"type": "string"},
    "reuseSession": {"type": "boolean", "default": true},
    "command": {"type": "string", "minLength": 1},
    "timeoutMs": {"type": "integer", "minimum": 1, "maximum": 300000, "default": 30000},
    "waitMs": {"type": "integer", "minimum": 1, "maximum": 300000, "default": 1000},
    "maxOutputBytes": {"type": "integer", "minimum": 1, "maximum": 262144, "default": 65536},
    "shell": {"type": "string", "enum": ["default"], "default": "default"}
  },
  "required": ["hostId", "command"]
}
```

`timeoutMs` 计时从申请命令通道开始，不含审批/连接；底层通道建立仍受原有最多 20 秒约束。`waitMs` 默认为 1 秒，并限制为不超过 timeoutMs；超过该等待且当前页已排空时返回 RUNNING，交给 exec_read/close。移交后 timeoutMs 不会在后台杀死任务，由调用方管理通道。HTTP 高层调用最多等 2 秒就返回当前请求快照，用户操作状态会立即唤醒返回；操作可继续在 requestId 下进行。

### 完成

```json
{
  "version": 2, "requestId": "request-id", "pending": false,
  "ok": true, "hostId": "host-id", "sessionId": "session-id",
  "commandId": "command-id", "status": "COMPLETED", "exitCode": 0, "exitSignal": null,
  "stdout": "text", "stderr": "", "stdoutEncoding": "utf-8", "stderrEncoding": "utf-8",
  "stdoutBytes": 4, "stderrBytes": 0,
  "nextStdoutOffset": 4, "nextStderrOffset": 0,
  "truncated": false, "outputLimitBytes": 65536,
  "durationMs": 50, "remoteStatusKnown": true, "untrusted": true
}
```

`ok` 表示接口取得可信完成结果或成功移交通道；非零 exitCode 仍为 COMPLETED，调用方必须自行检查退出码。由信号结束时 exitCode 可能为空，exitSignal 返回信号名称（例如 TERM），remoteStatusKnown 仍为 true。完成后的 commandId 仅作关联，通道已经释放。

### 待审批或连接

```json
{
  "version": 2, "requestId": "request-id", "pending": true,
  "hostId": "host-id", "ok": false,
  "state": "WAITING_APPROVAL", "status": "APPROVAL_REQUIRED",
  "requiresUserAction": true,
  "approval": {
    "agentId": "agent-id", "agentName": "client", "hostId": "host-id",
    "hostName": "server", "command": "df -h", "type": "exec_run", "cancellable": true
  },
  "userAction": {"type": "APPROVE_REQUEST", "message": "请在 Salp 窗口审批请求"},
  "error": {"code": "APPROVAL_REQUIRED", "message": "使用 request_status 查询此请求；不要重复提交命令", "retryable": false, "requiresUserAction": true}
}
```

用 `request_status({requestId})` 查询原请求；不要再次 exec_run。每个 agent/host 同时只有一个待处理高层请求。重复 session_ensure 返回原 requestId，重复 exec_run 返回 SESSION_BUSY，不能用它做幂等重放。请求结果在完成后保留 5 分钟，服务中最多保留 64 个；仅原 agent 且主机仍获授权时可查询。重启、撤销或上下文变化会使其失效。

### 长任务与输出上限

RUNNING 结果包含当前文本、sessionId、commandId、双流 nextOffset、`running: true`、`hasMore: false` 和 nextAction。hasMore 只表示当前保留缓冲的未读页；此时为 false 仍可能随后产生输出。继续 exec_read（可选 version:2），结束后 exec_close。

OUTPUT_TRUNCATED 返回 `ok:false`、已读内容、`truncated:true`、outputLimitBytes 和 nextAction，释放通道。commandId **仅作关联、不能续读**，调用 exec_read 会得到 COMMAND_NOT_FOUND；不会为被截断结果额外保留后台资源。`remoteStatusKnown:true` 时，可信 exitCode/exitSignal 已确认命令结束，nextAction 明确“命令已结束，但输出被截断”；只有状态未知时才提示“远程进程可能仍在运行”。两种情况都不建议重放原命令来补输出。

需要完整大输出时，**从一开始**使用 `exec_start → exec_read（按双流 nextOffset 分页）→ exec_close`，并遵守 256 KiB 总保留上限；分页并非无限输出存储。不要把 OUTPUT_TRUNCATED 与可续读的 `RUNNING/pending:false` 混淆。

超时/断线/没有可信退出状态返回 UNKNOWN 和 REMOTE_PROCESS_STATUS_UNKNOWN；超时带 timedOut/timeoutMs。关闭本地通道不证明远程进程已停止，不自动重放。能够收到可信 exitCode/exitSignal 且双流结束时返回 COMPLETED；因此当前不虚构 TIMEOUT“已停止”结果。

支持的命令 status 是 COMPLETED、RUNNING、FAILED_TO_START、APPROVAL_REQUIRED、SESSION_UNAVAILABLE、OUTPUT_TRUNCATED、UNKNOWN。执行尚在原请求内等待时也可返回 RUNNING/pending:true，仍用 request_status；只有 pending:false 的 RUNNING 才移交 commandId。

### 执行诊断与提交状态

exec_run 最终执行结果增量提供 `phase` 与 `submissionState`，request_status 查询同一请求保留这些字段，不会重新执行。它们描述本地可靠观测到的进度，不替代 `remoteStatusKnown`，不构成自动重试许可。

| 字段 | 值与边界 |
| --- | --- |
| phase | `preflight`：请求/审计前置检查；`approval`：审批；`connection`：建立或复用 SSH 会话；`command_start`：命令前置检查、打开通道或提交；`result_wait`：已取得命令通道，读取/等待结果。 |
| submissionState | `not_submitted`：尚未进入底层 SSH execute（例如审批拒绝、连接拒绝、通道上限）；`unknown`：已进入 execute，但未确认其成功返回；`submitted`：execute 已成功返回，确认远程已接受执行请求，不表示执行成功或进程已结束。 |

SSH execute 同时包含通道打开与 exec 请求；此边界内失败时不能进一步判断“通道未打开”还是“命令已发出但确认丢失”，因此保留 `command_start/unknown`，不虚构更细阶段。即使成功提交后，上下文校验仍可能失败而不返回 commandId；**commandId:null 不等于未提交**。只有能够证明尚未进入 execute 才返回 FAILED_TO_START，其余无可信完成状态的执行失败仍为 UNKNOWN。

可靠观测到的超时附 `timedOut:true` 和 `timeoutMs`（包含启动超时）；超时是等待失败的原因，不是远端已停止的状态。断线等其他失败不冒充超时。`timeoutMs` 是调用方总等待预算，命令启动还有最多 20 秒的既有限制。审批/连接失败在进入执行之前可报告 not_submitted；取消、上下文失效等响应若没有足够观测则不补猜测字段。

## exec_read 分页语义

每流每页最多 32768 字节，总缓冲最多 262144 字节。返回 sessionId/commandId、version、stdout/stderr、各自 encoding、请求偏移和 nextOffset、保留字节数、running、hasMore、exitCode、exitSignal、truncated、failed、remoteStatusKnown 和 untrusted。

- `running` 直到 stdout、stderr、通道全部结束才为 false。
- `hasMore` 表示保留缓冲中还有未读页，与 running 独立；不能用空 stdout 判结束。
- `remoteStatusKnown` 只有流与通道全部结束、无流错误且收到 exitCode 或 exitSignal 才为 true。exitCode 可能为空，信号名称单独返回。
- `truncated` 表示远端输出曾超过内存上限，输出不完整，即使所有保留页都已读完也不清除此标志。
- version:2 避免在正常 UTF-8 页边界中间切开多字节字符；二进制或不完整的流片段仍按 Base64 原样保留。调用方必须检查每页 encoding。

## 稳定业务错误码

所有诊断都含 code、message、retryable、requiresUserAction；非明确安全重试默认 false。

| code | 含义 |
| --- | --- |
| HOST_NOT_FOUND | 主机不存在或不在当前 agent 主机范围，二者不泄露区别。 |
| SESSION_NOT_FOUND | sessionId 不存在或不可访问。误用当前 agent 已授权且存在的 hostId 时，提示先用 session_ensure 获取 sessionId；未授权主机、其他 agent 的会话和未知 ID 不泄露区别。 |
| SESSION_STALE | 已断开/关闭，允许建立新会话；不表示可以重放命令。 |
| SESSION_CONTEXT_CHANGED | 凭据库/服务/客户端/会话或审批绑定上下文变化。 |
| SESSION_CONNECTING | 连接已在进行，查询原 requestId。 |
| HOST_KEY_CONFIRMATION_REQUIRED | Salp 主机密钥确认。 |
| APPROVAL_REQUIRED | Salp agent 审批。 |
| APPROVAL_DENIED | 审批拒绝或到期。 |
| SALP_LOCKED | 解锁 Salp。 |
| SSH_AUTH_REQUIRED | Salp 交互认证。 |
| SSH_AUTH_FAILED | 认证失败，检查主机凭据。 |
| SSH_NETWORK_ERROR | SSH 连接失败。 |
| SSH_REQUIRED | 高层接口不支持该协议。 |
| COMMAND_CHANNEL_LIMIT | 每会话上限 16，附 limit/count/commandIds/nextAction/cleanupAvailable。 |
| COMMAND_NOT_FOUND | 命令通道无效或已释放。 |
| OUTPUT_TRUNCATED | 输出超过限制。 |
| REMOTE_PROCESS_STATUS_UNKNOWN | 提交失败、超时、断网或缺少可信远程状态，禁止自动重放。 |
| SESSION_LIMIT | 服务专用终端上限 16（含正在建立的）。 |
| SESSION_BUSY | 会话/主机有操作进行中，查询原请求。 |
| REQUEST_NOT_FOUND | 请求不存在、非本人或已过期。 |
| REQUEST_CANCELLED | 本地请求已取消，不能推断远程停止。 |
| REQUEST_LIMIT | 待处理/保留请求总量达到 64。 |
| AUDIT_UNAVAILABLE | 审计启动行无法持久化，未发送操作。 |
| INVALID_ARGUMENT | 类型、额外字段、版本或大小不符合要求。 |
| MCP_UNAVAILABLE | 活跃请求观察到服务关闭；服务未监听时由客户端诊断。 |
| OPERATION_FAILED | 旧工具的其他安全摘要；不返回原始底层异常或凭据。 |

## 服务不可达、升级与限制

服务停止时没有 HTTP 响应方，无法通过 MCP 自查询“未监听”。客户端应把连接失败区分为 MCP_UNAVAILABLE，并检查 Salp 桌面/托盘进程是否在运行、设置 → MCP 是否启用、监听地址/端口是否正确；需要连接时先解锁。没有新增独立守护进程。

默认审批策略未变。session_status/request_status 是不创建资源的元数据查询；session_ensure 新建和 exec_run 在 approve/smart 下都走原有审批回调。一个 exec_run 的审批载荷包含完整命令和选项，内部 start/read/close 复用现有操作实现，不重复对内部分页弹窗。旧工具保持其原有逐次审批方式。取消请求不会关闭现有审批或主机密钥对话框；用户仍可在窗口中关闭它，后续点击同意也不能复活已取消操作。

数据均在内存中；没有数据库迁移、凭据格式迁移、依赖升级或 Token 轮换要求。更新应用/重新构建后重启 MCP 服务，客户端重新 initialize、刷新 tools/list，并丢弃旧 sessionId/requestId。旧客户端无需修改；要采用文本分页才传 version:2。没有安装/发布应用，本轮工作留在源码工作区。

## 改动清单与验证入口

- `apps/salp/lib/core/mcp.dart`：工具 schema、结构化返回/旧协议兼容、统一错误、会话上下文、授权及生命周期。
- `apps/salp/lib/core/mcp_remote.dart`：内部统一会话入口、请求状态/取消、审批绑定、快速状态返回、诊断保留。
- `apps/salp/lib/core/mcp_error.dart`：稳定安全错误对象。
- `apps/salp/lib/core/mcp_operations.dart`：短命令聚合、共享通道限制、双流分页、编码/结束语义、清理。
- `apps/salp/lib/core/connection.dart`：连接进度观察及安全错误分类；原 opener 签名不变。
- `apps/salp/test/mcp_remote_test.dart`：新状态/请求/协议、真实 SSH 命令与故障测试。
- `apps/salp/test/mcp_run_test.dart`：截断结果已知/未知退出状态、提交前/提交中/提交后失败的确定性边界测试。
- `apps/salp/test/mcp_operations_test.dart`：锁定后的旧会话显式重建，继续原 SFTP 验证。
- `apps/salp/README.md`、本文件及验证记录：接口和真实检查结果。

在 `apps/salp` 下运行：

```sh
python3 tool/verify_ssh.py test/mcp_remote_test.dart --reporter expanded
python3 tool/verify_ssh.py test --reporter expanded
python3 tool/verify_ssh.py test/ssh_connection_cancel_test.dart --reporter expanded
python3 tool/run.py flutter analyze --no-pub
```

真实 SSH fixture 使用一次性回环 OpenSSH、临时密钥/认证文件，不修改个人 SSH 配置。无 fixture 时 SSH 用例明确条件跳过；纯 HTTP/内存会话测试继续运行，不删除集成测试。测试实际结果及条件跳过范围见[交付验证记录](verification/mcp-remote-sessions.md)。
