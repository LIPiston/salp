import 'dart:convert';
import 'dart:io';
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/repository.dart';

/// Collects real engine frame timings while a benchmark window is open.
class ProfileFrameRecorder {
  ProfileFrameRecorder() {
    WidgetsBinding.instance.addTimingsCallback(_onTimings);
  }

  final List<Map<String, Object?>> _current = [];
  final List<Map<String, Object?>> _all = [];
  bool _capturing = false;

  List<Map<String, Object?>> get all => List.unmodifiable(_all);
  int get count => _all.length;

  List<Map<String, Object?>> since(int index) =>
      List<Map<String, Object?>>.of(_all.skip(index));

  void _onTimings(List<FrameTiming> timings) {
    for (final timing in timings) {
      final record = <String, Object?>{
        'frameNumber': timing.frameNumber,
        'vsyncStartUs': timing.timestampInMicroseconds(FramePhase.vsyncStart),
        'buildMs': timing.buildDuration.inMicroseconds / 1000.0,
        'rasterMs': timing.rasterDuration.inMicroseconds / 1000.0,
        'totalSpanMs': timing.totalSpan.inMicroseconds / 1000.0,
        'vsyncOverheadMs': timing.vsyncOverhead.inMicroseconds / 1000.0,
      };
      _all.add(record);
      if (_capturing) _current.add(record);
    }
  }

  void begin() {
    _current.clear();
    _capturing = true;
  }

  List<Map<String, Object?>> end() {
    _capturing = false;
    return List<Map<String, Object?>>.of(_current);
  }

  void dispose() {
    WidgetsBinding.instance.removeTimingsCallback(_onTimings);
  }
}

/// Repository that counts real [Repository.update] calls and lets the test
/// wait for every queued disk commit, including writes started during a drag.
class BenchRepository extends Repository {
  BenchRepository(super.directory, super.key);

  int updateCalls = 0;
  int writesCompleted = 0;
  final List<double> writeLatencyMs = [];
  final List<Future<void>> _pending = [];

  @override
  Future<void> update(
    void Function(Repository change) change, {
    int? authority,
    void Function()? authorize,
  }) {
    updateCalls++;
    final watch = Stopwatch()..start();
    final future = super.update(
      change,
      authority: authority,
      authorize: authorize,
    );
    _pending.add(
      future.whenComplete(() {
        writesCompleted++;
        writeLatencyMs.add(watch.elapsedMicroseconds / 1000.0);
      }),
    );
    return future;
  }

  void resetCounters() {
    updateCalls = 0;
    writesCompleted = 0;
    writeLatencyMs.clear();
    _pending.clear();
  }

  Future<void> drain() async {
    while (_pending.isNotEmpty) {
      final batch = List<Future<void>>.of(_pending);
      _pending.clear();
      await Future.wait(batch);
    }
  }
}

Directory benchmarkDataRoot() {
  final configured = Platform.environment['SALP_DATA_DIR'];
  final base = Directory(configured ?? Directory.systemTemp.path);
  base.createSync(recursive: true);
  return base;
}

