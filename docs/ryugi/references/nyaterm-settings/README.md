# NyaTerm 设置参考记录

2026-11-27，当前本机已打开的 NyaTerm。用途：为 salp 设置改版收集布局与交互参考；不是 NyaTerm 的功能测试报告。

已查看侧栏全部 15 个设置页，并滚动查看长页。通过当前 Wayland 桌面完成分类点击、滚动和窗口截图；未修改字段、切换配置、登录、测试连接或点击应用／确定。未逐一展开下拉框、编辑对话框或 Agent 高级设置。最后返回数据传输页。

`*-crop.png` 为裁去主机侧栏的本地截图；`*-reference.png` 为原始窗口截图，仅作本地核对。部分截图仍含个人云端配置；所有参考截图及设计文档中的副本仅保留本机，不纳入Git提交，也未发布。下方截图链接在原工作区可用，其他检出使用本页的文字观察记录。

## 页面清单

| 页面 | 可见内容与设计观察 | 截图 |
| --- | --- | --- |
| 工作区／常规 | ADB 路径、语言、信息栏、关闭到托盘、活动连接关闭提示、启动恢复、数据目录；程序诊断日志级别、保留及轮转另成一组。 | [上部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/workspace-general-crop.png) · [下部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/workspace-general-bottom-crop.png) |
| 工作区／外观 | 界面与终端主题、对比度、窗口材质与透明度、装饰、背景图；有序字体列表、不可用及实际回退状态、字号字重、光标。当前界面字体显示不可用并回退。 | [上部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/appearance-top-crop.png) · [背景](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/appearance-background-crop.png) · [字体](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/appearance-middle-crop.png) |
| 工作区／交互 | 剪贴板、鼠标、OSC52、终端缩放、命令与凭据补全、历史、重复会话延迟、标签鼠标动作分组。 | [上部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/interaction-crop.png) · [下部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/interaction-bottom-crop.png) |
| 工作区／快捷键 | 可搜索分组列表；左侧动作名、右侧键帽和编辑。看到“锁定屏幕”与“全部清除”占用同一组合的红色冲突提示；未修改或触发。 | [上部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/shortcuts-crop.png) · [中部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/shortcuts-middle-crop.png) · [下部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/shortcuts-bottom-crop.png) · [末尾](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/shortcuts-end-crop.png) |
| 终端／常规 | 回滚、保活、X11、行背景、粘贴、编码、内容识别；高亮按类型及规则组织；底部是录制、输入记录、轮转等。页面较长，salp 不宜直接复制这种长度。 | [上部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/terminal-general-crop.png) · [交互](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/terminal-general-middle-crop.png) · [高亮](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/terminal-general-highlight-crop.png) · [规则](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/terminal-general-rules-crop.png) · [录制](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/terminal-general-bottom-crop.png) · [末尾](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/terminal-general-end-crop.png) |
| 终端／搜索 | Google、Bing、GitHub 等外部网页搜索引擎；URL 模板使用 `%s`，有启用和添加入口。不是终端内容查找。 | [页面](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/terminal-search-crop.png) |
| 终端／翻译 | 目标语言；供应商分卡显示无需密钥／未配置，按所需字段呈现 API 凭据。仅观察 UI，未验证服务是否可用。 | [上部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/terminal-translation-crop.png) · [下部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/terminal-translation-bottom-crop.png) |
| 终端／远程监控 | 分别设置资源、GPU、NPU、进程、Docker 的采集间隔；说明使用监控数据时才自动采集，并标注图标识别可能触发一次采集。 | [页面](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/terminal-monitoring-crop.png) |
| AI／常规 | 助手、脱敏、命令与历史记录；上下文、超时、连接模式；自动执行等级、步数、单步超时和输出行数。 | [上部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/ai-general-crop.png) · [下部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/ai-general-bottom-crop.png) |
| AI／模型 | 当前供应商数量为零；添加入口和供应商模板按钮，尚无实际配置卡片。没有打开新增表单。 | [页面](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/ai-models-crop.png) |
| AI／Agent | 本地 CLI 的安装、连接状态与路径；外部 MCP 的运行状态、权限、会话范围、执行方式和客户端配置入口。没有启动或连接 Agent；高级设置未展开。 | [上部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/ai-agent-crop.png) · [中部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/ai-agent-bottom-crop.png) · [末尾](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/ai-agent-end-crop.png) |
| AI／规则 | 文件大小上限；终端和文件右键动作分组，以名称、开关和提示词编辑区构成一项。未编辑或调用。 | [上部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/ai-rules-crop.png) · [下部](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/ai-rules-bottom-crop.png) |
| 数据传输 | 下载目录、下载前询问、文件侧栏、同名策略、外部编辑器；上传／下载并发、重试、缓冲区、时间戳、续传、默认权限。 | [页面](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/transfer-top-crop.png) |
| 安全认证 | 主密码、启动／空闲锁定、SSH 主机密钥策略；主密码状态与相关说明紧邻输入和开关。未展开策略选项。 | [页面](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/security-crop.png) |
| 云同步 | 提供方和连接配置、自动同步策略、状态与人工操作、冲突处理分组。当前提供方显示 S3 Compatible。未查看其他提供方或执行同步。 | [配置](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/cloud-top-crop.png) · [策略与状态](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/cloud-bottom-crop.png) · [冲突](/home/lipiston/Documents/codes/salp/docs/ryugi/references/nyaterm-settings/cloud-end-crop.png) |

