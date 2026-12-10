import 'package:flutter/scheduler.dart' show Ticker;
import 'package:material_ui/material_ui.dart';

import '../core/log_replay.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';

class LogReplayView extends StatefulWidget {
  const LogReplayView({
    super.key,
    required this.replay,
    required this.checkAuthority,
  });
  final LogReplay? replay;
  final void Function() checkAuthority;

  @override
  State<LogReplayView> createState() => _LogReplayViewState();
}

class _LogReplayViewState extends State<LogReplayView>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  Duration position = Duration.zero;
  Duration _base = Duration.zero;
  Duration _elapsed = Duration.zero;
  double speed = 1;
  bool playing = false;
  bool expired = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    WidgetsBinding.instance.addObserver(this);
  }

  bool _authorized() {
    try {
      widget.checkAuthority();
      return !expired;
    } catch (_) {
      expired = true;
      _pause();
      return false;
    }
  }

  void _pause() {
    _ticker.stop();
    playing = false;
  }

  void _tick(Duration elapsed) {
    if (!mounted) return;
    setState(() {
      if (!_authorized()) return;
      _elapsed = elapsed;
      final next =
          _base +
          Duration(microseconds: (elapsed.inMicroseconds * speed).round());
      final end = widget.replay!.duration;
      position = next >= end ? end : next;
      if (position == end) _pause();
    });
  }

  void _play() {
    if (!_authorized() || !TickerMode.valuesOf(context).enabled) return;
    final replay = widget.replay;
    if (replay == null || replay.duration == Duration.zero) return;
    if (position >= replay.duration) position = Duration.zero;
    _base = position;
    _elapsed = Duration.zero;
    playing = true;
    _ticker.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled) _pause();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && mounted) {
      setState(_pause);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    super.dispose();
  }

  String _time(Duration value) {
    final seconds = value.inSeconds;
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    return '$minutes:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (!_authorized()) return Center(child: Text(l10n.toolsLogsAuthExpired));
    final replay = widget.replay;
    if (replay == null) {
      return Center(child: Text(l10n.toolsLogsReplayUnavailable));
    }
    final seconds =
        replay.duration.inMicroseconds / Duration.microsecondsPerSecond;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: SalpTokens.space2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.tonalIcon(
              key: const Key('log-replay-play'),
              onPressed: seconds == 0
                  ? null
                  : () => setState(() {
                      if (playing) {
                        _pause();
                      } else {
                        _play();
                      }
                    }),
              icon: Icon(playing ? Icons.pause : Icons.play_arrow, size: 20),
              label: Text(
                playing ? l10n.toolsLogsReplayPause : l10n.toolsLogsReplayPlay,
              ),
            ),
            IconButton(
              key: const Key('log-replay-restart'),
              tooltip: l10n.toolsLogsReplayRestart,
              onPressed: () => setState(() {
                _pause();
                position = Duration.zero;
              }),
              icon: const Icon(Icons.replay, size: 20),
            ),
            Text(
              '${_time(position)} / ${_time(replay.duration)}',
              key: const Key('log-replay-position'),
              style: const TextStyle(fontFamily: SalpTokens.monoFontFamily),
            ),
            Tooltip(
              message: l10n.toolsLogsReplaySpeed,
              child: DropdownButton<double>(
                key: const Key('log-replay-speed'),
                value: speed,
                underline: const SizedBox(),
                items: [
                  for (final value in [0.5, 1.0, 2.0, 4.0])
                    DropdownMenuItem(
                      value: value,
                      child: Text(
                        '${value == value.roundToDouble() ? value.toInt() : value}×',
                      ),
                    ),
                ],
                onChanged: (value) => setState(() {
                  if (value == null) return;
                  speed = value;
                  _base =
                      position -
                      Duration(
                        microseconds: (_elapsed.inMicroseconds * speed).round(),
                      );
                }),
              ),
            ),
          ],
        ),
        Slider(
          key: const Key('log-replay-seek'),
          value: position.inMicroseconds / Duration.microsecondsPerSecond,
          max: seconds == 0 ? 1 : seconds,
          label: _time(position),
          semanticFormatterCallback: (value) =>
              _time(Duration(milliseconds: (value * 1000).round())),
          onChanged: seconds == 0
              ? null
              : (value) => setState(() {
                  _pause();
                  position = Duration(
                    microseconds: (value * Duration.microsecondsPerSecond)
                        .round(),
                  );
                }),
        ),
        Expanded(
          child: SingleChildScrollView(
            child: SelectableText(
              replay.textAt(position),
              key: const Key('log-replay-text'),
              style: const TextStyle(
                fontFamily: SalpTokens.monoFontFamily,
                fontSize: 12,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
