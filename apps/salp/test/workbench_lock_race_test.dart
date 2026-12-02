import 'support/localized_app.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:salp/core/master_password.dart';
import 'package:salp/core/repository.dart';
import 'package:salp/ui/workbench.dart';

Future<void> osEvent(WidgetTester tester, String method) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'dev.salp/session-lock',
    const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
    (_) {},
  );
  await tester.pump();
}

Future<Repository> lockedRepository(
  WidgetTester tester,
  String password,
) async {
  final repo = Repository(Directory.systemTemp, Uint8List(32));
  repo.masterPassword = (await tester.runAsync(
    () => MasterPassword.create(password),
  ))!;
  return repo;
}

Future<dynamic> showLockScreen(
  WidgetTester tester,
  Repository repo, {
  bool passwordScreen = true,
  MasterPasswordCheck? verifyPassword,
}) async {
  tester.view.physicalSize = const Size(1280, 844);
  tester.view.devicePixelRatio = 1;
  await tester.pumpWidget(
    localizedTestApp(
      home: Workbench(repository: repo, verifyPassword: verifyPassword),
    ),
  );
  await tester.ensureVisible(find.byKey(const Key('lock-open-button')));
  await tester.tap(find.byKey(const Key('lock-open-button')));
  await tester.pumpAndSettle();
  expect(repo.locked, true);
  if (passwordScreen) {
    expect(find.widgetWithText(FilledButton, '解锁'), findsOneWidget);
  }
  return tester.state(find.byType(Workbench));
}

