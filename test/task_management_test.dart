import 'package:bantaycare/shared/widgets/care_composition.dart';
import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/features/today/widgets/task_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_care_repository.dart';
import 'helpers/demo_app_tester.dart';

final _demoTime = DateTime(2026, 10, 11, 10, 15);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await _tap(
    tester,
    find.descendant(
      of: find.byType(CareFloatingNavigation),
      matching: find.text(label),
    ),
  );
}

Future<void> _chooseDate(WidgetTester tester, String day) async {
  await _tap(tester, find.byKey(const ValueKey('task-date')));
  await tester.tap(
    find.descendant(
      of: find.byType(DatePickerDialog),
      matching: find.text(day),
    ),
  );
  await _tap(tester, find.text('OK'));
}

Future<void> _chooseTime(
  WidgetTester tester, {
  String hour = '11',
  String minute = '30',
}) async {
  await _tap(tester, find.byKey(const ValueKey('task-time')));
  await tester.tap(find.byTooltip('Switch to text input mode'));
  await tester.pumpAndSettle();
  final inputs = find.descendant(
    of: find.byType(TimePickerDialog),
    matching: find.byType(TextFormField),
  );
  await tester.enterText(inputs.first, hour);
  await tester.enterText(inputs.last, minute);
  await _tap(tester, find.text('OK'));
}

Future<void> _assign(WidgetTester tester, String caregiver) async {
  await _tap(tester, find.byKey(const ValueKey('task-caregiver')));
  await tester.tap(find.text(caregiver).last);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) =>
    _tap(tester, find.byKey(const ValueKey('save-task')));

Finder _taskCard(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(TaskCard));

Future<void> _addReadingTask(WidgetTester tester) async {
  await _tap(tester, find.byKey(const ValueKey('add-task')));
  await tester.enterText(
    find.byKey(const ValueKey('task-title')),
    '  Read together  ',
  );
  await _chooseDate(tester, '12');
  await _chooseTime(tester);
  await _assign(tester, 'Ana Santos');
  await _save(tester);
}

