import 'package:bantaycare/shared/widgets/care_composition.dart';

import 'dart:async';
import 'dart:convert';

import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/shared/data/care_snapshot.dart';
import 'package:bantaycare/shared/state/care_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_care_repository.dart';

final _now = DateTime(2026, 10, 11, 10, 15);

Future<void> _start(WidgetTester tester, FakeCareRepository repository) async {
  await tester.pumpWidget(
    BantayCareApp(clock: () => _now, repository: repository),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('first launch saves welcome completion and restart skips it', (
    tester,
  ) async {
    final repository = FakeCareRepository();
    await _start(tester, repository);
    expect(find.text('Care together.\nEvery day.'), findsOneWidget);
    expect(find.byType(CareFloatingNavigation), findsNothing);
    expect((await repository.load())!.onboardingCompleted, isFalse);
    expect((await repository.load())!.tasks, hasLength(4));
    await _tap(tester, find.byKey(const ValueKey('get-started')));
    expect(find.byType(CareFloatingNavigation), findsOneWidget);
    expect((await repository.load())!.onboardingCompleted, isTrue);
    final saved = repository.storedJson;
    await tester.pumpWidget(const SizedBox.shrink());
    await _start(tester, repository);
    expect(find.byKey(const ValueKey('get-started')), findsNothing);
    expect(find.byType(CareFloatingNavigation), findsOneWidget);
    expect(repository.storedJson, saved);
  });

  testWidgets('welcome remains retryable after a save failure', (tester) async {
    final repository = FakeCareRepository();
    await _start(tester, repository);
    final saved = repository.storedJson;
    repository.failSaves = true;
    await _tap(tester, find.byKey(const ValueKey('get-started')));
    expect(
      find.textContaining('Could not save your welcome preference'),
      findsOneWidget,
    );
    expect(find.byType(CareFloatingNavigation), findsNothing);
    expect(repository.storedJson, saved);
    repository.failSaves = false;
    await _tap(tester, find.byKey(const ValueKey('get-started')));
    expect(find.byType(CareFloatingNavigation), findsOneWidget);
    expect((await repository.load())!.onboardingCompleted, isTrue);
  });

  testWidgets(
    'Get started waits for storage and prevents repeated submission',
    (tester) async {
      final repository = FakeCareRepository();
      await _start(tester, repository);
      repository.saveGate = Completer<void>();
      final button = find.byKey(const ValueKey('get-started'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(find.text('Saving…'), findsOneWidget);
      expect(find.byType(CareFloatingNavigation), findsNothing);
      expect(repository.saves, 2);
      repository.saveGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CareFloatingNavigation), findsOneWidget);
    },
  );

  test(
    'version 2 migration preserves all care fields and skips welcome',
    () async {
      final originalSession = CareSession(
        repository: FakeCareRepository(),
        clock: () => _now,
      );
      await originalSession.load();
      originalSession.completeTask('drink');
      originalSession.acknowledgeHandover();
      originalSession.createHandover(
        note: 'A saved handover.',
        receivingCaregiverId: 'ana',
      );
      originalSession.selectCaregiver('ana');
      originalSession.acknowledgeHandover();
      await originalSession.savePendingChanges();
      final original = (await originalSession.repository.load())!.toJson()
        ..['version'] = 2
        ..remove('onboardingCompleted');
      originalSession.dispose();
      final repository = FakeCareRepository()
        ..storedJson = jsonEncode(original);
      final session = CareSession(
        repository: repository,
        clock: () => DateTime(2027),
      );
      await session.load();
      await session.savePendingChanges();
      expect(session.onboardingCompleted, isTrue);
      final migrated =
          jsonDecode(repository.storedJson!) as Map<String, dynamic>;
      expect(migrated['version'], 3);
      expect(migrated['onboardingCompleted'], isTrue);
      for (final key in original.keys.where((key) => key != 'version')) {
        expect(migrated[key], original[key], reason: 'Preserve $key');
      }
      final saves = repository.saves;
      session.dispose();
      final restored = CareSession(repository: repository);
      await restored.load();
      expect(restored.onboardingCompleted, isTrue);
      expect(repository.saves, saves);
      restored.dispose();
    },
  );

  test('missing or invalid version 3 welcome state is unreadable', () {
    for (final invalid in [null, 'true', 1]) {
      final document = CareSnapshot.demo(_now).toJson()
        ..['onboardingCompleted'] = invalid;
      expect(() => CareSnapshot.fromJson(document), throwsFormatException);
    }
    final missing = CareSnapshot.demo(_now).toJson()
      ..remove('onboardingCompleted');
    expect(() => CareSnapshot.fromJson(missing), throwsFormatException);
  });

  test(
    'reset preserves completed onboarding while replacing demo records',
    () async {
      final repository = FakeCareRepository();
      final session = CareSession(repository: repository, clock: () => _now);
      await session.load();
      await session.completeOnboarding();
      session.completeTask('drink');
      await session.savePendingChanges();
      expect(await session.resetDemoData(), isTrue);
      expect(session.onboardingCompleted, isTrue);
      expect(session.completedTaskCount, 1);
      expect((await repository.load())!.onboardingCompleted, isTrue);
      session.dispose();
    },
  );

  testWidgets('welcome is accessible at large text and supports safe areas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 32, bottom: 24);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final handle = tester.ensureSemantics();
    try {
      await _start(tester, FakeCareRepository());
      final button = find.byKey(const ValueKey('get-started'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      expect(tester.getRect(button).bottom, lessThanOrEqualTo(616));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      expect(tester.takeException(), isNull);
      await _tap(tester, button);
      expect(find.byType(CareFloatingNavigation), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      handle.dispose();
    }
  });
}
