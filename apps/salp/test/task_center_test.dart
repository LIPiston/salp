import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/host.dart';
import 'package:salp/core/sftp_session.dart';
import 'package:salp/l10n/localization.dart';
import 'package:salp/ui/app_theme.dart';
import 'package:salp/ui/task_center.dart';

// Exercise the real queue runner with local, controllable transfer callbacks.
class LocalSession extends SftpSession {
  LocalSession(String name)
    : super(Host(id: name, name: name, address: '$name.test')) {
    directoryReady = true;
  }

  @override
  bool get available => !closed && !locked;

  void publish() => notifyListeners();
}

Future<void> frame(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

Future<void> openCenter(
  WidgetTester tester,
  List<SftpSession> sessions, {
  ValueChanged<SftpSession>? select,
  String language = 'en',
  Brightness brightness = Brightness.dark,
  Size size = const Size(1200, 900),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: Locale(language),
      localizationsDelegates: salpLocalizationDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: salpTheme(brightness: brightness, touch: size.width < 600),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                showTaskCenter(context, sessions, select ?? (_) {}),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await frame(tester);
}

Finder row(TransferJob job) => find.byKey(ObjectKey(job));
Finder cancel(TransferJob job) =>
    find.descendant(of: row(job), matching: find.byTooltip('Cancel'));

void main() {
  testWidgets(
    'real runner updates progress, new jobs, filtering and session jump',
    (tester) async {
      final first = LocalSession('Alpha');
      final second = LocalSession('Beta');
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      final gate = Completer<void>();
      final running = TransferJob('upload.bin', true, (job) async {
        await gate.future;
        job.check();
      })..total = 100;
      first.enqueue(running);
      final done = TransferJob('done.bin', false, (_) async {})
        ..state = TransferState.complete
        ..total = 10
        ..bytes = 10;
      second.jobs.add(done);
      SftpSession? selected;
      await openCenter(tester, [
        first,
        second,
        first,
      ], select: (session) => selected = session);
      expect(
        tester.widget<Text>(find.byKey(const Key('task-center-summary'))).data,
        'Queued 0 · Transferring 1 · Complete 1 · Cancelled 0 · Failed, retryable 0',
      );
      running.bytes = 45;
      first.publish();
      await frame(tester);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byKey(const Key('task-center-progress')),
            )
            .value,
        .45,
      );
      final queued = TransferJob('later.bin', false, (_) async {});
      first.enqueue(queued);
      await frame(tester);
      expect(row(queued), findsOneWidget);
      // An unknown queued size makes the overall byte total indeterminate.
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byKey(const Key('task-center-progress')),
            )
            .value,
        isNull,
      );
      await tester.tap(find.widgetWithText(ChoiceChip, 'Queued'));
      await frame(tester);
      expect(row(queued), findsOneWidget);
      expect(row(running), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.enterText(
        find.byKey(const Key('task-center-search')),
        ' BETA.TEST ',
      );
      await frame(tester);
      expect(row(done), findsOneWidget);
      expect(row(running), findsNothing);
      await tester.enterText(
        find.byKey(const Key('task-center-search')),
        'missing',
      );
      await frame(tester);
      expect(find.text('No transfers match the filters.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('task-center-search')), '');
      gate.complete();
      await frame(tester);
      expect(running.state, TransferState.complete);
      expect(queued.state, TransferState.complete);
      expect(find.byKey(const Key('task-center-progress')), findsNothing);
      await tester.tap(
        find.descendant(
          of: row(done),
          matching: find.byTooltip('Go to session'),
        ),
      );
      await frame(tester);
      expect(selected, same(second));
      expect(find.text('Tasks center'), findsNothing);
      first.publish(); // The dismissed center no longer listens.
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'cancel requires confirmation and uses the real queue cancellation',
    (tester) async {
      final session = LocalSession('Alpha');
      addTearDown(session.dispose);
      final gate = Completer<void>();
      final running = TransferJob('upload.bin', true, (job) async {
        await gate.future;
        job.check();
      })..total = 100;
      final queued = TransferJob('later.bin', false, (_) async {});
      session.enqueue(running);
      session.enqueue(queued);
      await openCenter(tester, [session]);
      await tester.tap(cancel(queued));
      await frame(tester);
      expect(queued.cancelled, isFalse);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await frame(tester);
      expect(queued.state, TransferState.queued);
      await tester.tap(cancel(queued));
      await frame(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
      await frame(tester);
      expect(queued.state, TransferState.cancelled);
      await tester.tap(cancel(running));
      await frame(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
      await frame(tester);
      expect(running.cancelled, isTrue);
      expect(find.textContaining('Cancelling…'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find
                  .descendant(
                    of: row(running),
                    matching: find.byType(IconButton),
                  )
                  .last,
            )
            .onPressed,
        isNull,
      );
      gate.complete();
      await frame(tester);
      expect(running.state, TransferState.cancelled);
      expect(cancel(running), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('confirmation cannot cancel a transfer that finished meanwhile', (
    tester,
  ) async {
    final session = LocalSession('Alpha');
    addTearDown(session.dispose);
    final gate = Completer<void>();
    final job = TransferJob('fast.bin', true, (_) => gate.future)..total = 100;
    session.enqueue(job);
    await openCenter(tester, [session]);
    await tester.tap(cancel(job));
    await frame(tester);
    gate.complete();
    await frame(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
    await frame(tester);
    expect(job.state, TransferState.complete);
    expect(job.cancelled, isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    for (final size in [
      const Size(1440, 900),
      const Size(320, 600),
      const Size(390, 300),
    ]) {
      testWidgets('Chinese long text, all states, $brightness at $size', (
        tester,
      ) async {
        final session = LocalSession('很长的会话名称' * 12);
        addTearDown(session.dispose);
        for (final state in TransferState.values) {
          session.jobs.add(
            TransferJob('很长的文件名称-$state-' * 10, true, (_) async {})
              ..state = state
              ..bytes = 10
              ..total = 100
              ..error = state == TransferState.failed ? '本地传输失败' : null,
          );
        }
        await openCenter(
          tester,
          [session],
          language: 'zh',
          brightness: brightness,
          size: size,
          scale: 1.5,
        );
        expect(find.text('任务中心'), findsOneWidget);
        final failed = session.jobs.last;
        await tester.scrollUntilVisible(
          row(failed),
          120,
          scrollable: find
              .descendant(
                of: find.byKey(const Key("task-center-scroll")),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await frame(tester);
        expect(find.text('本地传输失败'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('跳转到会话').last);
        await frame(tester);
        expect(find.text('任务中心'), findsNothing);
      });
    }
  }

  testWidgets(
    'empty state follows close and lock notifications, Escape dismisses',
    (tester) async {
      final session = LocalSession('Alpha');
      addTearDown(session.dispose);
      final job = TransferJob('private.bin', true, (_) async {})
        ..state = TransferState.complete;
      session.jobs.add(job);
      await openCenter(tester, [session]);
      session.setLocked(true);
      await frame(tester);
      expect(find.text('No transfers in open sessions.'), findsOneWidget);
      expect(row(job), findsNothing);
      session.setLocked(false);
      await frame(tester);
      expect(row(job), findsOneWidget);
      await session.close();
      await frame(tester);
      expect(find.text('No transfers in open sessions.'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await frame(tester);
      expect(find.text('Tasks center'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
