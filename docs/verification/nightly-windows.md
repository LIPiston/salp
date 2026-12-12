# Nightly Windows 失败修复记录

修复位于独立分支 `fix/nightly-windows`，首个修复提交为 `cfce322f377364ce09fdb45566d7cf4277e90a78`。两次 Windows 验证分别发现损坏日志行定位和进程输出等待的残留问题，均已继续修正；最新本地回归通过，Windows 最终结果待复验。修复尚未进入远端 main，也未发布新安装包。

## 原失败及根因

最近一次 nightly：[48756982900](https://github.com/LIPiston/salp/actions/runs/48756982900)，2026-12-11，源码 `8630ee660303d4eacf86db385c51094116e01c59`。Windows job `149886994438` 已完成原生依赖构建，在 `Run Windows tests and native app flow` 中的 Flutter 测试阶段失败，结果为 977 通过、106 跳过、4 失败。发布包和安装包步骤因此未执行。

| 失败用例 | 已查明的原因 | 修复 |
| --- | --- | --- |
| `file_association_test.dart` 的实际进程测试 | 写死 `/usr/bin/python3`，Windows 无法启动；后续 `/bin/false` 也不能验证 Windows 下真正的非零退出。改正后又发现 `open()` 最多检查进程 1 秒，返回时输出未必生成 | 从 PATH 选择 Windows 的 `python` 或其他平台的 `python3`；使用 Python 明确退出 7 并断言错误码；不存在的程序使用临时目录下的路径；等待捕获脚本发布已完成的结果文件 |
| `sftp_file_association_test.dart` 的打开关联应用测试 | 同样写死 Linux Python 路径，等待输出文件超时；源文件路径还混用了路径分隔符。后续运行读到了刚创建但尚未写完的空 JSON | 按平台选择 Python，源文件使用 `File.fromUri` 构建本机路径；脚本先写并关闭 `.pending` 文件，再重命名为结果文件，测试等待结果文件 |
| `logs_panel_test.dart` 的损坏日志测试 | 基于构造路径的 widget key 与 Windows 目录枚举得到的路径不一致；首次仅修正路径分隔符后仍失败，日志没有打印实际 key，不能进一步断定长短路径的影响 | 文件用 `File.fromUri` 构建，点击测试已唯一确认的“信息不可读”文字，验证用户可见的同一行和读取失败提示 |
| `close_to_tray_test.dart` 的 Workbench dispose 测试 | 200 次零延迟循环没有保证真实文件 I/O 完成，关闭通知尚未发生就断言和删除目录，随后产生文件占用错误 | 复用现有 `pumpCommitted`，等待关闭通知并交替推进真实 I/O 与测试 zone，保留共享关闭 future 的断言 |

只修改上述四个测试文件，没有跳过测试、删除断言或改变产品代码、构建脚本和 CI 配置。新增的退出码断言区分“程序已启动但失败”和“程序不存在”。

## 本轮验证

工作目录为独立 worktree 的 `apps/salp`，Linux，项目固定的 Flutter 工具链。先在未修改的远端 main 基线上运行相关四个文件，21 项通过；Windows 的失败证据来自上述实际 nightly 日志，并未声称 Linux 重现了 Windows 特有错误。

修复后执行：

```sh
python3 tool/run.py flutter test --no-pub test/file_association_test.dart test/sftp_file_association_test.dart test/logs_panel_test.dart test/close_to_tray_test.dart --reporter expanded
```

最新一次修正进程输出等待后，实际结果：`00:06 +21: All tests passed!`，没有跳过。两个进程脚本保留 2 秒延迟，超过产品 `open()` 的 1 秒启动检查，覆盖慢启动及输出写入场景；同时覆盖 SFTP 打开/预览、损坏日志、日志导出和权限、托盘退出及 MCP 资源关闭。

```sh
python3 tool/run.py flutter analyze --no-pub
```

最新一次实际结果：`No issues found! (ran in 1.8s)`。修改文件已格式化；`git diff --check` 退出 0。

## Windows 验证进度

独立 `windows.yml` 工作流验证完整 Windows 测试、原生应用流程、便携包和安装包。工具权限检查曾两次阻止推送；用户随后在终端成功推送，并于 2026-12-12 启动运行 `48906982437`，Windows job 为 `150412340089`。

该运行于 2026-12-12T00:47:19Z 结束：Windows 测试 980 通过、106 跳过、1 失败。原来的真实进程、SFTP 关联应用和 Workbench dispose 用例均已通过。唯一失败仍为 `a damaged log remains visible without hiding readable session records`：`log-row-...broken.salp-log` 找不到匹配 widget。测试此前已确认“信息不可读”恰有一处，改为点击此可见文字后仍保留读取失败、可读日志不受影响及无异步异常的断言。

补正日志行定位的提交 `0528599f9443448a7302cb8f7466951df0f6e63c` 已由用户推送并启动 [Windows 验证 48908824484](https://github.com/LIPiston/salp/actions/runs/48908824484)，Windows job `150418621661` 于 2026-12-12T01:00:54Z 结束。静态分析通过，测试 979 通过、106 跳过、2 失败；损坏日志用例已通过。两个关联应用用例分别在读取输出时出现文件不存在和空 JSON，显示测试没有等待捕获脚本完成。

在修改等待逻辑前，为两个原有脚本分别加入 2 秒的输出前延迟和创建空文件后的写入延迟。本地运行这两个文件，实际得到同样的 `PathNotFoundException` 和 `FormatException: Unexpected end of input`，3 通过、2 失败。随后脚本改为写完并关闭同目录 `.pending` 文件再调用 `os.replace` 发布结果，普通测试也等待结果文件；保留 2 秒延迟后，上述 21 项回归通过。没有延长产品的启动检查，也没有把超时当作进程失败。

两次 Windows 运行都因单元测试失败，后续 Windows agent fixture、原生应用流程、便携包和安装包步骤未执行。最新改动仍需 Windows 完整复验，不能把这些运行作为构建已恢复的证明。没有触发会发布 nightly 的工作流。

原工作区 `/home/lipiston/Documents/codes/salp` 的 main 保持干净，仍有原先未推送的 3 个提交；没有把它们加入本修复分支。独立 worktree 保留在 `/home/lipiston/.local/share/opencode/worktree/3316fb/nightly-windows-fix`，供继续验证。
