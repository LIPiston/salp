import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import '../l10n/localization.dart';

/// Bounded, ordered input accepted under a specific lock generation.
/// Completion means handed to the local transport, never remote execution.
class InputGate {
  InputGate(Future<void> Function(Uint8List) write, {this.capacity = 65536})
    : write = ((bytes, _) => write(bytes));
  InputGate.guarded(this.write, {this.capacity = 65536});
  final Future<void> Function(Uint8List, void Function()) write;
  final int capacity;
  final _pending = Queue<_Input>();
  bool locked = false;
  bool _running = false;
  bool _closed = false;
  int generation = 0;
  // A local input lock always discards queued keystrokes. It need not
  // invalidate independent SSH channels on the same transport.
  int sessionGeneration = 0;
  int _bytes = 0;

  Future<void> send(Uint8List bytes, int epoch, {void Function()? authorize}) {
    if (_closed || locked || epoch != generation) {
      return Future.error(
        LocalizedStateError(
          (l10n) => l10n.transportInputContextExpired,
        ),
      );
    }
    if (_bytes + bytes.length > capacity || _pending.length >= 1024) {
      return Future.error(
        LocalizedStateError((l10n) => l10n.transportInputQueueFull),
      );
    }
    final item = _Input(Uint8List.fromList(bytes), epoch, authorize);
    _bytes += bytes.length;
    _pending.add(item);
    unawaited(_drain());
    return item.done.future;
  }

  Future<void> _drain() async {
    if (_running) return;
    _running = true;
    try {
      while (_pending.isNotEmpty) {
        final item = _pending.removeFirst();
        try {
          void check() {
            if (_closed || locked || item.epoch != generation) {
              throw LocalizedStateError(
                (l10n) => l10n.transportInputContextExpired,
              );
            }
            item.authorize?.call();
          }

          check();
          await write(item.bytes, check).timeout(const Duration(seconds: 10));
          item.done.complete();
        } catch (_) {
          item.done.completeError(
            LocalizedStateError(
              (l10n) => l10n.transportInputStateUnknown,
            ),
          );
          invalidate();
        } finally {
          _bytes -= item.bytes.length;
        }
      }
    } finally {
      _running = false;
    }
  }

  void invalidate() {
    sessionGeneration++;
    _discardPending();
  }

  void _discardPending() {
    generation++;
    while (_pending.isNotEmpty) {
      final item = _pending.removeFirst();
      _bytes -= item.bytes.length;
      item.done.completeError(
        LocalizedStateError((l10n) => l10n.transportInputDiscarded),
      );
    }
  }

  void lock({bool preserveSession = false}) {
    locked = true;
    if (!preserveSession) sessionGeneration++;
    _discardPending();
  }

  void unlock() {
    locked = false;
  }

  void close() {
    _closed = true;
    invalidate();
  }
}

class _Input {
  _Input(this.bytes, this.epoch, this.authorize);
  final void Function()? authorize;
  final Uint8List bytes;
  final int epoch;
  final done = Completer<void>();
}
