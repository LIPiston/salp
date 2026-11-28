import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import '../core/platform_files.dart';

import 'package:material_ui/material_ui.dart';

import '../core/sftp_session.dart';
import '../core/sftp_browser.dart';
import '../core/sftp_browser_state.dart';
import 'app_theme.dart';
import 'dialogs.dart';

class SftpView extends StatefulWidget {
  const SftpView({
    super.key,
    required this.session,
    this.onReconnect,
    this.workspaceActions,
  });
  final SftpSession session;
  final Widget? workspaceActions;
  final Future<void> Function()? onReconnect;
  @override
  State<SftpView> createState() => _SftpViewState();
}

class _SftpViewState extends State<SftpView> {
  Set<String> get selected => session.browser.selected;
  late final TextEditingController _filter;
  late final ScrollController _scroll;
  final _pageFocus = FocusNode();
  final _filterFocus = FocusNode();
  bool _filterVisible = true;
  List<SftpName>? _source;
  List<SftpName> _visible = [];
  SftpBrowserState get _browser => session.browser;
  bool get _showHidden => _browser.showHidden;
  set _showHidden(bool value) => _browser.showHidden = value;
  SftpSort get _sort => _browser.sort;
  set _sort(SftpSort value) => _browser.sort = value;
  bool get _ascending => _browser.ascending;
  set _ascending(bool value) => _browser.ascending = value;
  bool get _queueCollapsed => _browser.queueCollapsed;
  set _queueCollapsed(bool value) => _browser.queueCollapsed = value;
  late int _browserRevision;
  bool _queuePanelOpen = false;
  SftpSession get session => widget.session;
  bool get _canBrowse =>
      session.available && !session.loading && !session.connecting;
  bool get _canAct => _canBrowse && session.directoryReady;
  List<SftpName> get _selectedFiles => _visible
      .where(
        (entry) =>
            selected.contains(sftpEntryKey(entry)) && canDownloadEntry(entry),
      )
      .toList();

  @override
  void initState() {
    super.initState();
    _browserRevision = _browser.revision;
    _filter = TextEditingController(text: _browser.query);
    _scroll =
        ScrollController(
          initialScrollOffset: _browser.scrollOffset,
          keepScrollOffset: false,
        )..addListener(() {
          if (!session.closed && !session.locked) {
            _browser.scrollOffset = _scroll.offset;
          }
        });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _pageFocus.canRequestFocus &&
          ModalRoute.of(context)?.isCurrent == true) {
        _pageFocus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _filter.dispose();
    _scroll.dispose();
    _pageFocus.dispose();
    _filterFocus.dispose();
    super.dispose();
  }

  void _resetScroll() {
    _browser.scrollOffset = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  void _syncFiles({bool force = false}) {
    if (_browserRevision != _browser.revision) {
      _browserRevision = _browser.revision;
      _filter.text = _browser.query;
      _queuePanelOpen = false;
      _resetScroll();
      force = true;
    }
    if (!listEquals(_browser.selectionPath, session.path)) {
      selected.clear();
      _browser.selectionPath = Uint8List.fromList(session.path);
      _resetScroll();
    }
    if (!force && identical(_source, session.entries)) return;
    _source = session.entries;
    _visible = browseSftpEntries(
      session.entries,
      query: _filter.text,
      showHidden: _showHidden,
      sort: _sort,
      ascending: _ascending,
    );
    final valid = _visible.where(canDownloadEntry).map(sftpEntryKey).toSet();
    selected.retainAll(valid);
  }

  void _changeView(VoidCallback change) => setState(() {
    change();
    _browser.query = _filter.text;
    _resetScroll();
    _syncFiles(force: true);
  });

  KeyEventResult _onKey(KeyEvent event) {
    if (session.closed ||
        session.locked ||
        ModalRoute.of(context)?.isCurrent != true) {
      return KeyEventResult.ignored;
    }
    bool accepts(
      LogicalKeyboardKey key, {
      bool control = false,
      bool alt = false,
    }) => SingleActivator(
      key,
      control: control,
      alt: alt,
      includeRepeats: false,
    ).accepts(event, HardwareKeyboard.instance);
    if (accepts(LogicalKeyboardKey.keyF, control: true)) {
      if (_filterVisible) {
        _filterFocus.requestFocus();
        _filter.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _filter.text.length,
        );
      } else {
        unawaited(_filterDialog());
      }
      return KeyEventResult.handled;
    }
    if (accepts(LogicalKeyboardKey.escape)) {
      if (_filter.text.isNotEmpty) {
        _changeView(_filter.clear);
        return KeyEventResult.handled;
      }
      if (_filterFocus.hasFocus) {
        _pageFocus.requestFocus();
        return KeyEventResult.handled;
      }
    }
    if (!_canBrowse) return KeyEventResult.ignored;
    Future<void> Function()? action;
    if (accepts(LogicalKeyboardKey.keyL, control: true)) {
      action = _goTo;
    } else if (accepts(LogicalKeyboardKey.f5) ||
        accepts(LogicalKeyboardKey.keyR, control: true)) {
      action = () => session.list(session.path);
    } else if (accepts(LogicalKeyboardKey.arrowLeft, alt: true)) {
      action = session.goBack;
    } else if (accepts(LogicalKeyboardKey.arrowRight, alt: true)) {
      action = session.goForward;
    } else if (accepts(LogicalKeyboardKey.arrowUp, alt: true)) {
      action = session.parent;
    }
    if (action == null) return KeyEventResult.ignored;
    unawaited(act(action));
    return KeyEventResult.handled;
  }

