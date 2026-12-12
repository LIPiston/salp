# Nightly Windows 失败修复记录

修复代码已提交到本地独立分支 `fix/nightly-windows`，提交 `cfce322f377364ce09fdb45566d7cf4277e90a78`。Linux 下相关 21 项测试和静态分析通过；Windows 上的完整验证尚未执行。工具权限检查两次拒绝分支推送，用户确认允许推送后仍返回 `Permission denied: shell`，没有提供更具体的原因。修复尚未进入远端 main，也未发布新安装包。

## 原失败及根因

最近一次 nightly：[48756982900](https://github.com/LIPiston/salp/actions/runs/48756982900)，2026-12-11，源码 `8630ee660303d4eacf86db385c51094116e01c59`。Windows job `149886994438` 已完成原生依赖构建，在 `Run Windows tests and native app flow` 中的 Flutter 测试阶段失败，结果为 977 通过、106 跳过、4 失败。发布包和安装包步骤因此未执行。

| 失败用例 | 已查明的原因 | 修复 |
| --- | --- | --- |
| `file_association_test.dart` 的实际进程测试 | 写死 `/usr/bin/python3`，Windows 无法启动；后续 `/bin/false` 也不能验证 Windows 下真正的非零退出 | 从 PATH 选择 Windows 的 `python` 或其他平台的 `python3`；使用 Python 明确退出 7 并断言错误码；不存在的程序使用临时目录下的路径 |
| `sftp_file_association_test.dart` 的打开关联应用测试 | 同样写死 Linux Python 路径，等待输出文件超时；源文件路径还混用了路径分隔符 | 按平台选择 Python，源文件使用 `File.fromUri` 构建本机路径 |
| `logs_panel_test.dart` 的损坏日志测试 | 手工拼出的路径含混合分隔符，与 Windows 目录枚举得到的路径不一致，基于路径的 widget key 无法匹配 | 使用 `File.fromUri` 构建损坏日志文件路径 |
| `close_to_tray_test.dart` 的 Workbench dispose 测试 | 200 次零延迟循环没有保证真实文件 I/O 完成，关闭通知尚未发生就断言和删除目录，随后产生文件占用错误 | 复用现有 `pumpCommitted`，等待关闭通知并交替推进真实 I/O 与测试 zone，保留共享关闭 future 的断言 |

只修改上述四个测试文件，没有跳过测试、删除断言或改变产品代码、构建脚本和 CI 配置。新增的退出码断言区分“程序已启动但失败”和“程序不存在”。

## 本轮验证

工作目录为独立 worktree 的 `apps/salp`，Linux，项目固定的 Flutter 工具链。先在未修改的远端 main 基线上运行相关四个文件，21 项通过；Windows 的失败证据来自上述实际 nightly 日志，并未声称 Linux 重现了 Windows 特有错误。

修复后执行：

```sh
python3 tool/run.py flutter test --no-pub test/file_association_test.dart test/sftp_file_association_test.dart test/logs_panel_test.dart test/close_to_tray_test.dart --reporter expanded
```

实际结果：`00:07 +21: All tests passed!`，没有跳过。覆盖关联应用真实进程及失败路径、SFTP 打开/预览、损坏日志、日志导出和权限、托盘退出及 MCP 资源关闭。

```sh
python3 tool/run.py flutter analyze --no-pub
```

实际结果：`No issues found! (ran in 13.8s)`。四个修改文件已格式化；`git diff --cached --check` 在提交前退出 0。

## 尚未验证和阻塞

计划推送仅包含该修复的分支，然后运行独立 `windows.yml` 工作流，验证完整 Windows 测试、原生应用流程、便携包和安装包。当前环境是 Linux，没有可用的 Windows 运行器；工具权限检查阻止了 `git push -u origin fix/nightly-windows`，包括用户明确同意后的再次执行。没有绕过此权限检查，也没有触发会发布 nightly 的工作流。

需要解除工具对这次分支推送的拦截后才能完成 Windows 验证。此记录不能作为 Windows 构建已恢复或 nightly 已修复上线的证明。

原工作区 `/home/lipiston/Documents/codes/salp` 的 main 保持干净，仍有原先未推送的 3 个提交；没有把它们加入本修复分支。独立 worktree 保留在 `/home/lipiston/.local/share/opencode/worktree/3316fb/nightly-windows-fix`，供继续验证。
