import 'package:bantaycare/shared/widgets/care_composition.dart';

import 'dart:async';

import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_care_repository.dart';
import 'helpers/demo_app_tester.dart';

final _now = DateTime(2026, 10, 11, 10, 15);

Future<void> _start(WidgetTester tester, FakeCareRepository repository) async {
  await tester.pumpWidget(
    BantayCareApp(repository: repository, clock: () => _now),
  );
  await tester.pumpAndSettle();
  await finishWelcome(tester);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tab(WidgetTester tester, String name) => _tap(
  tester,
  find.descendant(
    of: find.byType(CareFloatingNavigation),
    matching: find.text(name),
  ),
);

Future<void> _restart(
  WidgetTester tester,
  FakeCareRepository repository,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
  await _start(tester, repository);
}

void main() {
  testWidgets('loading is visible and task actions wait for storage', (
    tester,
  ) async {
    final repository = FakeCareRepository()..readGate = Completer<void>();
    await tester.pumpWidget(
      BantayCareApp(repository: repository, clock: () => _now),
    );
    expect(find.text('Loading local demo data…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(CareFloatingNavigation), findsNothing);
    repository.readGate!.complete();
    await tester.pumpAndSettle();
    expect(repository.saves, 1);
    expect(find.byKey(const ValueKey('get-started')), findsOneWidget);
    await finishWelcome(tester);
    expect(find.text('1 of 4 tasks complete'), findsOneWidget);
    expect(repository.saves, 2);
  });

  testWidgets(
    'failed saving is visible, retryable, and restored after restarting',
    (tester) async {
      final repository = FakeCareRepository();
      await _start(tester, repository);
      final before = repository.storedJson;
      repository.failSaves = true;
      await _tap(tester, find.byKey(const ValueKey('complete-drink')));

      expect(find.text('2 of 4 tasks complete'), findsOneWidget);
      expect(
        find.textContaining('Changes could not be saved.'),
        findsOneWidget,
      );
      expect(find.text('Retry save'), findsOneWidget);
      expect(repository.storedJson, before);
      repository.failSaves = false;
      await _tap(tester, find.text('Retry save'));
      expect(find.textContaining('Changes could not be saved.'), findsNothing);
      await _restart(tester, repository);
      expect(find.text('2 of 4 tasks complete'), findsOneWidget);
      expect(
        find.text('Completed by Marco Reyes\n11 Oct 2026, 10:15 AM'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'unreadable data stays blocked through retry and canceled reset',
    (tester) async {
      final repository = FakeCareRepository()..storedJson = '{unreadable';
      await _start(tester, repository);
      expect(find.text('Local data could not be loaded'), findsOneWidget);
      expect(find.textContaining('Saved data is unreadable'), findsOneWidget);
      expect(find.byType(CareFloatingNavigation), findsNothing);
      expect(repository.saves, 0);
      await _tap(tester, find.text('Retry loading'));
      expect(repository.storedJson, '{unreadable');
      expect(repository.saves, 0);
      await _tap(tester, find.byKey(const ValueKey('reset-demo-data')));
      expect(find.text('Reset demo data?'), findsOneWidget);
      await _tap(tester, find.text('Cancel'));
      expect(repository.resets, 0);
      expect(repository.storedJson, '{unreadable');

      await _tap(tester, find.byKey(const ValueKey('reset-demo-data')));
      await _tap(tester, find.byKey(const ValueKey('confirm-reset-demo')));
      expect(find.text('Demo data reset.'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('get-started')).hitTestable(),
        findsOneWidget,
      );
      await finishWelcome(tester);
      expect(find.text('1 of 4 tasks complete'), findsOneWidget);
      expect(repository.resets, 1);
      await _restart(tester, repository);
      expect(find.text('1 of 4 tasks complete'), findsOneWidget);
    },
  );

  testWidgets('reset requires confirmation and persists the fresh demo', (
    tester,
  ) async {
    final repository = FakeCareRepository();
    await _start(tester, repository);
    await _tap(tester, find.byKey(const ValueKey('complete-drink')));
    final saved = repository.storedJson;
    await _tab(tester, 'Care Circle');
    await _tap(tester, find.byKey(const ValueKey('reset-demo-data')));
    await _tap(tester, find.text('Cancel'));
    expect(repository.resets, 0);
    expect(repository.storedJson, saved);
    await _tap(tester, find.byKey(const ValueKey('reset-demo-data')));
    await _tap(tester, find.byKey(const ValueKey('confirm-reset-demo')));
    expect(repository.resets, 1);
    await _tab(tester, 'Today');
    expect(find.text('1 of 4 tasks complete'), findsOneWidget);
    await _restart(tester, repository);
    expect(find.text('1 of 4 tasks complete'), findsOneWidget);
  });

  testWidgets('failed reset is visible and leaves the current tasks intact', (
    tester,
  ) async {
    final repository = FakeCareRepository();
    await _start(tester, repository);
    await _tap(tester, find.byKey(const ValueKey('complete-drink')));
    final saved = repository.storedJson;
    repository.failResets = true;
    await _tab(tester, 'Care Circle');
    await _tap(tester, find.byKey(const ValueKey('reset-demo-data')));
    await _tap(tester, find.byKey(const ValueKey('confirm-reset-demo')));
    expect(
      find.textContaining('Demo data could not be reset.'),
      findsOneWidget,
    );
    expect(repository.storedJson, saved);
    await _tab(tester, 'Today');
    expect(find.text('2 of 4 tasks complete'), findsOneWidget);
  });

  testWidgets('in-flight saves show a local saving indicator', (tester) async {
    final repository = FakeCareRepository();
    await _start(tester, repository);
    repository.saveGate = Completer<void>();
    final button = find.byKey(const ValueKey('complete-drink'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    expect(find.text('Saving locally…'), findsOneWidget);
    repository.saveGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Saving locally…'), findsNothing);
    expect(find.text('2 of 4 tasks complete'), findsOneWidget);
  });
}
