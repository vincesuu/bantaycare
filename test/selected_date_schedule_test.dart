import 'package:bantaycare/shared/widgets/care_composition.dart';
import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/app/care_shell.dart';
import 'package:bantaycare/features/today/widgets/task_card.dart';
import 'package:bantaycare/features/today/widgets/week_strip.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/models/care_models.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_authenticated_backend.dart';

CareTask _task(String id, DateTime at, {bool complete = false}) => CareTask(
  id: id,
  title: id,
  details: '',
  scheduledAt: at,
  assignedCaregiverId: 'recipient',
  completion: complete
      ? CareRecord(caregiverId: 'caregiver', recordedAt: at)
      : null,
);

void _tasks(FakeCloudRepository repository, List<CareTask> tasks) {
  repository.data = CircleData(
    patient: repository.data.patient,
    members: repository.data.members,
    tasks: tasks,
    handovers: [],
  );
}

Future<_ScheduleSession> _start(
  WidgetTester tester,
  FakeCloudRepository repository,
  DateTime Function() clock,
) async {
  repository.joined = true;
  final session = _ScheduleSession(repository, clock);
  addTearDown(session.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: CareShell(session: session),
    ),
  );
  await tester.pumpAndSettle();
  return session;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _control(WidgetTester tester, String key) =>
    _tap(tester, find.byKey(ValueKey(key)));

DateTime _selected(WidgetTester tester) =>
    tester.widget<WeekStrip>(find.byType(WeekStrip)).selectedDate;

List<String> _activities(WidgetTester tester) => tester
    .widgetList<TaskCard>(find.byType(TaskCard))
    .map((card) => card.task.id)
    .toList();

List<String> _overdue(WidgetTester tester) => tester
    .widgetList<ListTile>(
      find.descendant(
        of: find.byKey(const ValueKey('overdue-section')),
        matching: find.byType(ListTile),
      ),
    )
    .map((tile) => (tile.key! as ValueKey<String>).value)
    .toList();

Future<void> _time(WidgetTester tester) async {
  await _control(tester, 'task-time');
  await _tap(tester, find.byTooltip('Switch to text input mode'));
  final fields = find.descendant(
    of: find.byType(TimePickerDialog),
    matching: find.byType(TextFormField),
  );
  await tester.enterText(fields.first, '11');
  await tester.enterText(fields.last, '30');
  await _tap(tester, find.text('OK'));
}

