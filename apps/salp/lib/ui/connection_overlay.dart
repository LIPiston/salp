import 'package:material_ui/material_ui.dart';

import '../core/connection.dart';
import '../l10n/localization.dart';
import 'app_theme.dart';

/// Compact, safe connection-progress card shown over a terminal tab.
///
/// It renders only the bounded lifecycle steps recorded on [TerminalSession]:
/// never endpoints, credentials, fingerprints, exception text or terminal
/// output. A successful connection slides the card up and removes it; a
/// failure keeps it until the close button or an upward swipe dismisses it.
/// While swiping the card follows the finger and springs back when the swipe
/// is too short. Dismissing never touches the session, so an in-flight
/// connection continues.
class ConnectionOverlay extends StatefulWidget {
  const ConnectionOverlay({
    super.key,
    required this.session,
    this.onEditHost,
  });

  final TerminalSession session;

  /// Opens the failed session's host in the vault editor. Null hides the
  /// action, for example for an unsaved or non-host session.
  final VoidCallback? onEditHost;

  @override
  State<ConnectionOverlay> createState() => _ConnectionOverlayState();
}

class _ConnectionOverlayState extends State<ConnectionOverlay>
    with TickerProviderStateMixin {
  static const double _dismissDistance = 30;
  static const double _dismissVelocity = 250;
  static const double _maxDragUp = 120;

  late final AnimationController _hide;
  late final AnimationController _snap;
  late final Animation<Offset> _slide;
  late final Animation<double> _fade;
  late TerminalConnectionPhase _phase;
  bool _hidden = false;
  bool _closing = false;
  double _dragDelta = 0;
  double _snapFrom = 0;

  @override
  void initState() {
    super.initState();
    _snap =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 160),
        )..addListener(() {
          if (!mounted) return;
          setState(() {
            _dragDelta =
                _snapFrom * (1 - Curves.easeOutCubic.transform(_snap.value));
          });
        });
    _hide =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 180),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() {
              _hidden = true;
              _closing = false;
              _dragDelta = 0;
            });
          }
        });
    _slide = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(0, -0.35),
    ).animate(CurvedAnimation(parent: _hide, curve: Curves.easeIn));
    _fade = Tween<double>(
      begin: 1,
      end: 0,
    ).animate(CurvedAnimation(parent: _hide, curve: Curves.easeIn));
    _phase = widget.session.phase;
    _hidden = _finished(_phase);
    widget.session.addListener(_sessionChanged);
  }

  @override
  void didUpdateWidget(ConnectionOverlay old) {
    super.didUpdateWidget(old);
    if (!identical(old.session, widget.session)) {
      old.session.removeListener(_sessionChanged);
      widget.session.addListener(_sessionChanged);
      _phase = widget.session.phase;
      _hide.value = 0;
      _snap.value = 0;
      _hidden = _finished(_phase);
      _closing = false;
      _dragDelta = 0;
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(_sessionChanged);
    _hide.dispose();
    _snap.dispose();
    super.dispose();
  }

  static bool _finished(TerminalConnectionPhase phase) =>
      phase == TerminalConnectionPhase.connected ||
      phase == TerminalConnectionPhase.disconnected ||
      phase == TerminalConnectionPhase.closed;

  void _sessionChanged() {
    if (!mounted) return;
    final phase = widget.session.phase;
    setState(() => _phase = phase);
    if (_finished(phase)) _hideCard();
  }

  void _hideCard() {
    if (_hidden || _closing) return;
    _snap.stop();
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _hidden = true);
      return;
    }
    _closing = true;
    _hide.forward(from: 0);
  }

  void _onDragStart() {
    _snap.stop();
  }

  void _onDragUpdate(double dy) {
    setState(() {
      _dragDelta = (_dragDelta + dy).clamp(-_maxDragUp, 0.0);
    });
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (_dragDelta < -_dismissDistance || velocity < -_dismissVelocity) {
      _hideCard();
      return;
    }
    _returnToOrigin();
  }

  void _returnToOrigin() {
    if (_dragDelta == 0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _dragDelta = 0);
      return;
    }
    _snapFrom = _dragDelta;
    _snap.forward(from: 0);
  }

  String _stepLabel(
    AppLocalizations l10n,
    TerminalConnectionStep step,
  ) => switch (step) {
    TerminalConnectionStep.connecting => l10n.transportStatusConnecting,
    TerminalConnectionStep.verifyingHost => l10n.connectionStepVerifyingHost,
    TerminalConnectionStep.authenticating => l10n.connectionStepAuthenticating,
    TerminalConnectionStep.openingShell => l10n.connectionStepOpeningShell,
    TerminalConnectionStep.connected => l10n.transportStatusConnected,
    TerminalConnectionStep.disconnected => l10n.transportStatusDisconnected,
    TerminalConnectionStep.failed => l10n.transportStatusConnectFailed,
    TerminalConnectionStep.closed => l10n.transportStatusClosed,
  };

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    if (_phase == TerminalConnectionPhase.disconnected ||
        _phase == TerminalConnectionPhase.closed) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final failed = _phase == TerminalConnectionPhase.failed;
    final steps = widget.session.connectionSteps;
    final visible = steps.length > 6 ? steps.sublist(steps.length - 6) : steps;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.all(SalpTokens.space2),
        child: SlideTransition(
          key: const Key('connection-overlay-slide'),
          position: _slide,
          child: FadeTransition(
            key: const Key('connection-overlay-fade'),
            opacity: _fade,
            child: Transform.translate(
              offset: Offset(0, _dragDelta),
              child: IgnorePointer(
                ignoring: _closing,
                child: GestureDetector(
                  key: const Key('connection-overlay'),
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: (_) => _onDragStart(),
                  onVerticalDragUpdate: (details) =>
                      _onDragUpdate(details.delta.dy),
                  onVerticalDragEnd: _onDragEnd,
                  onVerticalDragCancel: _returnToOrigin,
                  child: Semantics(
                    container: true,
                    liveRegion: true,
                    label: l10n.workspaceSectionConnection,
                    hint: l10n.workspaceCloseBanner,
                    onDismiss: _hideCard,
                    child: Material(
                      elevation: 6,
                      color: colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(
                        SalpTokens.radiusGroup,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            SalpTokens.space3,
                            SalpTokens.space2,
                            SalpTokens.space2,
                            SalpTokens.space2,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Center(
                                child: Container(
                                  key: const Key('connection-overlay-grabber'),
                                  width: 36,
                                  height: 4,
                                  margin: const EdgeInsets.only(
                                    bottom: SalpTokens.space2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.onSurfaceVariant.withValues(
                                      alpha: 0.4,
                                    ),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              Row(
                                children: [
                                  Icon(
                                    failed ? Icons.error_outline : Icons.sync,
                                    size: 16,
                                    color: failed
                                        ? colors.error
                                        : colors.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: SalpTokens.space2),
                                  Expanded(
                                    child: Text(
                                      l10n.workspaceSectionConnection,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge,
                                    ),
                                  ),
                                  if (failed)
                                    IconButton(
                                      key: const Key(
                                        'connection-overlay-close',
                                      ),
                                      tooltip: l10n.workspaceCloseBanner,
                                      onPressed: _hideCard,
                                      padding: EdgeInsets.zero,
                                      visualDensity: VisualDensity.standard,
                                      constraints:
                                          const BoxConstraints.tightFor(
                                            width: 48,
                                            height: 48,
                                          ),
                                      icon: const Icon(Icons.close, size: 16),
                                    ),
                                ],
                              ),
                              const SizedBox(height: SalpTokens.space1),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxHeight: 180,
                                ),
                                child: SingleChildScrollView(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      for (final step in visible)
                                        Padding(
                                          key: Key(
                                            'connection-step-${step.name}',
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 1,
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                step ==
                                                        TerminalConnectionStep
                                                            .failed
                                                    ? Icons.error_outline
                                                    : step ==
                                                          TerminalConnectionStep
                                                              .connected
                                                    ? Icons.check_circle_outline
                                                    : Icons.circle,
                                                size: 8,
                                                color:
                                                    step ==
                                                        TerminalConnectionStep
                                                            .failed
                                                    ? colors.error
                                                    : colors.onSurfaceVariant,
                                              ),
                                              const SizedBox(
                                                width: SalpTokens.space2,
                                              ),
                                              Expanded(
                                                child: Text(
                                                  _stepLabel(l10n, step),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              if (failed && widget.onEditHost != null)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton.icon(
                                    key: const Key(
                                      'connection-overlay-edit-host',
                                    ),
                                    onPressed: _closing
                                        ? null
                                        : widget.onEditHost,
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 16,
                                    ),
                                    label: Text(
                                      l10n.workspaceConnectionEditVault,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