void main() {
  testWidgets('OS relock during password verification keeps the app locked', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final started = Completer<void>();
    final gate = Completer<bool>();
    final repo = await lockedRepository(tester, 'race-password');
    await showLockScreen(
      tester,
      repo,
      verifyPassword: (_, _) {
        started.complete();
        return gate.future;
      },
    );
    await tester.enterText(
      find.widgetWithText(TextField, '主密码'),
      'race-password',
    );
    await tester.tap(find.widgetWithText(FilledButton, '解锁'));
    await started.future;

    // Verification is held at a deterministic barrier: relock and unlock the
    // OS session before releasing it. The pending attempt must not resume.
    await osEvent(tester, 'lock');
    await osEvent(tester, 'unlock');
    gate.complete(true);
    await tester.pumpAndSettle();

    expect(repo.locked, true);
    expect(find.widgetWithText(FilledButton, '解锁'), findsOneWidget);
    expect(find.byKey(const Key('host-overview')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'application relock during password verification invalidates the attempt',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final started = Completer<void>();
      final gate = Completer<bool>();
      final repo = await lockedRepository(tester, 'race-password');
      final dynamic state = await showLockScreen(
        tester,
        repo,
        verifyPassword: (_, _) {
          started.complete();
          return gate.future;
        },
      );
      await tester.enterText(
        find.widgetWithText(TextField, '主密码'),
        'race-password',
      );
      await tester.tap(find.widgetWithText(FilledButton, '解锁'));
      await started.future;

      state.lock();
      gate.complete(true);
      await tester.pumpAndSettle();

      expect(repo.locked, true);
      expect(find.widgetWithText(FilledButton, '解锁'), findsOneWidget);
      expect(find.byKey(const Key('host-overview')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'disposing during password verification neither unlocks nor throws',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final started = Completer<void>();
      final gate = Completer<bool>();
      final repo = await lockedRepository(tester, 'race-password');
      await showLockScreen(
        tester,
        repo,
        verifyPassword: (_, _) {
          started.complete();
          return gate.future;
        },
      );
      await tester.enterText(
        find.widgetWithText(TextField, '主密码'),
        'race-password',
      );
      await tester.tap(find.widgetWithText(FilledButton, '解锁'));
      await started.future;

      await tester.pumpWidget(const SizedBox());
      gate.complete(true);
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(repo.locked, true);
    },
  );

  testWidgets(
    'wrong-password verification completing after relock does not surface a stale error',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final started = Completer<void>();
      final gate = Completer<bool>();
      final repo = await lockedRepository(tester, 'race-password');
      final dynamic state = await showLockScreen(
        tester,
        repo,
        verifyPassword: (_, _) {
          started.complete();
          return gate.future;
        },
      );
      await tester.enterText(
        find.widgetWithText(TextField, '主密码'),
        'wrong-password',
      );
      await tester.tap(find.widgetWithText(FilledButton, '解锁'));
      await started.future;

      state.lock();
      await tester.pump();
      gate.complete(false);
      await tester.pumpAndSettle();

      expect(repo.locked, true);
      expect(find.text('主密码不正确或验证失败'), findsNothing);
      expect(find.widgetWithText(FilledButton, '解锁'), findsOneWidget);
      expect(find.byKey(const Key('host-overview')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'wrong-password verification completing after dispose writes nothing',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final started = Completer<void>();
      final gate = Completer<bool>();
      final repo = await lockedRepository(tester, 'race-password');
      await showLockScreen(
        tester,
        repo,
        verifyPassword: (_, _) {
          started.complete();
          return gate.future;
        },
      );
      await tester.enterText(
        find.widgetWithText(TextField, '主密码'),
        'wrong-password',
      );
      await tester.tap(find.widgetWithText(FilledButton, '解锁'));
      await started.future;

      await tester.pumpWidget(const SizedBox());
      gate.complete(false);
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(repo.locked, true);
    },
  );

  testWidgets(
    'active wrong-password verification still reports the password error',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final started = Completer<void>();
      final gate = Completer<bool>();
      final repo = await lockedRepository(tester, 'race-password');
      await showLockScreen(
        tester,
        repo,
        verifyPassword: (_, _) {
          started.complete();
          return gate.future;
        },
      );
      await tester.enterText(
        find.widgetWithText(TextField, '主密码'),
        'wrong-password',
      );
      await tester.tap(find.widgetWithText(FilledButton, '解锁'));
      await started.future;

      gate.complete(false);
      await tester.pumpAndSettle();

      expect(repo.locked, true);
      expect(find.text('主密码不正确或验证失败'), findsOneWidget);
      expect(find.byKey(const Key('host-overview')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a stale concurrent attempt cannot unlock after a newer one starts',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = await lockedRepository(tester, 'race-password');
      final dynamic state = await showLockScreen(tester, repo);

      await tester.runAsync(() async {
        final stale = expectLater(
          state.unlock('race-password'),
          throwsA(isA<StateError>()),
        );
        final newer = expectLater(
          state.unlock('wrong-password'),
          throwsA(isA<StateError>()),
        );
        await Future.wait([stale, newer]);
      });
      await tester.pumpAndSettle();

      expect(repo.locked, true);
      expect(find.widgetWithText(FilledButton, '解锁'), findsOneWidget);
      expect(find.byKey(const Key('host-overview')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'replacing the verifier during verification rejects the stale password',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = await lockedRepository(tester, 'old-password');
      final replacement = (await tester.runAsync(
        () => MasterPassword.create('old-password'),
      ))!;
      final dynamic state = await showLockScreen(tester, repo);

      await tester.runAsync(() async {
        final pending = expectLater(
          state.unlock('old-password'),
          throwsA(isA<StateError>()),
        );
        repo.masterPassword = replacement;
        await pending;
      });
      await tester.pumpAndSettle();

      expect(repo.locked, true);
      expect(find.widgetWithText(FilledButton, '解锁'), findsOneWidget);
      expect(find.byKey(const Key('host-overview')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'OS-only lock without a master password resumes after its own lock/unlock cycle',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 844);
      tester.view.devicePixelRatio = 1;
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      await tester.pumpWidget(localizedTestApp(home: Workbench(repository: repo)));
      final before = repo.epoch;
      await osEvent(tester, 'lock');
      expect(repo.locked, true);
      expect(repo.epoch, greaterThan(before));
      expect(find.text('等待系统解锁'), findsOneWidget);
      await osEvent(tester, 'unlock');
      expect(repo.locked, false);
      expect(find.byKey(const Key('host-overview')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'no-password manual lock cannot invalidate an ongoing OS lock cycle',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 844);
      tester.view.devicePixelRatio = 1;
      final repo = Repository(Directory.systemTemp, Uint8List(32));
      await tester.pumpWidget(localizedTestApp(home: Workbench(repository: repo)));
      final dynamic state = tester.state(find.byType(Workbench));
      final epoch = repo.epoch;
      state.lock();
      await osEvent(tester, 'unlock');
      expect(repo.locked, false);
      expect(repo.epoch, epoch);
      await osEvent(tester, 'lock');
      expect(repo.locked, true);
      final lockedEpoch = repo.epoch;
      state.lock();
      expect(repo.epoch, lockedEpoch);
      await osEvent(tester, 'unlock');
      expect(repo.locked, false);
      expect(find.byKey(const Key('host-overview')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'an OS cycle cannot bypass a manual lock protected by a master password',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = await lockedRepository(tester, 'race-password');
      final dynamic state = await showLockScreen(tester, repo);

      await osEvent(tester, 'lock');
      await osEvent(tester, 'unlock');
      expect(state.locked, true);
      expect(find.widgetWithText(FilledButton, '解锁'), findsOneWidget);
      expect(find.byKey(const Key('host-overview')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