Future<void> waitUntil(
  WidgetTester tester,
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 20),
  required String reason,
}) async {
  final watch = Stopwatch()..start();
  while (!condition()) {
    if (watch.elapsed > timeout) {
      throw TestFailure('timeout waiting for $reason');
    }
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Injects a real touch gesture on the wall clock, one pointer move per
/// rendered frame. Unlike [WidgetTester.timedDrag], it does not queue pointer
/// records ahead of presentation, so each step is visible to the engine.
Future<void> realClockDrag(
  WidgetTester tester,
  Finder finder,
  Offset delta, {
  int steps = 66,
  Duration frame = const Duration(milliseconds: 16),
}) async {
  final gesture = await tester.startGesture(tester.getCenter(finder));
  await tester.pump(frame);
  final step = delta / steps.toDouble();
  for (var i = 0; i < steps; i++) {
    await gesture.moveBy(step);
    await tester.pump(frame);
  }
  await gesture.up();
  await tester.pump(frame);
}

List<Map<String, Object?>> framesInWindow(
  ProfileFrameRecorder recorder,
  int firstIndex,
  int startUs,
  int endUs,
) => recorder.since(firstIndex).where((frame) {
  final vsync = frame['vsyncStartUs'] as int;
  return vsync >= startUs && vsync <= endUs;
}).toList();

Map<String, Object?> summarizeFrames(List<Map<String, Object?>> frames) {
  final valid = frames.where((frame) {
    final total = (frame['totalSpanMs'] as num).toDouble();
    final build = (frame['buildMs'] as num).toDouble();
    final raster = (frame['rasterMs'] as num).toDouble();
    return total > 0 && build >= 0 && raster >= 0;
  }).toList();
  final build = [for (final f in valid) (f['buildMs'] as num).toDouble()];
  final raster = [for (final f in valid) (f['rasterMs'] as num).toDouble()];
  final total = [for (final f in valid) (f['totalSpanMs'] as num).toDouble()];
  double ratio(List<double> values, double threshold) => values.isEmpty
      ? 0
      : values.where((value) => value > threshold).length / values.length;
  return <String, Object?>{
    'frames': valid.length,
    'buildMs': percentiles(build),
    'rasterMs': percentiles(raster),
    'totalSpanMs': percentiles(total),
    'ratio': <String, Object?>{
      'buildOver16_67': ratio(build, 16.67),
      'buildOver4_17': ratio(build, 4.17),
      'rasterOver16_67': ratio(raster, 16.67),
      'rasterOver4_17': ratio(raster, 4.17),
      'totalSpanOver16_67': ratio(total, 16.67),
      'totalSpanOver4_17': ratio(total, 4.17),
    },
  };
}

Map<String, double> percentiles(List<double> values) {
  if (values.isEmpty) {
    return <String, double>{'p50': 0, 'p95': 0, 'p99': 0};
  }
  final sorted = List<double>.of(values)..sort();
  double at(double fraction) {
    final index = ((sorted.length - 1) * fraction).round().clamp(
      0,
      sorted.length - 1,
    );
    return sorted[index];
  }

  return <String, double>{'p50': at(.50), 'p95': at(.95), 'p99': at(.99)};
}

void printFrameSummary(
  String label,
  Map<String, Object?> summary, {
  String? detail,
}) {
  final ratio = summary['ratio'] as Map;
  final build = summary['buildMs'] as Map;
  final raster = summary['rasterMs'] as Map;
  final total = summary['totalSpanMs'] as Map;
  // ignore: avoid_print
  print(
    'FRAME_SUMMARY $label frames=${summary['frames']} '
    'buildP50=${(build['p50'] as num).toStringAsFixed(2)} '
    'buildP95=${(build['p95'] as num).toStringAsFixed(2)} '
    'buildP99=${(build['p99'] as num).toStringAsFixed(2)} '
    'rasterP50=${(raster['p50'] as num).toStringAsFixed(2)} '
    'rasterP95=${(raster['p95'] as num).toStringAsFixed(2)} '
    'rasterP99=${(raster['p99'] as num).toStringAsFixed(2)} '
    'totalP50=${(total['p50'] as num).toStringAsFixed(2)} '
    'totalP95=${(total['p95'] as num).toStringAsFixed(2)} '
    'totalP99=${(total['p99'] as num).toStringAsFixed(2)} '
    'buildOver16=${(ratio['buildOver16_67'] as num).toStringAsFixed(3)} '
    'rasterOver16=${(ratio['rasterOver16_67'] as num).toStringAsFixed(3)} '
    'totalOver16=${(ratio['totalSpanOver16_67'] as num).toStringAsFixed(3)} '
    'buildOver4_17=${(ratio['buildOver4_17'] as num).toStringAsFixed(3)} '
    'rasterOver4_17=${(ratio['rasterOver4_17'] as num).toStringAsFixed(3)} '
    '${detail ?? ''}',
  );
}

String benchmarkLabel() {
  final raw = Platform.environment['SALP_BENCH_LABEL'] ?? 'unlabeled';
  return raw.replaceAll(RegExp(r'[^a-zA-Z0-9_.-]'), '_');
}

Future<void> writeBenchmarkEvidence(String name, Object value) async {
  final root = Platform.environment['SALP_UI_EVIDENCE'];
  if (root == null) {
    // ignore: avoid_print
    print('FRAME_EVIDENCE_SKIPPED reason=SALP_UI_EVIDENCE-unset name=$name');
    return;
  }
  final file = File('$root/$name');
  await file.parent.create(recursive: true);
  await file.writeAsString(
    const JsonEncoder.withIndent('  ').convert(value),
    flush: true,
  );
  // ignore: avoid_print
  print('FRAME_EVIDENCE $name ${file.path} bytes=${await file.length()}');
}

/// Small deterministic colour image used by both scenarios so the measured
/// raster work includes image scaling, opacity and blur, not a blank panel.
const String benchmarkBackgroundPngBase64 =
    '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'
    'aF0XWnYOhYIoHEIru1GuBx0W0MUImu5FC32o2I/uDqDLF9HJQbR9CCWHUWQUBVdQ+VWUGkN94+jNa+jqBLo3iYpTaH4aTd1C526j'
    'l+6g7F0Uv4dKZ1AoimIxtGEWvfAQffAITT5Gc0/Q4lM0O4euL6D3l9Dwc5R+gZa9RKFXKPwaJeJo8wo6kkCX3qDbb9HCO1R8j+6u'
    'ofEN9HoSbfuAkh9R5BMKPqPyFEql0c4v6PRXNPEN3d9Bixk0v4+mvqPPfqCDWZTNofhPVHqIQgUU+4Vaf6MRALAtCbYgxS6XYE0y'
    'rBLBYDkGHcFUSqwexc6rsL/KsU01dqDBihXYgRbbILCoDus5itUfw8oMGERisBGrrMY4EzZcgy0ex9K1WIHGxHos04AtN2KTNqz9'
    'BFZ1Eis9hQEWK23CjM1YRws25cJWW7G9M5h4Fsvz2FY7Nt+BDXVip/2YtguTnsOgIKYKYUw3JvRgMQHbjGC5XqzYh2X7sfUBLHoR'
    'Cw9idUNY2TAGjWLwFYy4inFj2Mg4tngNS09ghUlMnMJ2p7H4Lez6baztDkbexZB7GJjB5FGMimG+WezmQyzxCNt7jIlPsPxTLDWH'
    'zS1gl5Yw9jmGv8CkLzHoFYa9xhri2IUV7EECS77Bcm+x4jss+x5bX8Pub2DdSYz+gKEfMfAJgz9jRAprTmOjX7Clr9j2N6ywg4kZ'
    'bHcfi3/HJn5gfBb7M4chPzFwiMkLWPUvrPM3Nv1/l7UiUd+Qqr0l6iqZuhRRA7m69IjaqFR7UfUNlXqlXJ1Rq0WNOl+h3tKqFwj1'
    'ZZ266ahae0wNG9QQqVYZ1Uy1+rxJHatRbx5XH9Sqi7T6oF690aCONqp7bOq6E+qyk2rolBpm1ZVNaq5ZPdyiXnSp063qwhm1eFad'
    '4dXL7erJDnV7p7rKry7tUoNzanlQbQypO7rVUz3qVUG9F1GLvep8nzrVr54fUA9dVJ8eVGuH1NJhNTSqxq6omatqYUwdG1cnr6lz'
    'E+ripDo7pV6fVt+/pQ7fVtfdUZfdVUP31PCMmoiqm2PqkVn10kP19iN14bFafKLefaqOz6mvL6jbltTkczXyQg1equWv1NRrtS+u'
    'vrmiTiTUe2/Uxbfq/Dt16r16bk19aUPNJtX4B7X0oxr6pMY+qxtS6gtp9YMv6uRXde6burijzmbUa/vqme/q7h9qOqtGc2rwUw0f'
    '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'
    'pD4xzz4zgymGTTP4F0b6lYG+MdgOY80wkX1m9jvzzw8ml2WKOSb7k1k7ZGYKTPcv5j+/GRQA618S66bUelBiLcqsB4h1Q26NHrH2'
    'KK31qLVMZYXKrbDaWqmxchXWYa11kbCmddbCUat4zJoxWJdJ66TR2l5trTJZS2us4Li1tNZqpK0d9dapButqo3XPZhVPWPMnrVun'
    'rPOsdajJerrZqm2xSl1WqNWqOmNlzloF3hprt252WHOd1qLfmu2yrp+zRoPWcMha120t67FCghWOWIleK9dnHem3Lg5Y0xethUGr'
    'OGTdHbbGR63Xr1jbrlrJMSsybgXXrPIJKzVp9U1Zb05bE7ese7et4h1r/q41dc86N2O9FLWyMSs+a5U+tEKPrNhja8MT64Wn1gdz'
    '1uSCNbdkLT63Zl9Y119a77+ydr+20nErumIFCSv8xkq8tTa/s46+ty6tWbc3rIWkVfxg3f1ojX+yTny28inrn2kr8sUKvlrl36zV'
    'O9bOjHV635r4bt3/YS1mrYc5678/rc8OrYMF639/WfHfVikAthWJLSO1iSW2vMy2hdgW5LbLR2xNSpsWtcEqG1RuU6ltjMZ2vsIW'
    '09o2CduBzlY8ajs4Ztsw2KKkrcdoq6u2lZlsUI0NPm6rrLVxtG243rbYYEs32go2m3jCljlpWz5lm2Rt7U22qmZbaYsNuGzyVpvx'
    'jK3jrG2Kt6222/Y6bGKnLe+3pbps8+dsQ0Hb6ZBN222T9tggwYZFbEyvTeizxfptyQFb7qKtOGjLDtnWh233R23hK7a6q7ayMRs0'
    'boOv2YgJW/OkbWTKtjRt275lK9y2iXdsu3dt8Xu26zO2tqiNjNmQWRt4aJM/slGPbb4ntptPbYk5296Crbhkyz+3pV7Y5l7aLr2y'
    'sa9teNwmXbFBCRv2xtbw1nbhne3Be1tyzZbbsBWTtuwH29pH28wnW/dnG52yoWkb+GKDv9r++GZz7thGM7a/923b322FHzYxa9vN'
    '2f730zZxaOMLtj9/2ZDfNgCAPS2x56V2scSekdlXEPsNud17xF6ltJeidqCyl5bbjWp7h8Y+VWFf0dr3CLuos+eP2reO2ecN9iHS'
    'ftpo11bbpSY7VGNXHbcztXaBtsfq7ZsN9oNGe9FmPzhh3zhpj56y97D2uiZ7WbMdarHDLntlq507Yx8+a1/k7el2e6HDLnbad/32'
    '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'
    'NF9zmmxew+9q9vY0Pwoa/Jem77fmMgBoOw9oBwXa2SLt1kEtJ9Lui7X/HNb6i7WQRHulVFtTrhVUaMFKbWmV9myNtkeqHa3Tfjui'
    '/XlUyx/T/pRpFxq0I3Jt93Ft8wltyUkteEorbNL+eUZ7rUULn9N+PK9dvqAtXNRyl7QbCm30qhZt03a0a2U3tKKbWuCWVnxb26jU'
    'dnVorZ3aLyrt1l0td0+7f1/LPNBOPNT2q7WKbm11j1ag0YKPtWVPtC06ba9e++6plu7T5iEtD2tzA1rqudZl0j4ya5teaEteakFE'
    'K0S10kFt25D2mU1LvNayb7SFt1rOqd0Y1kZGtK9GtXcwrey9VvRBC4xpxT5t47hWNaEdmtSShDb7Sct/1u5Pa5mQFp/R9kW0illt'
    'NakVzGnBeW1ZXNua0GqSWmxB+53W5lNaflGbW9ImM9phRqte1p5e0UpWtcCatmhdW7upvZ7VDmxrp3a0bE5byGu5Xe36njZc0CK/'
    'tMrf2noA0MEHdB8FuuUiXeGgjhPpNsW66GEdWqzrkOj+KtUdKtcBFbpDlbqGKl1njW5QqvtSp9s6ouOO6vaP6f6R6fwNOkiuu3Jc'
    'V3NCJzipA0/pSpt0Z8/oelp0o+d0387r8hd0/EVd7pKOUuhGruoetema23UlN3TgTZ3wlk56W3dNqXvWofvYqVtW6Qp3ddw93cZ9'
    'XeSB7tVD3R21TtatE/XoAI1O/FjX+ETXpdNZ9TryqW6rT8dBun1YxwzoJp7r+k06hVlX/UIneKkDEV0ZqmsZ1PUO6d7ZdPRrXf6N'
    'jn+ryzl11LDONaJTj+qaMJ3kvQ74oBOO6aQ+Xdu4bmBCR0zqWEJX+KTjPus2pnWRkA6Z0SkjuvpZnYjUAXM68bxOHtepErqhpI5c'
    '0GVpHZ/S7S3qfizp8Iyuj9FdXtZVr+gEqzpwTVe2rmvd1GmyOmxb931Hl8/p+Lwut6tL7umGCzr1L93p3zoJAOhHD+i/CfQ/i/T8'
    'Qf1PkX5BrB85rO8u1jdL9CWlerBcL6zQ/1mpv1alh2v0H6X65Tp94YieO6rfPKaPyvRog75Drv/ruP7QCT1wUi8+pW9o0nee0Q+2'
    '6L+c02+d13MX9PsX9cwlvV+hh67qr7Tpa9r1ght68Ka+7Jb+7G19j1I/2qGnO/V5lZ6/q8/d01P39a4H+kcP9c1qfUm3HuzRCzV6'
    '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'
    'Z8XHrX0TVsWktZqwCj5Zwc/Wsmlra8iqmbFiEev3WWuetPJz1ty8NRm3Dies6qT19IJVQluBlLVo0Vq7ZL2esQ4w1qllK7tiLaxa'
    'uTXr+ro1vGlFslbltrV+xyrKWYG89Y9dq3zPqipY//5l/frbmgUAW8cB218C26EiG3DQdkhkaxDbOg/bBottXyS2rVIbV27br7D9'
    'U2nzV9mgGtsVqa2mziY4YgOP2kqP2c7KbD0NtlG57dtxW/6EjT9py52yUU22kTO2Ry225nO2kvM28IJNeNEmvWS7prA9u2r72GZb'
    'brcVbti4m7aNW7bIbdsrpe1Oh03WaROpbMBdm/ierfG+reuBzfrQRqptW902rse2r7Exj20TT2z9OptCb6t+ahP02UDIVgbbWgZs'
    'vc9t70w22mzLv7DxL205xEahNtegTT1ka7LZJK9twBub8K1N6rS1DdsGRmzEqI3FbIX3Nu6DbWPMFvHZkHGbcsJWP2kTETbgk038'
    '2SaftqlCtqEZGxmxZWdtPGnbm7P9mLfhcVtfwnY5aatesAloG5iylS3aWpdsmowNY2zfl235FRu/asut2ZLrtuFNmzprO71tk+zY'
    'gJytKG+r3bVd37MZC7apX7aV37YCANibD9hLBHawyC48aP9TZL8mtsOH7R+L7csSe6HUzpXbNyvs0Uo7WmXvqLH/JbUfqrMDR+zi'
    'o/aGY/ZOmX2wwf5Fbt86budO2PdP2plTdn+THTpjv9JirzlnF5y3gxfsZRftZy/ZexT20at2us2eb7fzN+y5m3bqlt112/5IaW/u'
    'sJd02kGVXXjXLr1nb7tvf/bATjy0s2p7odvO9dg3NPbIY/urJ/Y7OrtMbxc9tQN9djFkb4TtXQN263M7abJvme38C/v+SzuD2CdQ'
    'e/+gXTFkr7bZBa/t4Bt72Vt7i9PeO2x/N2KnR+15zM6/t+c+2JNj9mGfXT1ub5qwSybtAGEXfrLXfrZfn7YPhOxTM3Y2Yi/M2jnS'
    'vjFnD8/bkbhdmbDXJ+2iBTtA28Upu3zRrlqyD2XsXxl7dtnOr9j3Vu0/1uz4ur1v0345a6/atgt27GDOXp63t+7aNXt2rGD//sue'
    '/23nAcBRc8AhEDjAIkfpQcdZkaNH7Bg97PhW7PgpcfCljp/ljoUKx0ilo7vK0VzjKJE6wDqH8Ijjz6OOa8ccsMzxscGxLHcUjju4'
    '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'
    '5wPnfWVxX2vCp0n6sAXfd9qXT/n4RV9uyZfM+IYZn3rZd3rFJ1n1AWu+onVf7abvetZn3PZN7fhWcr5C3sft+tb3fOGC79+/fMrf'
    'vnoAwOED+EcBvlyEFw7inAjfFOPRwzhajHdI8L9K8UPlOFCBiyvxhiq8swYflOJf6vCtIzh3FN8/hjMy3N+AQ3L8ynG85gQuOImD'
    'p/CyJvzsGbynBR89h9Pn8fwFnL+I5y7hlAJ3XcUfteHN7XjJDRy8iQtv4dLbeJsSf9aBE504q8ILd3HuHr5xH488wF89xO+ocVk3'
    'LurBAQ0ufow3PsG7dLhVj5NP8a0+nIfwfRhnBvCJ53i/CVeY8eoXuOAlDiJ4GYq3DOK9Q/g7G06/xvNvcP4tnnPiyWF8eARXj+JN'
    'GC55jwMfcOEYXuvDr4/jAxP41CTOEnjhE859xjem8XAIR2ZwZQSvn8VFJA7M4eJ5XB7HVQl8KIl/XcCzNM6n8L1F/McSjmfwPga/'
    'vIxXreCCVRxcw8vX8dZNXJPFsW38+w6ez+F8Hv/vLp7cw/9TwP/1Cz/9G5cAgH/0gP+bwP+zyM8f9P8U+RfE/pHD/u5if7PEX1Lq'
    'B8v9wgr/n5X+a1V+uMb/UepfrvMXjvi5o/6NY/6ozI82+Dvkftlxv+iEHzjpF5/yNzb5u874rS3+L+f8W+f93AX//kU/c8k/ofD3'
    'X/Ur2vzV7X7BDT940192y99y29+r9L/r8NOd/rzKz9/15+75qft+1wP/o4f+JrW/pNsP9viFGr/0sb/tif+Zzk/o/exTf6HPz0H+'
    'DdgfGfC/eu6/Y/LLzH7RCz/w0i9G/I2oXzXoHxrykzZ/9rWff+Pff+tnnH582N834leM+qsxv+C9H/zgLxvzt/r8mnE/NuH/PunP'
    'E37+kz/32Z+c9g+H/OoZ/+mIXzLrB0h/0Zy/dt5/Pe4fSPinkn52wV+g/VzKv77oDy/5kYxfyfjrl/2iFT+w6v9jzS9f96s2/X9n'
    '/V+3/dkdP5/z7+X9P3b9+J7fUPBf/uWv+u0XAADx5QCxJSC4ImL/IPGPiPCLCegwcaWYqJEQglICLCdKK4izlURPFTFaQ3yTEvk6'
    'gj9C5I4S1DFiREY8aiCa5UTJcQI8QQhPEtJTxLUm4tkZ4mMLsXyOKJwnuAvExkUicol4pSDuXCVkbYSonQBuEOKbROMtous2YVUS'
    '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'
    '+6Vppjztr0hDlekrVemamrRAmgbr0mVH0mePpnuOpUdlabohnZen+ePp3Ik0dTLtOpV+1JRuPpMuaUmD59LC82nphXTbxfSzS2lC'
    'kWavpgttaa49vXEjHbmZfnUrfed2WqZMizrSQGdarEo33k133Utb76fJB+mth2lend7vTjM96QlNuv9xWvEkXa1LC/Rp8Gm6rC/d'
    'AqV74fS7gTT9PJ03pXlzOvcinXyZHkbSajTdNJiWDKUBW1r4Ol37Jn39bXrAmZ4aTrMj6cJomsPSG+/T4Q9pZCyt9KXrx9OiiTQw'
    'mRYTafmntOpzemg6/TWUzs6k+Uh6bzb9g0zjc+m++fTleLoqkRYk0+BCupxOt6bSmsU0tpT+nknnmTS/nP7vSjq5mv7PWvpf6+nT'
    'm2lJNg1sp4t20rW5dHs+bdxNT+2lVwrpwq809zu9DgAZ8EBGKMj8WZS5djADizIfxZnlw5lCcYaTZDZKM9HyDFqR6ajMyKoyopoM'
    'IM2I6zKNRzJdRzPWY5kvssxWQ4aTZ/aPZ5gTmYmTmf5TGUVTpvpMRtCSAc9lys5nWi5kei9m3l3K0IpM/mqGb8vk2jPUjYzrZubR'
    'rUzT7UyJMgN2ZISdGakq03Y38+xehrifYR9kCg8znDqz0Z2J9GReaTJ3HmdkTzIiXQbQZ8RPM419GRWUGYIz5EAm+zzDmzL75gzz'
    'IoO/zPQhGQWaqR7MCIYyoC1T9jrT+iajeZvBnJnvw5n8SIYfzeSwTPJ9ZvhDRj2WOe3LSMYzwESmaDJTS2Suf8oMfM5MTWfYUKYw'
    'k+EimfXZTJjMIHMZ5XymPp4RJTJAMvPHQkZOZ1SpzN+Lma9LmWwmwzOZveXMj5UMvpoxrGUur2eqNjOCbAbczpTvZFpzmf/NZ/7P'
    'bub7Xub/FjL8r8x/f2f+PwBgwANMqYA5W8T0HGRGRcw3MZM/zPDFTE7CUKXMSDnzqIJprmRKqhiwhhFKGWkdc+0I8+wo8/EYsyxj'
    'Cg0MJ2c2jjORE8yrk8ydU4ysiRGdYYAWRnyOaTzPdF1grBcZ8hKzpWC4q8x+G8O0MxM3mP6bjOIWU32bESgZsIMp62RaVEzvXebd'
    'PYa+z+QfMPxDJqdmqG7G1cOoNUzTY0byhAF0jFDPSJ8ybX3MAMQQMMMOMIXnDGdiNsxM5AWDvGSUCFOPMqJBBhhixDZG/ppRvWGG'
    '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';
