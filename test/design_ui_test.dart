import 'package:bantaycare/shared/widgets/care_composition.dart';

import 'dart:convert';
import 'dart:math' as math;

import 'package:bantaycare/app/design_tokens.dart';
import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/features/today/widgets/task_card.dart';
import 'package:bantaycare/shared/data/care_snapshot.dart';
import 'package:bantaycare/shared/state/care_session.dart';
import 'package:bantaycare/shared/widgets/care_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_care_repository.dart';
import 'helpers/demo_app_tester.dart';

final _now = DateTime(2026, 10, 11, 10, 15);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tab(WidgetTester tester, String label) => _tap(
  tester,
  find.descendant(
    of: find.byType(CareFloatingNavigation),
    matching: find.text(label),
  ),
);

Future<void> _start(
  WidgetTester tester, [
  FakeCareRepository? repository,
]) async {
  await tester.pumpWidget(
    BantayCareApp(
      repository: repository ?? FakeCareRepository(),
      clock: () => _now,
    ),
  );
  await tester.pumpAndSettle();
  await finishWelcome(tester);
}

void main() {
  test('text and semantic status color pairs meet WCAG AA contrast', () {
    final pairs = [
      (CareTokens.navy, CareTokens.mint),
      (CareTokens.navy, CareTokens.background),
      (Colors.white, CareTokens.navy),
      (CareTokens.muted, Colors.white),
      (CareTokens.muted, CareTokens.mint),
      (Colors.white, CareTokens.teal),
      (CareTokens.teal, Colors.white),
      (Colors.white, CareTokens.deepTeal),
      for (final tone in CareTone.values) (tone.foreground, tone.background),
    ];
    for (final (foreground, background) in pairs) {
      final first = foreground.computeLuminance();
      final second = background.computeLuminance();
      final ratio =
          (math.max(first, second) + .05) / (math.min(first, second) + .05);
      expect(
        ratio,
        greaterThanOrEqualTo(4.5),
        reason: '$foreground on $background',
      );
    }
  });

  testWidgets(
    'upcoming activity opens details and live completion advances the activity',
    (tester) async {
      await _start(tester);
      final featured = find.byKey(const ValueKey('next-pending-task'));
      expect(
        find.descendant(of: featured, matching: find.text('Help set up lunch')),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(const ValueKey('view-next-task')));
      expect(find.text('Task details'), findsOneWidget);
      expect(find.text('Help set up lunch'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('detail-complete-lunch')));
      expect(find.byKey(const ValueKey('detail-complete-lunch')), findsNothing);
      await _tap(tester, find.byTooltip('Back'));
      final cards = tester
          .widgetList<TaskCard>(find.byType(TaskCard))
          .map((card) => card.task.id);
      expect(cards, ['comfort', 'drink', 'lunch', 'call']);
      expect(
        find.descendant(of: featured, matching: find.text('Family video call')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('complete-lunch')), findsNothing);
    },
  );

  testWidgets(
    'older unacknowledged records stay prominent when the latest is acknowledged',
    (tester) async {
      final repository = FakeCareRepository();
      final session = CareSession(repository: repository, clock: () => _now);
      await session.load();
      final latest = session.createHandover(
        note: 'A newer handover already read.',
        receivingCaregiverId: 'ana',
      );
      session.selectCaregiver('ana');
      session.acknowledgeHandover(latest.id);
      session.selectCaregiver('marco');
      await session.savePendingChanges();
      session.dispose();
      await _start(tester, repository);
      await _tab(tester, 'Handover');
      expect(find.text('Needs your review (1)'), findsOneWidget);
      expect(find.byKey(const ValueKey('acknowledge-handover')), findsNothing);
      await _tap(
        tester,
        find.byKey(const ValueKey('open-handover-handover-demo')),
      );
      expect(find.text('From Ana Santos to Marco Reyes'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('acknowledge-handover')),
            )
            .onPressed,
        isNotNull,
      );
      await _tap(tester, find.byKey(const ValueKey('acknowledge-handover')));
      await _tap(tester, find.byTooltip('Back'));
      expect(find.text('All handovers acknowledged'), findsOneWidget);
      expect(
        (await repository.load())!.tasks.where((task) => !task.isComplete),
        hasLength(3),
      );
    },
  );

  testWidgets('empty schedules show a useful state with a working add action', (
    tester,
  ) async {
    final document = CareSnapshot.demo(_now).toJson()..['tasks'] = [];
    final repository = FakeCareRepository()..storedJson = jsonEncode(document);
    await _start(tester, repository);
    expect(find.text('No tasks yet'), findsOneWidget);
    expect(find.byKey(const ValueKey('next-pending-task')), findsNothing);
    await _tap(tester, find.byKey(const ValueKey('add-task')));
    expect(find.byKey(const ValueKey('task-title')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion skips page and navigation transitions', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _start(tester);
    expect(
      tester
          .widget<CareFloatingNavigation>(find.byType(CareFloatingNavigation))
          .animationDuration,
      Duration.zero,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('add-task')));
    await tester.tap(find.byKey(const ValueKey('add-task')));
    await tester.pump();
    final form = tester.element(find.byKey(const ValueKey('task-title')));
    expect(ModalRoute.of(form)!.animation!.value, 1);
    expect(ModalRoute.of(form)!.transitionDuration, Duration.zero);
    expect(CareMotion.duration(form), Duration.zero);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    '320dp screens at 200% text keep actions reachable with 48dp targets',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _start(tester);
      final add = find.byKey(const ValueKey('add-task'));
      expect(tester.getSize(add).height, greaterThanOrEqualTo(48));
      await _tap(tester, add);
      await _tap(tester, find.byKey(const ValueKey('save-task')));
      expect(find.text('Enter a task title.'), findsOneWidget);
      await _tap(tester, find.text('Cancel'));
      await _tab(tester, 'Handover');
      await _tap(tester, find.byKey(const ValueKey('create-handover')));
      await _tap(tester, find.byKey(const ValueKey('submit-handover')));
      expect(find.text('Enter a handover note.'), findsOneWidget);
      await _tap(tester, find.text('Cancel'));
      await _tab(tester, 'Care Circle');
      final picker = find.byType(DropdownButtonFormField<String>);
      await _tap(tester, picker);
      await _tap(tester, find.text('Ana Santos').last);
      expect(find.byKey(const ValueKey('caregiver-ana')), findsOneWidget);
      final activeCard = find.byKey(const ValueKey('caregiver-card-ana'));
      expect(
        find.descendant(
          of: activeCard,
          matching: find.text('Active demo profile'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: activeCard, matching: find.text('AS')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('caregiver-card-marco')),
          matching: find.text('MR'),
        ),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(const ValueKey('reset-demo-data')));
      await _tap(tester, find.text('Cancel'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'save errors remain readable and retryable on small screens with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repository = FakeCareRepository();
      await _start(tester, repository);
      repository.failSaves = true;
      await _tap(tester, find.byKey(const ValueKey('complete-drink')));
      expect(
        find.textContaining('Changes could not be saved.'),
        findsOneWidget,
      );
      expect(find.byType(CareFloatingNavigation), findsOneWidget);
      repository.failSaves = false;
      await _tap(tester, find.text('Retry save'));
      expect(find.textContaining('Changes could not be saved.'), findsNothing);
      expect(
        (await repository.load())!.tasks
            .firstWhere((task) => task.id == 'drink')
            .isComplete,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'visible controls meet Android touch target and label guidelines',
    (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await _start(tester);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await _tab(tester, 'Handover');
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await _tab(tester, 'Care Circle');
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        handle.dispose();
      }
    },
  );
}
