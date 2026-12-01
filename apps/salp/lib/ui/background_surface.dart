import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../core/background.dart';
import '../core/repository.dart';
import 'terminal_scroll_activity.dart';

class BackgroundSurface extends StatefulWidget {
  const BackgroundSurface({
    super.key,
    required this.repository,
    required this.child,
    this.terminal = false,
    this.settings,
  });
  final Repository repository;
  final Widget child;
  final bool terminal;

  /// A panel draft can preview opacity and blur before the vault commit.
  final BackgroundSettings? settings;
  @override
  State<BackgroundSurface> createState() => _BackgroundSurfaceState();
}

/// Applies the configured background blur. Kept as its own widget so tests and
/// future policy can observe the sigma currently used without touching the
/// cached image below it.
class BackgroundBlur extends StatelessWidget {
  const BackgroundBlur({super.key, required this.sigma, required this.child});
  final double sigma;
  final Widget child;
  @override
  Widget build(BuildContext context) => ImageFiltered(
    imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
    child: child,
  );
}

class _BackgroundSurfaceState extends State<BackgroundSurface> {
  // One entry per still-scrolling pane. A pane ending its activity only removes
  // its own token, so a sibling that is still scrolling keeps blur degraded.
  final _scrollingTokens = <TerminalScrollActivityToken>{};
  bool _rebuildScheduled = false;

  bool _onTerminalScroll(TerminalScrollActivityNotification notification) {
    final settings =
        widget.settings ?? widget.repository.appearance.value.background;
    // A zero-blur background has no effect to degrade, so keep its existing
    // static path free of scroll-driven rebuilds.
    if (settings.blur <= 0) {
      _scrollingTokens.clear();
      return false;
    }
    final changed = notification.active
        ? _scrollingTokens.add(notification.token)
        : _scrollingTokens.remove(notification.token);
    if (!changed) return false;
    // Scroll notifications can be dispatched while a frame is being laid out;
    // defer the rebuild instead of marking the tree dirty mid-build.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (_rebuildScheduled) return false;
      _rebuildScheduled = true;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        _rebuildScheduled = false;
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.repository.appearance,
    builder: (context, appearance, _) {
      final settings = widget.settings ?? appearance.background;
      if (!settings.applies(widget.terminal)) return widget.child;
      // The configured value stays in the repository; only this rendered sigma
      // is degraded while any terminal viewport is moving.
      final blur = _scrollingTokens.isEmpty ? settings.blur : 0.0;
      return ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: NotificationListener<TerminalScrollActivityNotification>(
          onNotification: _onTerminalScroll,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: ClipRect(
                      child: Opacity(
                        opacity: settings.opacity,
                        child: BackgroundBlur(
                          sigma: blur,
                          child: Image.file(
                            File(
                              '${widget.repository.directory.path}/backgrounds/${settings.file}',
                            ),
                            fit: settings.fit == BackgroundFit.cover
                                ? BoxFit.cover
                                : BoxFit.contain,
                            repeat: settings.fit == BackgroundFit.tile
                                ? ImageRepeat.repeat
                                : ImageRepeat.noRepeat,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              widget.child,
            ],
          ),
        ),
      );
    },
  );
}