  Future<void> _keyboardHelp() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('文件管理快捷键'),
        content: const SingleChildScrollView(
          child: Text(
            'Ctrl+L　转到目录\n'
            'Ctrl+F　筛选当前目录\n'
            'F5 / Ctrl+R　刷新\n'
            'Alt+← / →　后退 / 前进\n'
            'Alt+↑　上级目录\n'
            'Esc　清空筛选，再按一次返回文件区\n\n'
            '仅在文件页内生效，输入框保留原有文字编辑快捷键。',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
    // The menu button can disappear when the responsive toolbar changes.
    // Return focus to the persistent page, not to that transient control.
    if (mounted &&
        _pageFocus.canRequestFocus &&
        ModalRoute.of(context)?.isCurrent == true) {
      _pageFocus.requestFocus();
    }
  }

  Future<void> _goTo() => act(() async {
    final check = session.captureNavigation();
    // Invalid UTF-8 paths remain byte-exact; their escaped display label is
    // never used as a default operation path.
    String initial;
    try {
      initial = utf8.decode(session.path);
    } catch (_) {
      initial = '';
    }
    final path = await textDialog(context, '转到目录', initial: initial);
    if (path == null || !mounted) return;
    check();
    await session.goTo(path);
  });

  Future<void> _filterDialog() async {
    final revision = _browser.revision;
    final query = await textDialog(context, '筛选当前目录', initial: _filter.text);
    if (query == null ||
        !mounted ||
        session.closed ||
        session.locked ||
        revision != _browser.revision) {
      return;
    }
    _changeView(() => _filter.text = query);
  }

  Future<void> act(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('操作失败，请检查权限、文件名或连接状态')));
      }
    }
  }

  Future<ConflictChoice> conflict(String name) async =>
      await showDialog<ConflictChoice>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('目标文件已存在'),
          content: Text('$name\n现有文件将被保留。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, ConflictChoice.skip),
              child: const Text('跳过'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, ConflictChoice.keepBoth),
              child: const Text('保留双方'),
            ),
          ],
        ),
      ) ??
      ConflictChoice.skip;
  Future<void> download(List<SftpName> entries) async {
    final check = session.captureAction();
    if (Platform.isAndroid) {
      final directory = await PlatformFiles.chooseAndroidDirectory();
      if (directory == null || !mounted) return;
      check();
      for (final entry in entries.where(canDownloadEntry)) {
        session.downloadAndroid(entry, directory, conflict);
      }
      return;
    }
    final destination = await PlatformFiles.pickDirectory();
    final directory = destination?.scheme == 'file'
        ? destination!.toFilePath()
        : null;
    if (directory == null || !mounted) return;
    check();
    for (final entry in entries.where(canDownloadEntry)) {
      session.download(entry, directory, conflict);
    }
  }

  Future<void> preview(SftpName entry) async {
    final bytes = await session.preview(entry);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(remoteLabel(entry.filenameBytes)),
        content: SizedBox(
          width: 720,
          height: 480,
          child: SingleChildScrollView(
            child: SelectableText(
              utf8.decode(bytes, allowMalformed: true),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _pageFocus,
    onKeyEvent: (_, event) => _onKey(event),
    child: Listener(
      onPointerDown: (_) {
        if (!_pageFocus.hasFocus) _pageFocus.requestFocus();
      },
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) => LayoutBuilder(
          builder: (context, constraints) {
            _syncFiles();
            _filterVisible = constraints.maxHeight >= 420;
            final textScale =
                MediaQuery.textScalerOf(context).scale(
                  Theme.of(context).textTheme.bodyMedium?.fontSize ?? 14,
                ) /
                14;
            final compact = constraints.maxWidth < 960 * textScale;
            final narrow = constraints.maxWidth < 280;
            final queueListHeight = _queueListHeight(
              constraints.maxHeight,
              compact,
            );
            final crampedQueue =
                session.jobs.isNotEmpty && queueListHeight < 32;
            final queuePanelOpen = crampedQueue && _queuePanelOpen;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _toolbar(
                  context,
                  compact,
                  narrow,
                  short: constraints.maxHeight < 360,
                ),
                if (session.loading || session.connecting)
                  const LinearProgressIndicator(),
                if (session.error != null || session.status == '重新连接中')
                  _errorBanner(
                    context,
                    compact,
                    condensed: constraints.maxHeight < 420,
                  ),
                if (queuePanelOpen)
                  Expanded(child: _transferQueuePanel(context, compact))
                else
                  Expanded(
                    child: _fileArea(
                      context,
                      compact,
                      showFilter: _filterVisible,
                    ),
                  ),
                if (session.jobs.isNotEmpty && !queuePanelOpen)
                  _transferQueue(
                    context,
                    compact,
                    maxListHeight: queueListHeight,
                    cramped: crampedQueue,
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );

  /// Reserves the toolbar, status banners, a usable file area and the queue
  /// header before letting the inline queue grow. Below this budget the queue
  /// keeps only its header and opens a full-height panel on demand.
  double _queueListHeight(double availableHeight, bool compact) {
    final toolbar = compact ? 128.0 : 64.0;
    final banners =
        (session.loading ? 4.0 : 0.0) + (session.error != null ? 72.0 : 0.0);
    final fileReserve = 60.0;
    final queueHeader = compact ? 68.0 : 60.0;
    final listHeight =
        (availableHeight - toolbar - banners - fileReserve - queueHeader)
            .clamp(0.0, 168.0)
            .toDouble();
    return listHeight;
  }

  Widget _toolbar(
    BuildContext context,
    bool compact,
    bool narrow, {
    bool short = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final controlSize = narrow
        ? 40.0
        : compact
        ? SalpTokens.controlTouch
        : SalpTokens.controlDesktop;
    final horizontalPadding = narrow
        ? SalpTokens.space2
        : compact
        ? SalpTokens.space3
        : SalpTokens.space4;
    final pathGap = narrow ? SalpTokens.space1 : SalpTokens.space2;
    final path = _PathField(
      path: remoteLabel(session.path),
      height: controlSize,
      narrow: narrow,
      onOpen: _canBrowse ? _goTo : null,
    );
    final back = IconButton(
      tooltip: '上级目录',
      onPressed: !_canBrowse ? null : () => act(session.parent),
      icon: const Icon(Icons.arrow_upward),
      style: IconButton.styleFrom(minimumSize: Size.square(controlSize)),
    );
    final refresh = IconButton(
      tooltip: '刷新',
      onPressed: !_canBrowse
          ? null
          : () => act(() => session.list(session.path)),
      icon: const Icon(Icons.refresh),
      style: IconButton.styleFrom(minimumSize: Size.square(controlSize)),
    );
    final createDirectory = !_canAct
        ? null
        : () => act(() async {
            final check = session.captureAction();
            final name = await textDialog(context, '新建目录');
            if (name != null && name.isNotEmpty && mounted) {
              check();
              await session.mkdir(name);
            }
          });
    final uploadFiles = !_canAct
        ? null
        : () => act(() async {
            final check = session.captureAction();
            final files = await PlatformFiles.pickFiles();
            if (!mounted) return;
            check();
            for (final f in files) {
              session.upload(f, conflict);
            }
          });
    final downloadSelected = !_canAct || _selectedFiles.isEmpty
        ? null
        : () => act(() => download(_selectedFiles));
    return Container(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        SalpTokens.space2,
        horizontalPadding,
        SalpTokens.space2,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: compact
          ? Column(
              children: [
                Row(
                  children: [
                    if (short)
                      SizedBox.square(
                        dimension: controlSize,
                        child: _viewOptions(
                          compact: true,
                          actions: true,
                          createDirectory: createDirectory,
                          uploadFiles: uploadFiles,
                          downloadSelected: downloadSelected,
                        ),
                      )
                    else
                      back,
                    SizedBox(width: pathGap),
                    Expanded(child: path),
                    SizedBox(width: pathGap),
                    refresh,
                    if (widget.workspaceActions != null)
                      widget.workspaceActions!,
                  ],
                ),
                if (!short) const SizedBox(height: SalpTokens.space1),
                if (!short)
                  Row(
                    children: [
                      _compactAction(
                        icon: Icons.create_new_folder_outlined,
                        tooltip: '新建目录',
                        controlSize: controlSize,
                        onPressed: createDirectory,
                      ),
                      _compactAction(
                        icon: Icons.upload,
                        tooltip: '上传文件',
                        controlSize: controlSize,
                        onPressed: uploadFiles,
                      ),
                      _compactAction(
                        icon: Icons.download,
                        tooltip: '下载所选',
                        controlSize: controlSize,
                        onPressed: downloadSelected,
                      ),
                      _compactAction(
                        icon: _filter.text.isEmpty
                            ? Icons.search
                            : Icons.filter_alt,
                        tooltip: '筛选文件',
                        controlSize: controlSize,
                        onPressed: _filterDialog,
                      ),
                      SizedBox.square(
                        dimension: controlSize,
                        child: _viewOptions(compact: true),
                      ),
                    ],
                  ),
              ],
            )
          : Row(
              children: [
                IconButton(
                  tooltip: '后退',
                  onPressed: session.canGoBack
                      ? () => act(session.goBack)
                      : null,
                  icon: const Icon(Icons.arrow_back),
                ),
                IconButton(
                  tooltip: '前进',
                  onPressed: session.canGoForward
                      ? () => act(session.goForward)
                      : null,
                  icon: const Icon(Icons.arrow_forward),
                ),
                back,
                const SizedBox(width: SalpTokens.space2),
                Expanded(child: path),
                const SizedBox(width: SalpTokens.space2),
                refresh,
                const SizedBox(width: SalpTokens.space1),
                _toolbarAction(
                  icon: Icons.create_new_folder_outlined,
                  label: '新建目录',
                  tooltip: '新建目录',
                  onPressed: createDirectory,
                ),
                _toolbarAction(
                  icon: Icons.upload,
                  label: '上传文件',
                  tooltip: '上传文件',
                  tonal: true,
                  onPressed: uploadFiles,
                ),
                _toolbarAction(
                  icon: Icons.download,
                  label: '下载所选',
                  tooltip: '下载所选',
                  onPressed: downloadSelected,
                ),
                _viewOptions(compact: false),
                if (widget.workspaceActions != null) widget.workspaceActions!,
              ],
            ),
    );
  }

  Widget _viewOptions({
    required bool compact,
    bool actions = false,
    VoidCallback? createDirectory,
    VoidCallback? uploadFiles,
    VoidCallback? downloadSelected,
  }) => PopupMenuButton<String>(
    tooltip: '浏览选项',
    icon: const Icon(Icons.tune, size: 20),
    onSelected: (action) {
      switch (action) {
        case 'mkdir':
          createDirectory?.call();
        case 'upload':
          uploadFiles?.call();
        case 'download':
          downloadSelected?.call();
        case 'filter':
          _filterDialog();
        case 'parent':
          act(session.parent);
        case 'back':
          act(session.goBack);
        case 'forward':
          act(session.goForward);
        case 'home':
          act(session.goHome);
        case 'path':
          _goTo();
        case 'hidden':
          _changeView(() => _showHidden = !_showHidden);
        case 'direction':
          _changeView(() => _ascending = !_ascending);
        case 'select':
          setState(
            () => selected.addAll(
              _visible.where(canDownloadEntry).map(sftpEntryKey),
            ),
          );
        case 'clear':
          setState(selected.clear);
        case 'keyboard':
          _keyboardHelp();
        default:
          final sort = SftpSort.values
              .where((value) => value.name == action)
              .firstOrNull;
          if (sort != null) _changeView(() => _sort = sort);
      }
    },
    itemBuilder: (_) => [
      if (actions) ...[
        PopupMenuItem(
          value: 'upload',
          enabled: uploadFiles != null,
          child: const Text('上传文件'),
        ),
        PopupMenuItem(
          value: 'download',
          enabled: downloadSelected != null,
          child: const Text('下载所选'),
        ),
        PopupMenuItem(
          value: 'mkdir',
          enabled: createDirectory != null,
          child: const Text('新建目录'),
        ),
        const PopupMenuItem(value: 'filter', child: Text('筛选文件')),
        PopupMenuItem(
          value: 'parent',
          enabled: _canBrowse,
          child: const Text('上级目录'),
        ),
        const PopupMenuDivider(),
      ],
      if (compact) ...[
        PopupMenuItem(
          value: 'back',
          enabled: session.canGoBack,
          child: const Text('后退'),
        ),
        PopupMenuItem(
          value: 'forward',
          enabled: session.canGoForward,
          child: const Text('前进'),
        ),
      ],
      PopupMenuItem(
        value: 'home',
        enabled: _canBrowse,
        child: const Text('初始目录'),
      ),
      PopupMenuItem(
        value: 'path',
        enabled: _canBrowse,
        child: const Text('转到目录'),
      ),
      const PopupMenuDivider(),
      for (final sort in SftpSort.values)
        CheckedPopupMenuItem(
          value: sort.name,
          checked: _sort == sort,
          child: Text(switch (sort) {
            SftpSort.name => '按名称排序',
            SftpSort.size => '按大小排序',
            SftpSort.modified => '按修改时间排序',
          }),
        ),
      CheckedPopupMenuItem(
        value: 'direction',
        checked: !_ascending,
        child: const Text('降序排列'),
      ),
      CheckedPopupMenuItem(
        value: 'hidden',
        checked: _showHidden,
        child: const Text('显示隐藏文件'),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'select',
        enabled: _visible.any(canDownloadEntry),
        child: const Text('选择所有可下载文件'),
      ),
      PopupMenuItem(
        value: 'clear',
        enabled: selected.isNotEmpty,
        child: const Text('取消选择'),
      ),
      const PopupMenuDivider(),
      const PopupMenuItem(value: 'keyboard', child: Text('键盘快捷键')),
    ],
  );

  Widget _compactAction({
    required IconData icon,
    required String tooltip,
    required double controlSize,
    required VoidCallback? onPressed,
  }) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Icon(icon, size: 20),
    style: IconButton.styleFrom(
      minimumSize: Size.square(controlSize),
      tapTargetSize: controlSize < SalpTokens.controlTouch
          ? MaterialTapTargetSize.shrinkWrap
          : null,
    ),
  );

  Widget _toolbarAction({
    required IconData icon,
    required String label,
    required String tooltip,
    required VoidCallback? onPressed,
    bool tonal = false,
  }) {
    final child = tonal
        ? FilledButton.tonalIcon(
            onPressed: onPressed,
            icon: Icon(icon, size: 18),
            label: Text(label),
          )
        : TextButton.icon(
            onPressed: onPressed,
            icon: Icon(icon, size: 18),
            label: Text(label),
          );
    return Tooltip(message: tooltip, child: child);
  }

  Widget _errorBanner(
    BuildContext context,
    bool compact, {
    bool condensed = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final reconnecting = session.status == '重新连接中';
    final disconnected =
        session.status == '已断开' || session.status == '连接失败' || reconnecting;
    final canReconnect =
        widget.onReconnect != null && disconnected && !session.closed;
    final foreground = reconnecting
        ? colors.onSurfaceVariant
        : colors.onErrorContainer;
    final message = reconnecting
        ? '正在重新连接，列表将在连接建立后刷新。'
        : session.error ?? '目录读取失败';
    final summary = reconnecting
        ? '正在重新连接…'
        : disconnected
        ? session.status
        : '无法读取目录';
    return Container(
      margin: EdgeInsets.fromLTRB(
        compact ? SalpTokens.space3 : SalpTokens.space5,
        SalpTokens.space2,
        compact ? SalpTokens.space3 : SalpTokens.space5,
        0,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: SalpTokens.space3,
        vertical: condensed ? SalpTokens.space1 : SalpTokens.space3,
      ),
      decoration: BoxDecoration(
        color: reconnecting
            ? colors.surfaceContainerHigh
            : colors.errorContainer,
        borderRadius: BorderRadius.circular(SalpTokens.radiusGroup),
        border: Border.all(
          color: reconnecting
              ? colors.outlineVariant
              : colors.error.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        crossAxisAlignment: condensed
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Icon(
            reconnecting ? Icons.sync : Icons.error_outline,
            size: 20,
            color: foreground,
          ),
          const SizedBox(width: SalpTokens.space2),
          Expanded(
            child: Text(
              condensed ? summary : message,
              maxLines: condensed ? 1 : null,
              overflow: condensed ? TextOverflow.ellipsis : null,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: foreground),
            ),
          ),
          if (canReconnect)
            Tooltip(
              message: '重新连接文件会话',
              child: condensed
                  ? IconButton(
                      onPressed: session.connecting || session.locked
                          ? null
                          : () => act(widget.onReconnect!),
                      icon: const Icon(Icons.refresh, size: 20),
                    )
                  : FilledButton.tonal(
                      onPressed: session.connecting || session.locked
                          ? null
                          : () => act(widget.onReconnect!),
                      child: Text(reconnecting ? '正在重连…' : '重新连接'),
                    ),
            ),
          if (condensed && !reconnecting)
            IconButton(
              tooltip: '查看目录错误',
              icon: const Icon(Icons.info_outline, size: 20),
              color: colors.onErrorContainer,
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: Text(disconnected ? session.status : '无法读取目录'),
                  content: SingleChildScrollView(child: Text(message)),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('关闭'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _fileArea(
    BuildContext context,
    bool compact, {
    required bool showFilter,
  }) {
    final colors = Theme.of(context).colorScheme;
    final Widget body;
    if (_visible.isEmpty && session.entries.isNotEmpty) {
      body = _SftpState(
        icon: Icons.search_off,
        title: '没有匹配的文件',
        message: _filter.text.isEmpty ? '可在浏览选项中显示隐藏文件。' : '尝试其他名称，或清空筛选。',
      );
    } else if (session.entries.isEmpty) {
      if (session.error != null) {
        body = _SftpState(
          icon: Icons.error_outline,
          title: '目录读取失败',
          message: session.error,
        );
      } else if (session.loading) {
        body = const _SftpState(
          busy: true,
          title: '正在读取目录…',
          message: '请稍候，目录列表会在这里显示。',
        );
      } else if (session.client == null) {
        body = _SftpState(
          busy: session.status == '连接中',
          icon: Icons.terminal,
          title: session.status,
          message: '连接建立后可浏览远端文件。',
        );
      } else {
        body = const _SftpState(
          icon: Icons.folder_open_outlined,
          title: '此目录为空',
          message: '上传文件或新建目录后会显示在这里。',
        );
      }
    } else {
      body = ListView.builder(
        key: const Key('sftp-file-list'),
        controller: _scroll,
        itemCount: _visible.length,
        itemBuilder: (context, index) =>
            _fileRow(context, _visible[index], compact),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? SalpTokens.space3 : SalpTokens.space5,
        showFilter ? SalpTokens.space3 : SalpTokens.space2,
        compact ? SalpTokens.space3 : SalpTokens.space5,
        showFilter ? SalpTokens.space3 : SalpTokens.space2,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(SalpTokens.radiusPanel),
          border: Border.all(color: colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            if (showFilter)
              Padding(
                padding: const EdgeInsets.all(SalpTokens.space3),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('sftp-filter'),
                        controller: _filter,
                        focusNode: _filterFocus,
                        onChanged: (_) => _changeView(() {}),
                        decoration: InputDecoration(
                          hintText: '筛选当前目录',
                          prefixIcon: const Icon(Icons.search, size: 20),
                          suffixIcon: _filter.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: '清空筛选',
                                  onPressed: () => _changeView(_filter.clear),
                                  icon: const Icon(Icons.close, size: 18),
                                ),
                        ),
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(width: SalpTokens.space4),
                      Text(
                        '${_visible.length} / ${session.entries.length} 项'
                        '${selected.isEmpty ? '' : ' · 已选 ${selected.length}'}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            if (showFilter && compact)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  SalpTokens.space3,
                  0,
                  SalpTokens.space3,
                  SalpTokens.space2,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${_visible.length} / ${session.entries.length} 项'
                    '${selected.isEmpty ? '' : ' · 已选 ${selected.length}'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ),
              ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }

  Widget _fileRow(BuildContext context, SftpName entry, bool compact) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final label = remoteLabel(entry.filenameBytes);
    final entryKey = sftpEntryKey(entry);
    final isSelected = selected.contains(entryKey);
    final subtitle = entry.attr.isDirectory
        ? '目录'
        : entry.attr.isSymbolicLink
        ? '符号链接'
        : fileSizeLabel(entry.attr.size);
    final modified = fileModifiedLabel(entry.attr.modifyTime);
    return Material(
      color: isSelected
          ? colors.primaryContainer.withValues(alpha: SalpTokens.selectionAlpha)
          : Colors.transparent,
      child: InkWell(
        key: ValueKey('sftp-entry-$entryKey'),
        onTap: !_canAct
            ? null
            : () => act(() async {
                if (entry.attr.isDirectory && !entry.attr.isSymbolicLink) {
                  selected.clear();
                  await session.list(
                    remoteChild(session.path, entry.filenameBytes),
                  );
                } else {
                  await preview(entry);
                }
              }),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: compact ? 56 : SalpTokens.rowDesktop,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? SalpTokens.space1 : SalpTokens.space2,
              vertical: SalpTokens.space1,
            ),
            child: Row(
              children: [
                Checkbox(
                  value: isSelected,
                  onChanged: !canDownloadEntry(entry)
                      ? null
                      : (checked) => setState(() {
                          if (checked == true) {
                            selected.add(entryKey);
                          } else {
                            selected.remove(entryKey);
                          }
                        }),
                ),
                Container(
                  width: SalpTokens.controlDesktop,
                  height: SalpTokens.controlDesktop,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? colors.primaryContainer
                        : colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(
                      SalpTokens.radiusControl,
                    ),
                  ),
                  child: Icon(
                    entry.attr.isDirectory
                        ? Icons.folder_outlined
                        : entry.attr.isSymbolicLink
                        ? Icons.link
                        : Icons.insert_drive_file_outlined,
                    size: 19,
                    color: isSelected
                        ? colors.onPrimaryContainer
                        : colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: SalpTokens.space3),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodyMedium?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$subtitle${!compact && modified.isNotEmpty ? ' · $modified' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: '文件操作',
                  enabled: _canAct,
                  onSelected: (action) => act(() async {
                    final check = session.captureAction();
                    if (action == 'download') await download([entry]);
                    if (action == 'rename' && context.mounted) {
                      final name = await textDialog(
                        context,
                        '重命名',
                        initial: label,
                      );
                      if (name != null && mounted) {
                        check();
                        await session.rename(entry, name);
                      }
                    }
                    if (action == 'delete' &&
                        context.mounted &&
                        await confirmDialog(context, '删除远端条目？', label)) {
                      if (!mounted) return;
                      check();
                      await session.remove(entry);
                    }
                  }),
                  itemBuilder: (_) => [
                    if (canDownloadEntry(entry))
                      const PopupMenuItem(value: 'download', child: Text('下载')),
                    const PopupMenuItem(value: 'rename', child: Text('重命名')),
                    const PopupMenuItem(value: 'delete', child: Text('删除')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _transferQueue(
    BuildContext context,
    bool compact, {
    required double maxListHeight,
    required bool cramped,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const Key('sftp-transfer-queue'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      padding: EdgeInsets.fromLTRB(
        compact ? SalpTokens.space3 : SalpTokens.space5,
        SalpTokens.space2,
        compact ? SalpTokens.space3 : SalpTokens.space5,
        SalpTokens.space2,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.swap_vert, size: 18, color: colors.onSurfaceVariant),
              const SizedBox(width: SalpTokens.space2),
              Expanded(child: _queueHeading(context, condensed: cramped)),
              if (session.jobs.any(
                (job) => job.state == TransferState.complete,
              ))
                IconButton(
                  tooltip: '清除已完成记录',
                  onPressed: session.clearCompleted,
                  icon: const Icon(Icons.playlist_remove, size: 20),
                ),
              IconButton(
                tooltip: cramped
                    ? '打开传输队列'
                    : _queueCollapsed
                    ? '展开传输队列'
                    : '收起传输队列',
                onPressed: cramped
                    ? () => setState(() => _queuePanelOpen = true)
                    : () => setState(() => _queueCollapsed = !_queueCollapsed),
                icon: Icon(
                  cramped
                      ? Icons.open_in_full
                      : _queueCollapsed
                      ? Icons.expand_less
                      : Icons.expand_more,
                  size: 18,
                ),
                style: IconButton.styleFrom(
                  minimumSize: Size.square(
                    compact
                        ? SalpTokens.controlTouch
                        : SalpTokens.controlDesktop,
                  ),
                ),
              ),
            ],
          ),
          if (!cramped && !_queueCollapsed) ...[
            const SizedBox(height: SalpTokens.space1),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxListHeight),
              child: ListView(
                key: const Key('sftp-transfer-list'),
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  for (final job in session.jobs.reversed)
                    _jobRow(context, job),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _transferQueuePanel(BuildContext context, bool compact) {
    final colors = Theme.of(context).colorScheme;
    final horizontalPadding = compact ? SalpTokens.space3 : SalpTokens.space5;
    return Container(
      key: const Key('sftp-transfer-panel'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        SalpTokens.space2,
        horizontalPadding,
        SalpTokens.space2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.swap_vert, size: 18, color: colors.onSurfaceVariant),
              const SizedBox(width: SalpTokens.space2),
              Expanded(child: _queueHeading(context)),
              if (session.jobs.any(
                (job) => job.state == TransferState.complete,
              ))
                IconButton(
                  tooltip: '清除已完成记录',
                  onPressed: session.clearCompleted,
                  icon: const Icon(Icons.playlist_remove, size: 20),
                ),
              IconButton(
                tooltip: '关闭传输队列',
                onPressed: () => setState(() => _queuePanelOpen = false),
                icon: const Icon(Icons.close, size: 18),
                style: IconButton.styleFrom(
                  minimumSize: Size.square(
                    compact
                        ? SalpTokens.controlTouch
                        : SalpTokens.controlDesktop,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: SalpTokens.space1),
          Expanded(
            child: ListView(
              key: const Key('sftp-transfer-list'),
              padding: EdgeInsets.zero,
              children: [
                for (final job in session.jobs.reversed) _jobRow(context, job),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _queueHeading(BuildContext context, {bool condensed = false}) {
    final text = Theme.of(context).textTheme;
    final counts = <TransferState, int>{};
    for (final job in session.jobs) {
      counts.update(job.state, (count) => count + 1, ifAbsent: () => 1);
    }
    final summary = [
      for (final state in TransferState.values)
        if (counts[state] != null) '${_jobState(state)} ${counts[state]}',
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Tooltip(
          message: summary,
          child: Text(
            '传输队列',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.titleMedium,
          ),
        ),
        if (!condensed)
          Tooltip(
            message: summary,
            child: Text(
              summary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  Widget _jobRow(BuildContext context, TransferJob job) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final active =
        job.state == TransferState.running || job.state == TransferState.queued;
    final retryable =
        job.state == TransferState.failed ||
        job.state == TransferState.cancelled;
    final double? progress = job.total != null && job.total! > 0
        ? (job.bytes / job.total!).clamp(0.0, 1.0).toDouble()
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: SalpTokens.space1),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
            ),
            child: Icon(
              job.upload ? Icons.upload : Icons.download,
              size: 18,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: SalpTokens.space2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  job.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(color: colors.onSurface),
                ),
                Tooltip(
                  message: job.error ?? '${job.bytes} / ${job.total ?? '?'} B',
                  child: Text(
                    '${_jobState(job.state)} · ${fileSizeLabel(job.bytes)} / '
                    '${job.total == null ? '未知' : fileSizeLabel(job.total)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(
                      color: job.state == TransferState.failed
                          ? colors.error
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
                if (active &&
                    job.state == TransferState.running &&
                    progress != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 3,
                    ),
                  ),
              ],
            ),
          ),
          if (job.state == TransferState.failed)
            IconButton(
              tooltip: '查看失败原因',
              onPressed: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('传输未完成'),
                  content: Text(
                    '${job.name}\n\n${job.error ?? '请检查连接与文件权限后重试。'}',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('关闭'),
                    ),
                  ],
                ),
              ),
              icon: Icon(Icons.info_outline, size: 18, color: colors.error),
            ),
          if (active)
            IconButton(
              tooltip: '取消',
              onPressed: () => session.cancel(job),
              icon: const Icon(Icons.close, size: 18),
            )
          else if (retryable)
            IconButton(
              tooltip: '重试',
              onPressed: !session.canRetry(job)
                  ? null
                  : () => act(() async => session.retry(job)),
              icon: const Icon(Icons.refresh, size: 18),
            )
          else
            Icon(Icons.check, size: 18, color: colors.primary),
        ],
      ),
    );
  }

  String _jobState(TransferState state) => switch (state) {
    TransferState.queued => '排队中',
    TransferState.running => '传输中',
    TransferState.complete => '完成',
    TransferState.cancelled => '已取消',
    TransferState.failed => '失败，可重试',
  };
}

class _PathField extends StatelessWidget {
  const _PathField({
    required this.path,
    required this.height,
    this.narrow = false,
    this.onOpen,
  });
  final String path;
  final double height;
  final bool narrow;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = path.isEmpty ? '/' : path;
    return Tooltip(
      message: label,
      child: Container(
        height: height,
        padding: EdgeInsets.symmetric(
          horizontal: narrow ? SalpTokens.space2 : SalpTokens.space3,
        ),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Row(
          children: [
            Expanded(
              child: Tooltip(
                message: '转到目录',
                child: InkWell(
                  onTap: onOpen,
                  borderRadius: BorderRadius.circular(SalpTokens.radiusControl),
                  child: SizedBox(
                    height: height,
                    child: Row(
                      children: [
                        if (!narrow) ...[
                          Icon(
                            Icons.folder_open_outlined,
                            size: 18,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: SalpTokens.space2),
                        ],
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  fontFamily: SalpTokens.monoFontFamily,
                                  color: colors.onSurface,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: '复制远端路径',
              onPressed: () => Clipboard.setData(ClipboardData(text: label)),
              icon: const Icon(Icons.copy_outlined, size: 16),
              style: IconButton.styleFrom(
                minimumSize: Size.square(narrow ? 32 : height),
                padding: narrow ? EdgeInsets.zero : null,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SftpState extends StatelessWidget {
  const _SftpState({
    required this.title,
    this.message,
    this.icon,
    this.busy = false,
  });

  final String title;
  final String? message;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(SalpTokens.space8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy)
              const SizedBox(
                width: 32,
                height: 32,
                child: CircularProgressIndicator(strokeWidth: 3),
              )
            else
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(SalpTokens.radiusPanel),
                ),
                child: Icon(
                  icon ?? Icons.folder_outlined,
                  size: 24,
                  color: colors.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: SalpTokens.space3),
            Text(
              title,
              textAlign: TextAlign.center,
              style: text.titleMedium?.copyWith(color: colors.onSurface),
            ),
            if (message != null) ...[
              const SizedBox(height: SalpTokens.space1),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
