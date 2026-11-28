# 文件工作区连续使用交接

2026-11-27。持续推进的第二批文件管理改进。原工作区中的前序修改保留，本轮未提交、推送或发布。实现、自动检查与Linux运行包已完成；两组视觉效果待用户验收。

## 已实现

- 切换主机总览、设置和其他会话后，保留文件页筛选词、排序、隐藏文件选项、有效勾选、列表滚动位置和队列收起状态。
- 每个SFTP会话有自己的临时浏览状态，不写入磁盘设置。刷新核对选择，换目录清空选择并回到顶部；锁定或关闭清理浏览状态。页面隐藏时同样清理，旧筛选弹窗不能把状态恢复回来。
- 文件页内支持 `Ctrl+L` 路径、`Ctrl+F` 筛选、`F5` / `Ctrl+R` 刷新、`Alt+←/→` 历史、`Alt+↑` 上级。`Esc` 清空筛选，再按一次返回文件区。
- 短窗口使用筛选弹窗；模态窗口阻止后台快捷键。文本框保留Ctrl+A等文字编辑操作。关闭快捷键说明后焦点回到文件页，缩窄窗口仍可继续使用键盘。
- MD3E主题、表面层级、圆角和控件沿用现有设计，只在浏览菜单加入快捷键说明。

## 复现与验证

原生复现显示：选择beta文件、切到主机总览再返回，筛选和勾选消失。行为测试补充发现长列表滚动900后返回0；设置页原本已保留页面，不误报为同一故障。

| 检查 | 本轮结果 |
| --- | --- |
| 静态分析 | 无问题 |
| 完整常规测试 | 263通过、87按环境条件跳过 |
| 隔离SFTP专项 | 15通过，覆盖字节路径、超时、目录历史与选择器授权 |
| 原生Linux界面 | 5场景通过：本轮连续使用、前轮文件布局／实际传输、日常SSH流程与3次原标签重连 |
| Wayland运行包 | 新release启动、窗口调整与正常关闭通过；独立探针倍率变化、20次点击及5次按键通过 |
| Linux release | 构建成功，源码与整包清单已记录 |

关键入口：`apps/salp/test/sftp_continuity_test.dart`、`apps/salp/test/sftp_keyboard_test.dart`、`apps/salp/integration_test/sftp_continuity_visual_test.dart`。

原始日志：`.artideck/sdd/2026-11-27-sftp-continuity/`。截图、录屏、清单与Wayland证据：`docs/verification/sftp-continuity/`。`before/`保留修改前截图；最后画面与运行包使用同一份产品源码。

## 程序入口

```text
/home/lipiston/Documents/codes/salp/apps/salp/build/linux/x64/release/bundle/salp
```

保留同目录`lib/`和`data/`。源码标识：`e86a6104c821a2de822f8834c4b0e541467694543e32301c8af9ba1dbf3f129f`；整包标识：`29a10282baa0854eca9df5be06c4444e02faa1691367856c5855d9b1bc373db6`。

## 证据与边界

- 画板：`.artideck/artifacts/artboard/verify-sftp-continuity/canvas.json`，两组为状态保持和键盘操作；未替用户判定视觉通过。输出报告：`.artideck/artifacts/verify/sftp-continuity/verify.xml`。
- 真实目录、上传下载、重名保留双方、失败重试通过临时回环SSH与磁盘验证；系统文件选择器仅返回预设临时文件，未自动操作原生选择器窗口。
- 390×300是完整Linux工作台的逻辑窗口，不是Android实机。录屏为4fps实际渲染采样，不证明动画帧率。
- Wayland输入属于独立显示探针，不是完整SFTP界面的原生键鼠验收。Windows／Android实机、跨倍率显示器和真实中文输入法仍待对应环境。
- 本轮保留“一个会话一个当前滚动位置”，不保存每个历史目录各自的滚动位置。
- SFTP断线检测与原标签恢复尚未实现。下一批先复现空闲断线和处理中断，再区分重新连接、重新读取目录及手动重试任务，避免自动重放文件操作。

计划与来源：`docs/ryugi/specs/2026-11-27-sftp-continuity.md`、`docs/ryugi/references/sftp-continuity/README.md`、`docs/ryugi/2026-11-27-workbench-roadmap.md`。
