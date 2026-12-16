// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get codeEditor => '代码编辑器';

  @override
  String get codeFind => '查找';

  @override
  String get codeReplace => '替换为';

  @override
  String get codeAll => '全部替换';

  @override
  String get codeIndent => '缩进';

  @override
  String get codeUndo => '撤销';

  @override
  String get codeRedo => '重做';

  @override
  String get codeNext => '下一处';

  @override
  String get appName => 'salp';

  @override
  String get filesAssociations => '文件关联';

  @override
  String get filesAssociationsNote =>
      '为扩展名选择本地应用。双击或“打开”使用关联应用；未关联的文件继续文本预览。远端文件先下载到本地目录；外部应用中的修改不会自动上传。关联配置仅保存在此设备。';

  @override
  String get filesAssociationsEmpty => '还没有文件关联，添加后可用偏好的应用打开文件。';

  @override
  String get filesAssociationAdd => '应用关联';

  @override
  String get filesAssociationExtension => '文件扩展名';

  @override
  String get filesAssociationApplication => '应用程序路径';

  @override
  String get filesAssociationChoose => '选择应用程序';

  @override
  String get filesAssociationArguments => '启动参数 · 每行一个';

  @override
  String filesAssociationArgumentsHint(String file) {
    return '单独一行填写 $file 作为文件路径；不填时将路径追加到末尾。空格会保留，无需 shell 引号。支持 .tar.gz 等复合扩展名。';
  }

  @override
  String get filesAssociationInvalid => '请输入 .txt 等扩展名和应用程序路径，启动参数最多 64 个。';

  @override
  String get filesAssociationSaveFailed => '未能保存关联，输入和原配置均已保留，请重试。';

  @override
  String get filesAssociationOpenFailed =>
      '无法打开应用，请在“文件关联”检查程序路径和参数。本地文件已保留，可重试或使用“文本预览”。';

  @override
  String get filesAssociationOpened => '已交给关联应用打开';

  @override
  String get filesAssociationDownloading => '正在下载到本地目录，完成后打开…';

  @override
  String get filesTextPreview => '文本预览';

  @override
  String get appRetry => '重试';

  @override
  String get appOpeningVaultError => '无法打开系统安全存储或本地保险库。请解锁系统密钥库后重试；已有数据会保留。';

  @override
  String appTemporaryFilesPending(num count) {
    return '$count 个临时文件暂时无法清理，请恢复目标目录访问后重新打开应用。';
  }

  @override
  String get auxCommonBack => '返回';

  @override
  String get auxCommonCancel => '取消';

  @override
  String get auxCommonClose => '关闭';

  @override
  String get auxCommonConfirm => '确定';

  @override
  String get auxBackgroundTitle => '自定义背景';

  @override
  String get auxBackgroundDescription => '图片保存在本机。在线图片仅在点击应用时下载。';

  @override
  String get auxBackgroundChooseImage => '选择本机图片';

  @override
  String get auxBackgroundRemove => '移除背景';

  @override
  String get auxBackgroundUrlLabel => '在线图片 URL';

  @override
  String get auxBackgroundUrlHint => 'https://…/image.png';

  @override
  String get auxBackgroundApplyUrl => '应用在线图片';

  @override
  String get auxBackgroundLoading => '正在读取与验证图片…';

  @override
  String get auxBackgroundUpdateFailed => '背景未更新，已保留原图片';

  @override
  String get auxBackgroundPreview => '背景预览 · Terminal 0123456789';

  @override
  String auxBackgroundOpacity(int percent) {
    return '不透明度 $percent%';
  }

  @override
  String auxBackgroundBlur(int px) {
    return '模糊 $px px';
  }

  @override
  String get auxBackgroundScopeLabel => '应用范围';

  @override
  String get auxBackgroundScopeWorkspace => '工作台';

  @override
  String get auxBackgroundScopeTerminal => '终端';

  @override
  String get auxBackgroundScopeBoth => '工作台与终端';

  @override
  String get auxBackgroundFitLabel => '显示方式';

  @override
  String get auxBackgroundFitCover => '填充';

  @override
  String get auxBackgroundFitContain => '适应';

  @override
  String get auxBackgroundFitTile => '平铺';

  @override
  String get auxFontTitleTerminal => '选择终端字体';

  @override
  String get auxFontTitleUi => '选择界面字体';

  @override
  String get auxFontSearchLabel => '搜索系统字体';

  @override
  String get auxFontShowAll => '显示全部字体';

  @override
  String get auxFontShowAllHint => '默认只列出已确认的等宽字体';

  @override
  String get auxFontLoading => '正在加载字体…';

  @override
  String get auxFontReadFailed => '无法读取系统字体，请重试';

  @override
  String get auxFontLoadFailed => '字体无法加载，已保留原选择';

  @override
  String get auxFontSystemDefault => '系统默认';

  @override
  String get auxFontReading => '正在读取系统字体…';

  @override
  String auxFontCurrentUnavailable(String family) {
    return '$family · 当前不可用';
  }

  @override
  String get auxFontFallback => '使用系统字体回退';

  @override
  String get auxFontMonospaceHint => '等宽 · Aa 中文 0123456789';

  @override
  String get auxFontProportionalHint => 'Aa 中文 0123456789';

  @override
  String get auxFontRefresh => '刷新列表';

  @override
  String get auxHighlightTitleGlobal => '终端规则着色';

  @override
  String get auxHighlightTitleHost => '此主机的着色规则';

  @override
  String get auxHighlightInherit => '继承全局规则';

  @override
  String get auxHighlightInheritHint => '预览使用全局规则；关闭继承后可保存独立规则。';

  @override
  String get auxHighlightEnable => '启用规则着色';

  @override
  String get auxHighlightEnableHint => '保留程序显式 ANSI 颜色，仅改变显示';

  @override
  String get auxHighlightOrderInfo =>
      '按列表顺序匹配，先匹配的规则优先。正则在独立任务中计算，超时仅停用当前会话着色。';

  @override
  String get auxHighlightRuleLimit => '最多 64 条规则';

  @override
  String get auxHighlightInvalid => '规则无效';

  @override
  String get auxHighlightSaveFailed => '保存失败或授权失效';

  @override
  String get auxHighlightRegex => '正则';

  @override
  String get auxHighlightLiteral => '字面量';

  @override
  String get auxHighlightWholeLine => '整行';

  @override
  String get auxHighlightSegment => '匹配段';

  @override
  String get auxHighlightRaise => '提高优先级';

  @override
  String get auxHighlightDelete => '删除规则';

  @override
  String get auxHighlightPatternLabel => '匹配内容或正则';

  @override
  String get auxHighlightRegexExpression => '正则表达式';

  @override
  String get auxHighlightWholeLineToggle => '整行着色';

  @override
  String get auxHighlightColorRed => '红';

  @override
  String get auxHighlightColorYellow => '黄';

  @override
  String get auxHighlightColorTeal => '青绿';

  @override
  String get auxHighlightColorBlue => '蓝';

  @override
  String get auxHighlightColorPurple => '紫';

  @override
  String get auxHighlightAddPreview => '添加并预览';

  @override
  String get auxHighlightSave => '保存规则';

  @override
  String get auxHighlightBuiltinTitle => '内置分类';

  @override
  String get auxHighlightBuiltinGeneral => '通用规则';

  @override
  String get auxHighlightBuiltinSpecialized => '仅命令输出';

  @override
  String get auxHighlightBuiltinRegex => '正则';

  @override
  String get auxHighlightBuiltinLiteralWords => '文本词';

  @override
  String get auxHighlightBuiltinStructured => '结构化';

  @override
  String get auxHighlightBuiltinStructuredHint =>
      '作为结构化行解析的配色来源，应用于已识别的命令输出和提示符输入。';

  @override
  String get auxHighlightBuiltinSpecializedHint => '作为命令输出角色解析的配色来源，不单独匹配文本。';

  @override
  String get auxHighlightBuiltinHostHint => '内置分类使用全局设置；主机规则只会替换自定义规则。';

  @override
  String get auxImportIncludeLocalOnly => 'Include目前仅支持本地文件目录';

  @override
  String get auxImportChooseScopeFailed => '选择目录失败或授权已失效';

  @override
  String get auxImportWindowClosed => '窗口已关闭';

  @override
  String get auxImportIncludeLocalFile => 'Include仅支持本地文件';

  @override
  String get auxImportReadFailed => '读取或解析失败，未修改现有配置';

  @override
  String get auxImportCommitFailed => '导入失败，现有配置已保留';

  @override
  String get auxImportConflictSuffix => '（导入）';

  @override
  String get auxImportBackToHosts => '返回主机';

  @override
  String get auxImportTitle => '导入主机配置';

  @override
  String get auxImportChooseIncludeDir => '选择 Include 允许目录（可选）';

  @override
  String auxImportAllowedDir(String path) {
    return '允许目录：$path';
  }

  @override
  String get auxImportIncludeInfo =>
      '只展开文件顶部Include；相对路径及~/以所选目录为根，常规用户配置选择.ssh目录。条件Include、越界或循环会停止预览。';

  @override
  String get auxImportChooseFile => '选择配置文件';

  @override
  String get auxImportInfo => '仅导入预览中列出的主机字段。密码和私钥不会自动读取；同名主机保留双方。';

  @override
  String get auxImportNyaTermInfo =>
      '支持 NyaTerm version 1 JSON 及加密 .nya 备份中的 SSH/Telnet 主机。加密备份会要求输入文件密码；可读取的主机与凭据引用会映射到新主机。OTP、证书、代理、额外账户及无法解析的引用会跳过并逐项警告。已存在的主机与凭据不会被覆盖。';

  @override
  String get auxImportWindTermInfo =>
      '支持 WindTerm user.sessions 中的 SSH/Telnet 主机。加密登录信息和凭据引用需手动配置。';

  @override
  String auxImportHostsReady(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 台主机可以导入',
      zero: '没有可导入的主机',
    );
    return '$_temp0';
  }

  @override
  String auxImportWarnings(int count) {
    return '$count 项未导入或需确认';
  }

  @override
  String auxImportHostSubtitle(String protocol, String target, int jumps) {
    return '$protocol · $target · 跳板 $jumps';
  }

  @override
  String get auxImportImporting => '导入中…';

  @override
  String get auxImportCommit => '导入预览中的主机';

  @override
  String get auxLogsTitle => '终端日志设置';

  @override
  String get auxLogsIntro =>
      '新连接默认自动记录。设置和正则规则仅在本机加密保存，不同步。脱敏规则用于下次开启的日志，不会修改已有日志。保留期和每主机大小清理会立即应用，活动日志停止后可清理。';

  @override
  String get auxLogsEnabled => '自动记录会话日志';

  @override
  String get auxLogsEnabledHelp => '新连接建立后自动开始记录；关闭后不再自动记录新连接，仍可在会话工具菜单中手动开启。';

  @override
  String get auxLogsRetention => '保留期限';

  @override
  String auxLogsDays(int days) {
    return '$days 天';
  }

  @override
  String get auxLogsMaxTotal => '每主机日志上限';

  @override
  String get auxLogsRedact => '按正则规则脱敏';

  @override
  String get auxLogsSecretsLabel => '脱敏正则规则（每行一条）';

  @override
  String get auxLogsSecretsHelp =>
      '最多32条，每条最多256字符；必须是可编译且不能匹配空串的正则。匹配不跨行；未命中的内容仍会被记录。';

  @override
  String get auxLogsRedactNote =>
      '每处命中会替换为随机的 <…> 字符串，不保留原文长度。匹配不跨行；单行超过4096字符时会分段匹配，跨段命中可能漏掉。脱敏仅影响日志，不改变终端显示。';

  @override
  String get auxLogsSaveFailed => '保存或清理失败；请检查日志设置';

  @override
  String get auxLogsSave => '保存设置';

  @override
  String get auxQuickSwitchTitle => '快速切换';

  @override
  String get auxQuickSwitchClose => '关闭快速切换';

  @override
  String get auxQuickSwitchSearch => '搜索会话、主机或操作';

  @override
  String get auxQuickSwitchNoMatches => '没有匹配项，试试名称、地址或分组';

  @override
  String get auxQuickSwitchFooter => '↑ ↓ 选择 · Enter 打开 · Esc 关闭';

  @override
  String get auxSensitivePasswordLabel => '当前主密码';

  @override
  String get auxSensitivePolicyChanged => '保护设置已变化';

  @override
  String get auxSensitiveAuthFailed => '主密码不正确或授权已失效，请重试';

  @override
  String get auxSensitiveVerifyChange => '验证当前主密码以更改再认证';

  @override
  String get auxSensitiveChangeFailed => '未更改保护，请检查当前主密码或重新打开设置';

  @override
  String get auxSensitiveTitle => '敏感操作再认证';

  @override
  String get auxSensitiveIntro =>
      '各类默认开启；设置主密码后生效。更改开关需验证当前主密码。关闭仅跳过该类再次验证，保险库和日志仍加密，应用锁定与同步验证继续生效。普通连接不增加主密码验证。';

  @override
  String get auxSensitiveNeedMaster => '请先返回设置创建主密码；纯本地使用仍可不设置。';

  @override
  String get auxSerialTitle => '串口终端';

  @override
  String get auxSerialIntro => '配置仅保存在本机，不同步设备路径。载入配置后点击打开串口连接。';

  @override
  String auxSerialLoad(String name) {
    return '载入：$name';
  }

  @override
  String auxSerialDeleteProfile(String name) {
    return '删除$name';
  }

  @override
  String get auxSerialProfileName => '配置名称';

  @override
  String get auxSerialSaveProfile => '保存当前配置';

  @override
  String get auxSerialChooseDevice => '选择设备或填写设备路径';

  @override
  String get auxSerialRefreshDevices => '刷新设备';

  @override
  String get auxSerialDevicePath => '设备路径';

  @override
  String get auxSerialDeviceHint => '/dev/ttyUSB0 或 COM3';

  @override
  String get auxSerialBaud => '波特率';

  @override
  String get auxSerialDataBits => '数据位';

  @override
  String get auxSerialStopBits => '停止位';

  @override
  String get auxSerialParity => '校验';

  @override
  String get auxSerialFlow => '流控制';

  @override
  String get auxSerialNone => '无';

  @override
  String get auxSerialOdd => '奇校验';

  @override
  String get auxSerialEven => '偶校验';

  @override
  String get auxSerialMark => '标记校验';

  @override
  String get auxSerialSpace => '空格校验';

  @override
  String get auxSerialLoadFailed => '配置不可读取或授权已失效';

  @override
  String get auxSerialReplaceTitle => '替换串口配置？';

  @override
  String auxSerialReplaceBody(String name) {
    return '将替换本机保存的“$name”参数。';
  }

  @override
  String get auxSerialSaved => '已保存配置';

  @override
  String get auxSerialSaveFailed => '保存失败或授权已失效';

  @override
  String get auxSerialDeleteTitle => '删除串口配置？';

  @override
  String auxSerialDeleteBody(String name) {
    return '删除本机配置“$name”。';
  }

  @override
  String get auxSerialDeleteFailed => '删除失败或授权已失效';

  @override
  String get auxSerialOpen => '打开串口';

  @override
  String get auxSerialInvalid => '请输入有效串口参数，并确认应用已解锁';

  @override
  String get auxServerStatusTitle => '服务器状态';

  @override
  String get auxServerStatusConnectingProbe => '正在建立采样通道…';

  @override
  String get auxServerStatusDisconnectedPaused => '连接已断开，状态面板已暂停';

  @override
  String get auxServerStatusUnsupported => '此会话不支持服务器状态（仅 SSH/Mosh）';

  @override
  String get auxServerStatusPaused => '面板已暂停';

  @override
  String get auxServerStatusDisconnected => '连接已断开';

  @override
  String get auxServerStatusMemory => '内存';

  @override
  String auxServerStatusUptime(String uptime) {
    return '运行 $uptime';
  }

  @override
  String get auxServerStatusLoading => '正在采集…';

  @override
  String auxServerStatusProcessCount(int count) {
    return '$count 项 · 最多 50 行';
  }

  @override
  String get auxServerStatusCollapsed => '默认折叠 · 展开后采集';

  @override
  String get auxServerStatusProcesses => '进程';

  @override
  String get auxServerStatusNoProcesses => '没有可显示的进程';

  @override
  String get auxServerStatusExpandProcesses => '展开后读取进程列表';

  @override
  String auxServerStatusDockerCount(int count) {
    return '$count 个容器 · 最多 50 行';
  }

  @override
  String get auxServerStatusNoContainers => '没有运行中的容器';

  @override
  String get auxServerStatusExpandContainers => '展开后读取容器列表';

  @override
  String get auxServerStatusRetry => '重试';

  @override
  String get auxSnippetsSessionChanged => '会话已变更';

  @override
  String get auxSnippetsInvalid => '请输入名称；片段不能超过 64 KiB';

  @override
  String get auxSnippetsDeleted => '已删除';

  @override
  String get auxSnippetsSaved => '已保存';

  @override
  String get auxSnippetsFailed => '操作未完成，请检查内容或重新打开片段';

  @override
  String get auxSnippetsNotConnected => '尚未连接';

  @override
  String get auxSnippetsSessionUnavailable => '会话不可用，请重新连接后打开片段';

  @override
  String get auxSnippetsTitle => '命令片段';

  @override
  String get auxSnippetsSearch => '搜索分组或名称';

  @override
  String get auxSnippetsAll => '全部';

  @override
  String get auxSnippetsUngrouped => '未分组';

  @override
  String get auxSnippetsNameLabel => '分组 / 名称';

  @override
  String get auxSnippetsNameHint => '维护 / 查看磁盘';

  @override
  String get auxSnippetsBodyLabel => '发送前预览并编辑内容';

  @override
  String get auxSnippetsNote => '粘贴会发送当前可见内容；片段中如含换行，远端可能立即执行。不会自动追加回车。';

  @override
  String get auxSnippetsDelete => '删除';

  @override
  String get auxSnippetsSave => '保存片段';

  @override
  String get auxSnippetsPaste => '粘贴到当前会话';

  @override
  String get auxSplitDragLabel => '拖动调整分屏大小';

  @override
  String get auxSyncTitle => 'WebDAV 加密同步';

  @override
  String get auxSyncDescription => '同步主机、分组、密码、私钥和片段。外观偏好与主机密钥信任保留在本机。';

  @override
  String get auxSyncUrlLabel => 'HTTPS 文件地址';

  @override
  String get auxSyncUrlHint => 'https://example.com/dav/salp.vault';

  @override
  String get auxSyncUrlInfo =>
      '填写现有目录中的同步地址；应用会创建相邻的加密版本目录。已有旧文件保留原样，请先升级所有设备。';

  @override
  String get auxSyncUsernameLabel => 'WebDAV 用户名';

  @override
  String get auxSyncPasswordLabel => 'WebDAV 密码或应用密码';

  @override
  String get auxSyncCredentialNote => '连接配置仅保存在本机加密保险库。服务器只能看到加密文件的大小和修改时间。';

  @override
  String get auxSyncPrepareTitle => '准备同步';

  @override
  String get auxSyncPrepareDescription => '点击“保存连接并预览”会保存上方配置，并连接服务器读取加密记录。';

  @override
  String get auxSyncMasterLabel => '应用主密码';

  @override
  String get auxSyncRemoteMasterLabel => '远端新主密码（通常留空）';

  @override
  String get auxSyncMasterNote =>
      '其他设备更改主密码后，在此输入新密码；同步成功后本机也会改用新密码。主密码不会保存或发送给服务器。';

  @override
  String get auxSyncPreviewTitle => '同步预览';

  @override
  String auxSyncPreviewSummary(int local, int remote, int conflicts) {
    return '$local 项本地记录 · $remote 项远端记录 · $conflicts 项冲突';
  }

  @override
  String get auxSyncPreviewNote => '独立修改会自动合并。冲突必须逐项选择，上传前会保存双方加密备份。';

  @override
  String auxSyncBranchInfo(String branch, int remaining) {
    return '$branch\n左侧为本地及已确认的合并结果；右侧为本次远端分支。尚余 $remaining 个分支，全部确认后才上传。';
  }

  @override
  String get auxSyncReveal => '显示详细内容（含密码、私钥）';

  @override
  String get auxSyncNoConflicts => '没有冲突，可以同步';

  @override
  String get auxSyncLocalConfirmed => '本地与已确认分支';

  @override
  String get auxSyncLocalVersion => '本地版本';

  @override
  String get auxSyncChooseVersion => '选择保留版本';

  @override
  String get auxSyncKeepMerged => '保留当前合并结果';

  @override
  String get auxSyncKeepLocal => '保留本地';

  @override
  String get auxSyncTakeBranch => '采用此分支';

  @override
  String get auxSyncKeepRemote => '保留远端';

  @override
  String get auxSyncBackupTitle => '本地加密备份';

  @override
  String get auxSyncRestoreBackup => '恢复同步备份';

  @override
  String get auxSyncNoBackup => '暂无记录。同步前会保存双方版本，恢复仅修改本机记录。';

  @override
  String get auxSyncMigrate => '迁移到新同步地址';

  @override
  String get auxSyncReprepare => '重新预览';

  @override
  String get auxSyncBusy => '处理中…';

  @override
  String get auxSyncPrepare => '保存连接并预览';

  @override
  String get auxSyncNextBranch => '确认并处理下一分支';

  @override
  String get auxSyncCommit => '同步已确认的版本';

  @override
  String get auxSyncPageClosed => '同步页面已关闭';

  @override
  String get auxSyncDiscardTitle => '放弃未提交的同步信息？';

  @override
  String get auxSyncDiscardBody => '关闭不会保存连接配置或连接服务器。';

  @override
  String get auxSyncContinueEditing => '继续编辑';

  @override
  String get auxSyncDiscard => '放弃修改';

  @override
  String get auxSyncNeedMaster => '请先在安全设置中创建主密码';

  @override
  String get auxSyncWrongMaster => '主密码不正确';

  @override
  String get auxSyncPreviewFailed => '无法完成同步预览；请检查连接和授权状态';

  @override
  String get auxSyncCompleted => '同步完成；双方同步前版本已保存在本地加密备份中';

  @override
  String get auxSyncCommitFailed => '同步未完成；本地数据与双方备份保留。请重新预览核对远端状态';

  @override
  String get auxSyncMigrated =>
      '已填写新的同步地址。请输入主密码并预览，将当前本地记录发布到新地址；旧地址的全部历史继续保留。其他设备需改用这个新地址，再预览合并其离线修改。';

  @override
  String get auxSyncRestored => '已恢复本地记录，恢复前版本可撤销；远端尚未修改';

  @override
  String get auxSyncDeletedEntry => '删除此条目';

  @override
  String auxSyncHostSummary(
    String name,
    String endpoint,
    String group,
    String jumps,
  ) {
    return '$name\n$endpoint\n分组：$group\n跳板：$jumps\n凭据已隐藏';
  }

  @override
  String get auxSyncSnippetHidden => '片段内容已隐藏；显示详细内容后可比较';

  @override
  String get auxSyncAuthExpired => '预览授权已失效，请重新打开同步';

  @override
  String get auxRestoreFailed => '恢复未完成；当前数据保留，请重试';

  @override
  String auxRestoreHost(String name) {
    return '主机：$name';
  }

  @override
  String auxRestoreSnippet(String name) {
    return '片段：$name';
  }

  @override
  String get auxRestoreTitle => '恢复本地备份';

  @override
  String get auxRestoreIntro =>
      '所选版本将替换本地主机、凭据和片段。恢复前版本会保留，可再次进入这里撤销恢复。下次同步前仍需预览确认。';

  @override
  String auxRestoreBackupTime(String time) {
    return '备份时间：$time';
  }

  @override
  String auxRestoreBackupSource(String source) {
    return '备份来源：$source';
  }

  @override
  String get auxRestoreVersionLabel => '选择版本';

  @override
  String get auxRestoreVersionLocal => '同步前的本地版本';

  @override
  String get auxRestoreVersionRemote => '同步前的远端版本';

  @override
  String get auxRestoreVersionUndo => '恢复前的版本（撤销恢复）';

  @override
  String auxRestoreVersionBranch(int index) {
    return '同步前的远端分支 $index';
  }

  @override
  String auxRestoreCounts(int added, int changed, int removed) {
    return '新增 $added · 修改 $changed · 移除 $removed';
  }

  @override
  String get auxRestoreHidden => '凭据和片段内容已隐藏。';

  @override
  String auxRestoreMore(int count) {
    return '另有 $count 项变更';
  }

  @override
  String get auxRestoreMasterLabel => '当前应用主密码';

  @override
  String get auxRestoreBusy => '恢复中…';

  @override
  String get auxRestoreCommit => '替换本地记录';

  @override
  String get auxTerminalSelectFirst => '请先选择终端输出';

  @override
  String get auxTerminalCopied => '已复制所选内容';

  @override
  String get auxTerminalClipboardWriteFailed => '无法写入剪贴板，请重试';

  @override
  String get auxTerminalClipboardEmpty => '剪贴板中没有可粘贴的文字';

  @override
  String get auxTerminalClipboardReadFailed => '无法读取剪贴板，请重试';

  @override
  String get auxTerminalCopy => '复制所选';

  @override
  String get auxTerminalPaste => '粘贴';

  @override
  String get auxTerminalSelectAll => '全选输出';

  @override
  String get auxTerminalSearch => '查找输出';

  @override
  String get auxTerminalNoMatches => '无匹配';

  @override
  String get auxTerminalCaseSensitive => '区分大小写';

  @override
  String get auxTerminalPreviousMatch => '上一处（Shift+Enter）';

  @override
  String get auxTerminalNextMatch => '下一处（Enter）';

  @override
  String get auxTerminalCloseSearch => '关闭查找（Esc）';

  @override
  String get auxTerminalSearchHint => '查找终端输出';

  @override
  String get auxVncHideKeyboard => '隐藏键盘';

  @override
  String get auxVncShowKeyboard => '显示键盘';

  @override
  String get auxVncScaleNote => '画面按窗口缩放 · 不同步剪贴板或重定向文件';

  @override
  String auxTrayOpen(String app) {
    return '打开 $app';
  }

  @override
  String get auxTrayQuit => '退出';

  @override
  String get duplicateLaunchTitle => 'salp 已在运行';

  @override
  String get duplicateLaunchDescription => '已有一个 salp 实例隐藏在托盘。请选择如何处理它的窗口。';

  @override
  String get duplicateLaunchClose => '关闭弹窗';

  @override
  String get duplicateLaunchOpen => '打开已有的 salp';

  @override
  String get duplicateLaunchRemember => '记住下次的做法';

  @override
  String get mcpErrorAndroidUnsupported => 'Android 不提供 MCP';

  @override
  String get mcpErrorAlreadyRunning => 'MCP 已启动或正在切换状态';

  @override
  String get mcpErrorInvalidListen => '请输入有效监听IP与端口';

  @override
  String get mcpErrorNonLoopbackConfirmation => '非回环监听需要确认明文传输风险';

  @override
  String get mcpErrorAllowedHosts => '允许的主机必须为明确IP或域名，不含端口、通配符或路径';

  @override
  String get mcpErrorHostScopeMixed => 'ALL 必须是 agent 主机范围中唯一的条目';

  @override
  String get mcpErrorStartCancelled => 'MCP 启动已取消';

  @override
  String get mcpErrorLocked => '需要解锁 salp';

  @override
  String get mcpErrorStopped => 'MCP 服务已停止';

  @override
  String get mcpErrorAgentRevoked => 'agent 授权已撤销';

  @override
  String get mcpErrorUnauthorized => '需要有效 MCP 凭据';

  @override
  String get mcpErrorHostOrigin => 'Host/Origin 不被允许';

  @override
  String get mcpErrorNoEndpoint => '无此端点';

  @override
  String get mcpErrorTooManyRequests => '请求过多';

  @override
  String get mcpErrorRequestTooLarge => '请求超过 128 KiB 上限';

  @override
  String get mcpErrorInvalidJsonRpc => 'JSON-RPC 格式无效';

  @override
  String get mcpErrorClientContextExpired => 'MCP 客户端上下文已失效，请重新初始化';

  @override
  String get mcpErrorClientContextLimit => '客户端上下文已达上限，请重启服务';

  @override
  String get mcpErrorUnsupportedMethod => '不支持的 MCP 方法';

  @override
  String get mcpErrorOperationFailed => 'MCP 操作失败；不会自动重试';

  @override
  String get mcpErrorAuditUnavailable => 'MCP审计已达容量或不可写，请重新启动MCP';

  @override
  String get mcpErrorScope => '目标不在当前 agent 授权范围';

  @override
  String get mcpErrorProtocol => 'MCP 仅支持 SSH/Mosh 专用会话';

  @override
  String get mcpErrorSessionChanged => '会话上下文已变化，请重新申请操作';

  @override
  String get mcpErrorStructuredNeedsSsh => '结构化工具需要SSH专用会话';

  @override
  String get mcpErrorUnsupportedArgs => '包含不支持的参数，不允许本地文件路径';

  @override
  String get mcpErrorInputSize => '输入必须为 1–65536 字节';

  @override
  String get mcpErrorToolMissing => '工具不存在';

  @override
  String get mcpErrorNotApproved => '操作未获批准';

  @override
  String get mcpErrorSessionBusy => '此代理会话有操作进行中，请等待结果';

  @override
  String get mcpErrorSessionLimit => '代理会话已达 16 个上限';

  @override
  String get mcpErrorNotConnected => '会话尚未连接';

  @override
  String get mcpErrorApprovalChanged => '审批上下文已变化';

  @override
  String get mcpErrorCommandOwnership => '命令不属于此代理会话';

  @override
  String get mcpErrorStructuredConnection => '结构化操作需要已连接的 SSH 专用会话';

  @override
  String get mcpErrorCommandLimit => '请关闭旧命令，最多保留16个';

  @override
  String get mcpErrorCommandInvalid => '命令必须为1–32768字节且不含NUL';

  @override
  String get mcpErrorCommandTimeout => '命令提交超时，结果未知；不会自动重试';

  @override
  String get mcpErrorFileTimeout => '文件操作超时，可能部分完成；不会自动重试';

  @override
  String get mcpErrorUploadLimit => '最多保留4个上传，请先完成或取消';

  @override
  String get mcpErrorUploadManifest => '需要0–64MiB长度及小写SHA-256';

  @override
  String get mcpErrorUploadOwnership => '上传不属于此会话';

  @override
  String get mcpErrorUploadExpired => '上传已失效；请显式取消临时文件后重新开始';

  @override
  String get mcpErrorUploadOffset => '上传偏移或长度无效，必须按顺序发送最多64KiB';

  @override
  String get mcpErrorUploadTempChanged => '远端临时文件已变化';

  @override
  String get mcpErrorUploadIncomplete => '上传尚未完整，不会提交';

  @override
  String get mcpErrorUploadDigest => 'SHA-256校验失败，不会提交';

  @override
  String get mcpErrorUploadTempType => '远端临时文件长度或类型已变化';

  @override
  String get mcpErrorUploadTempGrew => '远端临时文件变长，不会提交';

  @override
  String get mcpErrorUploadRemoteDigest => '远端文件SHA-256或长度不符，不会提交';

  @override
  String get mcpErrorListOffset => '目录偏移必须在0–10000';

  @override
  String get mcpErrorReadRange => '读取范围无效，单次最多64KiB';

  @override
  String get mcpErrorRegularOnly => '只读取普通文件';

  @override
  String get mcpErrorWriteSize => '单次文件写入最多64KiB';

  @override
  String get mcpErrorOverwriteBool => 'overwrite必须为boolean';

  @override
  String get mcpErrorNoPosixRename =>
      '服务器未声明posix-rename@openssh.com版本1，无法原子覆盖';

  @override
  String get mcpErrorOverwriteSource => '覆盖移动仅允许普通文件或符号链接，不移动目录或特殊文件';

  @override
  String get mcpErrorOverwriteTarget => '覆盖目标仅允许普通文件或符号链接，不删除目录或特殊文件';

  @override
  String get mcpErrorBatchSize => '批量操作必须为1–100项';

  @override
  String get mcpErrorBatchEntry => '批量条目无效';

  @override
  String get mcpErrorBatchKind => '仅支持移动或删除';

  @override
  String get mcpErrorBatchArgs => '批量条目参数无效';

  @override
  String mcpErrorPathChoice(String key) {
    return '必须提供$key或${key}Base64之一';
  }

  @override
  String get mcpErrorRemotePath => '远端路径必须为1–4096字节且不含NUL';

  @override
  String get mcpErrorOutputOffset => '输出偏移无效';

  @override
  String get mcpExecutionInterrupted => '传输中断';

  @override
  String get mcpExecutionSent => '已发送';

  @override
  String get mcpExecutionSending => '发送中';

  @override
  String get mcpExecutionInteractiveUnknown => '交互输出区段，命令完成状态未知';

  @override
  String get mcpExecutionWaiting => '等待执行结果…';

  @override
  String get mcpExecutionInterruptedUnknown => '中断 · 结果未知';

  @override
  String get mcpExecutionExitUnknown => '退出状态未知';

  @override
  String mcpExecutionExit(int code) {
    return 'exit $code';
  }

  @override
  String mcpExecutionHeader(String agent, int sequence, String client) {
    return '$agent #$sequence · $client';
  }

  @override
  String get mcpExecutionTruncated => '输出已截断（256 KiB）';

  @override
  String mcpApprovalTitle(String agent) {
    return '$agent 请求操作';
  }

  @override
  String mcpApprovalSession(String sessionId) {
    return '专用会话 $sessionId';
  }

  @override
  String mcpApprovalBytes(int count) {
    return '字节数：$count。不可见字节与反斜线以 \\xHH 显示。批准只适用于本次精确输入。';
  }

  @override
  String get mcpApprovalWarning => '远端命令可能修改数据或使用远端网络与凭据。锁定、人工输入或会话变化后此审批失效。';

  @override
  String get mcpDeny => '拒绝';

  @override
  String get mcpApproveOnce => '仅批准这一次';

  @override
  String get mcpNameRequired => '请填写 agent 名称并选择主机范围';

  @override
  String get mcpYoloTitle => '允许这些主机免逐次审批？';

  @override
  String get mcpYoloBody =>
      'YOLO 全局作用于所有 agent。agent 可发送任意远端命令，可能删除数据或访问远端网络；主机密钥和应用锁定仍生效。';

  @override
  String get mcpCreated => '已创建，只能访问勾选的主机';

  @override
  String get mcpCreateFailed => '创建失败或授权已失效';

  @override
  String get mcpInvalidPort => '端口无效';

  @override
  String get mcpInvalidListenIp => '请输入有效监听IP';

  @override
  String get mcpNonLoopbackTitle => '允许非回环明文监听？';

  @override
  String mcpNonLoopbackBody(String ip, int port, String hosts) {
    return '监听 $ip:$port 会让其他设备有机会连接。HTTP会明文传输agent密钥、命令和输出，旁路监听者可能取得远端操作权限。这不适合直接暴露到公网。仅允许以下主机头：$hosts。';
  }

  @override
  String get mcpServiceOpFailed => '服务操作失败，请检查地址、端口与授权状态';

  @override
  String get mcpTitle => 'MCP 服务与客户端';

  @override
  String get mcpIntro =>
      '默认监听127.0.0.1:7789，需要请求头密钥。非回环监听需另行确认。agent 使用专用终端及独立SSH/SFTP通道，无法操作本地 shell、串口或任意本地文件。所有 agent 共用一个全局权限等级。服务默认关闭。审计只记录元数据，在本机加密保留7天，总量约20MiB。';

  @override
  String get mcpListenIpLabel => '监听 IP';

  @override
  String get mcpPortLabel => '端口（0 表示系统分配）';

  @override
  String get mcpAllowedHostsLabel => '实际访问的主机名或 IP';

  @override
  String get mcpAllowedHostsHelper =>
      '逗号分隔，不含端口。回环监听自动允许本机地址；监听0.0.0.0或::时必须填写实际访问地址。Host/Origin 校验由监听地址自动推导。';

  @override
  String get mcpStop => '停止 MCP 并关闭代理会话';

  @override
  String get mcpStart => '启动 MCP';

  @override
  String get mcpViewAudit => '查看本地审计';

  @override
  String mcpAgentSummary(String mode, int count) {
    return '$mode · $count 台主机';
  }

  @override
  String get mcpRevokeAgent => '撤销 agent';

  @override
  String get mcpRevokeFailed => '撤销未完成，请重试';

  @override
  String get mcpNewAgentLabel => '新 agent 名称';

  @override
  String get mcpKeepOnSystemLock => '系统锁屏时保持 MCP 可用';

  @override
  String get mcpKeepOnSystemLockHelper =>
      '系统锁屏期间，已授权的 MCP 客户端仍可按权限执行远程命令。本地窗口和交互式输入保持锁定。手动锁定或需要主密码时，MCP 仍会暂停。';

  @override
  String get mcpGlobalModeLabel => '全局权限等级';

  @override
  String get mcpGlobalModeHelper =>
      '对所有 agent 的下一次操作生效。approve 每次操作都审批，smart 仅结构化读取免审批，yolo 免逐次审批。';

  @override
  String get mcpModeApprove => '每次操作审批';

  @override
  String get mcpModeSmart => '智能：读取免审批，输入仍审批';

  @override
  String get mcpModeYolo => 'YOLO：免逐次审批';

  @override
  String get mcpModeChangeFailed => '修改全局权限等级失败，请重试';

  @override
  String get mcpHostScopeLabel => '允许访问的主机（创建后可修改，修改前需解锁管理）';

  @override
  String get mcpAllHostsOption => '全部主机（含以后新增）';

  @override
  String get mcpAllHostsWarning =>
      '风险：此 agent 可操作保险库中当前及以后新增的全部主机。除非完全信任该 agent，否则不要选择。';

  @override
  String get mcpAgentAllHosts => '全部主机';

  @override
  String mcpAgentHostCount(int count) {
    return '$count 台主机';
  }

  @override
  String mcpDeletedHostCount(int count) {
    return '$count 个已删除的主机';
  }

  @override
  String get mcpDeletedHost => '已删除的主机';

  @override
  String get mcpEditScope => '编辑主机范围';

  @override
  String get mcpSaveScope => '保存主机范围';

  @override
  String get mcpCleanDeletedHosts => '清理已删除的主机';

  @override
  String get mcpScopeUpdated => '主机范围已更新';

  @override
  String get mcpScopeEditFailed => '修改主机范围失败，请解锁管理后重试';

  @override
  String get mcpCreatedAllHosts => '已创建，可访问全部当前及以后新增的主机';

  @override
  String get mcpCreateAgent => '创建 agent 与随机密钥';

  @override
  String get mcpTokenWarning => '请保存此密钥，以 Authorization 请求头使用。此处只显示本次创建的密钥。';

  @override
  String get mcpCopyKey => '复制密钥';

  @override
  String get mcpClose => '关闭';

  @override
  String get storageHostAddressInvalid => '请输入有效的主机地址与端口';

  @override
  String get storageHostUsernameRequired => '用户名不能为空';

  @override
  String get storageHostJumpPathInvalid => '跳板路径无效或形成循环';

  @override
  String get storageFileTooLarge => '文件超过大小上限';

  @override
  String get storageHostKeyInvalid => '无效主机密钥';

  @override
  String get storageDocumentCreateFailed => '无法创建目标文件';

  @override
  String get storageDocumentsPickerBusy => '文件选择器已打开';

  @override
  String get storageDocumentsPickerUnavailable => '无法打开目录选择器';

  @override
  String get storageDocumentsConflict => '目标已存在';

  @override
  String get storageDocumentsIoFailed => '文件操作失败，请检查授权或可用空间';

  @override
  String get storageDocumentsPermission => '无法保留目录授权';

  @override
  String get storageDocumentsClosed => '窗口已关闭';

  @override
  String get storageDocumentsFailed => '文件操作失败';

  @override
  String get storageDownloadCommitDenied => '无法提交下载：目标已存在或文件系统拒绝操作';

  @override
  String get storageDownloadCommitUnsupported => '无法提交下载：目标已存在或文件系统不支持硬链接';

  @override
  String get storageBackgroundRequestCancelled => '背景请求已取消';

  @override
  String get storageBackgroundUrlScheme => '请输入 HTTP 或 HTTPS 图片地址';

  @override
  String get storageBackgroundTooManyRedirects => '图片地址重定向过多';

  @override
  String get storageBackgroundRedirectInvalid => '重定向地址无效';

  @override
  String get storageBackgroundHttpFailure => '图片服务器未返回成功响应';

  @override
  String get storageBackgroundTooLarge => '图片超过 10 MiB';

  @override
  String get storageBackgroundFetchFailed => '无法获取图片';

  @override
  String get storageBackgroundUnsupportedImage => '只支持 PNG、JPEG 和静态 WebP 图片';

  @override
  String get storageBackgroundTooManyPixels => '图片超过 25 MP';

  @override
  String get storageBackgroundAnimated => '请选择静态图片';

  @override
  String get storageHighlightRuleLength => '规则必须为 1–256 个字符';

  @override
  String get storageHighlightRuleInvalidRegex => '正则表达式无效';

  @override
  String get storageHighlightTooManyRules => '最多 64 条规则';

  @override
  String get storageHighlightParseFailed => '规则解析失败';

  @override
  String get storageHighlightWorkerFailed => '规则计算超时或失败，当前会话规则着色已停用；终端继续运行';

  @override
  String get storageMasterPasswordTooShort => '主密码至少需要 8 个字符';

  @override
  String get storageSessionLogTooLarge => '日志过大';

  @override
  String get storageSessionLogTruncated => '日志末尾不完整';

  @override
  String get storageSessionLogRecordTruncated => '日志记录不完整';

  @override
  String get storageFontCollectionInvalid => '字体集合无效';

  @override
  String get storageFontCollectionIndexInvalid => '字体集合索引无效';

  @override
  String get storageFontFileTooLarge => '字体文件过大';

  @override
  String get storageFontListFailed => '系统字体列表读取失败';

  @override
  String get storageLogPolicyInvalid => '日志规则无效：最多32条，每条1–256字符';

  @override
  String storageLogRuleRegexInvalid(int index) {
    return '第 $index 条规则不是有效的正则表达式';
  }

  @override
  String storageLogRuleEmptyMatch(int index) {
    return '第 $index 条规则会匹配空字符串';
  }

  @override
  String storageLogPolicyDescriptionRedacted(
    int ruleCount,
    int totalMiB,
    int retentionDays,
  ) {
    return '按$ruleCount条正则规则脱敏（每处命中替换为随机 <…>，匹配不跨行）；只在本机加密保存，不同步；每个主机的日志最多$totalMiB MiB，保留$retentionDays天。达到每主机上限时先清理该主机最旧的已停止日志，写满的活动日志会切换到新文件继续记录。';
  }

  @override
  String storageLogPolicyDescriptionPlain(int totalMiB, int retentionDays) {
    return '不脱敏，记录原始输出；只在本机加密保存，不同步；每个主机的日志最多$totalMiB MiB，保留$retentionDays天。达到每主机上限时先清理该主机最旧的已停止日志，写满的活动日志会切换到新文件继续记录。';
  }

  @override
  String storageImportEntryContext(int index) {
    return '第 $index 项';
  }

  @override
  String storageImportEntryInvalid(String context) {
    return '$context 格式无效';
  }

  @override
  String storageImportProtocolConflict(String context) {
    return '$context 协议标记冲突，整项跳过';
  }

  @override
  String storageImportProtocolUnsupported(String context) {
    return '$context 协议未支持或无效，整项跳过；请手动配置';
  }

  @override
  String storageImportProtocolUnsupportedNamed(
    String context,
    String protocol,
  ) {
    return '$context 协议 $protocol 未支持或无效，整项跳过；请手动配置';
  }

  @override
  String storageImportRouteUnsupported(String context) {
    return '$context：存在未支持的路由或网络配置，整项跳过；请手动配置';
  }

  @override
  String storageImportLoginRouteUnsupported(String context) {
    return '$context：登录数据含未支持的路由，整项跳过';
  }

  @override
  String storageImportLoginUsernameOnly(String context) {
    return '$context：仅读取明文登录用户名；凭据未导入，请手动配置';
  }

  @override
  String storageImportLoginEncrypted(String context) {
    return '$context：加密或无法读取的登录凭据未导入；请在来源应用解锁，认证信息需手动配置';
  }

  @override
  String storageImportCredentialRefSkipped(String context) {
    return '$context：来源凭据引用未导入，请手动配置；不会读取其它本地文件';
  }

  @override
  String storageImportAuthSkipped(String context) {
    return '$context：来源凭据和认证引用未导入，请手动配置';
  }

  @override
  String storageImportGroupPathInvalid(String context) {
    return '$context 分组路径无效，整项跳过';
  }

  @override
  String storageImportUnknownFields(String context, String fields) {
    return '$context：未导入字段 $fields；凭据和命令需手动配置';
  }

  @override
  String storageImportEntryAddressInvalid(String context) {
    return '$context 地址、用户名或端口无效';
  }

  @override
  String storageImportEntryNoUser(String context) {
    return '$context：未指定可读取的用户名，暂使用 root，请在预览后确认';
  }

  @override
  String get storageImportUnsupportedFormat => '未支持的导入格式';

  @override
  String get storageImportNyaVersion =>
      '此处仅支持可读的 NyaTerm JSON version 1；加密 .nya 备份请使用备份密码导入路径';

  @override
  String get storageImportUnrecognizedStructure =>
      '未识别的配置结构；需要 sessions/hosts 数组';

  @override
  String get storageImportCredentialsNotImported =>
      '来源中的凭据库和引用未导入；密码、私钥和口令请手动配置。不会读取引用的本地文件。';

  @override
  String get storageImportRootGroupsSkipped =>
      '根级 groups 独立分组未导入（包括空分组）；仅保留会话中声明的分组路径。';

  @override
  String storageImportRootFieldsSkipped(String fields) {
    return '根级未导入字段 $fields；不读取字段内容或引用文件。';
  }

  @override
  String get storageImportUnterminatedQuote => '配置引号或转义未结束';

  @override
  String get storageImportIncludeOutsideRoot => 'Include超出所选目录';

  @override
  String get storageImportIncludeLimits => 'Include循环、深度或文件数量超过限制';

  @override
  String get storageImportConditionalInclude =>
      '暂不展开Host/Match条件块内的Include，请整理为文件顶部Include后重试';

  @override
  String get storageImportIncludeMissingPath => 'Include缺少路径';

  @override
  String get storageImportIncludeVariables => 'Include暂不支持变量或字符集合匹配';

  @override
  String get storageImportIncludeHome => 'Include用户目录不在所选范围';

  @override
  String get storageImportIncludeTooManyEntries => 'Include目录条目过多';

  @override
  String get storageImportIncludeSymlink => 'Include符号链接超出所选目录';

  @override
  String get storageImportIncludeTooManyMatches => 'Include匹配文件过多';

  @override
  String storageImportIncludeNoMatch(String pattern) {
    return 'Include $pattern 未匹配文件';
  }

  @override
  String get storageImportIncludeNotFile => 'Include目标不是普通文件';

  @override
  String get storageImportIncludeExpanded =>
      'Include已在所选目录内展开；相对路径及~/以该目录为根。行号为展开后的行号。未执行任何配置命令。';

  @override
  String storageImportSyntaxInvalid(int line) {
    return '第 $line 行语法无效，未导入';
  }

  @override
  String storageImportMatchSkipped(int line) {
    return '第 $line 行 Match 条件未导入；其后的条件配置跳过';
  }

  @override
  String storageImportDirectiveUnsupported(int line, String keyword) {
    return '第 $line 行 $keyword 未导入';
  }

  @override
  String storageImportDirectiveIdentityFile(int line, String keyword) {
    return '第 $line 行 $keyword 未导入：请通过主机编辑器手动选择私钥';
  }

  @override
  String storageImportUnresolvedRoute(String alias) {
    return '$alias：包含未解析的路由或 Include，整项跳过；请手动配置';
  }

  @override
  String storageImportInvalidHost(String alias) {
    return '$alias：主机或端口无效，未导入';
  }

  @override
  String storageImportNoUser(String alias) {
    return '$alias：未指定 User，暂使用 root，请在预览后确认';
  }

  @override
  String storageImportVariablesUnsupported(String alias) {
    return '$alias：配置变量展开未实现，未导入';
  }

  @override
  String storageImportJumpCycle(String alias) {
    return '$alias：跳板形成循环';
  }

  @override
  String storageImportJumpUndefined(String alias, String jump) {
    return '$alias：跳板 $jump 未定义，请手动配置后再导入';
  }

  @override
  String storageImportJumpInvalid(String alias) {
    return '$alias：跳板路径重复或过长';
  }

  @override
  String get storageSyncRemoteChanged => '远端已被其他设备修改；请重新拉取并处理冲突';

  @override
  String get storageSyncQuotaExceeded =>
      '同步历史已达到容量限制；完整版本均保留。请迁移到同一服务器的新文件地址以继续同步';

  @override
  String get storageSyncConflictChoiceRequired => '请为每个冲突选择保留版本';

  @override
  String get storageSyncVaultTooLarge => '同步保险库过大（上限 16 MiB）';

  @override
  String get storageSyncVaultVersionUnsupported => '不支持的同步保险库版本';

  @override
  String get storageSyncSaltInvalid => '盐长度错误';

  @override
  String get storageSyncOpenFailed => '主密码不正确或远端保险库损坏；本地数据未修改';

  @override
  String get storageSyncUrlInvalid => '请使用不含账号信息的 HTTPS 文件地址（本机测试可用 HTTP）';

  @override
  String get storageSyncEtagMissing => '服务器未提供强 ETag，已停止同步以防覆盖冲突';

  @override
  String get storageSyncConditionalUnsupported => '服务器未遵守条件写入，已停止同步；不会覆盖保险库';

  @override
  String get storageSyncProbeCleanupFailed =>
      '同步检查文件清理失败；已停止同步，请检查 WebDAV 写入和删除权限';

  @override
  String storageSyncFetchHttpFailure(int status) {
    return '拉取失败（HTTP $status），本地数据未修改';
  }

  @override
  String get storageSyncRemoteTooLarge => '远端保险库超过 16 MiB 上限';

  @override
  String storageSyncPropfindUnsupported(int status) {
    return '服务器不支持安全同步所需 PROPFIND（HTTP $status）；本地与远端版本保留';
  }

  @override
  String get storageSyncDirectoryCorrupt => 'WebDAV 目录响应损坏';

  @override
  String get storageSyncUnsafeVersionUrl => 'WebDAV 返回了不安全的版本地址';

  @override
  String get storageSyncUnsafeVersionPath => 'WebDAV 返回了不安全的版本路径';

  @override
  String get storageSyncUnknownObject => '同步目录中存在未知对象；已停止以保留数据';

  @override
  String get storageSyncCommittedMissing => '已提交的同步版本缺失；已停止以防退回旧数据';

  @override
  String get storageSyncCommittedCorrupt => '已提交的同步版本损坏；已停止以防退回旧数据';

  @override
  String get storageSyncChainCorrupt => '同步版本链损坏；所有版本保留';

  @override
  String storageSyncLockUnsupported(int status) {
    return '服务器不支持独占 WebDAV LOCK（HTTP $status）；已停止安全同步';
  }

  @override
  String storageSyncUploadUnconfirmed(int status) {
    return '上传未确认（HTTP $status）；旧完整版本保留，请重新拉取核对';
  }

  @override
  String get storageSyncEtagInvalid => '缺少有效的强 ETag，拒绝覆盖';

  @override
  String storageSyncMkcolUnsupported(int status) {
    return '服务器不支持版本目录 MKCOL（HTTP $status）；远端数据保留';
  }

  @override
  String get storageSyncUploadVerificationFailed => '上传完整性核对失败；旧版本保留';

  @override
  String get storageSyncVersionCorrupt => '同步版本内容损坏；本地与远端版本保留';

  @override
  String get storageSyncRemote => '远端';

  @override
  String storageSyncRemoteBranch(int index, int total, String id) {
    return '远端分支 $index/$total（$id）';
  }

  @override
  String get storageSyncNoPendingBranch => '没有待处理分支';

  @override
  String get storageSyncInProgress => '同步正在进行';

  @override
  String get storageSyncLocalPasswordIncorrect => '本机主密码不正确';

  @override
  String get storageSyncKeyPinMissing =>
      '本机同步历史缺少数据密钥指纹，已停止同步以防替换；本地与远端数据均保留。请使用“迁移到新同步地址”重新初始化';

  @override
  String get storageSyncRemoteMissing => '远端保险库缺失；已停止同步，本地数据保留。请检查地址和服务器备份';

  @override
  String get storageSyncKeyPinMismatch =>
      '远端数据密钥与本机同步历史不一致，已停止同步；本地与远端数据均保留。请检查服务器是否被替换';

  @override
  String get storageSyncBranchKeyMismatch =>
      '远端分支数据密钥与本机不一致，已停止同步；所有分支与本地数据均已保留';

  @override
  String get storageSyncPreviewStale => '此同步预览已失效';

  @override
  String get storageSyncStateChanged => '主密码或同步历史已变化，请重新生成预览';

  @override
  String get storageSyncLocalChanged => '本地配置已修改，请重新生成同步预览';

  @override
  String get storageSyncPendingBranches => '请先逐一处理所有远端分支';

  @override
  String get storageSyncCurrentPasswordIncorrect => '当前主密码不正确';

  @override
  String get storageSyncRemoteMissingPassword => '远端保险库缺失，未更改主密码';

  @override
  String get storageSyncKeyPinUnbound =>
      '同步地址尚未通过同步预览绑定数据密钥指纹；请先完成一次同步预览，再更改主密码';

  @override
  String get storageSyncBranchesPending => '远端存在多个保留分支；请先完成同步冲突处理，再更改主密码';

  @override
  String get storageSyncKeyPinMismatchPassword =>
      '远端数据密钥与本机同步历史不一致，未更改主密码；本地与远端数据均保留';

  @override
  String get storageSyncKeyChanged => '数据密钥在轮换中发生变化，未上传；主密码未更改';

  @override
  String get storageSyncPasswordChanged => '主密码已变更，请重新验证';

  @override
  String get storageSyncLocalSaveFailed =>
      '本地主密码保存未完成；如果远端已更新，请用旧本机密码和新远端密码同步恢复';

  @override
  String get repoAuthorityExpired => '授权上下文已失效';

  @override
  String get repoSyncBusy => '同步、恢复或主密码变更正在进行';

  @override
  String get repoVaultKeyMissing => '系统安全存储缺少解密密钥；现有保险库已保留';

  @override
  String get repoWrongMasterPassword => '当前主密码不正确';

  @override
  String get repoMasterPasswordChanged => '主密码已变更，请重新验证';

  @override
  String get repoProtectionChanged => '保护设置或主密码已变化，请重新验证';

  @override
  String get repoInvalidProfileName => '配置名称必须为1–100字符且不含控制字符';

  @override
  String get repoSerialProfileLimit => '最多保存100份串口配置';

  @override
  String get repoTooManySyncEntries => '同步条目过多';

  @override
  String get repoHostIdentityMismatch => '主机身份不匹配';

  @override
  String get repoUnknownSyncEntry => '未知同步条目，不会覆盖本地数据';

  @override
  String get repoMissingJumpHost => '同步主机引用了缺失的跳板，请保留相应跳板或修改主机';

  @override
  String get repoInvalidSyncFingerprint => '同步数据密钥指纹格式无效';

  @override
  String get repoSyncIdentityMismatch => '同步地址与数据密钥指纹不匹配';

  @override
  String get repoSyncPreviewOutdated => '本地配置已修改，请重新生成同步预览';

  @override
  String get repoMissingBackup => '所选备份不存在';

  @override
  String get repoRestorePreviewOutdated => '本地数据、备份或主密码已变化，请重新预览';

  @override
  String get filesKeyboardShortcutsTitle => '文件管理快捷键';

  @override
  String get filesKeyboardShortcutsBody =>
      'Ctrl+L　转到当前面板目录\nCtrl+F　筛选当前面板\nF5 / Ctrl+R　刷新当前面板\nAlt+← / →　后退 / 前进\nAlt+↑　上级目录\nEnter　打开聚焦项\nEsc　清空筛选，再按一次返回文件区\n\n仅在文件页内生效，输入框保留原有文字编辑快捷键。';

  @override
  String get filesClose => '关闭';

  @override
  String get filesSessionUnavailable => '文件会话不可用';

  @override
  String get filesLinkNotOpenable => '符号链接和特殊文件不可打开';

  @override
  String get filesGoToDirectoryTitle => '转到目录';

  @override
  String get filesGoToLocalTitle => '转到本地文件夹';

  @override
  String get filesFilterRemoteTitle => '筛选当前目录';

  @override
  String get filesFilterLocalTitle => '筛选本地文件夹';

  @override
  String get filesOperationFailed => '操作失败，请检查权限、文件名或连接状态';

  @override
  String get filesConflictTitle => '目标文件已存在';

  @override
  String filesConflictBody(String name) {
    return '$name\n现有文件将被保留。';
  }

  @override
  String get filesSkip => '跳过';

  @override
  String get filesKeepBoth => '保留双方';

  @override
  String get filesLocalTab => '本地';

  @override
  String get filesRemoteTab => '远端';

  @override
  String get filesLocalPaneTitle => '本地文件';

  @override
  String get filesRemotePaneTitle => '远端文件';

  @override
  String get filesChooseLocalFolder => '选择本地文件夹';

  @override
  String get filesCopyLocalPath => '复制本地路径';

  @override
  String get filesGoToLocalDirectory => '转到本地目录';

  @override
  String get filesBack => '后退';

  @override
  String get filesForward => '前进';

  @override
  String get filesParent => '上级目录';

  @override
  String get filesRefreshLocal => '刷新本地文件夹';

  @override
  String get filesUploadSelected => '上传所选';

  @override
  String get filesFilter => '筛选';

  @override
  String get filesLocalBrowserOptions => '本地浏览选项';

  @override
  String get filesChooseFolder => '选择文件夹';

  @override
  String get filesInitialDirectory => '初始目录';

  @override
  String get filesSortName => '按名称排序';

  @override
  String get filesSortSize => '按大小排序';

  @override
  String get filesSortModified => '按修改时间排序';

  @override
  String get filesSortDescending => '降序排列';

  @override
  String get filesShowHidden => '显示隐藏文件';

  @override
  String get filesSelectAllFiles => '选择所有文件';

  @override
  String get filesClearSelection => '取消选择';

  @override
  String get filesSwitchToRemote => '切换到远端文件';

  @override
  String get filesSwitchToLocal => '切换到本地文件';

  @override
  String get filesKeyboardShortcuts => '键盘快捷键';

  @override
  String get filesNoLocalHome => '无法确定系统用户主目录。请选择一个本地文件夹开始浏览。';

  @override
  String get filesNoMatches => '没有匹配的文件';

  @override
  String get filesShowHiddenHint => '可在浏览选项中显示隐藏文件。';

  @override
  String get filesTryOtherName => '尝试其他名称，或清空筛选。';

  @override
  String get filesLocalReadFailed => '本地文件夹读取失败';

  @override
  String get filesReadingLocal => '正在读取本地文件夹…';

  @override
  String get filesLocalListHint => '目录列表会在读取完成后显示。';

  @override
  String get filesFolderEmpty => '此文件夹为空';

  @override
  String get filesLocalEmptyHint => '本地文件会显示在这里。';

  @override
  String get filesClearLocalFilter => '清空本地筛选';

  @override
  String filesItemsCount(int visible, int total) {
    return '$visible / $total 项';
  }

  @override
  String filesSelectedSuffix(int count) {
    return ' · 已选 $count';
  }

  @override
  String get filesViewLocalError => '查看本地目录错误';

  @override
  String get filesLocalFileActions => '本地文件操作';

  @override
  String get filesOpen => '打开';

  @override
  String get filesUpload => '上传';

  @override
  String get filesRefresh => '刷新';

  @override
  String get filesNewDirectory => '新建目录';

  @override
  String get filesUploadFiles => '上传文件';

  @override
  String get filesDownloadSelected => '下载所选';

  @override
  String get filesFilterFiles => '筛选文件';

  @override
  String get filesBrowseOptions => '浏览选项';

  @override
  String get filesSelectAllDownloadable => '选择所有可下载文件';

  @override
  String get filesReconnectingHint => '正在重新连接，列表将在连接建立后刷新。';

  @override
  String get filesDirectoryReadFailed => '目录读取失败';

  @override
  String get filesReconnectingShort => '正在重新连接…';

  @override
  String get filesCannotReadDirectory => '无法读取目录';

  @override
  String get filesReconnectSession => '重新连接文件会话';

  @override
  String get filesReconnecting => '正在重连…';

  @override
  String get filesReconnect => '重新连接';

  @override
  String get filesViewDirectoryError => '查看目录错误';

  @override
  String get filesReadingDirectory => '正在读取目录…';

  @override
  String get filesReadingWait => '请稍候，目录列表会在这里显示。';

  @override
  String get filesConnectToBrowse => '连接建立后可浏览远端文件。';

  @override
  String get filesDirectoryEmpty => '此目录为空';

  @override
  String get filesRemoteEmptyHint => '上传文件或新建目录后会显示在这里。';

  @override
  String get filesFilterCurrent => '筛选当前目录';

  @override
  String get filesClearFilter => '清空筛选';

  @override
  String get filesDirectoryType => '目录';

  @override
  String get filesSymlinkType => '符号链接';

  @override
  String get filesFileType => '文件';

  @override
  String get filesOtherType => '其他';

  @override
  String get filesFileActions => '文件操作';

  @override
  String get filesRename => '重命名';

  @override
  String get filesDelete => '删除';

  @override
  String get filesDeleteConfirmTitle => '删除远端条目？';

  @override
  String get filesDownload => '下载';

  @override
  String get filesClearCompleted => '清除已完成记录';

  @override
  String get filesOpenQueue => '打开传输队列';

  @override
  String get filesExpandQueue => '展开传输队列';

  @override
  String get filesCollapseQueue => '收起传输队列';

  @override
  String get filesCloseQueue => '关闭传输队列';

  @override
  String get filesTransferQueue => '传输队列';

  @override
  String get filesUnknown => '未知';

  @override
  String get filesViewFailureReason => '查看失败原因';

  @override
  String get filesTransferIncomplete => '传输未完成';

  @override
  String get filesRetryHint => '请检查连接与文件权限后重试。';

  @override
  String get filesRetry => '重试';

  @override
  String get filesCancelAction => '取消';

  @override
  String get filesStateQueued => '排队中';

  @override
  String get filesStateRunning => '传输中';

  @override
  String get filesStateComplete => '完成';

  @override
  String get filesStateCancelled => '已取消';

  @override
  String get filesStateFailed => '失败，可重试';

  @override
  String filesTransferProgress(String state, String current, String total) {
    return '$state · $current / $total';
  }

  @override
  String filesTransferFailureDetail(String name, String reason) {
    return '$name\n\n$reason';
  }

  @override
  String get filesCopyRemotePath => '复制远端路径';

  @override
  String get filesGoToRemoteDirectory => '转到目录';

  @override
  String get filesUnknownSize => '未知大小';

  @override
  String get filesErrorInvalidRemoteName => '无效远端文件名';

  @override
  String get filesErrorConnectionContextExpired => '文件连接上下文已失效';

  @override
  String get filesErrorOperationContextExpired => '文件操作上下文已失效';

  @override
  String get filesErrorOperationContextChanged => '文件操作上下文已变化，请重新选择';

  @override
  String get filesErrorConnectionClosed => '文件连接已经结束';

  @override
  String get filesErrorHostConfigChanged => '主机连接配置已更改，请从主机总览重新打开文件传输。';

  @override
  String get filesErrorConnectFailed => 'SFTP 连接失败，请检查网络、凭据和主机密钥后重试。';

  @override
  String get filesErrorDisconnected => '连接已断开，列表尚未刷新。重新连接后可继续浏览；未完成的传输需要手动重试。';

  @override
  String get filesErrorInterrupted => '连接已中断，传输结果未确认。请检查目标文件，再决定是否重试。';

  @override
  String get filesErrorSessionUnavailable => '文件会话不可用';

  @override
  String get filesErrorNeedReload => '请先重新读取目录';

  @override
  String get filesErrorInvalidRemotePath => '请输入有效的远端路径';

  @override
  String filesErrorDirectoryTooLarge(int max) {
    return '目录超过 $max 项上限，请进入较小的子目录';
  }

  @override
  String filesErrorReadDirectory(int max) {
    return '无法读取目标目录，请检查路径与权限（最多 $max 项）。已保留当前列表。';
  }

  @override
  String get filesErrorPreviewSymlink => '预览不跟随符号链接';

  @override
  String get filesErrorPreviewLimit => '预览上限为 1 MiB';

  @override
  String get filesErrorQueueFull => '传输队列已满';

  @override
  String get filesErrorCannotRetry => '此任务不能重试';

  @override
  String get filesErrorDownloadSymlink => '下载不跟随符号链接';

  @override
  String get filesErrorUploadChanged => '本地源文件在选择后大小已变化，上传已取消。';

  @override
  String get filesTransferLocalIo => '无法读写本地文件，请检查保存位置、权限或可用空间。现有目标文件未覆盖。';

  @override
  String get filesTransferMissing => '远端文件或目录不存在，请刷新目录后重试。';

  @override
  String get filesTransferAccess => '远端拒绝访问，请检查文件和目录权限。';

  @override
  String get filesTransferTimeout => '传输等待超时，请检查连接后重试。';

  @override
  String get filesTransferGeneric => '传输未完成，请检查连接与文件权限后重试。现有目标文件未覆盖。';

  @override
  String get filesStatusConnecting => '连接中';

  @override
  String get filesStatusReconnecting => '重新连接中';

  @override
  String get filesStatusConnected => '已连接';

  @override
  String get filesStatusConnectFailed => '连接失败';

  @override
  String get filesStatusDisconnected => '已断开';

  @override
  String get filesStatusClosed => '已关闭';

  @override
  String get filesLocalErrorInvalidPath => '请输入有效的本地文件夹';

  @override
  String get filesLocalErrorHome => '无法确定系统用户主目录';

  @override
  String get filesLocalErrorAbsolute => '请输入绝对路径或先选择本地文件夹';

  @override
  String get filesLocalErrorUnavailable => '本地文件浏览不可用';

  @override
  String get filesLocalErrorSymlink => '不跟随符号链接目录';

  @override
  String get filesLocalErrorNotFolder => '本地文件夹不存在或不可读';

  @override
  String filesLocalLimit(int count) {
    return '本地文件夹已达到 $count 项上限，仅显示前 $count 项';
  }

  @override
  String get filesLocalErrorRead => '无法读取本地文件夹，请检查路径和权限。已保留当前目录。';

  @override
  String get filesLocalErrorStale => '本地文件操作上下文已失效';

  @override
  String get filesLocalErrorSourceChanged => '本地源文件已消失、被替换或不是普通文件，上传已取消。';

  @override
  String get filesLocalTypeFolder => '文件夹';

  @override
  String get filesLocalTypeFile => '文件';

  @override
  String get filesLocalTypeLink => '链接';

  @override
  String get filesLocalTypeOther => '其他';

  @override
  String get themeSectionGeneral => '常规';

  @override
  String get themeSectionMcp => 'MCP';

  @override
  String get themeSectionAppearance => '外观';

  @override
  String get themeSectionTerminal => '终端';

  @override
  String get themeSectionShortcuts => '快捷键';

  @override
  String get themeSectionSecurity => '安全';

  @override
  String get themeSectionSync => '同步';

  @override
  String get themeSettingsTitle => '设置';

  @override
  String get themeBackToCategories => '返回设置分类';

  @override
  String get themeSearchHint => '搜索设置';

  @override
  String get themeSettingsCategory => '设置分类';

  @override
  String get themeClose => '关闭';

  @override
  String get themeLanguageTitle => '语言';

  @override
  String get themeLanguageDescription => '跟随系统语言，或固定为中文 / English。';

  @override
  String get themeLanguageSystem => '跟随系统';

  @override
  String get themeLanguageChinese => '中文';

  @override
  String get themeLanguageEnglish => 'English';

  @override
  String get themeSearchAppearance =>
      '外观 主题 颜色预设 界面字体 字号 背景 图片 URL 状态栏 详细提示 本地终端 串口 语言';

  @override
  String get themeSearchTerminal => '终端 字体 字号 输出 着色 快捷键';

  @override
  String get themeSearchShortcuts =>
      '快捷键 键盘 按键 终端 文件 工作区 主机 命令面板 复制 粘贴 查找 刷新 导航';

  @override
  String get themeSearchSecurity => '安全 主密码 锁定 敏感操作 身份核验';

  @override
  String get themeSearchSync => '同步 WebDAV 备份';

  @override
  String get themeSearchMcp => 'MCP 服务 客户端 agent 监听 审批 密钥 系统锁屏';

  @override
  String get themeSearchGeneral => '常规 关闭 窗口 系统托盘 重复启动 双开 实例 关于 版本 许可证';

  @override
  String get themeStatusSyncLocal => '连接配置仅保存在本机';

  @override
  String get themeStatusSaveFailed => '未保存，已恢复上一值';

  @override
  String get themeStatusSaving => '正在保存…';

  @override
  String get themeStatusDirty => '尚未保存';

  @override
  String get themeStatusSaved => '已保存到本机';

  @override
  String get themeFontDraftTitle => '字体名称尚未保存';

  @override
  String get themeFontDraftMessage => '已保存的设置会保留。如何处理尚未提交的字体名称？';

  @override
  String get themeContinueEditing => '继续编辑';

  @override
  String get themeDiscardDraft => '放弃未提交内容';

  @override
  String get themeSaveAndClose => '保存并关闭';

  @override
  String themeUiFontFallback(String family) {
    return '界面字体“$family”：无法确认系统能否解析；如果不可用，将回退到系统界面字体。';
  }

  @override
  String themeTerminalFontFallback(String family) {
    return '终端字体“$family”：无法确认系统能否解析；如果不可用，将回退到系统等宽字体。';
  }

  @override
  String get themeVerifyMasterPassword => '验证当前主密码';

  @override
  String get themeMasterPasswordIncorrect => '主密码不正确';

  @override
  String get themeSetMasterPasswordPrompt => '设置主密码（至少 8 字符）';

  @override
  String get themeConfirmMasterPassword => '再次输入主密码';

  @override
  String get themeMasterPasswordMismatch => '两次输入不一致';

  @override
  String get themeMasterPasswordSetupFailed => '主密码设置未完成，请检查密码长度与同步状态';

  @override
  String get themeVerifyMasterPasswordToChangeStartup => '验证主密码以更改启动保护';

  @override
  String get themeStartupProtectionFailed => '未更改启动保护，请检查主密码或重新打开设置';

  @override
  String get themeResetAppearanceTitle => '重置外观与终端？';

  @override
  String get themeResetAppearanceMessage =>
      '只重置主题预设、界面字体与终端字体/字号；不会改动安全、同步、主机或凭据。';

  @override
  String get themeResetAppearanceButton => '重置外观与终端';

  @override
  String get themeCloseWindowTitle => '关闭窗口';

  @override
  String get themeCloseWindowDescription =>
      '仅桌面端。开启且系统托盘可用时，关闭窗口会隐藏到托盘，MCP 继续运行。';

  @override
  String get themeKeepInTray => '关闭后保留在系统托盘';

  @override
  String get themeKeepInTrayOn => '关闭窗口只会隐藏；请从托盘菜单选择“退出”来结束应用。';

  @override
  String get themeKeepInTrayOff => '关闭窗口会退出应用。';

  @override
  String get themeTraySettingsFailed => '保留托盘设置未保存，已恢复上一值';

  @override
  String get themeStartupTitle => '登录时启动';

  @override
  String get themeStartupDescription => '仅桌面端。登录系统后自动启动 salp。';

  @override
  String get themeLaunchOnStartup => '登录系统时自动启动';

  @override
  String get themeLaunchOnStartupOn => '已创建当前用户的启动项。';

  @override
  String get themeLaunchOnStartupOff => '不会随系统登录启动。';

  @override
  String get themeSilentStartup => '静默启动';

  @override
  String get themeSilentStartupOn => '启动后隐藏到系统托盘；可从托盘菜单重新显示窗口。';

  @override
  String get themeSilentStartupOff => '启动时显示主窗口。';

  @override
  String get themeSilentStartupRequires => '需要先开启“登录系统时自动启动”。';

  @override
  String get themeStartupSettingsFailed => '登录启动设置未保存，已恢复上一值';

  @override
  String get themeDuplicateLaunchTitle => '重复启动';

  @override
  String get themeDuplicateLaunchDescription =>
      '再次启动 salp 不会打开第二个进程，而是由已运行的实例处理。';

  @override
  String get themeDuplicateLaunchRemember => '记住下次的做法';

  @override
  String get themeDuplicateLaunchRememberOn => '从托盘隐藏状态再次启动时，会直接执行上次在提示中选择的操作。';

  @override
  String get themeDuplicateLaunchRememberOff => '隐藏到托盘后再次启动会显示提示。';

  @override
  String get themeDuplicateLaunchSettingsFailed => '重复启动设置未保存，已恢复上一值';

  @override
  String get themeAboutTitle => '关于 salp';

  @override
  String get themeAboutDescription => '跨平台 SSH 与远程访问工作台';

  @override
  String get themeVersion => '版本';

  @override
  String get themeOpenSourceLicense => '开源许可证';

  @override
  String get themeThirdPartyLicenses => '第三方许可证';

  @override
  String get themeMonospaceFontName => '等宽字体名称';

  @override
  String get themeUiFontName => '界面字体名称';

  @override
  String get themeFontHint => '系统默认 · 点选系统字体';

  @override
  String get themeChooseSystemFont => '选择系统字体';

  @override
  String get themeSaveFont => '保存字体';

  @override
  String get themeColorPresets => '颜色预设';

  @override
  String get themeColorPresetsDescription => '外观偏好仅保存在本机。';

  @override
  String get themeMode => '界面主题';

  @override
  String get themeModeDescription => '仅改变应用界面；终端保持所选配色。';

  @override
  String get themeModeLight => '浅色';

  @override
  String get themeModeDark => '深色';

  @override
  String get themeModeSystem => '跟随系统';

  @override
  String get themePresetCarbonOrange => '炭黑橙';

  @override
  String get themePresetGraphiteTeal => '石墨青绿';

  @override
  String get themePresetTermiusBlueGray => 'Termius 蓝灰';

  @override
  String get themePresetNocturneAmber => '暗夜琥珀';

  @override
  String get themePresetSlateAzure => '深岩天青';

  @override
  String get themeInterfaceText => '界面文字';

  @override
  String get themeInterfaceFont => '界面字体';

  @override
  String get themeInterfaceFontDescription => '从系统列表选择并预览，也可输入旧字体名称。';

  @override
  String get themeInterfaceFontSize => '界面字号';

  @override
  String get themeUiFontPreview =>
      '连接你的工作空间 The quick brown fox jumps over the lazy dog 我可以吞下玻璃而不伤身体 Aa 0123456789';

  @override
  String get themeStatusBar => '状态栏';

  @override
  String get themeStatusBarDescription => '控制工作台底部状态栏的信息密度。';

  @override
  String get themeShowStatusBarHints => '显示详细提示';

  @override
  String get themeShowStatusBarHintsDescription =>
      '开启后显示资源探测指标、重试与主机/脚本计数，并为本地终端和串口入口显示文字。';

  @override
  String get themeTerminalText => '终端文字';

  @override
  String get themeTerminalTextDescription => '独立于界面文字，应用于当前终端和预览。';

  @override
  String get themeTerminalFont => '终端字体';

  @override
  String get themeTerminalFontDescription => '建议使用等宽字体。';

  @override
  String get themeTerminalFontSize => '终端字号';

  @override
  String get themeOutputHighlighting => '输出着色';

  @override
  String get themeTerminalRuleHighlighting => '终端规则着色';

  @override
  String get themeTerminalRuleHighlightingDescription => '字面量 / 正则 · ANSI 颜色优先';

  @override
  String get themeEditHighlightRules => '编辑高亮规则';

  @override
  String get themeTerminalSettings => '终端设置';

  @override
  String get themeTerminalSettingsDescription => '让终端输入与重连行为贴近当前 Shell。';

  @override
  String get themeAutocomplete => '自动补全（Beta）';

  @override
  String get themeAutocompleteDescription =>
      '按需显示已导入的本地 Shell History 命令。选择只插入文本，不会执行命令。';

  @override
  String get themeAutocompleteDisabled => '禁用';

  @override
  String get themeAutocompleteShellHistory => 'Shell History';

  @override
  String get themeAutoreconnect => '自动重连';

  @override
  String get themeAutoreconnectDescription => 'SSH 和 Mosh 意外断开后使用有限退避重试。';

  @override
  String get themeImportShellHistory => '导入 Shell History';

  @override
  String get themeImportShellHistoryDescription =>
      '从用户选择的 Bash 或 Zsh 历史文件中读取有限条目，并加密保存在本机。';

  @override
  String get themeImportShellHistoryButton => '选择 History 文件';

  @override
  String get themeImportShellHistoryEmpty => '文件中没有找到可用命令。';

  @override
  String get themeImportShellHistoryFailed => '无法导入 Shell History。';

  @override
  String get themeCopyOnSelect => '选择文本后复制';

  @override
  String get themeCopyOnSelectDescription => '完成终端选择后立即复制文本。';

  @override
  String get themeRightClickPaste => '右键粘贴';

  @override
  String get themeRightClickPasteDescription => '在终端右键时直接粘贴剪贴板文本。';

  @override
  String get themeBellSound => 'Bell 声音';

  @override
  String get themeBellSoundDescription => 'Shell 触发终端 Bell 时播放系统提示音。';

  @override
  String get themeBrightBold => '粗体使用亮色';

  @override
  String get themeBrightBoldDescription => 'ANSI 粗体颜色使用对应的亮色变体。';

  @override
  String get themeTerminalEmulation => '终端仿真类型';

  @override
  String get themeTerminalEmulationDescription => 'SSH PTY 会向远端声明此终端类型。';

  @override
  String get themeAutocompleteShortcut => 'Ctrl + Space';

  @override
  String get themeAutocompleteTitle => 'Shell History 候选';

  @override
  String get themeAutocompleteSearchHint => '筛选命令';

  @override
  String get themeAutocompleteInsert => '插入';

  @override
  String get themeAutocompleteNoHistory => '导入 Shell History 后才能显示候选。';

  @override
  String get themeImportShellHistoryDone => 'Shell History 已导入。';

  @override
  String get themeShortcutPageDescription => '按操作、按键或生效界面搜索。输入框和终端继续保留各自的输入规则。';

  @override
  String get themeShortcutSearchHint => '搜索快捷键';

  @override
  String get themeShortcutClearSearch => '清空快捷键搜索';

  @override
  String get themeShortcutPlatform => '平台';

  @override
  String get themeShortcutPlatformAll => '所有平台';

  @override
  String get themeShortcutPlatformPc => 'PC';

  @override
  String get themeShortcutPlatformApple => 'macOS / iOS';

  @override
  String get themeShortcutScope => '生效于';

  @override
  String get themeShortcutScopeAll => '所有界面';

  @override
  String get themeShortcutScopeWorkspace => '工作区';

  @override
  String get themeShortcutScopeTerminal => '终端';

  @override
  String get themeShortcutScopeFiles => '文件页';

  @override
  String get themeShortcutScopeLibrary => '主机页';

  @override
  String get themeShortcutScopePalette => '命令面板';

  @override
  String get themeShortcutGroupWorkspace => '工作区';

  @override
  String get themeShortcutGroupTerminal => '终端';

  @override
  String get themeShortcutGroupFiles => '文件页';

  @override
  String get themeShortcutGroupLibrary => '主机页';

  @override
  String get themeShortcutGroupPalette => '命令面板';

  @override
  String get themeShortcutActionQuickSwitch => '在终端外打开快速切换';

  @override
  String get themeShortcutActionQuickSwitchGlobal => '从任意工作区界面打开快速切换';

  @override
  String get themeShortcutActionTabs => '切换到上一个或下一个标签';

  @override
  String get themeShortcutActionCopy => '复制终端选区';

  @override
  String get themeShortcutActionPaste => '粘贴到终端';

  @override
  String get themeShortcutActionSelectAll => '选择全部终端输出';

  @override
  String get themeShortcutActionPasteInsert => '粘贴到终端';

  @override
  String get themeShortcutActionSearch => '打开终端输出查找';

  @override
  String get themeShortcutActionSearchNext => '跳到下一处终端匹配';

  @override
  String get themeShortcutActionSearchPrevious => '跳到上一处终端匹配';

  @override
  String get themeShortcutActionSearchClose => '关闭终端查找';

  @override
  String get themeShortcutActionFilesFilter => '筛选当前文件面板';

  @override
  String get themeShortcutActionFilesGoTo => '转到当前文件面板目录';

  @override
  String get themeShortcutActionFilesRefresh => '刷新当前文件面板';

  @override
  String get themeShortcutActionFilesBack => '在文件面板中后退';

  @override
  String get themeShortcutActionFilesForward => '在文件面板中前进';

  @override
  String get themeShortcutActionFilesParent => '打开上级目录';

  @override
  String get themeShortcutActionFilesOpen => '打开聚焦的文件或目录';

  @override
  String get themeShortcutActionFilesClear => '清空文件筛选或返回文件区';

  @override
  String get themeShortcutActionLibraryOpen => '打开聚焦的主机';

  @override
  String get themeShortcutActionLibrarySelect => '选择聚焦的主机';

  @override
  String get themeShortcutActionPaletteMove => '在命令面板结果中移动';

  @override
  String get themeShortcutActionPaletteAccept => '打开选中的命令面板结果';

  @override
  String get themeShortcutActionPaletteClose => '关闭命令面板';

  @override
  String get themeShortcutNoMatches => '没有匹配的快捷键';

  @override
  String get themeCommonShortcuts => '常用快捷键';

  @override
  String get themeCommonShortcutsDescription =>
      '查找只检索当前终端的输出。Ctrl+C、Ctrl+D 等终端按键继续发送给远端。';

  @override
  String get themeShortcutQuickSwitch => '快速切换主机或会话';

  @override
  String get themeShortcutFindTerminal => '查找终端输出';

  @override
  String get themeShortcutPreviousNextTab => '上一个 / 下一个标签';

  @override
  String get themeShortcutPreviousNextMatch => '上一处 / 下一处匹配';

  @override
  String get themeShortcutCloseFind => '关闭查找，返回终端';

  @override
  String get themeMasterPassword => '主密码';

  @override
  String get themeMasterPasswordDescription =>
      '本机数据始终加密保存；主密码用于应用锁定、敏感操作验证和加密同步。';

  @override
  String get themeMasterPasswordIsSet => '已设置主密码';

  @override
  String get themeMasterPasswordNotSet => '尚未设置主密码';

  @override
  String get themeChangeMasterPassword => '更改主密码';

  @override
  String get themeSetMasterPassword => '设置主密码';

  @override
  String get themeSessionLock => '会话锁定';

  @override
  String get themeSessionLockWithMaster => '手动锁定与空闲锁定使用主密码解锁。操作系统锁屏保护始终保留。';

  @override
  String get themeSessionLockWithoutMaster =>
      '先设置主密码，才能使用应用手动锁定与空闲锁定。操作系统锁屏保护仍然有效。';

  @override
  String get themeVerifyMasterAtStartup => '启动时验证主密码';

  @override
  String get themeVerifyMasterAtStartupDescription => '关闭时使用系统密钥库自动打开。';

  @override
  String get themeAutoLockAfterIdle => '空闲后自动锁定';

  @override
  String get themeAutoLockOff => '关闭';

  @override
  String themeAutoLockMinutes(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String get themeAutoLockFailed => '自动锁定设置未保存';

  @override
  String get themeSensitiveReauth => '敏感操作再认证';

  @override
  String get themeSensitiveReauthDescription =>
      '修改凭据与主机信任、显示敏感内容、查看本地日志、配置 MCP 权限。';

  @override
  String get themeVerifyByCategory => '按类别要求验证';

  @override
  String get themeVerifyByCategoryWithMaster => '更改需要验证当前主密码。';

  @override
  String get themeVerifyByCategoryWithoutMaster => '先设置主密码。';

  @override
  String get themeConfigureSensitiveActions => '配置敏感操作';

  @override
  String get themeHostKeyVerification => 'SSH 主机身份核验';

  @override
  String get themeHostKeyVerificationDescription =>
      '首次连接需核对并保存主机密钥。密钥变更会阻断连接，重新确认并保存后才能再次连接。';

  @override
  String themeDecreaseSize(String label) {
    return '减小$label';
  }

  @override
  String themeIncreaseSize(String label) {
    return '增大$label';
  }

  @override
  String get themeMcpUnavailableAndroid => 'Android 暂不提供 MCP 服务';

  @override
  String get themeMcpServiceAndClients => 'MCP 服务与客户端';

  @override
  String get themeManageMcp => '管理 MCP 服务与客户端';

  @override
  String get toolsAuthSshAgent => 'SSH Agent';

  @override
  String get toolsAuthPrivateKeyPassphrase => '私钥 · 已配置口令';

  @override
  String get toolsAuthPrivateKey => '私钥';

  @override
  String get toolsKeysTitle => '密钥管理';

  @override
  String get toolsKeysSubtitle => '密钥认证主机 · 仅显示认证元数据';

  @override
  String get toolsKeysDescription => '按主机查看认证方式；编辑仍进入现有主机编辑器。';

  @override
  String toolsKeysHostCount(int count) {
    return '$count 台主机';
  }

  @override
  String get toolsUngrouped => '未分组';

  @override
  String get toolsMetadataTitle => '仅显示认证元数据';

  @override
  String get toolsKeysMetadataBody => '不显示私钥、口令或指纹；这里不是独立密钥库，也不提供密钥 CRUD。';

  @override
  String get toolsEdit => '编辑';

  @override
  String toolsEditHost(String name) {
    return '编辑 $name';
  }

  @override
  String get toolsKeysEmptyTitle => '还没有密钥认证主机';

  @override
  String get toolsKeysEmptyBody =>
      '在主机编辑中选择 SSH Agent 或导入私钥后，这里会显示主机标签、地址和认证方式。';

  @override
  String get toolsKeysEmptyFootnote => '仅元数据；不显示私钥、口令或指纹。';

  @override
  String get toolsKeysNoMatchTitle => '没有匹配的密钥主机';

  @override
  String toolsKeysNoMatchBody(String query) {
    return '“$query”没有匹配主机名称、地址、用户名或分组。';
  }

  @override
  String get toolsScriptsSelectToDelete => '请选择要删除的脚本';

  @override
  String get toolsScriptsInvalidName => '请输入名称；脚本不能超过 64 KiB';

  @override
  String get toolsScriptsDeleted => '已删除脚本';

  @override
  String get toolsScriptsSaved => '已保存脚本';

  @override
  String get toolsScriptsSaveFailed => '操作未完成，请检查内容或重新打开脚本管理';

  @override
  String get toolsScriptsSelectTarget => '请选择已连接的终端会话';

  @override
  String get toolsScriptsTargetUnavailable => '所选会话未连接或正在锁定';

  @override
  String get toolsScriptsPasted => '已粘贴当前预览内容，不会自动追加回车';

  @override
  String get toolsScriptsContent => '脚本内容';

  @override
  String toolsScriptsSelected(String name) {
    return '已选 · $name';
  }

  @override
  String get toolsScriptsSearch => '搜索脚本';

  @override
  String get toolsScriptsNoMatches => '还没有匹配的脚本。';

  @override
  String get toolsScriptsNameLabel => '分组 / 名称';

  @override
  String get toolsScriptsNameHint => '维护 / 查看磁盘';

  @override
  String get toolsScriptsPreviewLabel => '脚本预览（发送前在此编辑）';

  @override
  String get toolsScriptsPreviewNote => '粘贴只发送当前预览内容；如含换行，远端可能立即执行。不会自动追加回车。';

  @override
  String get toolsScriptsSave => '保存脚本';

  @override
  String get toolsScriptsDelete => '删除脚本';

  @override
  String get toolsScriptsPaste => '粘贴到所选会话';

  @override
  String get toolsScriptsClear => '清空表单';

  @override
  String get toolsScriptsTargetTitle => '粘贴目标';

  @override
  String get toolsScriptsTargetNote => '必须显式选择一个已连接终端；不会广播到其他会话。';

  @override
  String get toolsScriptsTargetLabel => '粘贴目标（已连接的终端）';

  @override
  String toolsScriptsTargetDisconnected(String label) {
    return '$label（未连接）';
  }

  @override
  String get toolsScriptsNoTarget => '尚未选择粘贴目标。';

  @override
  String get toolsScriptsDanger => '危险边界：内容含换行时，远端仍可能立即执行。粘贴只发送当前预览，不会自动追加回车。';

  @override
  String get toolsScriptsTitle => '脚本管理';

  @override
  String get toolsScriptsDescription => '保存常用命令，按需粘贴到一个选定的终端。';

  @override
  String get scriptNew => '新建脚本';

  @override
  String get scriptEdit => '编辑脚本';

  @override
  String get scriptDiscard => '放弃未保存的脚本？';

  @override
  String get scriptDiscardNote => '更改尚未保存。取消可继续编辑，确认后将放弃这些更改。';

  @override
  String scriptDeleteNote(String name) {
    return '删除 $name？只移除此条已保存脚本，不影响已连接终端。';
  }

  @override
  String get scriptNameExists => '该名称已存在，请使用其他名称。';

  @override
  String get scriptChanged => '脚本已变更或删除，请重新打开后再保存。';

  @override
  String toolsScriptsCount(int count) {
    return '$count 个脚本';
  }

  @override
  String get toolsLogsListFailed => '读取日志列表失败';

  @override
  String get toolsLogsReadFailed => '日志无法读取、尚未完成写入或授权已过期';

  @override
  String get toolsLogsDeleteTitle => '删除这份日志？';

  @override
  String get toolsLogsDeleteBody => '该操作仅删除所选本地日志；不会删除其他记录。';

  @override
  String get toolsLogsDeleteFailed => '删除失败';

  @override
  String get toolsLogsSaveFailed => '无法保存日志书签';

  @override
  String get toolsLogsExportFailed => '无法导出日志';

  @override
  String get toolsLogsCommentFailed => '无法保存备注，请重试。输入的内容仍保留。';

  @override
  String get toolsLogsCommentTooLong => '备注最多 2000 个字符。';

  @override
  String get toolsLogsCommentLimit => '本地备注数量已达上限，请先移除不再需要的备注。';

  @override
  String get toolsLogsBack => '返回列表';

  @override
  String get toolsAuditDescription =>
      '只含调用元数据，不含命令、文件路径、输出或密钥；本机加密，保留7天。started缺少结果表示操作结果未知。';

  @override
  String toolsLogsDescription(String policy) {
    return '新连接默认自动记录，可在日志设置中关闭；已有日志可能包含原始机密。当前设置：$policy';
  }

  @override
  String get toolsLogsSettings => '日志设置';

  @override
  String get toolsLogsCompactEnabled => '新连接自动记录；日志可能含有机密。';

  @override
  String get toolsLogsCompactDisabled => '自动记录已关闭；已有日志仍可能含有机密。';

  @override
  String get toolsLogsEmpty => '没有本地日志';

  @override
  String get toolsLogsAll => '全部';

  @override
  String get toolsLogsSavedFilter => '保存状态';

  @override
  String get toolsLogsSavedOnly => '仅已保存';

  @override
  String get toolsLogsSave => '保存日志';

  @override
  String get toolsLogsUnsave => '从已保存日志移除';

  @override
  String get toolsLogsExport => '导出日志';

  @override
  String get toolsLogsExported => '日志已导出';

  @override
  String get toolsLogsReadable => '可读文本';

  @override
  String get toolsLogsRaw => '原始记录';

  @override
  String get toolsLogsComment => '本地备注';

  @override
  String get toolsLogsCommentHint => '记录排查结论、变更原因或后续事项';

  @override
  String get toolsLogsCommentNote => '备注在本机加密保存，不同步；不会修改原始记录或导出正文。清空后保存可移除备注。';

  @override
  String get toolsLogsReadableNote => '终端文本 · 120 列 · 最近 10,000 屏幕行 · 导出保留原始正文';

  @override
  String get toolsLogsRawNote => '原始正文与记录时间戳 · 导出不含时间戳';

  @override
  String get toolsLogsReplay => '时间回放';

  @override
  String get toolsLogsReplayNote =>
      '回放 ANSI 颜色与记录尺寸 · 旧日志使用 120 × 40 · 最近10,000屏幕行';

  @override
  String get toolsLogsReplayUnavailable => '日志为空或缺少有效时间戳，请使用可读文本或原始记录。';

  @override
  String get toolsLogsReplayPlay => '播放';

  @override
  String get toolsLogsReplayPause => '暂停';

  @override
  String get toolsLogsReplayRestart => '回到开头';

  @override
  String get toolsLogsReplaySpeed => '回放速度';

  @override
  String toolsLogsRowMeta(String status, String size, String time) {
    return '本机加密 · $status · $size · $time';
  }

  @override
  String get toolsLogsActive => '记录中';

  @override
  String get toolsLogsStopped => '已停止';

  @override
  String get toolsLogsActiveDeleteTooltip => '请先停止记录，再删除活动日志';

  @override
  String get toolsLogsDeleteTooltip => '删除日志';

  @override
  String get toolsAuditFilesNote => '文件清单不附加主机、用户或评论元数据。';

  @override
  String get toolsLogsFilesNote => '会话信息来自日志创建时的加密快照；历史日志没有会话信息。日志仅保存在本机，不同步。';

  @override
  String get toolsLogsSearch => '搜索主机、用户、日志或备注';

  @override
  String get toolsLogsDateFilter => '日期';

  @override
  String get toolsLogsAllDates => '全部日期';

  @override
  String get toolsLogsToday => '今天';

  @override
  String get toolsLogsWeek => '最近7天';

  @override
  String get toolsLogsMonth => '最近30天';

  @override
  String get toolsLogsNoMatch => '没有匹配的日志';

  @override
  String get toolsLogsLegacy => '历史日志';

  @override
  String get toolsLogsMetadataFailed => '信息不可读';

  @override
  String get toolsLogsUser => '用户';

  @override
  String get toolsLogsHost => '主机 / 会话';

  @override
  String get toolsLogsStatus => '状态 / 大小';

  @override
  String get toolsLogsRefresh => '刷新日志';

  @override
  String get toolsAuditTitle => '本地MCP审计';

  @override
  String get toolsLogsTitle => '本地加密日志';

  @override
  String get toolsClose => '关闭';

  @override
  String get toolsLogsAuthRequired => '需要主密码验证后才能查看本地日志。';

  @override
  String get toolsLogsAuthExpired => '授权已失效，请重新验证。';

  @override
  String get toolsLogsPanelSubtitle => '本机加密 · 不同步 · 读取前需敏感认证';

  @override
  String get toolsLogsReauthTitle => '需要再验证';

  @override
  String get toolsLogsReauthBody => '查看本地日志前需要验证主密码。';

  @override
  String get toolsLogsVerifyAndView => '验证并查看';

  @override
  String get toolsForwardingNoSessionError => '请选择已连接的 SSH 会话';

  @override
  String get toolsForwardingPortError => '监听端口应为 0–65535；目标端口应为 1–65535';

  @override
  String get toolsForwardingSessionLost => '会话已断开，转发未保留';

  @override
  String get toolsForwardingCreateFailed => '转发创建失败，端口可能被占用或服务器不允许';

  @override
  String get toolsForwardingLocal => '本地转发';

  @override
  String get toolsForwardingRemote => '远端转发';

  @override
  String get toolsForwardingDynamic => '动态 SOCKS5';

  @override
  String get toolsForwardingListenLabel => '监听端口（0 自动分配）';

  @override
  String get toolsForwardingTargetHost => '目标地址';

  @override
  String get toolsForwardingTargetPort => '目标端口';

  @override
  String get toolsForwardingDynamicNote => '动态模式不填写目标字段；绑定仍限本机 127.0.0.1。';

  @override
  String get toolsForwardingRouteNote => '绑定仍限本机 127.0.0.1；中间路由就是所选 SSH 会话。';

  @override
  String get toolsForwardingCreating => '创建中…';

  @override
  String get toolsForwardingCreate => '创建隧道';

  @override
  String get toolsForwardingDialogTitle => 'SSH 隧道';

  @override
  String get toolsForwardingRunning => '运行中的隧道';

  @override
  String get toolsForwardingDialogNote => '每行只关闭对应的运行中隧道；不会保存为转发配置。';

  @override
  String get toolsForwardingDialogEmpty => '当前会话没有运行中的隧道。';

  @override
  String get toolsForwardingCloseTooltip => '关闭隧道';

  @override
  String get toolsForwardingEmptyTitle => '没有可用的 SSH 会话';

  @override
  String get toolsForwardingEmptyBody => '端口转发只使用已经连接的 SSH 会话；不会自动发起连接。';

  @override
  String get toolsForwardingGoHosts => '前往主机连接';

  @override
  String get toolsForwardingCreatorTitle => '创建到当前会话';

  @override
  String get toolsForwardingCreatorNote => '只有已连接 SSH 会话可作为新建来源；中间路由就是该会话。';

  @override
  String get toolsForwardingSessionHint => '选择已连接的 SSH 会话';

  @override
  String toolsForwardingSessionItem(String title) {
    return '$title · SSH · 已连接';
  }

  @override
  String toolsForwardingRunningCount(int count) {
    return '$count 条';
  }

  @override
  String get toolsForwardingRunningNote => '每行保留来源会话；关闭只结束对应的运行中隧道。';

  @override
  String get toolsForwardingRunningEmpty => '没有运行中的隧道。';

  @override
  String toolsForwardingSource(String title, String status) {
    return '来源 $title · $status';
  }

  @override
  String get toolsForwardingConnected => '已连接';

  @override
  String get toolsForwardingSessionEnded => '会话已结束';

  @override
  String get toolsForwardingTitle => '端口转发';

  @override
  String get toolsForwardingDescription => '汇总当前 SSH 会话；不保存持久转发配置。';

  @override
  String toolsForwardingSummary(int sessions, int running) {
    return '$sessions 个会话 · $running 条运行';
  }

  @override
  String get toolsKnownUnknownAlgorithm => '未知算法';

  @override
  String get toolsKnownCopied => '已复制公开指纹';

  @override
  String get toolsKnownRemoveTitle => '移除已知主机信任？';

  @override
  String toolsKnownRemoveBody(String endpoint, String algorithm) {
    return '将移除 $endpoint 的信任记录（$algorithm）。\n下次连接该端点将重新要求信任。';
  }

  @override
  String get toolsKnownRemoved => '已移除主机信任记录';

  @override
  String toolsKnownRemoveFailed(String endpoint) {
    return '未能移除 $endpoint；记录已保留，请重新验证或稍后重试。';
  }

  @override
  String get toolsKnownTitle => '已知主机';

  @override
  String get toolsKnownSubtitle => '本机信任记录 · 不参与同步';

  @override
  String get toolsKnownDescription => '管理此设备信任的 SSH 服务器指纹。';

  @override
  String toolsKnownCount(int count) {
    return '$count 个 pin';
  }

  @override
  String get toolsKnownNote => '服务器密钥变更需要重新核验。信任记录只影响后续连接，并仅保存在此设备。';

  @override
  String get knownImport => '导入 known_hosts';

  @override
  String get knownExport => '导出 known_hosts';

  @override
  String get knownExportFiltered => '导出筛选结果';

  @override
  String get knownExportAll => '本机全部已知主机';

  @override
  String knownExportQuery(String query) {
    return '“$query”的筛选结果';
  }

  @override
  String knownExportSummary(int count, int skipped) {
    return '将导出 $count 条公钥，跳过 $skipped 条记录。';
  }

  @override
  String get knownExportNote => 'OpenSSH 文件包含明文主机名、端口和公钥，请保存到可信的位置。';

  @override
  String get knownExportMissing =>
      '跳过的记录缺少与受信指纹匹配的公钥。请重新连接并验证主机，或导入已核验的 known_hosts 记录后重试。';

  @override
  String get knownExportSave => '保存文件';

  @override
  String knownExportDone(int count) {
    return '已导出 $count 条已知主机';
  }

  @override
  String get knownExportFailed => '无法导出 known_hosts。请重新验证授权并重试。';

  @override
  String get knownImportPreview => '导入预览';

  @override
  String get knownImportNote =>
      '请选择已核验的服务器密钥。已有信任默认保留，选中替换项后才会更改。每个端点只能保存一把密钥。';

  @override
  String get knownImportFailed =>
      '无法读取 known_hosts。请选择不超过 2 MiB、20,000 行的 UTF-8 文件。';

  @override
  String get knownImportChanged => '信任记录在预览后已改变。请重新打开文件并核对，本次未导入。';

  @override
  String get knownImportApply => '导入所选';

  @override
  String get knownImportNew => '新增信任';

  @override
  String get knownImportSame => '已经信任';

  @override
  String get knownImportConflict => '密钥不同 · 默认保留原记录';

  @override
  String get knownImportCurrent => '当前指纹';

  @override
  String get knownImportIncoming => '导入指纹';

  @override
  String get knownImportReplaceTitle => '替换所选主机信任？';

  @override
  String get knownImportReplaceBody =>
      '所选密钥与当前信任的指纹不同。替换前请向服务器管理员核验导入指纹。更改只影响后续连接。';

  @override
  String get knownImportDone => '已导入所选主机信任';

  @override
  String knownImportSummary(int count, int skipped) {
    return '$count 把密钥 · 跳过 $skipped 项';
  }

  @override
  String get knownImportSkipped => '跳过的行';

  @override
  String knownImportLine(int line, String reason) {
    return '第 $line 行：$reason';
  }

  @override
  String get knownImportComment => '注释';

  @override
  String get knownImportPattern => '暂不支持哈希名称、通配符或否定匹配';

  @override
  String get knownImportMarker => '暂不支持证书或撤销标记';

  @override
  String get knownImportInvalid => '端点无效，或公钥类型不支持、格式不正确';

  @override
  String get knownImportDuplicate => '重复密钥';

  @override
  String get knownDetails => '主机信任详情';

  @override
  String get knownDetailsEndpoint => '端点';

  @override
  String get knownDetailsAlgorithm => '密钥类型';

  @override
  String get knownDetailsFingerprint => 'SHA256 指纹';

  @override
  String get toolsKnownSearch => '搜索端点、算法或指纹';

  @override
  String get toolsKnownCopyTooltip => '复制公开指纹';

  @override
  String get toolsKnownRemovingTooltip => '正在移除信任记录';

  @override
  String get toolsKnownRemoveTooltip => '移除信任记录';

  @override
  String get toolsKnownNoMatchTitle => '没有匹配的信任记录';

  @override
  String get toolsKnownEmptyTitle => '还没有已知主机';

  @override
  String toolsKnownNoMatchBody(String query) {
    return '“$query”没有匹配端点、算法或指纹。';
  }

  @override
  String get toolsKnownEmptyBody => '连接主机并确认信任后，这里会显示端点、算法和 SHA256 指纹。';

  @override
  String get toolsSensitiveCredentialEditLabel => '修改凭据与主机信任';

  @override
  String get toolsSensitiveCredentialEditPrompt => '修改凭据或主机信任前验证主密码';

  @override
  String get toolsSensitiveSecretRevealLabel => '显示敏感内容';

  @override
  String get toolsSensitiveSecretRevealPrompt => '显示敏感内容前验证主密码';

  @override
  String get toolsSensitiveLogViewLabel => '查看本地日志';

  @override
  String get toolsSensitiveLogViewPrompt => '查看日志前验证主密码';

  @override
  String get toolsSensitiveMcpConfigureLabel => '配置 MCP 权限';

  @override
  String get toolsSensitiveMcpConfigurePrompt => '配置 MCP 前验证主密码';

  @override
  String get transportStatusConnecting => '连接中';

  @override
  String get connectionStepVerifyingHost => '验证主机身份';

  @override
  String get connectionStepAuthenticating => '身份认证';

  @override
  String get connectionStepOpeningShell => '正在打开会话';

  @override
  String get transportStatusConnected => '已连接';

  @override
  String get transportStatusDisconnected => '已断开';

  @override
  String get transportStatusConnectFailed => '连接失败';

  @override
  String get transportStatusClosed => '已关闭';

  @override
  String get transportStatusStartFailed => '启动失败';

  @override
  String get transportStatusExited => '已退出';

  @override
  String get transportStatusTelnetInsecure => 'Telnet · 未加密';

  @override
  String get transportStatusMoshConnected => 'Mosh · 已连接';

  @override
  String transportStatusSerial(int baud, int bits, int stopBits) {
    return '串口 · $baud · $bits/$stopBits';
  }

  @override
  String get transportStatusVncDirect => 'VNC · 直连未加密';

  @override
  String get transportStatusVncTunnel => 'VNC · SSH 隧道';

  @override
  String get transportStatusRdpTls => 'RDP · TLS';

  @override
  String get transportProbeWaitingStart => '等待启动探测';

  @override
  String get transportProbeWaiting => '等待采样';

  @override
  String get transportProbeSampling => '正在采样…';

  @override
  String get transportProbeUpdated => '已更新';

  @override
  String get transportProbeWaitingSample => '等待下一样本';

  @override
  String get transportProbePausedRetry => '探测已暂停，请手动重试';

  @override
  String get transportProbePausedReconnect => '探测已暂停，请手动连接后重试';

  @override
  String get transportProbeUnsupported => '资源采集不支持此系统';

  @override
  String get transportProbePaused => '采样已暂停';

  @override
  String transportProbePausedWith(String reason) {
    return '$reason，已暂停';
  }

  @override
  String get transportProbeTimeout => '采样超时，已暂停';

  @override
  String get transportProbeDataUnavailable => '采样数据不可用，已暂停';

  @override
  String get transportProbeFailed => '采样失败，已暂停';

  @override
  String get transportProbeProcessEmpty => '没有可显示的进程';

  @override
  String get transportProbeDockerEmpty => '没有运行中的容器';

  @override
  String transportProbeUnavailablePermission(String target) {
    return '$target 不可用：权限不足';
  }

  @override
  String transportProbeUnavailableDocker(String target) {
    return '$target 不可用：Docker 服务未运行';
  }

  @override
  String transportProbeUnavailableMissing(String target) {
    return '$target 不可用：未安装或不在 PATH';
  }

  @override
  String transportProbeUnavailableDetail(String target, String detail) {
    return '$target 不可用：$detail';
  }

  @override
  String transportProbeUnavailableExit(String target, String code) {
    return '$target 不可用（退出码 $code）';
  }

  @override
  String get transportProbeExitUnknown => '未知';

  @override
  String get transportProbeProcessLabel => '进程';

  @override
  String get transportProbeDockerLabel => 'Docker';

  @override
  String get transportProbeCancelled => '探测已取消';

  @override
  String get transportProbeManualHostKey => '请先手动连接并确认主机身份';

  @override
  String get transportProbeManualAuth => '需要手动连接完成交互认证';

  @override
  String transportMetricsSummary(String cpu, String used, String total) {
    return 'CPU $cpu% · 内存 $used/$total GiB';
  }

  @override
  String transportMetricsNetwork(String receive, String transmit) {
    return '↓ $receive ↑ $transmit KiB/s';
  }

  @override
  String transportUptimeDays(int days, int hours) {
    return '$days天 $hours小时';
  }

  @override
  String transportUptimeHours(int hours, int minutes) {
    return '$hours小时 $minutes分';
  }

  @override
  String transportUptimeMinutes(int minutes) {
    return '$minutes分';
  }

  @override
  String transportUptimeSeconds(int seconds) {
    return '$seconds秒';
  }

  @override
  String get transportUptimeUnknown => '—';

  @override
  String get transportErrorHostKeySaved => '主机密钥已保存，请再次点击连接';

  @override
  String get transportErrorSessionNotConnected => '会话尚未连接';

  @override
  String get transportErrorLogCloseFailed => '日志关闭失败，末尾内容可能未保存；已停止记录';

  @override
  String get transportErrorLogSizeLimit => '日志达到大小上限，已停止记录';

  @override
  String get transportErrorLogWriteFailed => '日志写入失败，终端连接保留';

  @override
  String get transportErrorReadFailed => '连接读取失败';

  @override
  String get transportErrorInputRejected => '输入未接受或状态未知，请检查终端后重新输入';

  @override
  String get transportErrorHiddenOverflow => '[锁定期间输出超过缓冲上限]';

  @override
  String get transportErrorContextExpired => '连接上下文已失效，请重新连接';

  @override
  String get transportErrorSshConnect => '连接失败，请检查地址、凭据或主机密钥';

  @override
  String get transportErrorTelnetConnect => 'Telnet 连接失败';

  @override
  String get transportErrorMoshNetwork => 'Mosh 网络异常；可关闭后选择 SSH 重连';

  @override
  String get transportErrorMoshStart =>
      'Mosh 启动失败，请确认服务器安装 mosh-server、UDP 可达，或手动选择 SSH';

  @override
  String get transportErrorSerialOpen => '无法打开串口';

  @override
  String get transportErrorLocalShellUnsupported => 'Android 不提供本地 shell';

  @override
  String get transportErrorLocalShellOpen => '无法打开本地终端';

  @override
  String get transportErrorClosePartial => '部分会话资源关闭失败，已继续清理其余连接';

  @override
  String get transportErrorListSeparator => '；';

  @override
  String get transportRdpContextExpired => 'RDP 连接上下文失效';

  @override
  String get transportRdpAuthentication => 'RDP 登录';

  @override
  String transportRdpCredentialsPrompt(String host) {
    return '请输入 $host 缺少的 Windows 登录凭据，仅用于本次连接。';
  }

  @override
  String get transportRdpAuthCancelled => '已取消 RDP 登录';

  @override
  String get transportRdpCredentialsMissing => 'RDP 登录需要用户名和密码输入结果';

  @override
  String transportErrorRdpAuthentication(String code) {
    return 'RDP 登录失败：NLA 认证未通过（FreeRDP $code）。请检查 Windows 用户名、域和密码；确认证书不代表账号登录成功。';
  }

  @override
  String transportErrorRdpCertificateRejected(String code) {
    return '未接受 RDP 证书（FreeRDP $code），连接已在 Windows 登录前停止。';
  }

  @override
  String transportErrorRdpNetwork(String code) {
    return '无法连接 RDP 服务器（FreeRDP $code），请检查地址、当前映射端口和服务器是否运行。';
  }

  @override
  String get transportErrorRdpInit => 'FreeRDP 初始化失败';

  @override
  String get transportErrorRdpStart => 'RDP 无法启动：请检查本机 FreeRDP 库、跳板和连接设置';

  @override
  String transportErrorRdpConnect(String code) {
    return 'RDP 连接失败（FreeRDP $code），请检查认证、证书与服务器设置';
  }

  @override
  String get transportVncChallengeLength => 'VNC challenge 长度错误';

  @override
  String get transportVncMessageTooLarge => 'VNC 消息过大';

  @override
  String get transportVncDisconnected => 'VNC 连接已断开';

  @override
  String get transportVncResolution => 'VNC 分辨率超过 4096×4096 上限';

  @override
  String get transportVncVersion => '仅支持 RFB 3.3/3.7/3.8';

  @override
  String get transportVncRejected => 'VNC 服务器拒绝连接';

  @override
  String get transportVncTlsUnsupported =>
      '服务器需要未支持的 TLS/VeNCrypt 认证，请配置 SSH 跳板与兼容的 VNC 认证';

  @override
  String get transportVncAuthUnsupported => '不支持的 VNC 认证方式';

  @override
  String get transportVncAuthFailed => 'VNC 密码错误或认证失败';

  @override
  String get transportVncNameTooLong => 'VNC 桌面名称过长';

  @override
  String get transportVncTooManyRects => 'VNC 矩形过多';

  @override
  String get transportVncRectBounds => 'VNC 矩形越界';

  @override
  String get transportVncCopyBounds => 'VNC 复制区域越界';

  @override
  String get transportVncEncoding => '服务器发送了未协商的 VNC 编码';

  @override
  String get transportVncClipboardTooLarge => 'VNC 剪贴板过大';

  @override
  String get transportVncUnknownMessage => '未知 VNC 服务端消息';

  @override
  String get transportVncContextExpired => 'VNC 授权已失效';

  @override
  String get transportVncClosed => 'VNC 已关闭';

  @override
  String get transportErrorVncConnect => 'VNC 连接失败，请检查地址、密码和服务端认证方式';

  @override
  String get transportErrorVncEnded => 'VNC 连接结束或收到无效数据';

  @override
  String get transportErrorSerialAndroid => 'Android 不提供本地串口';

  @override
  String get transportErrorSerialLibrary => '无法加载 libserialport；请安装系统串口库';

  @override
  String get transportErrorSerialInvalid => '串口参数无效';

  @override
  String transportErrorSerialOperation(int code) {
    return '串口操作失败（$code），请检查设备、占用情况和用户权限';
  }

  @override
  String get transportErrorSerialClosed => '串口已关闭';

  @override
  String get transportErrorSerialWriteLimit => '串口输入超过 64 KiB 上限';

  @override
  String get transportErrorSerialClosedUnknown => '串口已关闭，输入结果未知';

  @override
  String get transportErrorSerialWriteTimeout => '串口写入超时，部分数据可能已发送';

  @override
  String get transportErrorAgentAndroid => 'Android 不提供桌面 ssh-agent';

  @override
  String get transportErrorAgentLength => 'ssh-agent 请求长度无效';

  @override
  String get transportErrorAgentSocket =>
      '未找到 SSH_AUTH_SOCK，请启动 ssh-agent 并加载密钥';

  @override
  String get transportErrorAgentIncomplete => 'ssh-agent 响应不完整';

  @override
  String get transportErrorAgentResponseTooLarge => 'ssh-agent 响应过大';

  @override
  String get transportErrorAgentResponseLength => 'ssh-agent 响应长度无效';

  @override
  String get transportErrorAgentListRejected => 'ssh-agent 拒绝列出密钥';

  @override
  String get transportErrorAgentTooManyKeys => 'ssh-agent 密钥过多';

  @override
  String get transportErrorAgentSignRejected => 'ssh-agent 拒绝签名';

  @override
  String get transportErrorAgentAlgorithmMismatch => 'ssh-agent 签名算法不匹配';

  @override
  String get transportErrorAgentNoKeys => 'ssh-agent 未加载支持的密钥';

  @override
  String get transportErrorAgentTruncated => 'agent 数据截断';

  @override
  String get transportErrorAgentFieldTruncated => 'agent 字段截断';

  @override
  String get transportErrorAgentPipePath =>
      'Windows ssh-agent 仅允许本机 \\\\.\\pipe\\ 命名管道';

  @override
  String get transportErrorAgentBusy => 'ssh-agent 请求过多，请稍后重试';

  @override
  String get transportErrorAgentTimeout => 'ssh-agent 请求超时';

  @override
  String transportErrorAgentPipeConnect(int code) {
    return '无法连接本机 ssh-agent（Windows $code）；请启动 OpenSSH Authentication Agent 并加载密钥';
  }

  @override
  String get transportErrorAgentPipeBusyTimeout => 'ssh-agent 管道忙，连接超时';

  @override
  String get transportErrorAgentEvent => 'ssh-agent 无法创建管道事件';

  @override
  String transportErrorAgentPipeIo(int code) {
    return 'ssh-agent 管道读写失败（Windows $code）';
  }

  @override
  String transportErrorAgentPipeIncomplete(int code) {
    return 'ssh-agent 响应不完整（Windows $code）';
  }

  @override
  String get transportErrorAgentPipeShort => 'ssh-agent 响应不完整';

  @override
  String transportTunnelLocal(String listen, String target) {
    return '$listen → $target';
  }

  @override
  String transportTunnelRemote(String listen, String target) {
    return '远端 $listen → $target';
  }

  @override
  String transportTunnelDynamic(String listen) {
    return 'SOCKS5 · $listen';
  }

  @override
  String get transportErrorRemoteForwardRejected => '服务器拒绝远端转发';

  @override
  String get transportInputContextExpired => '输入上下文已失效，请重新输入';

  @override
  String get transportInputQueueFull => '输入队列已满，此次输入未接受';

  @override
  String get transportInputStateUnknown => '输入状态未知或已失效，请检查终端后重新输入';

  @override
  String get transportInputDiscarded => '排队输入已作废，不会重放';

  @override
  String get transportSampleLinuxOnly => '资源采集仅支持 Linux 远端';

  @override
  String get transportSampleMissingCpu => '缺少 CPU 样本';

  @override
  String get transportSampleInvalidCpu => 'CPU 样本无效';

  @override
  String transportProbeCommandFailed(String code) {
    return '采样命令失败（退出码 $code）';
  }

  @override
  String get transportProbeSessionClosed => '状态面板已关闭';

  @override
  String get transportProbeSessionUnavailable => '会话不可用';

  @override
  String get workspaceLibraryTab => '主机库';

  @override
  String get workspaceHomeTab => '主页';

  @override
  String get workspaceHomeTitle => '主页';

  @override
  String get workspaceHomeSubtitle => '连接到主机，或继续最近的会话。';

  @override
  String get workspaceNewConnection => '新建连接';

  @override
  String get workspaceNewConnectionHint =>
      'host、host:port、user@host:port 或 [IPv6]';

  @override
  String get workspaceNewConnectionDraftNote => '打开未保存的草稿；在你选择保存前不会写入或连接。';

  @override
  String get workspaceSearchOnlyHint => '这段文本不是明确的连接目标，只用于筛选已保存主机。';

  @override
  String get workspaceSavedHosts => '已保存主机';

  @override
  String workspaceMatchCount(int count) {
    return '显示 $count 项';
  }

  @override
  String get workspaceNoSavedHosts => '还没有已保存主机。';

  @override
  String get workspaceNoHostMatch => '没有符合筛选的已保存主机。';

  @override
  String get workspaceNoHosts => '此保险库还没有已保存主机。';

  @override
  String get workspaceClearSearch => '清除搜索';

  @override
  String get workspaceLocalEntries => '本地';

  @override
  String get workspaceLocalEntriesNote => '不使用保险库';

  @override
  String get workspaceLocalTerminal => '本地终端';

  @override
  String get workspaceSerial => '串口';

  @override
  String get workspaceRecent => '最近连接';

  @override
  String get workspaceRecentNote => '最多 50 项，仅本机';

  @override
  String get workspaceClearHistory => '清除';

  @override
  String get workspaceHistoryStorage => '本机加密保存，不参与同步，也不会自动重连。';

  @override
  String get workspaceNoRecent => '暂无最近连接。';

  @override
  String get workspaceOpenRecent => '打开';

  @override
  String get workspaceRemoveRecent => '从历史记录移除';

  @override
  String get workspaceQuickSwitch => '快速切换';

  @override
  String get workspaceQuickSwitchShortcut => 'Ctrl+Shift+K';

  @override
  String workspaceQuickSwitchSession(String status) {
    return '$status';
  }

  @override
  String get workspaceSettings => '设置';

  @override
  String get workspaceCloseSettings => '关闭设置';

  @override
  String get workspaceSettingsSubtitle => '本机偏好与同步';

  @override
  String get workspaceStatusSettings => '设置 · 本机偏好与同步';

  @override
  String get workspaceStatusHome => '主页';

  @override
  String workspaceStatusLibrary(int hosts) {
    return '$hosts 台主机';
  }

  @override
  String workspaceStatusCounts(int hosts, int scripts) {
    return '$hosts 主机 · $scripts 脚本';
  }

  @override
  String get workspaceReady => '就绪';

  @override
  String get workspaceKindTerminal => '终端';

  @override
  String workspaceStatusSession(String kind, String title, String status) {
    return '$kind · $title · $status';
  }

  @override
  String workspaceStatusSessionCompact(String kind, String status) {
    return '$kind · $status';
  }

  @override
  String get workspaceProbeDisabled => '资源探测未启用';

  @override
  String get workspaceRetryProbe => '重试探测';

  @override
  String get workspaceCloseFailed => '关闭未完成，请重试。';

  @override
  String get workspaceHistoryUnchanged => '历史记录未修改。';

  @override
  String get workspaceCloseSplitTitle => '关闭两个会话？';

  @override
  String workspaceCloseSplitBody(String names) {
    return '将关闭 $names。';
  }

  @override
  String get workspaceSplitChoose => '选择分屏会话';

  @override
  String get workspaceSplitFromHosts => '从主机库新建会话';

  @override
  String workspacePaneSemantic(String title, String state) {
    return '$title，$state';
  }

  @override
  String get workspacePaneCurrent => '当前窗格';

  @override
  String get workspacePaneSplit => '分屏窗格';

  @override
  String get workspaceLock => '锁定';

  @override
  String get workspaceLockApp => '锁定应用';

  @override
  String get workspaceLockUnavailable => '未设置主密码，无法锁定';

  @override
  String get workspaceNavigationMenu => '资源导航';

  @override
  String get workspaceHideNavigation => '收起导航';

  @override
  String get workspaceShowNavigation => '展开导航';

  @override
  String get workspaceResourceHosts => '主机';

  @override
  String get workspaceResourceKeys => '密钥';

  @override
  String get workspaceResourceTunnels => '端口转发';

  @override
  String get workspaceResourceScripts => '脚本';

  @override
  String get workspaceResourceKnownHosts => '已知主机';

  @override
  String get workspaceResourceLogs => '会话日志';

  @override
  String get workspaceAllHosts => '全部主机';

  @override
  String get workspaceImportConfig => '导入配置';

  @override
  String get workspaceNewHost => '新建主机';

  @override
  String get workspaceSearchHostsHint => '搜索主机';

  @override
  String get workspaceHostSearchConnect => '搜索主机或输入 ssh user@hostname…';

  @override
  String get workspaceHostSort => '主机排序';

  @override
  String get workspaceHostGrid => '网格视图';

  @override
  String get workspaceHostList => '列表视图';

  @override
  String get workspaceSftpTitle => 'SFTP';

  @override
  String get workspaceSftpChooseHost => '选择文件传输主机';

  @override
  String get workspaceSwitchSessions => '已打开的会话';

  @override
  String get workspaceSwitchNavigation => '前往';

  @override
  String get workspaceSwitchActions => '快捷操作';

  @override
  String get keyLibraryGenerate => '生成密钥对';

  @override
  String get keyLibraryAlgorithm => '密钥类型';

  @override
  String get keyLibraryGenerateNote =>
      '在本机生成并加密保存到保险库。连接前，请将公钥添加到服务器的 authorized_keys。';

  @override
  String get keyLibraryGenerateFailed => '无法生成密钥对，请重试。';

  @override
  String get keyLibraryGenerating => '正在生成并保存…';

  @override
  String get keyLibraryGenerateSave => '生成并保存';

  @override
  String get keyLibraryCopyPublic => '复制公钥';

  @override
  String get keyLibraryPublicCopied => '公钥已复制';

  @override
  String get keyLibraryNew => '新建密钥';

  @override
  String get keyLibraryImport => '从文件导入密钥';

  @override
  String get keyLibraryEdit => '密钥详情';

  @override
  String get keyLibraryLegacy => '主机凭据';

  @override
  String get keyLibrarySaved => '已保存的密钥';

  @override
  String get keyLibraryEmpty => '集中管理 SSH 密钥';

  @override
  String get keyLibraryNote =>
      '密钥加密保存在保险库中，可供多台主机复用。启用保险库同步时，密钥会随主机引用一起同步；同步前请更新其他客户端。';

  @override
  String get keyLibraryName => '名称';

  @override
  String get keyLibraryPrivate => '私钥';

  @override
  String get keyLibraryReplace => '替换私钥（可选）';

  @override
  String get keyLibraryReplaceNote => '私钥留空则保留已保存的密钥和口令。粘贴或导入新私钥会同时替换两者。';

  @override
  String get keyLibraryPublic => '公钥';

  @override
  String get keyLibraryReferences => '引用主机';

  @override
  String get keyLibraryNoReferences => '尚无主机引用';

  @override
  String get keyLibraryChoose => '已保存的 SSH 密钥';

  @override
  String get keyLibraryNone => '不使用独立密钥';

  @override
  String get keyLibraryInvalid => '请输入名称，以及一份有效的 SSH 私钥和正确口令（最大 1 MiB）。';

  @override
  String get keyLibraryMissing => '引用的 SSH 密钥不存在或与其他认证方式冲突，请重新选择有效密钥。';

  @override
  String get keyLibraryChanged => '此密钥已被修改或删除，请重新打开后保存。';

  @override
  String get keyLibraryInUse => '此密钥仍被主机引用，请先移除主机引用再删除。';

  @override
  String get keyLibraryDelete => '删除密钥？';

  @override
  String get keyLibraryDeleteNote => '将从保险库中移除此密钥，操作无法撤销。';

  @override
  String get keyLibraryDiscard => '放弃密钥修改？';

  @override
  String get keyLibraryDiscardNote => '尚未保存的密钥修改将丢失。';

  @override
  String get keyLibraryImportFailed => '无法读取密钥文件，请选择小于 1 MiB 的 UTF-8 私钥文件。';

  @override
  String get forwardingRuleNew => '新建转发';

  @override
  String get forwardingWizardType => '选择转发类型';

  @override
  String get forwardingWizardHost => '名称与 SSH 主机';

  @override
  String get forwardingWizardPorts => '端口与目标服务';

  @override
  String get forwardingWizardReview => '确认转发规则';

  @override
  String get forwardingWizardContinue => '继续';

  @override
  String get forwardingWizardBack => '上一步';

  @override
  String get forwardingWizardSkip => '跳过向导';

  @override
  String get forwardingWizardOpen => '打开端口转发向导';

  @override
  String get forwardingWizardDevice => '本机';

  @override
  String get forwardingWizardDestination => '目标服务';

  @override
  String get forwardingWizardLocalListen => '本机监听端口';

  @override
  String get forwardingWizardRemoteListen => 'SSH 主机监听端口';

  @override
  String get forwardingWizardLoopback => '监听 127.0.0.1；填 0 自动分配端口';

  @override
  String get forwardingWizardAutomatic => '127.0.0.1 · 启动时自动分配端口';

  @override
  String get forwardingWizardLocalPorts => '目标地址从 SSH 主机访问，监听端口位于本机。';

  @override
  String get forwardingWizardRemotePorts => '目标地址从本机访问，监听端口位于 SSH 主机。';

  @override
  String get forwardingWizardNameError => '请输入 1–100 个字符的名称，不能包含控制字符。';

  @override
  String get forwardingWizardListenError => '请输入 0–65535；0 表示自动分配。';

  @override
  String get forwardingWizardTargetError => '请输入目标主机名或 IP，不能包含空白字符。';

  @override
  String get forwardingWizardPortError => '请输入 1–65535 的目标端口。';

  @override
  String get forwardingRuleEdit => '转发详情';

  @override
  String get forwardingRuleName => '名称';

  @override
  String get forwardingRuleHost => 'SSH 主机';

  @override
  String get forwardingRuleSaved => '已保存的规则';

  @override
  String get forwardingRuleEmpty => '设置端口转发';

  @override
  String get forwardingRuleNote => '保存数据库、网页和其他服务的访问规则。规则加密保存在本机，仅在点击“启动”时运行。';

  @override
  String get forwardingRuleInvalid =>
      '请填写名称、0–65535 的监听端口及有效的目标地址和端口（1–65535）。';

  @override
  String get forwardingRuleHostMissing => '请选择已保存的 SSH 主机。原主机可能已被删除或更改。';

  @override
  String get forwardingRuleChanged => '已保存的规则发生了变化，请重新选择后启动。';

  @override
  String get forwardingRuleStart => '启动';

  @override
  String get forwardingRuleStop => '停止';

  @override
  String get forwardingRuleStopped => '已停止';

  @override
  String get forwardingRuleRunning => '运行中';

  @override
  String get forwardingRuleBusy => '启动中…';

  @override
  String get forwardingRuleStopToEdit => '请先停止规则再编辑或删除。关闭来源 SSH 标签页也会停止其隧道。';

  @override
  String get forwardingRuleLocal => '本地';

  @override
  String get forwardingRuleRemote => '远程';

  @override
  String get forwardingRuleDynamic => '动态';

  @override
  String get forwardingRuleLocalNote =>
      '本机 → SSH 主机 → 目标服务。监听地址为本机的 127.0.0.1。';

  @override
  String get forwardingRuleRemoteNote =>
      'SSH 主机 → 本机 → 目标服务。监听地址为 SSH 主机的 127.0.0.1。';

  @override
  String get forwardingRuleDynamicNote =>
      '本机 SOCKS5 代理 → SSH 主机。监听 127.0.0.1，无需固定目标地址。';

  @override
  String get forwardingRuleDiscard => '放弃未保存的规则更改？';

  @override
  String get forwardingRuleDiscardNote => '已保存的规则与运行中的隧道不会受影响。';

  @override
  String get forwardingRuleDelete => '删除规则';

  @override
  String get forwardingRuleDeleteNote => '从本机删除这条已保存的配置？';

  @override
  String get workspaceClearHostSearch => '清除主机搜索';

  @override
  String get workspaceAllGroups => '全部分组';

  @override
  String workspaceSavedHostCount(int count) {
    return '已保存 $count 台主机';
  }

  @override
  String workspaceFilteredHostCount(int count, int total) {
    return '筛选出 $count / $total 台';
  }

  @override
  String workspaceHostCardSemantic(
    String protocol,
    String username,
    String address,
    int port,
  ) {
    return '$protocol，$username 位于 $address:$port';
  }

  @override
  String get workspaceSelected => '已选择';

  @override
  String get workspaceHostOpenHint => '双击或按 Enter 连接';

  @override
  String get workspaceHostDetails => '主机详情';

  @override
  String get workspaceBackToHosts => '返回主机';

  @override
  String get workspaceEdit => '编辑';

  @override
  String get workspaceConnect => '连接';

  @override
  String get workspaceDetailEmpty => '选择一台主机查看详情。';

  @override
  String get workspaceDetailEmptyHint => '点按主机打开详情。';

  @override
  String get workspaceCredentialNone => '未保存凭据';

  @override
  String get workspaceCredentialSaved => '已保存并隐藏';

  @override
  String get workspaceCredential => '凭据';

  @override
  String get workspaceAuthMethod => '认证方式';

  @override
  String get workspaceAuthTelnet => 'Telnet';

  @override
  String get workspaceAuthAgent => 'ssh-agent';

  @override
  String get workspaceAuthKey => '私钥';

  @override
  String get workspaceAuthPassword => '密码';

  @override
  String get workspaceAuthNone => '无';

  @override
  String get workspaceFieldName => '名称';

  @override
  String get workspaceFieldProtocol => '协议';

  @override
  String get workspaceFieldAddress => '地址';

  @override
  String get workspaceFieldPort => '端口';

  @override
  String get workspaceFieldUsername => '用户名';

  @override
  String get workspaceFieldGroup => '分组';

  @override
  String get hostGroupsNew => '新建分组';

  @override
  String get hostGroupsEdit => '重命名或移动分组';

  @override
  String get hostGroupsName => '分组名称';

  @override
  String get hostGroupsParent => '上级分组';

  @override
  String get hostGroupsRoot => '顶层分组';

  @override
  String get hostGroupsEffect => '下级分组与主机将一起移动，已打开的会话保持连接。';

  @override
  String get hostGroupsInvalid => '名称不能包含 /、控制字符、首尾空格，也不能为 . 或 ..；嵌套层级请选择上级分组。';

  @override
  String get hostGroupsExists => '目标路径已有分组，请选择其他名称或上级分组。';

  @override
  String get hostGroupsCycle => '不能将分组移入自身或其下级分组。';

  @override
  String get hostGroupsChanged => '分组已发生变化，请重新打开管理表单后重试。';

  @override
  String get hostGroupsSaveFailed => '分组保存失败，已保留输入和原有分组，请重试。';

  @override
  String get hostGroupsEmpty => '此分组还没有主机';

  @override
  String get hostGroupsHelper => '用 / 创建层级，例如 生产/Web。';

  @override
  String get hostGroupsBrowse => '子分组 · 数量包含所有下级主机';

  @override
  String get workspaceHostTags => '标签';

  @override
  String get hostTagsHelper => '用逗号分隔，最多20个标签，每个40字。筛选时同时匹配所选标签。';

  @override
  String get hostTagsInvalid => '最多20个标签，每个40字；标签内不能包含逗号或控制字符。';

  @override
  String get hostTagsChoose => '选择已有标签';

  @override
  String get hostTagsNoExisting => '暂无已有标签';

  @override
  String get hostTagsFilterHint => '同时匹配所选标签';

  @override
  String get hostClearFilters => '清除筛选';

  @override
  String get workspaceSectionConnection => '连接';

  @override
  String get workspaceConnectionEditVault => '前往保险库修改';

  @override
  String get workspaceSectionAuth => '认证';

  @override
  String get workspaceSectionStatus => '服务器状态';

  @override
  String get workspaceSectionJumps => '跳板主机';

  @override
  String get workspaceProbeSetting => '定时探测服务器状态';

  @override
  String get workspaceProbeOn => '开';

  @override
  String get workspaceProbeOff => '关';

  @override
  String get workspaceJumpMissing => '跳板缺失';

  @override
  String get workspaceUngrouped => '未分组';

  @override
  String get workspaceOpenHostOverview => '主机列表';

  @override
  String get workspaceNewLocalSession => '本地终端';

  @override
  String workspaceRecentSubtitle(String kind, String time, int count) {
    return '$kind · $time · $count 次连接';
  }

  @override
  String workspaceTerminalOutputKept(String status) {
    return '$status，终端输出已保留。';
  }

  @override
  String get workspaceReconnect => '重新连接';

  @override
  String get workspaceReconnecting => '正在重连…';

  @override
  String get workspaceFilesNeedSsh => '文件传输需要 SSH 主机。';

  @override
  String get workspaceProtocolChangedReopen => '主机协议已更改，请从主机库重新打开。';

  @override
  String get workspaceProbeCpuUnknown => 'CPU — · 内存 —';

  @override
  String workspaceProbeUptime(String value) {
    return '运行 $value';
  }

  @override
  String get workspaceProbeSampling => '正在采样';

  @override
  String get workspaceLockNeedsUnlock => '需要解锁 salp';

  @override
  String workspaceRecoveryCleaned(int count) {
    return '上次下载已中断，已清理 $count 个临时文件。';
  }

  @override
  String workspaceRecoveryUncertain(int count) {
    return '$count 个文件的完成状态未知，请在目标目录核对。';
  }

  @override
  String workspaceRecoveryPending(int count) {
    return '$count 个临时文件暂时无法清理，请恢复目标目录访问后重新打开应用。';
  }

  @override
  String get workspaceDismiss => '知道了';

  @override
  String get workspaceProbePausedHidden => '应用隐藏，采样已暂停';

  @override
  String get workspaceProbePausedLocked => '应用锁定，等待手动重试';

  @override
  String get workspaceMasterPasswordIncorrect => '主密码不正确';

  @override
  String get workspaceRecentRecordFailed => '连接成功，但近期记录未保存。';

  @override
  String get workspaceVncConfirmTitle => '连接未加密的 VNC？';

  @override
  String get workspaceVncConfirmBody =>
      '直连 VNC 的画面与键盘输入未加密，传统密码认证较弱。只在可信网络使用，或配置 SSH 跳板。';

  @override
  String get workspaceRdpCertTitle => '核对 RDP 证书';

  @override
  String workspaceRdpCertBody(String details) {
    return '系统无法自动信任此证书。请通过可信渠道核对以下信息；确认仅适用于本次连接。\n\n$details';
  }

  @override
  String get workspaceHostActions => '主机操作';

  @override
  String get workspaceDeleteHostTitle => '删除主机？';

  @override
  String workspaceDeleteHostBody(String host) {
    return '$host\n会移除主机配置和保存的凭据，不会删除远端数据。';
  }

  @override
  String get workspaceJumpHostInUse => '此主机仍被用作跳板，请先修改相关路径。';

  @override
  String get workspaceDeleteIncomplete => '删除未完成，现有配置已保留。';

  @override
  String get workspaceConnectDesktop => '连接桌面';

  @override
  String get workspaceConnectTerminal => '连接终端';

  @override
  String get workspaceOpenFileTransfer => '打开文件传输';

  @override
  String get workspaceDuplicateConfig => '复制配置';

  @override
  String get workspaceHostHighlight => '此主机着色规则';

  @override
  String get workspaceDelete => '删除';

  @override
  String get workspaceSplitLayout => '分屏与布局';

  @override
  String get workspaceSplitApart => '拆开分屏';

  @override
  String get workspaceSplitAxis => '切换分屏方向';

  @override
  String get workspaceClosePane => '关闭此窗格';

  @override
  String get workspaceCloseCurrentPane => '关闭当前窗格';

  @override
  String get workspaceLocalHost => '本机';

  @override
  String get workspaceSshTunnel => 'SSH 隧道';

  @override
  String get workspaceFindTerminalShortcut => '查找终端（Ctrl+Shift+F）';

  @override
  String get workspaceOpenSftpTab => '打开独立 SFTP 标签';

  @override
  String get workspaceToggleSplit => '切换分屏';

  @override
  String get workspaceSessionTools => '会话工具';

  @override
  String get workspaceSplit => '分屏';

  @override
  String workspaceCopySelectionShortcut(String shortcut) {
    return '复制所选（$shortcut）';
  }

  @override
  String workspacePasteShortcut(String shortcut) {
    return '粘贴（$shortcut）';
  }

  @override
  String workspaceSelectAllShortcut(String shortcut) {
    return '全选输出（$shortcut）';
  }

  @override
  String get workspaceFindTerminal => '查找终端';

  @override
  String get workspaceCommandSnippets => '命令片段';

  @override
  String get workspaceStartEncryptedLog => '开始本地加密日志';

  @override
  String get workspaceStopLogging => '停止记录日志';

  @override
  String get workspaceViewLocalLogs => '查看本地日志';

  @override
  String get workspaceLogRecordTitle => '记录此会话的输出？';

  @override
  String workspaceLogRecordBody(String policy) {
    return '$policy 可在“查看本地日志 → 日志设置”修改。';
  }

  @override
  String get workspaceLogCreateFailed => '日志创建失败';

  @override
  String get workspaceCloseBanner => '关闭提示';

  @override
  String get workspaceCloseSession => '关闭会话';

  @override
  String get workspaceCloseSplitSession => '关闭分屏会话';

  @override
  String get workspaceSessionUnavailable => '会话不可用';

  @override
  String get workspaceSystemLockTitle => '等待系统解锁';

  @override
  String get workspaceSystemLockBody => '连接保留；等待系统会话恢复（依赖系统锁屏安全策略）。';

  @override
  String get workspaceLockedTitle => 'salp 已锁定';

  @override
  String get workspaceSystemAuthNoPassword =>
      '当前没有应用主密码。salp 只观察系统会话锁定/解锁事件，并等待系统会话恢复。';

  @override
  String get workspaceSystemAuthEventsCannotVerify =>
      '这些事件不能验证是否经过凭据挑战；无应用主密码时，此路径依赖系统锁屏安全策略。';

  @override
  String get workspaceSystemAuthRecommend =>
      '建议先配置并启用系统锁屏凭据（密码、PIN 或生物识别等），再锁定系统会话（Win+L、Ctrl+Alt+L 或电源键）并解锁。';

  @override
  String get workspaceSystemAuthAppVerification => '如需应用级验证，请设置主密码；设置应发生在锁定之前。';

  @override
  String get workspaceSystemAuthConnectionsPreserved =>
      '连接保留；等待系统会话恢复。OS 锁定/解锁事件只表示会话状态变化，不代表凭据验证已完成。';

  @override
  String get workspaceLockKeepWorking => '连接保留，解锁后继续工作。';

  @override
  String get workspaceMasterPassword => '主密码';

  @override
  String get workspaceVerifying => '正在验证…';

  @override
  String get workspaceUnlock => '解锁';

  @override
  String get workspaceUnlockFailed => '主密码不正确或验证失败';

  @override
  String get workspaceUnlockStale => '解锁已失效，应用保持锁定';

  @override
  String get hostEditorHostKeyFirstTitle => '确认首次连接的主机密钥';

  @override
  String get hostEditorHostKeyChangedTitle => '主机密钥已变更';

  @override
  String get hostEditorHostKeyFirstBody => '请通过可信渠道核对指纹。保存后需要再次点击连接。';

  @override
  String get hostEditorHostKeyChangedBody => '连接已阻断。请先核实变更原因；保存新密钥后需要重新连接。';

  @override
  String get hostEditorHostKeyPrevious => '之前保存的密钥';

  @override
  String get hostEditorCancel => '取消';

  @override
  String get hostEditorTrustAndSaveKey => '信任并保存这把密钥';

  @override
  String get hostEditorServerAuth => '服务器认证';

  @override
  String get hostEditorContinue => '继续';

  @override
  String get hostEditorConfirm => '确认';

  @override
  String get hostEditorOk => '确定';

  @override
  String hostEditorCopyName(String label) {
    return '$label 副本';
  }

  @override
  String hostEditorCopyNameIndex(String label, int index) {
    return '$label 副本 $index';
  }

  @override
  String get hostEditorAddressRequired => '请输入主机名或 IP 地址';

  @override
  String get hostEditorAddressInvalid => '地址不应包含协议、路径、用户名或空格';

  @override
  String get hostEditorPortInvalid => '端口须为 1–65535 的整数';

  @override
  String get hostEditorUsernameRequired => '请输入登录用户名';

  @override
  String get hostEditorJumpUnavailable => '存在不可用的跳板，请移除或重新选择后保存。';

  @override
  String get hostEditorEditExpired => '编辑已失效，请关闭窗口后重新打开。';

  @override
  String get hostEditorSaveFailed => '保存失败，请检查系统安全存储和磁盘空间';

  @override
  String get hostEditorDiscardNewTitle => '放弃未保存的主机？';

  @override
  String get hostEditorDiscardBody => '关闭后将丢弃这次修改，已保存的主机不受影响。';

  @override
  String get hostEditorContinueEditing => '继续编辑';

  @override
  String get hostEditorDiscardChanges => '放弃修改';

  @override
  String get hostEditorSaveNewTitle => '保存新主机？';

  @override
  String get hostEditorSaveChangesTitle => '保存未保存的修改？';

  @override
  String get hostEditorSaveChoiceBody => '可以保存这次修改，丢弃后继续其他操作，或返回继续编辑。';

  @override
  String get hostEditorSave => '保存';

  @override
  String get hostEditorChooseGroup => '选择已有分组';

  @override
  String get hostEditorCopyTitle => '复制主机';

  @override
  String get hostEditorCreateTitle => '新建主机';

  @override
  String get hostEditorEditTitle => '编辑主机';

  @override
  String hostEditorCopyNote(String host) {
    return '复用“$host”的连接与认证信息，保存为可单独修改的副本。';
  }

  @override
  String get hostEditorSectionJumps => '跳板';

  @override
  String get hostEditorProbeSubtitle => '默认关闭；采集失败后暂停，等待手动重试';

  @override
  String get hostEditorProbeInterval => '探测间隔';

  @override
  String hostEditorSeconds(int value) {
    return '$value 秒';
  }

  @override
  String hostEditorMinutes(int value) {
    return '$value 分钟';
  }

  @override
  String get hostEditorProbePersistent => '保持独立 SSH 连接；意外断开后需手动重试。';

  @override
  String get hostEditorProbeRelease => '每次采集后释放临时 SSH 连接，下个周期重新连接。';

  @override
  String get hostEditorUseAgent => '使用本机 ssh-agent';

  @override
  String get hostEditorUseAgentSubtitle => '使用已加载密钥进行本机签名';

  @override
  String get hostEditorPassword => '密码';

  @override
  String get hostEditorNoKey => '未选择私钥';

  @override
  String get hostEditorKeyLoaded => '已加载私钥（加密保存）';

  @override
  String get hostEditorKeyReadFailed => '私钥读取失败、超过 1 MiB 或授权已失效';

  @override
  String get hostEditorChooseKey => '选择私钥';

  @override
  String get hostEditorRemoveKey => '移除私钥';

  @override
  String get hostEditorPassphrase => '私钥口令';

  @override
  String hostEditorProtocolPasswordOnly(String protocol) {
    return '$protocol 仅使用密码认证；不会使用 SSH 私钥或本机 ssh-agent。';
  }

  @override
  String get hostEditorTelnetNote => 'Telnet 不内置认证；连接后在终端输入登录凭据。';

  @override
  String get hostEditorJumpHint => '按添加顺序建立 SSH 路径，最多 8 台。';

  @override
  String get hostEditorJumpMissingRow => '跳板主机已不存在';

  @override
  String get hostEditorChooseJump => '请选择 SSH 或 Mosh 主机';

  @override
  String hostEditorRemoveJump(int index) {
    return '移除跳板 $index';
  }

  @override
  String get hostEditorAddJump => '添加跳板主机';

  @override
  String get hostEditorSaving => '正在保存…';

  @override
  String get hostEditorSaveHost => '保存主机';

  @override
  String get hostEditorSaveAndConnect => '保存并连接';

  @override
  String get hostEditorUnsaved => '未保存';

  @override
  String get auxImportNyaPasswordTitle => '解锁 NyaTerm 备份';

  @override
  String get auxImportNyaPasswordLabel => '备份密码';

  @override
  String get auxImportNyaPasswordRequired => '请输入备份密码';

  @override
  String get auxImportNyaPasswordRetry => '密码不正确或无法打开该备份，请重试';

  @override
  String get auxImportNyaUnsupported => '该 NyaTerm 备份的格式、版本或加密参数不受支持，未导入任何内容';

  @override
  String get auxImportNyaCorrupt => '该 NyaTerm 备份已截断或损坏，未导入任何内容';

  @override
  String get auxImportNyaTooLarge => '该 NyaTerm 备份超过支持的大小限制';

  @override
  String auxImportNyaCredentialsReady(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '可导入 $count 个凭据',
      zero: '没有可导入的凭据',
    );
    return '$_temp0';
  }

  @override
  String get auxImportNyaCredentialNoticeTitle => '导入保存的凭据？';

  @override
  String get auxImportNyaCredentialNotice =>
      '该备份包含的凭据将保存到 Salp 保险库中的新主机。若启用云同步，它们可能进入 syncEntries()。已存在的主机与凭据不会被覆盖。是否继续？';

  @override
  String get auxImportNyaCredentialConfirm => '导入凭据';

  @override
  String get auxImportNyaPreviewStale => '预览后现有主机已变化，未导入任何内容；请重新预览';

  @override
  String get storageImportNyaSessionsInvalid => 'NyaTerm 快照缺少会话数据或格式无效，未导入任何内容';

  @override
  String get storageImportNyaSnapshotCorrupt => 'NyaTerm 快照数据格式无效，未导入任何内容';

  @override
  String storageImportNyaHostConflict(String context) {
    return '$context：已存在相同 ID 或地址的主机，该主机及其凭据已跳过';
  }

  @override
  String storageImportNyaDuplicateConnection(String context) {
    return '$context：NyaTerm 连接 ID 重复，该主机已跳过';
  }

  @override
  String storageImportNyaProxySkipped(String context) {
    return '$context：该连接使用代理配置，主机已跳过；请手动配置代理';
  }

  @override
  String storageImportNyaHostKeyAliasSkipped(String context) {
    return '$context：该连接使用无法表达的主机密钥别名，主机已跳过';
  }

  @override
  String storageImportNyaNetworkUnsupported(String context) {
    return '$context：NyaTerm 网络设置不受支持，主机已跳过';
  }

  @override
  String storageImportNyaJumpUnresolved(String context) {
    return '$context：跳板主机缺失、不是 SSH 或已被跳过，该主机已跳过';
  }

  @override
  String storageImportNyaJumpCycle(String context) {
    return '$context：跳板形成循环，该主机已跳过';
  }

  @override
  String storageImportNyaJumpInvalid(String context) {
    return '$context：跳板路径重复或过长，该主机已跳过';
  }

  @override
  String storageImportNyaGroupUnresolved(String context) {
    return '$context：未找到 NyaTerm 分组，主机将以根分组导入';
  }

  @override
  String storageImportNyaGroupInvalid(int count) {
    return '$count 个 NyaTerm 分组关系无效，受影响主机使用根分组';
  }

  @override
  String storageImportNyaGroupNameSanitized(int count) {
    return '$count 个 NyaTerm 分组名称包含路径分隔符，已规范化';
  }

  @override
  String storageImportNyaAccountMissing(String context) {
    return '$context：未找到引用的保存账户，未导入凭据';
  }

  @override
  String storageImportNyaAccountPasswordMissing(String context) {
    return '$context：保存账户的密码为空或无法解密，未导入密码';
  }

  @override
  String storageImportNyaKeyMissing(String context) {
    return '$context：未找到引用的 SSH 密钥，未导入私钥';
  }

  @override
  String storageImportNyaKeyDataMissing(String context) {
    return '$context：引用的 SSH 密钥没有私钥数据，未导入私钥';
  }

  @override
  String storageImportNyaPasswordLocked(String context) {
    return '$context：内联密码已锁定或无法读取，未导入密码';
  }

  @override
  String storageImportNyaPasswordUnavailable(String context) {
    return '$context：所选认证来源没有可用密码';
  }

  @override
  String storageImportNyaPasswordSourceUnknown(String context) {
    return '$context：密码来源未知，未导入密码';
  }

  @override
  String storageImportNyaUsernameSourceUnknown(String context) {
    return '$context：用户名来源未知，已使用连接用户名';
  }

  @override
  String storageImportNyaKeyRefIgnored(String context) {
    return '$context：存在密钥引用但认证模式不是密钥，未导入密钥';
  }

  @override
  String storageImportNyaOtpSkipped(String context) {
    return '$context：OTP 认证未导入，请手动配置';
  }

  @override
  String storageImportNyaOtpEntriesSkipped(int count) {
    return '$count 个 OTP 条目未导入';
  }

  @override
  String storageImportNyaCertificateSkipped(String context) {
    return '$context：SSH 证书未导入，且未写入私钥字段';
  }

  @override
  String storageImportNyaAgentSkipped(String context) {
    return '$context：SSH Agent 认证未导入，请手动配置认证';
  }

  @override
  String storageImportNyaAuthModeUnsupported(String context, String mode) {
    return '$context：NyaTerm 认证模式 $mode 不受支持，主机已导入但没有凭据';
  }

  @override
  String storageImportNyaAuthFieldsUnknown(String context, String fields) {
    return '$context：未导入未知认证字段：$fields';
  }

  @override
  String get storageImportNyaMasterKeyUnavailable =>
      '无法用该备份解密存储的 NyaTerm 凭据；主机已导入但没有凭据';

  @override
  String get storageImportNyaSecretDecryptFailed => '部分 NyaTerm 凭据字段无法解密，未导入';

  @override
  String storageImportNyaExtraAccountsSkipped(int count) {
    return '$count 个保存的 NyaTerm 账户未关联到已导入主机，未导入';
  }

  @override
  String storageImportNyaExtraKeysSkipped(int count) {
    return '$count 个保存的 NyaTerm SSH 密钥未关联到已导入主机，未导入';
  }

  @override
  String storageImportNyaSavedCredentialsSkipped(int count) {
    return '$count 个 NyaTerm 终端自动填充凭据未关联主机，未导入';
  }

  @override
  String storageImportNyaProxiesSkipped(int count) {
    return '$count 个备份中的代理配置未导入';
  }

  @override
  String storageImportNyaEntitiesSkipped(String entities) {
    return '未导入的 NyaTerm 数据：$entities';
  }

  @override
  String storageImportNyaRecordsInvalid(int count) {
    return '$count 个 NyaTerm 凭据记录格式无效，未导入';
  }

  @override
  String storageImportNyaDuplicateRecords(int count) {
    return '$count 个 NyaTerm 凭据记录 ID 重复，已使用第一条';
  }

  @override
  String get fleetDashboard => '仪表盘';

  @override
  String get fleetOnline => '在线';

  @override
  String get fleetIdle => '状态未知';

  @override
  String get fleetPaused => '已暂停';

  @override
  String get fleetTree => '主机树';

  @override
  String get fleetDisplay => '监控大屏';

  @override
  String get fleetLayout => '工作区布局';

  @override
  String get fleetClassic => '经典';

  @override
  String get fleetFocus => '终端优先';

  @override
  String get fleetMinimal => '极简';

  @override
  String get fleetHost => '主机优先';

  @override
  String get fleetOverview => '概览';

  @override
  String get fleetSessions => '会话';

  @override
  String get fleetNoSamples => '暂无有效采样';

  @override
  String get fleetActivity => '上次连接';

  @override
  String get fleetMetrics => '监控';

  @override
  String get fleetReset => '显示全部';

  @override
  String get fleetSaveError => '布局保存失败';

  @override
  String get fleetTools => '主机工具';

  @override
  String get fleetNext => '下一分组';

  @override
  String get fleetPrevious => '上一分组';

  @override
  String get scriptFolder => '文件夹（用 / 分隔子文件夹）';

  @override
  String get scriptNotes => '备注';

  @override
  String get scriptAllFolders => '全部文件夹';

  @override
  String get scriptUnfiled => '未分类';

  @override
  String get scriptImport => '导入 JSON';

  @override
  String get scriptExport => '导出 JSON';

  @override
  String get scriptImportInvalid => '导入失败。请检查 JSON、字段长度和仓库状态，未导入任何脚本。';

  @override
  String get scriptImported => '已导入脚本';

  @override
  String get scriptParametersRequired => '请填写所有参数后再粘贴。';

  @override
  String get scriptParametersHint =>
      '参数名两侧各加两个花括号来定义参数。参数值按原文替换，请在脚本中按需添加 shell 引号。参数值不会保存。';

  @override
  String get scriptPreview => '粘贴预览';

  @override
  String get scriptTransferNote =>
      '本地 JSON 包含明文脚本、文件夹和备注。可复制导出内容保存为本地文件，或在此粘贴导入。不会覆盖已有名称。';

  @override
  String get scriptDetailsInvalid =>
      '文件夹路径最多 256 个字符，不能包含空段、点或上级路径段。备注最多 8192 个字符。';

  @override
  String get auxServerHistory => 'CPU 历史 · 最近 5 分钟';

  @override
  String get auxServerDisk => '磁盘';

  @override
  String get auxServerIo => '磁盘读写';

  @override
  String get auxServerTemperature => '温度';

  @override
  String get auxServerAlerts => '告警中心';

  @override
  String get auxServerAlertTriggered => '服务器指标已超过阈值';

  @override
  String get auxServerAlertClear => '所有指标均低于阈值';

  @override
  String get auxServerAlertThresholds => '告警阈值';

  @override
  String get auxServerAlertHistory => '近期告警';

  @override
  String get auxServerCpuThreshold => 'CPU';

  @override
  String get auxServerMemoryThreshold => '内存';

  @override
  String get auxServerTemperatureThreshold => '温度';

  @override
  String get auxServerNotify => '通知我';

  @override
  String get workspaceAddPane => '添加分屏窗格';

  @override
  String get workspaceZoomPane => '最大化窗格';

  @override
  String get workspaceRestorePanes => '还原窗格';

  @override
  String get workspaceLayouts => '工作区布局';

  @override
  String get workspaceSaveLayout => '保存当前布局';

  @override
  String get workspaceRestoreLayout => '恢复已保存布局';

  @override
  String get workspaceLayoutDisconnected => '布局已恢复 · 未连接';

  @override
  String get workspaceLayoutFailed => '无法保存或恢复工作区布局';

  @override
  String get containerTitle => '容器';

  @override
  String get containerOwnership =>
      '使用远端账户的容器权限。若设置了 io.salp.owner，需与远端 UID 一致。';

  @override
  String get containerLogs => '日志（最近 100 行）';

  @override
  String get containerDetails => '日志 / 统计';

  @override
  String get containerRefresh => '刷新';

  @override
  String get containerEmpty => '此运行时中没有容器。';

  @override
  String get containerStart => '启动';

  @override
  String get containerStop => '停止';

  @override
  String get containerRestart => '重启';

  @override
  String get containerCancel => '取消';

  @override
  String get containerConfirm => '确认';

  @override
  String containerConfirmAction(String action, String name) {
    return '确认$action容器 $name？';
  }

  @override
  String containerCommandFailed(String detail) {
    return '容器命令失败：$detail';
  }

  @override
  String get containerMemory => '内存';

  @override
  String get containerNoSamples => '刷新详情以采集统计数据。';

  @override
  String get containerNoLogs => '暂无日志输出。';

  @override
  String get containerSamples => '最近采样（最多 30 次）';

  @override
  String get filesEditorOpen => '编辑 / 预览';

  @override
  String get filesEditorSave => '保存';

  @override
  String get filesEditorSaved => '已保存到远端';

  @override
  String get filesEditorReady => 'UTF-8 · Ctrl/⌘+S 保存';

  @override
  String get filesEditorPreview => '只读预览';

  @override
  String get filesEditorEmpty => '空文件';

  @override
  String get filesEditorUnsaved => '有未保存的更改';

  @override
  String get filesEditorDiscardPrompt => '放弃更改并关闭此文件？';

  @override
  String get filesEditorDiscard => '放弃更改';

  @override
  String get filesEditorConflict =>
      '远端文件已更改，本地编辑已保留。重新加载会放弃本地编辑；覆盖将替换检测到的远端版本。';

  @override
  String get filesEditorReload => '重新加载远端';

  @override
  String get filesEditorOverwrite => '覆盖远端';

  @override
  String get filesEditorSaveFailed =>
      '保存失败，本地编辑已保留。请检查连接、权限、大小限制及服务器原子重命名支持后重试。';

  @override
  String get filesEditorReloadFailed => '无法重新加载 UTF-8 文本文件，本地编辑已保留。';

  @override
  String get filesEditorUnsupported => '此文件不是支持的 UTF-8 文本或图片，请下载后使用外部应用打开。';

  @override
  String get filesEditorImageFailed => '无法解码此图片。';

  @override
  String get filesEditorRegularOnly => '仅支持编辑或预览普通文件，不跟随符号链接。';

  @override
  String get filesEditorReadChanged => '读取期间远端文件发生更改，请重新打开。';

  @override
  String get themePresetDracula => 'Dracula';

  @override
  String get themePresetNord => 'Nord';

  @override
  String get themePresetCatppuccin => 'Catppuccin';

  @override
  String get themePresetTokyoNight => 'Tokyo Night';

  @override
  String get themePresetGruvbox => 'Gruvbox';

  @override
  String get themeImport => '导入主题 JSON';

  @override
  String get themeExport => '导出主题 JSON';

  @override
  String get themeImportFailed => '无法导入主题 JSON';

  @override
  String get themeExportFailed => '无法导出主题 JSON';

  @override
  String themeCustomActive(String name) {
    return '自定义主题：$name';
  }

  @override
  String get hostBulkSelect => '多选主机';

  @override
  String get hostBulkSelectVisible => '选择当前可见主机';

  @override
  String hostBulkTitle(int count) {
    return '编辑 $count 台主机';
  }

  @override
  String get hostBulkHelp => '勾选要修改的字段。移动分组也会重新计算继承值。保存前请核对所有选中主机。';

  @override
  String get hostBulkReview => '复核变更';

  @override
  String get hostBulkReplaceTags => '替换标签（留空清除全部）';

  @override
  String get hostBulkAddTags => '添加标签';

  @override
  String get hostBulkRemoveTags => '移除标签';

  @override
  String get hostDefaultsTitle => '分组默认值';

  @override
  String get hostDefaultsGlobal => '全局默认值';

  @override
  String get hostDefaultsInherited => '继承';

  @override
  String get hostDefaultsUseInherited => '使用继承值';

  @override
  String get hostDefaultsHelp =>
      '未勾选的字段继承父分组，再继承全局默认值。修改将同时更新使用继承值的主机，保留主机显式覆盖。';

  @override
  String get hostDefaultsInvalid => '连接默认值无效，请检查用户名、端口和协议。';

  @override
  String get hostDefaultsOverride => '主机覆盖';

  @override
  String get hostBulkChanged => '主机或默认值已变更，请关闭此表单并重新打开，复核最新值。';

  @override
  String get shortcutNextTab => '下一个标签';

  @override
  String get shortcutRecord => '录制快捷键';

  @override
  String get shortcutRecordHint => '请按快捷键，Enter 保存，Esc 取消。';

  @override
  String get shortcutConflict => '与以下操作冲突';

  @override
  String get shortcutUnsafe => '字符键须搭配修饰键。Ctrl+B 保留用于前缀模式。';

  @override
  String get shortcutCancel => '取消';

  @override
  String get shortcutSave => '保存';

  @override
  String get shortcutRestore => '恢复默认';

  @override
  String get shortcutRestoreAll => '恢复全部默认快捷键';

  @override
  String get shortcutPrefix => '前缀键模式';

  @override
  String get shortcutPrefixHint => '先按 Ctrl+B，再在 2 秒内按快捷键。Esc 取消。';

  @override
  String get shortcutPreviousTab => '上一个标签';

  @override
  String get hostExchangeTitle => '主机配置 JSON';

  @override
  String get hostExchangeScope =>
      '仅导出连接字段、分组、标签和跳板路由，不含凭据、密钥引用、探测或偏好设置。导入将新建条目，请另行配置认证。未知字段将被拒绝。';

  @override
  String get hostExchangeOpen => '打开 JSON 文件';

  @override
  String get hostExchangeExport => '导出 JSON 文件';

  @override
  String get hostExchangeJson => '粘贴 Salp 主机 JSON';

  @override
  String get hostExchangePreview => '验证并预览';

  @override
  String get hostExchangeApply => '应用为新条目';

  @override
  String get hostExchangeInvalid =>
      'Salp 主机 JSON 无效。请检查版本 1、必填字段、端口、分组、标签和跳板引用，并移除不支持或含密内容的字段。';

  @override
  String get hostExchangeFailed => '操作失败。请检查文件与保险库访问状态后重试。';

  @override
  String get hostExchangeExported => '主机配置已导出。';

  @override
  String get hostExchangeApplied => '新条目已保存，请在连接前配置认证。';

  @override
  String hostExchangeCount(int hosts, int groups) {
    return '预览：$hosts 台主机，$groups 个分组';
  }

  @override
  String hostExchangeJumps(int count) {
    return '跳板引用：$count';
  }

  @override
  String get filesTransferToSession => '复制到其他会话';

  @override
  String filesTransferConfirm(int count) {
    return '将所选的 $count 个文件复制到下方会话的当前目录。源文件会保留。';
  }

  @override
  String get filesTransferNoSessions => '请打开另一个 SFTP 会话以选择目标。';

  @override
  String get filesTransferContextChanged => '会话或目录已变更。请重新选择目标或重新打开此对话框。';

  @override
  String get filesTransferStart => '确认复制';

  @override
  String get filesTransferRegularOnly => '会话之间仅支持复制普通文件。';

  @override
  String get alertsTitle => '服务器告警';

  @override
  String get alertsIntro =>
      '选择服务器和通知渠道后保存。阈值告警使用已有的服务器限制。历史仅保存在本机，最多保留最近 100 条。';

  @override
  String get alertsDesktop => '桌面通知';

  @override
  String get alertsDesktopHelp => '需要系统通知权限及可用的桌面通知程序。';

  @override
  String get alertsWebhook => 'Webhook';

  @override
  String get alertsWebhookHelp => '启用后将服务器名称、ID、告警内容和时间发送到你的 HTTPS 地址。';

  @override
  String get alertsWebhookUrl => 'HTTPS Webhook 地址（加密保存）';

  @override
  String get alertsInvalidWebhook => '请输入 HTTPS 地址，不得包含用户名密码或片段标识。';

  @override
  String get alertsCooldown => '每台服务器的最小通知间隔';

  @override
  String alertsSeconds(int seconds) {
    return '$seconds 秒';
  }

  @override
  String get alertsServers => '启用告警的服务器';

  @override
  String get alertsNoServers => '添加服务器后可启用阈值告警。';

  @override
  String get alertsHistory => '发送历史';

  @override
  String get alertsClearHistory => '清空历史';

  @override
  String get alertsEmptyHistory => '暂无告警。';

  @override
  String get alertsDisabled => '关闭';

  @override
  String get alertsPending => '发送中';

  @override
  String get alertsSent => '已发送';

  @override
  String get alertsFailed => '失败或中断';

  @override
  String get alertsSaveFailed => '保存失败。请解锁保险库并重新打开告警中心。';

  @override
  String get alertsSaved => '已保存';

  @override
  String get alertsClose => '关闭';

  @override
  String get alertsSave => '保存';

  @override
  String get auxMacroMode => '终端宏';

  @override
  String get auxMacroSnippetMode => '普通片段';

  @override
  String get auxMacroNotice => '在此本地编写。开始录制后仅记录此输入区，不会录制实时终端。播放包含编辑按键，不保存时间间隔。';

  @override
  String get auxMacroStart => '开始录制';

  @override
  String get auxMacroStop => '停止录制';

  @override
  String get auxMacroRecording => '正在录制本地输入';

  @override
  String get auxMacroIdle => '录制已停止';

  @override
  String get auxMacroComposer => '本地宏输入区';

  @override
  String get auxMacroAdd => '追加文本';

  @override
  String get auxMacroClear => '清空宏';

  @override
  String get auxMacroPreview => '宏输入预览';

  @override
  String get auxMacroEmpty => '尚未编写宏输入';

  @override
  String get auxMacroPlay => '预览播放…';

  @override
  String get auxMacroConfirmTitle => '确认播放终端宏';

  @override
  String get auxMacroConfirmNote =>
      '将向当前会话发送以下输入（包含编辑按键）。回车可能执行命令。确认前请检查终端光标和提示符。不会自动追加回车。';

  @override
  String get auxMacroConfirm => '发送宏';

  @override
  String get auxMacroLimit => '宏输入最多 64 KiB。请停止录制，清空或缩短内容。';

  @override
  String get auxMacroEnter => '回车';

  @override
  String get auxMacroTab => '制表符';

  @override
  String get auxMacroBackspace => '退格';

  @override
  String get auxMacroLeft => '左移';

  @override
  String get auxMacroRight => '右移';

  @override
  String get remoteFilesTitle => '远程文件';

  @override
  String get remoteFilesConnectHint =>
      '独立于终端会话浏览 FTP、WebDAV 或 SMB。FTP/WebDAV 需要 curl，SMB 需要 POSIX 系统上的 smbclient。凭据仅用于本次连接。';

  @override
  String get remoteFilesProtocol => '协议';

  @override
  String get remoteFilesEndpoint => '服务器 URL（不含凭据）';

  @override
  String get remoteFilesUsername => '用户名';

  @override
  String get remoteFilesPassword => '密码';

  @override
  String get remoteFilesConnect => '连接';

  @override
  String get remoteFilesDisconnect => '断开连接';

  @override
  String get remoteFilesUp => '上级目录';

  @override
  String get remoteFilesRefresh => '刷新';

  @override
  String get remoteFilesUpload => '上传';

  @override
  String get remoteFilesDownload => '下载';

  @override
  String get remoteFilesNewFolder => '新建文件夹';

  @override
  String get remoteFilesRename => '重命名';

  @override
  String get remoteFilesDelete => '删除';

  @override
  String get remoteFilesCancel => '取消';

  @override
  String get remoteFilesConfirm => '确认';

  @override
  String get remoteFilesName => '名称';

  @override
  String get remoteFilesEmpty => '此文件夹为空。';

  @override
  String get remoteFilesFolder => '文件夹';

  @override
  String get remoteFilesFile => '文件';

  @override
  String get remoteFilesOpen => '打开文件夹';

  @override
  String get remoteFilesInvalidConnection =>
      '请输入有效服务器 URL，不得包含凭据、查询或片段。SMB 需要共享名并使用默认端口。用户名不得含冒号，凭据不得含控制字符。';

  @override
  String get remoteFilesInvalidName => '名称不得为空或包含路径分隔符、双引号、分号、通配符或控制字符。';

  @override
  String get remoteFilesInvalidListing => '服务器未返回支持的目录列表（FTP 需要 MLSD）。';

  @override
  String get remoteFilesNameExists => '此文件夹中已存在同名项目。';

  @override
  String get remoteFilesOperationFailed => '操作失败。请检查连接、权限和本地文件后重试。';

  @override
  String get remoteFilesPartialDelete => '部分项目未能删除。请刷新文件夹后重试。';

  @override
  String remoteFilesBytes(int size) {
    return '$size 字节';
  }

  @override
  String remoteFilesTransferred(String name) {
    return '传输完成：$name';
  }

  @override
  String remoteFilesDeletePrompt(String name) {
    return '从远程服务器删除“$name”？WebDAV 可能同时删除文件夹内所有内容；FTP 和 SMB 仅删除空文件夹。此操作无法撤销。';
  }

  @override
  String remoteFilesUploadPrompt(String name) {
    return '上传“$name”？远程同名文件可能被覆盖。';
  }

  @override
  String remoteFilesOverwritePrompt(String name) {
    return '替换已有本地文件“$name”？';
  }

  @override
  String remoteFilesToolMissing(String tool) {
    return '无法运行 $tool。请在本机安装此客户端并确保其位于 PATH 中。';
  }

  @override
  String remoteFilesCommandFailed(String tool, int code) {
    return '$tool 执行失败（退出码 $code）。请检查身份验证、权限和服务器支持情况。';
  }

  @override
  String get filesTrash => '当前目录回收站';

  @override
  String get filesMoveToTrash => '移到回收站';

  @override
  String get filesTrashConfirm => '将此项目移到可恢复的回收站？';

  @override
  String get filesTrashHint =>
      '项目保存在此远端目录的 .salp-trash 中，可恢复到此处或另取名称。服务器必须支持移动；失败时不会删除源项目。';

  @override
  String get filesTrashEmpty => '此目录的回收站为空。';

  @override
  String get filesTrashRestore => '恢复';

  @override
  String get filesTrashRestoreAs => '恢复为…';

  @override
  String get filesTrashConflict => '该名称已存在，请使用“恢复为…”选择其他名称。';

  @override
  String get filesTrashUnsafe => '回收站必须使用私有目录且不能是符号链接。回收站目录本身不能移入回收站。';

  @override
  String get filesTrashFailed => '回收站操作失败。请刷新以确认远端状态；未尝试永久删除。';

  @override
  String get filesDeletePermanently => '永久删除';

  @override
  String get mediaPreviewEmpty => '文件为空。';

  @override
  String get mediaPreviewTooLarge => '媒体预览上限为 32 MiB。请使用本地应用打开更大的文件。';

  @override
  String get mediaPreviewUnsupported => '此文件类型不支持媒体预览。';

  @override
  String get mediaPreviewUnavailable =>
      '预览工具不可用。Linux 的 PDF 预览需要 /usr/bin/pdftoppm，音视频需要 /usr/bin/ffplay；macOS 使用快速查看。其他平台暂不支持此预览。';

  @override
  String get mediaPreviewFailed => '无法预览此文件或页面。文件格式可能无效，或 PDF 页面不存在。';

  @override
  String get mediaPreviewLoading => '正在准备预览';

  @override
  String get mediaPreviewNativeHint =>
      '在原生窗口中打开预览，音频通过系统输出播放。关闭此对话框将停止播放并删除临时文件。';

  @override
  String get mediaPreviewPrevious => '上一页';

  @override
  String get mediaPreviewNext => '下一页';

  @override
  String mediaPreviewPage(int page) {
    return '第 $page 页';
  }

  @override
  String get mediaPreviewStop => '停止';

  @override
  String get mediaPreviewOpen => '打开预览';

  @override
  String get taskCenterTitle => '任务中心';

  @override
  String get taskCenterSearch => '按文件或会话筛选';

  @override
  String get taskCenterAll => '全部';

  @override
  String get taskCenterEmpty => '打开的会话中暂无传输任务。';

  @override
  String get taskCenterNoMatches => '没有符合筛选条件的传输任务。';

  @override
  String get taskCenterActiveProgress => '进行中的传输';

  @override
  String get taskCenterJump => '跳转到会话';

  @override
  String get taskCenterCancelling => '正在取消…';

  @override
  String get taskCenterCancelTitle => '取消传输？';

  @override
  String taskCenterCancelBody(String name, String session) {
    return '取消会话“$session”中的“$name”传输？';
  }
}
