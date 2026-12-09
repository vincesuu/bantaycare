import 'package:bantaycare/shared/widgets/care_composition.dart';
import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/features/today/widgets/task_card.dart';
import 'package:bantaycare/shared/state/care_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/demo_app_tester.dart';
import 'helpers/fake_care_repository.dart';

final _now = DateTime(2026, 10, 11, 10, 15);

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

List<String> _visibleActivities(WidgetTester tester) => tester
    .widgetList<TaskCard>(find.byType(TaskCard))
    .map((card) => card.task.title)
    .toList();

Future<FakeCareRepository> _repository() async {
  final repository = FakeCareRepository();
  final session = CareSession(repository: repository, clock: () => _now);
  await session.load();
  session.addTask(
    title: 'Yesterday check-in',
    scheduledAt: DateTime(2026, 10, 10, 8),
    assignedCaregiverId: 'ana',
  );
  session.addTask(
    title: 'Tomorrow reading',
    scheduledAt: DateTime(2026, 10, 12, 11),
    assignedCaregiverId: 'marco',
  );
  session.addTask(
    title: 'Local midnight activity',
    scheduledAt: DateTime(2026, 10, 12, 0, 30).toUtc(),
    assignedCaregiverId: 'ana',
  );
  await session.savePendingChanges();
  session.dispose();
  return repository;
}

Future<void> _start(WidgetTester tester, FakeCareRepository repository) async {
  await tester.pumpWidget(
    BantayCareApp(clock: () => _now, repository: repository),
  );
  await tester.pumpAndSettle();
  await finishWelcome(tester);
}

void main() {
  testWidgets(
    'selected day stays visible in a horizontally scrolling large-text week',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _start(tester, await _repository());
      final sunday = find.byKey(const ValueKey('day-2026-10-11'));
      expect(tester.getRect(sunday).left, greaterThanOrEqualTo(16));
      expect(tester.getRect(sunday).right, lessThanOrEqualTo(304));
      await _tap(tester, sunday);
      expect(_visibleActivities(tester), hasLength(4));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'week selection filters activities by local calendar date in time order',
    (tester) async {
      await _start(tester, await _repository());
      expect(_visibleActivities(tester), [
        'Morning comfort check',
        'Offer a drink',
        'Help set up lunch',
        'Family video call',
      ]);
      await _tap(tester, find.byKey(const ValueKey('day-2026-10-10')));
      expect(_visibleActivities(tester), ['Yesterday check-in']);
      expect(find.text('Overdue'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('next-day')));
      await _tap(tester, find.byKey(const ValueKey('next-day')));
      expect(_visibleActivities(tester), [
        'Local midnight activity',
        'Tomorrow reading',
      ]);
      expect(find.text('Overdue'), findsNothing);
      await _tab(tester, 'Care Circle');
      await _tab(tester, 'Today');
      expect(_visibleActivities(tester), [
        'Local midnight activity',
        'Tomorrow reading',
      ]);
      await _tap(tester, find.byKey(const ValueKey('select-today')));
      expect(_visibleActivities(tester), hasLength(4));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'day controls cross weeks and empty dates keep a working add action',
    (tester) async {
      await _start(tester, await _repository());
      await _tap(tester, find.byKey(const ValueKey('next-day')));
      await _tap(tester, find.byKey(const ValueKey('next-day')));
      expect(_visibleActivities(tester), isEmpty);
      expect(find.byKey(const ValueKey('empty-activities')), findsOneWidget);
      expect(find.textContaining('13 Oct 2026. Add a task'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('previous-day')));
      expect(_visibleActivities(tester), hasLength(2));
      await _tap(tester, find.byKey(const ValueKey('previous-day')));
      expect(_visibleActivities(tester), hasLength(4));
      await _tap(tester, find.byKey(const ValueKey('day-2026-10-09')));
      expect(_visibleActivities(tester), isEmpty);
      await _tap(tester, find.byKey(const ValueKey('add-task')));
      expect(find.text('Add task'), findsOneWidget);
      await _tap(tester, find.text('Cancel'));
      expect(_visibleActivities(tester), isEmpty);
    },
  );

  testWidgets('date picker selects an activity date outside the visible week', (
    tester,
  ) async {
    await _start(tester, await _repository());
    await _tap(tester, find.byKey(const ValueKey('select-activity-date')));
    await _tap(
      tester,
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.text('12'),
      ),
    );
    await _tap(tester, find.text('OK'));
    expect(_visibleActivities(tester), [
      'Local midnight activity',
      'Tomorrow reading',
    ]);
    expect(find.byKey(const ValueKey('day-2026-10-12')), findsOneWidget);
  });

  testWidgets(
    'overdue panel opens details and completes care independently of the selected date and handover',
    (tester) async {
      final repository = await _repository();
      await _start(tester, repository);
      expect(find.text('2 overdue tasks · View'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('view-overdue')));
      expect(_visibleActivities(tester), hasLength(4));
      await _tap(tester, find.byKey(const ValueKey('overdue-task-1')));
      expect(find.text('Task details'), findsOneWidget);
      expect(find.text('No additional instructions.'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('detail-complete-task-1')));
      expect(find.text('Complete'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('detail-complete-task-1')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('detail-edit-task-1')), findsNothing);
      await _tap(tester, find.byTooltip('Back'));
      expect(find.byKey(const ValueKey('overdue-task-1')), findsNothing);
      await _tap(tester, find.byKey(const ValueKey('previous-day')));
      expect(_visibleActivities(tester), ['Yesterday check-in']);
      final saved = (await repository.load())!;
      final task = saved.tasks.firstWhere((task) => task.id == 'task-1');
      expect(task.completion!.caregiverId, 'marco');
      expect(task.completion!.recordedAt, _now);
      expect(saved.handovers.single.acknowledgment, isNull);
      await _tab(tester, 'Handover');
      expect(find.text('Pending tasks (5)'), findsOneWidget);
      expect(find.text('Yesterday check-in'), findsNothing);
      expect(find.text('Tomorrow reading'), findsOneWidget);
      await _tab(tester, 'Today');
      expect(find.text('1 overdue task · View'), findsOneWidget);
      expect(_visibleActivities(tester), ['Yesterday check-in']);
    },
  );

  testWidgets('photo care banner opens the functional handover destination', (
    tester,
  ) async {
    await _start(tester, await _repository());
    await _tap(tester, find.text('Open handover'));
    expect(
      tester
          .widget<CareFloatingNavigation>(find.byType(CareFloatingNavigation))
          .selectedIndex,
      1,
    );
    expect(find.text('Awaiting acknowledgment'), findsWidgets);
  });
}