void main() {
  testWidgets(
    'local day includes midnight but excludes both adjacent days, sorted by time',
    (tester) async {
      final now = DateTime(2026, 10, 11, 12);
      final repository = FakeCloudRepository();
      _tasks(repository, [
        _task('late', DateTime(2026, 10, 11, 23, 59, 59, 999)),
        _task('next-midnight', DateTime(2026, 10, 12).toUtc()),
        _task('noon', now),
        _task('previous-end', DateTime(2026, 10, 10, 23, 59, 59, 999).toUtc()),
        _task('morning', DateTime(2026, 10, 11, 9), complete: true),
        _task('midnight', DateTime(2026, 10, 11).toUtc(), complete: true),
      ]);
      await _start(tester, repository, () => now);
      expect(_selected(tester), DateTime(2026, 10, 11));
      expect(_activities(tester), ['midnight', 'morning', 'noon', 'late']);
      expect(_overdue(tester), ['overdue-previous-end']);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('next-pending-task')),
          matching: find.text('noon'),
        ),
        findsOneWidget,
      );
      await _control(tester, 'next-day');
      expect(_activities(tester), ['next-midnight']);
      await _control(tester, 'previous-day');
      expect(_activities(tester), ['midnight', 'morning', 'noon', 'late']);
    },
  );

  for (final (start, next) in [
    (DateTime(2024, 2, 28), DateTime(2024, 2, 29)),
    (DateTime(2024, 2, 29), DateTime(2024, 3, 1)),
    (DateTime(2026, 12, 31), DateTime(2027, 1, 1)),
  ]) {
    testWidgets('day controls preserve calendar dates across $start', (
      tester,
    ) async {
      final repository = FakeCloudRepository();
      _tasks(repository, []);
      await _start(tester, repository, () => start);
      await _control(tester, 'next-day');
      expect(_selected(tester), next);
      expect(find.byKey(const ValueKey('empty-activities')), findsOneWidget);
      await _control(tester, 'previous-day');
      expect(_selected(tester), start);
      expect(_overdue(tester), isEmpty);
      expect(
        find.text('No overdue tasks. Your care plan is up to date.'),
        findsOneWidget,
      );
    });
  }

  testWidgets('Today shortcut reads the current local day after midnight', (
    tester,
  ) async {
    var now = DateTime(2026, 12, 31, 23, 59);
    final repository = FakeCloudRepository();
    _tasks(repository, []);
    await _start(tester, repository, () => now);
    await _control(tester, 'previous-day');
    now = DateTime(2027, 1, 1, 0, 1).toUtc();
    await _control(tester, 'select-today');
    expect(_selected(tester), DateTime(2027, 1, 1));
  });

  testWidgets(
    'overdue is based on now across dates; completion removes it once as the actor',
    (tester) async {
      final now = DateTime(2026, 10, 11, 10, 15);
      final repository = FakeCloudRepository();
      _tasks(repository, [
        _task('future-day', DateTime(2026, 10, 12, 8)),
        _task(
          'earlier-today',
          now.subtract(const Duration(minutes: 1)).toUtc(),
        ),
        _task('due-now', now.toUtc()),
        _task('completed-old', DateTime(2026, 10, 9), complete: true),
        _task('older', DateTime(2026, 10, 10, 9).toUtc()),
        _task('later-today', now.add(const Duration(minutes: 1))),
      ]);
      final session = await _start(tester, repository, () => now);
      expect(_overdue(tester), ['overdue-older', 'overdue-earlier-today']);
      await _control(tester, 'next-day');
      expect(_activities(tester), ['future-day']);
      expect(_overdue(tester), ['overdue-older', 'overdue-earlier-today']);
      await _control(tester, 'overdue-older');
      await _control(tester, 'detail-complete-older');
      await _tap(tester, find.byTooltip('Back'));
      expect(_selected(tester), DateTime(2026, 10, 12));
      expect(_overdue(tester), ['overdue-earlier-today']);
      final completed = session.tasks.firstWhere((task) => task.id == 'older');
      expect(completed.assignedCaregiverId, 'recipient');
      expect(completed.completion!.caregiverId, 'caregiver');
      expect(await session.recordCompletion('older'), isFalse);
      expect(repository.completionCalls, 1);
      await _control(tester, 'previous-day');
      expect(_activities(tester), ['earlier-today', 'due-now', 'later-today']);
    },
  );

  testWidgets(
    'new tasks use the selected date, retain assignment, and survive tab changes',
    (tester) async {
      final now = DateTime(2026, 10, 31, 10, 15);
      final repository = _RecordingRepository();
      final session = await _start(tester, repository, () => now);
      await _control(tester, 'next-day');
      await _control(tester, 'add-task');
      final date = tester.widget<TextFormField>(
        find.byKey(const ValueKey('task-date')),
      );
      expect(date.controller!.text, '1 Nov 2026');
      await tester.enterText(
        find.byKey(const ValueKey('task-title')),
        'Read together',
      );
      await _time(tester);
      await _control(tester, 'task-caregiver');
      await _tap(tester, find.text('Test Recipient').last);
      await _control(tester, 'save-task');
      expect(repository.savedCircleId, 'circle');
      expect(_selected(tester), DateTime(2026, 11, 1));
      expect(_activities(tester), ['new-task']);
      final saved = session.tasks.firstWhere((task) => task.id == 'new-task');
      expect(saved.scheduledAt.toLocal(), DateTime(2026, 11, 1, 11, 30));
      expect(saved.assignedCaregiverId, 'recipient');
      expect(saved.completion, isNull);
      for (final tab in ['Handover', 'Care Circle', 'Today']) {
        await _tap(
          tester,
          find.descendant(
            of: find.byType(CareFloatingNavigation),
            matching: find.text(tab),
          ),
        );
        if (tab == 'Handover') {
          expect(find.text('Read together'), findsOneWidget);
        }
      }
      expect(_selected(tester), DateTime(2026, 11, 1));
      expect(_activities(tester), ['new-task']);
    },
  );

  testWidgets(
    'editing an overdue task keeps its original date while another day is selected',
    (tester) async {
      final now = DateTime(2026, 10, 11, 10, 15);
      final repository = FakeCloudRepository();
      _tasks(repository, [_task('older', DateTime(2026, 10, 10, 9).toUtc())]);
      await _start(tester, repository, () => now);
      await _control(tester, 'next-day');
      await _control(tester, 'overdue-older');
      await _control(tester, 'detail-edit-older');
      final date = tester.widget<TextFormField>(
        find.byKey(const ValueKey('task-date')),
      );
      expect(date.controller!.text, '10 Oct 2026');
      await _tap(tester, find.text('Cancel'));
      await _tap(tester, find.byTooltip('Back'));
      expect(_selected(tester), DateTime(2026, 10, 12));
    },
  );

  testWidgets('overdue details preserve patient completion restrictions', (
    tester,
  ) async {
    final now = DateTime(2026, 10, 11, 10, 15);
    final repository = FakeCloudRepository(userId: 'patient', role: 'patient');
    _tasks(repository, [_task('older', DateTime(2026, 10, 10, 9))]);
    final session = await _start(tester, repository, () => now);
    await _control(tester, 'overdue-older');
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('detail-complete-older')),
          )
          .onPressed,
      isNull,
    );
    expect(await session.recordCompletion('older'), isFalse);
    expect(repository.completionCalls, 0);
  });
}

class _ScheduleSession extends CloudCareSession {
  _ScheduleSession(FakeCloudRepository repository, this.clock)
    : super(
        repository: repository,
        userId: repository.userId,
        circleId: 'circle',
      );
  final DateTime Function() clock;
  @override
  DateTime get date => clock();
}

class _RecordingRepository extends FakeCloudRepository {
  String? savedCircleId;
  @override
  Future<String> saveTask(
    String circleId, {
    String? id,
    required String title,
    required String details,
    required DateTime scheduledAt,
    required String assignedCaregiverId,
  }) async {
    final savedId = await super.saveTask(
      circleId,
      id: id,
      title: title,
      details: details,
      scheduledAt: scheduledAt,
      assignedCaregiverId: assignedCaregiverId,
    );
    savedCircleId = circleId;
    data = CircleData(
      patient: data.patient,
      members: data.members,
      tasks: [
        ...data.tasks,
        CareTask(
          id: savedId,
          title: title,
          details: details,
          scheduledAt: scheduledAt.toUtc(),
          assignedCaregiverId: assignedCaregiverId,
        ),
      ],
      handovers: data.handovers,
    );
    return savedId;
  }
}