## 数据传输：不能把参考控件当作 salp 已有能力

| 参考项 | salp 当前代码行为 | 后续设计需要补齐的部分 |
| --- | --- | --- |
| 默认下载目录、下载前询问 | 每次下载动作先选择目录；Android 使用系统目录选择与授权。 | 偏好持久化、默认目录失效时的回退、平台区别。 |
| 同名文件策略 | 提示“跳过／保留双方”；上传与桌面下载使用临时文件和不覆盖提交。 | 若提供默认策略，仍需处理运行中冲突及目标变化；覆盖属于独立行为变更。 |
| 上传／下载并发数 | 每个 SFTP 会话以单个 drain 循环逐个运行任务。 | 调度、连接限制、取消、状态汇总；底层请求并行数不等于文件任务并发数。 |
| 自动重试次数 | 支持失败或取消后手动重试，重置已传字节。 | 自动重试时机、次数、错误分类、取消与锁定的优先级。 |
| 断点续传 | 当前从头重试，失败会清理临时文件。 | 偏移、部分文件生命周期、源文件变化核对，不能只加开关。 |
| 缓冲区、权限、时间戳 | 当前没有对应用户偏好；传输调用存在固定参数。 | 服务端支持、平台差异和实际应用点。不能把 NyaTerm 的界面数值当成 salp 默认值。 |
| 外部编辑器 | 内置文本预览，上限 1 MiB。 | 本地副本、编辑后回传、远端变化冲突及生命周期。 |

代码依据：

- [SFTP 会话、队列与传输](/home/lipiston/Documents/codes/salp/apps/salp/lib/core/sftp_session.dart)
- [目录选择、冲突提示和预览](/home/lipiston/Documents/codes/salp/apps/salp/lib/ui/sftp_view.dart)

## 对第一轮方案的实际影响

1. 保留“外观／终端／安全／同步／关于”五类，先把已有功能组织清楚。文件传输有真实偏好可配置时再新增分类；不要为参考产品的全部功能预留空页。
2. 外观与操作行为分开。字体字段旁给出诚实的回退说明；salp 目前不能可靠识别请求字体是否实际使用，不展示未经检测的“可用”徽标。
3. 高亮继续展示规则、颜色、顺序、全局／主机继承和预览，保留显式 ANSI 颜色语义。
4. 可借鉴快捷键的搜索与冲突反馈，但自定义快捷键、网页搜索、翻译和监控仍是独立需求。
5. MCP 借鉴状态与权限的分组方式。salp 已有服务开关、agent 主机范围和审批模式，不能等同于内置 AI 或外部 CLI 账户接入。
6. 文件传输与配置云同步、程序诊断与终端日志、终端查找与网页搜索均须明确区分。

补充代码依据：[外观偏好](/home/lipiston/Documents/codes/salp/apps/salp/lib/core/appearance.dart)、[字体回退提示与设置](/home/lipiston/Documents/codes/salp/apps/salp/lib/ui/workbench.dart)、[高亮编辑器](/home/lipiston/Documents/codes/salp/apps/salp/lib/ui/highlight_dialog.dart)、[MCP 设置](/home/lipiston/Documents/codes/salp/apps/salp/lib/ui/mcp_dialog.dart)。

统一方案见[设置改版计划](/home/lipiston/Documents/codes/salp/docs/ryugi/specs/2026-11-27-settings-redesign-plan.md)。所有建议尚未写入产品。
