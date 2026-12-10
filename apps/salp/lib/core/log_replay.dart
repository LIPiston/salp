import 'log_text.dart';

/// A file-order timeline over existing encrypted output records. No source
/// records are rewritten; rolled files start at their own first output.
class LogReplay {
  LogReplay._(this._frames);

  final List<(Duration, String)> _frames;
  Duration get duration => _frames.last.$1;
  var _renderer = LogTextRenderer();
  var _rendered = 0;
  String _text = '';

  static LogReplay? parse(List<Map<String, dynamic>> records) {
    final frames = <(Duration, String)>[];
    DateTime? origin;
    var previous = Duration.zero;
    for (final record in records) {
      final at = record['at'];
      final text = record['text'];
      final date = at is String ? DateTime.tryParse(at) : null;
      if (date == null || text is! String) return null;
      origin ??= date;
      final offset = date.difference(origin);
      if (offset > previous) previous = offset;
      frames.add((previous, text));
    }
    return frames.isEmpty ? null : LogReplay._(List.unmodifiable(frames));
  }

  String textAt(Duration position) {
    if (position < Duration.zero) position = Duration.zero;
    var low = 0;
    var high = _frames.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (_frames[middle].$1 <= position) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    if (low == _rendered) return _text;
    if (low < _rendered) {
      _renderer = LogTextRenderer();
      _rendered = 0;
    }
    while (_rendered < low) {
      _renderer.add(_frames[_rendered++].$2);
    }
    return _text = _renderer.text;
  }
}