void main() {
  testWidgets(
    'add form validates every required field and rejects whitespace',
    (tester) async {
      await tester.pumpWidget(
        BantayCareApp(clock: () => _demoTime, repository: FakeCareRepository()),
      );
      await tester.pumpAndSettle();
      await finishWelcome(tester);
      await _tap(tester, find.byKey(const ValueKey('add-task')));
      await _save(tester);

      expect(find.text('Enter a task title.'), findsOneWidget);
      expect(find.text('11 Oct 2026'), findsOneWidget);
      expect(find.text('Choose a scheduled date.'), findsNothing);
      expect(find.text('Choose a scheduled time.'), findsOneWidget);
      expect(find.text('Choose an assigned caregiver.'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('task-title')), '   ');
      await _save(tester);
      expect(find.text('Enter a task title.'), findsOneWidget);

      await _tap(tester, find.text('Cancel'));
      expect(find.text('1 of 4 tasks complete'), findsOneWidget);
      await _openTab(tester, 'Handover');
      expect(find.text('Pending tasks (3)'), findsOneWidget);
    },
  );

  testWidgets('adds a task without instructions and shares it across tabs', (
    tester,
  ) async {
    await tester.pumpWidget(
      BantayCareApp(clock: () => _demoTime, repository: FakeCareRepository()),
    );
    await tester.pumpAndSettle();
    await finishWelcome(tester);
    await _addReadingTask(tester);

    expect(find.text('1 of 5 tasks complete'), findsOneWidget);
    expect(find.text('Read together'), findsOneWidget);
    expect(
      find.descendant(
        of: _taskCard('Read together'),
        matching: find.text('11:30'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _taskCard('Read together'),
        matching: find.text('Ana Santos'),
      ),
      findsOneWidget,
    );

    await _openTab(tester, 'Handover');
    expect(find.text('Pending tasks (4)'), findsOneWidget);
    expect(find.text('Read together'), findsOneWidget);
    expect(
      find.text('12 Oct 2026, 11:30 AM · Pending\nAssigned to Ana Santos'),
      findsOneWidget,
    );
    await _openTab(tester, 'Care Circle');
    await _openTab(tester, 'Today');
    expect(find.text('Read together'), findsOneWidget);
    expect(find.text('1 of 5 tasks complete'), findsOneWidget);
  });

  testWidgets('edits all pending task fields and discards canceled changes', (
    tester,
  ) async {
    await tester.pumpWidget(
      BantayCareApp(clock: () => _demoTime, repository: FakeCareRepository()),
    );
    await tester.pumpAndSettle();
    await finishWelcome(tester);
    await _tap(tester, find.byKey(const ValueKey('edit-drink')));
    expect(find.text('Offer a drink'), findsOneWidget);
    expect(find.text('11 Oct 2026'), findsOneWidget);
    expect(find.text('9:00 AM'), findsOneWidget);
    expect(find.text('Marco Reyes'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('task-title')),
      'Offer warm tea',
    );
    await tester.enterText(
      find.byKey(const ValueKey('task-instructions')),
      'Ask about preference.',
    );
    await _chooseDate(tester, '12');
    await _chooseTime(tester, hour: '9', minute: '05');
    await _assign(tester, 'Ana Santos');
    await _save(tester);

    expect(find.text('Offer a drink'), findsNothing);
    expect(find.text('Offer warm tea'), findsOneWidget);
    expect(find.text('9:05'), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('details-drink')));
    expect(find.text('Ask about preference.'), findsOneWidget);
    expect(find.text('12 Oct 2026, 9:05 AM'), findsOneWidget);
    await _tap(tester, find.byTooltip('Back'));
    expect(
      find.descendant(
        of: _taskCard('Offer warm tea'),
        matching: find.text('Pending'),
      ),
      findsOneWidget,
    );
    expect(find.text('1 of 4 tasks complete'), findsOneWidget);

    await _openTab(tester, 'Handover');
    expect(find.text('Pending tasks (3)'), findsOneWidget);
    expect(find.text('Offer a drink'), findsNothing);
    expect(find.text('Offer warm tea'), findsOneWidget);
    expect(
      find.text(
        '12 Oct 2026, 9:05 AM · Pending\n'
        'Assigned to Ana Santos\nAsk about preference.',
      ),
      findsOneWidget,
    );

    await _openTab(tester, 'Today');
    await _tap(tester, find.byKey(const ValueKey('edit-drink')));
    expect(find.text('12 Oct 2026'), findsOneWidget);
    expect(find.text('9:05 AM'), findsOneWidget);
    expect(find.text('Ana Santos'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('task-title')),
      'Unsaved draft',
    );
    await _tap(tester, find.text('Cancel'));
    expect(find.text('Unsaved draft'), findsNothing);
    expect(find.text('Offer warm tea'), findsOneWidget);
  });

  testWidgets(
    'a new task completes once as the active caregiver, not its assignee',
    (tester) async {
      var now = _demoTime;
      await tester.pumpWidget(
        BantayCareApp(clock: () => now, repository: FakeCareRepository()),
      );
      await tester.pumpAndSettle();
      await finishWelcome(tester);
      await _addReadingTask(tester);
      now = now.add(const Duration(hours: 1));
      final complete = find.descendant(
        of: _taskCard('Read together'),
        matching: find.byKey(const ValueKey('complete-task-1')),
      );
      await tester.ensureVisible(complete);
      await tester.pumpAndSettle();
      await tester.tap(complete);
      now = now.add(const Duration(minutes: 20));
      await tester.tap(complete);
      await tester.pumpAndSettle();

      expect(find.text('2 of 5 tasks complete'), findsOneWidget);
      expect(
        find.text('Completed by Marco Reyes\n11 Oct 2026, 11:15 AM'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: _taskCard('Read together'),
          matching: find.text('Ana Santos'),
        ),
        findsOneWidget,
      );
      expect(complete, findsNothing);
      expect(
        find.descendant(
          of: _taskCard('Read together'),
          matching: find.byKey(const ValueKey('edit-task-1')),
        ),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('edit-comfort')), findsNothing);

      await _openTab(tester, 'Handover');
      expect(find.text('Pending tasks (3)'), findsOneWidget);
      expect(find.text('Read together'), findsNothing);
      expect(find.text('Awaiting acknowledgment'), findsWidgets);
      await _openTab(tester, 'Today');
      expect(
        find.text('Completed by Marco Reyes\n11 Oct 2026, 11:15 AM'),
        findsOneWidget,
      );
    },
  );

  testWidgets('the add form supports a narrow screen and larger text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      BantayCareApp(clock: () => _demoTime, repository: FakeCareRepository()),
    );
    await tester.pumpAndSettle();
    await finishWelcome(tester);
    await _tap(tester, find.byKey(const ValueKey('add-task')));
    await _save(tester);
    expect(find.text('Enter a task title.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('task-title')),
      'Read a favorite book together',
    );
    await _chooseDate(tester, '12');
    await _chooseTime(tester);
    await _assign(tester, 'Ana Santos');
    await _save(tester);
    expect(find.text('Read a favorite book together'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
