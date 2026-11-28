# 主机管理参考

2026-11-27读取官方资料。搜索工具未返回正文，改为直接读取官方站点；对应正文快照保存在本目录。

| 来源 | 观察 | Salp取舍 |
| --- | --- | --- |
| [Termius：Groups and tags](https://docs.termius.com/organize-and-connect-to-hosts/groups-and-tags) | 分组用于组织具有共同特征的主机；也有嵌套和继承设置 | 本轮提供已有分组选择，继续使用现有平铺字符串分组，不移植继承模型 |
| [Termius：Connecting to a server](https://docs.termius.com/organize-and-connect-to-hosts/connecting-to-a-server) | 连接配置围绕地址、协议、认证方式组织 | 编辑器按连接／认证／跳板分区，保留现有协议能力 |
| [WinSCP：Login dialog](https://winscp.net/eng/docs/ui_login) | “Clone to New Site”允许以已有站点为基础创建新站点；编辑和保存是独立步骤 | 复制先打开草稿，保存后才创建新ID，不直接生成未经检查的副本 |
| [MobaXterm：Documentation](https://mobaxterm.mobatek.net/documentation.html) | Session manager集中创建和保存连接；SSH设置分别描述主机、用户、端口和私钥 | 保留明确字段和默认端口，修复协议切换后的错误默认值，不复制整套高级参数 |

Royal TS文档尝试：组织页返回404，根页仅得到动态入口，未取得足够正文。本轮不据此声称其具体行为，也不依赖印象补写比较。

这些资料提供交互参考，不意味着复制其界面或全部功能。视觉以当前Salp的MD3E主题、字号和表面层级为准。
