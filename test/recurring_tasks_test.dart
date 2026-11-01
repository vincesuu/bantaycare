import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/app/care_shell.dart';
import 'package:bantaycare/features/today/recurring_tasks_page.dart';
import 'package:bantaycare/features/today/task_detail_page.dart';
import 'package:bantaycare/features/today/task_editor_page.dart';
import 'package:bantaycare/features/handover/handover_detail_page.dart';
import 'package:bantaycare/features/reminders/reminder_aware_cache.dart';
import 'package:bantaycare/features/reminders/reminder_controller.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/data/connection_failure.dart';
import 'package:bantaycare/shared/data/offline_care_cache.dart';
import 'package:bantaycare/shared/data/supabase_care_repository.dart';
import 'package:bantaycare/shared/models/care_models.dart';
import 'package:bantaycare/shared/models/task_recurrence.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_authenticated_backend.dart';
import 'helpers/fake_offline_cache.dart';
import 'helpers/fake_reminder_repository.dart';

final now = DateTime(2030, 1, 7, 8);
const rule = TaskRecurrence(
  id: 'rule',
  title: 'Read together',
  repeatKind: 'daily',
  weekdays: [],
  startDate: '2030-01-06',
  localTime: '09:00:00',
  timeZone: 'Asia/Manila',
  endDate: null,
  assignedCaregiverId: 'caregiver',
  generatedThrough: '2030-02-11',
);
RecurringTaskInput input({String? recipient}) => RecurringTaskInput(
  title: 'Read together',
  details: 'Original instructions',
  repeatKind: 'daily',
  weekdays: [],
  startDate: '2030-01-07',
  localTime: '09:00:00',
  timeZone: 'Asia/Manila',
  endDate: '2030-01-10',
  assignedCaregiverId: recipient ?? 'caregiver',
);
CareTask occurrence(String id, int day, {bool completed = false}) => CareTask(
  id: id,
  title: 'Read together',
  details: 'Original instructions',
  scheduledAt: DateTime(2030, 1, day, 9),
  assignedCaregiverId: 'caregiver',
  recurrenceId: 'rule',
  occurrenceDate: '2030-01-${day.toString().padLeft(2, '0')}',
  completion: completed
      ? CareRecord(caregiverId: 'caregiver', recordedAt: now)
      : null,
);

class _Backend extends FakeCloudRepository {
  _Backend() {
    joined = true;
    data = CircleData(
      patient: data.patient,
      members: data.members,
      tasks: [
        occurrence('old', 6),
        occurrence('next', 7),
        occurrence('later', 8),
      ],
      recurrences: [rule],
      handovers: [],
    );
  }
  bool offline = false;
  int creates = 0;
  int stops = 0;
  RecurringTaskInput? submitted;
  @override
  Future<CircleData> readCircle(String circleId) {
    if (offline) throw const CloudConnectionFailure();
    return super.readCircle(circleId);
  }

  @override
  Future<String> createRecurringTask(
    String circleId,
    RecurringTaskInput input,
  ) async {
    creates++;
    if (failWrite) {
      throw const CloudRuleFailure('Test server rejected the schedule.');
    }
    submitted = input;
    data = CircleData(
      patient: data.patient,
      members: data.members,
      tasks: data.tasks,
      handovers: data.handovers,
      recurrences: [
        TaskRecurrence(
          id: 'new-rule',
          title: input.title,
          repeatKind: input.repeatKind,
          weekdays: input.weekdays,
          startDate: input.startDate,
          localTime: input.localTime,
          timeZone: input.timeZone,
          endDate: input.endDate,
          assignedCaregiverId: input.assignedCaregiverId,
        ),
        ...data.recurrences,
      ],
    );
    return 'new-rule';
  }

  @override
  Future<void> stopRecurringTask(String circleId, String recurrenceId) async {
    stops++;
    if (failWrite) throw const CloudRuleFailure('Test stop rejected.');
    data = CircleData(
      patient: data.patient,
      members: data.members,
      handovers: data.handovers,
      tasks: data.tasks
          .where(
            (t) =>
                t.recurrenceId != recurrenceId ||
                t.isComplete ||
                !t.scheduledAt.isAfter(now),
          )
          .toList(),
      recurrences: [
        for (final r in data.recurrences)
          TaskRecurrence(
            id: r.id,
            title: r.title,
            repeatKind: r.repeatKind,
            weekdays: r.weekdays,
            startDate: r.startDate,
            localTime: r.localTime,
            timeZone: r.timeZone,
            endDate: r.endDate,
            assignedCaregiverId: r.assignedCaregiverId,
            stopped: r.id == recurrenceId
                ? CareRecord(caregiverId: userId, recordedAt: now)
                : r.stopped,
          ),
      ],
    );
  }

  @override
  Future<String> saveTask(
    String circleId, {
    String? id,
    required String title,
    required String details,
    required DateTime scheduledAt,
    required String assignedCaregiverId,
  }) async {
    data = CircleData(
      patient: data.patient,
      members: data.members,
      recurrences: data.recurrences,
      handovers: data.handovers,
      tasks: [
        for (final t in data.tasks)
          if (t.id == id)
            CareTask(
              id: t.id,
              title: title,
              details: details,
              scheduledAt: scheduledAt,
              assignedCaregiverId: assignedCaregiverId,
              recurrenceId: t.recurrenceId,
              occurrenceDate: t.occurrenceDate,
            )
          else
            t,
      ],
    );
    return id!;
  }
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder key(String value) => find.byKey(ValueKey(value));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Backend backend;
  late CloudCareSession session;
  setUp(() {
    backend = _Backend();
    session = CloudCareSession(
      repository: backend,
      userId: 'caregiver',
      circleId: 'circle',
      clock: () => now,
    );
  });
  tearDown(() => session.dispose());
  Future<void> show(WidgetTester tester, Widget page) async {
    await session.load();
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: page));
    await tester.pumpAndSettle();
  }

  Future<void> chooseRepeat(WidgetTester tester, String label) async {
    await tap(tester, key('task-repeat'));
    await tap(tester, find.text(label).last);
  }

  Future<void> validFields(WidgetTester tester) async {
    await tap(tester, key('task-title'));
    await tester.enterText(key('task-title'), 'Evening care');
    await tap(tester, key('task-time'));
    await tap(tester, find.byTooltip('Switch to text input mode'));
    final fields = find.descendant(
      of: find.byType(TimePickerDialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(fields.first, '11');
    await tester.enterText(fields.last, '30');
    await tap(tester, find.text('OK'));
    await tester.ensureVisible(key('task-time-zone'));
    await tester.enterText(key('task-time-zone'), 'Asia/Manila');
    await tap(tester, key('task-caregiver'));
    await tap(tester, find.text('Test Caregiver').last);
  }

  testWidgets(
    'new recurring form validates weekdays and zone, preserving selected calendar date',
    (tester) async {
      await show(
        tester,
        TaskEditorPage(session: session, initialDate: DateTime(2030, 1, 8)),
      );
      await chooseRepeat(tester, 'Selected weekdays');
      await validFields(tester);
      await tester.enterText(key('task-time-zone'), 'Wrong/Zone');
      await tap(tester, key('save-task'));
      expect(find.text('Select at least one weekday.'), findsOneWidget);
      expect(
        find.textContaining('Enter a valid IANA time zone'),
        findsOneWidget,
      );
      expect(backend.creates, 0);
      await tap(tester, key('repeat-day-1'));
      await tester.ensureVisible(key('task-time-zone'));
      await tester.enterText(key('task-time-zone'), 'Asia/Manila');
      await tap(tester, key('save-task'));
      expect(backend.submitted!.startDate, '2030-01-08');
      expect(backend.submitted!.localTime, '11:30:00');
      expect(backend.submitted!.timeZone, 'Asia/Manila');
      expect(backend.submitted!.weekdays, [1]);
      expect(backend.submitted!.assignedCaregiverId, 'caregiver');
    },
  );

  testWidgets('optional end date cannot precede start date', (tester) async {
    await show(
      tester,
      TaskEditorPage(session: session, initialDate: DateTime(2030, 1, 8)),
    );
    await chooseRepeat(tester, 'Daily');
    await validFields(tester);
    await tap(tester, key('task-end-date'));
    await tap(tester, find.byTooltip('Switch to input'));
    final dateInput = find.descendant(
      of: find.byType(DatePickerDialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(dateInput, '01/07/2030');
    await tap(tester, find.text('OK'));
    await tap(tester, key('save-task'));
    expect(
      find.text('End date must be on or after the start date.'),
      findsOneWidget,
    );
    expect(backend.creates, 0);
    await tap(tester, find.text('Remove end date'));
    await tap(tester, key('save-task'));
    expect(backend.submitted!.endDate, isNull);
    expect(backend.submitted!.repeatKind, 'daily');
    expect(backend.submitted!.weekdays, isEmpty);
  });

  testWidgets(
    'occurrence editing exposes scope and does not edit the schedule',
    (tester) async {
      await session.load();
      await show(
        tester,
        TaskEditorPage(session: session, task: session.tasks[1]),
      );
      expect(key('task-repeat'), findsNothing);
      expect(
        find.textContaining('edits affect only this occurrence'),
        findsOneWidget,
      );
      await tester.enterText(key('task-title'), 'Edited occurrence');
      await tap(tester, key('save-task'));
      expect(session.tasks[1].title, 'Edited occurrence');
      expect(session.tasks[1].recurrenceId, 'rule');
      expect(session.tasks[0].title, 'Read together');
      expect(session.recurrences.single.title, 'Read together');
      expect(backend.creates, 0);
    },
  );

  testWidgets(
    'Today navigation labels occurrences and confirms stopping by title',
    (tester) async {
      await show(tester, CareShell(session: session));
      expect(
        find.descendant(
          of: key('details-next'),
          matching: find.text('Recurring'),
        ),
        findsOneWidget,
      );
      await tap(tester, key('view-recurring-tasks'));
      expect(find.text('Daily · 09:00 · Asia/Manila'), findsOneWidget);
      await tap(tester, key('stop-recurrence-rule'));
      final dialog = find.byType(AlertDialog);
      expect(
        find.descendant(of: dialog, matching: find.text('Read together')),
        findsOneWidget,
      );
      await tap(tester, find.text('Keep repeating'));
      expect(backend.stops, 0);
      await tap(tester, key('stop-recurrence-rule'));
      await tap(tester, key('confirm-stop-repeating'));
      expect(backend.stops, 1);
      expect(session.tasks.map((t) => t.id), ['old']);
      expect(find.textContaining('Stopped by Test Caregiver'), findsOneWidget);
      expect(key('stop-recurrence-rule'), findsNothing);
    },
  );

  test(
    'completion records and recurring metadata remain independent',
    () async {
      await session.load();
      expect(await session.recordCompletion('next'), isTrue);
      expect(
        session.tasks.firstWhere((t) => t.id == 'next').isComplete,
        isTrue,
      );
      expect(
        session.tasks.firstWhere((t) => t.id == 'next').recurrenceId,
        'rule',
      );
      expect(
        session.tasks.firstWhere((t) => t.id == 'later').isComplete,
        isFalse,
      );
      expect(await session.recordCompletion('next'), isFalse);
      expect(backend.completionCalls, 1);
    },
  );

  testWidgets(
    'offline restart restores schedules and blocks create/stop writes',
    (tester) async {
      final cache = FakeOfflineCache();
      await cache.bindUser('caregiver');
      await cache.save(
        CachedCircle.fromJson(
          CachedCircle(
            userId: 'caregiver',
            circleId: 'circle',
            verifiedAt: now,
            data: backend.data,
          ).toJson(),
        ),
      );
      backend.offline = true;
      session.dispose();
      session = CloudCareSession(
        repository: backend,
        userId: 'caregiver',
        circleId: 'circle',
        cache: cache,
        clock: () => now,
      );
      await show(tester, RecurringTasksPage(session: session));
      expect(session.isOffline, isTrue);
      expect(session.recurrences.single.timeZone, 'Asia/Manila');
      expect(session.tasks[1].occurrenceDate, '2030-01-07');
      expect(
        tester.widget<OutlinedButton>(key('stop-recurrence-rule')).onPressed,
        isNull,
      );
      expect(await session.stopRecurringTask('rule'), isFalse);
      expect(await session.createRecurringTask(input()), isNull);
      expect(backend.stops, 0);
      expect(backend.creates, 0);
      await tester.pumpWidget(const SizedBox());
      session.dispose();
    },
  );

  test(
    'failed recurrence writes remain visible and preserve current records',
    () async {
      await session.load();
      backend.failWrite = true;
      expect(await session.createRecurringTask(input()), isNull);
      expect(session.saveError, contains('server rejected'));
      expect(session.tasks, hasLength(3));
      await session.load();
      expect(await session.stopRecurringTask('rule'), isFalse);
      expect(session.saveError, contains('stop rejected'));
      expect(session.recurrences.single.stopped, isNull);
    },
  );

  test(
    'stop sync cancels future reminders and preserves completed occurrences',
    () async {
      // An edited occurrence moved earlier is also within the 24-hour window.
      backend.data = CircleData(
        patient: backend.data.patient,
        members: backend.data.members,
        recurrences: backend.data.recurrences,
        handovers: backend.data.handovers,
        tasks: [
          for (final t in backend.data.tasks)
            if (t.id == 'later')
              CareTask(
                id: t.id,
                title: t.title,
                details: t.details,
                scheduledAt: now.add(const Duration(hours: 2)),
                assignedCaregiverId: t.assignedCaregiverId,
                recurrenceId: t.recurrenceId,
                occurrenceDate: t.occurrenceDate,
              )
            else
              t,
        ],
      );
      final cache = FakeOfflineCache();
      final native = FakeReminderRepository();
      final reminders = ReminderController(
        cache: cache,
        repository: native,
        clock: () => now,
      );
      addTearDown(reminders.dispose);
      final observed = ReminderAwareCache(cache, reminders);
      await observed.bindUser('caregiver');
      session.dispose();
      session = CloudCareSession(
        repository: backend,
        userId: 'caregiver',
        circleId: 'circle',
        cache: observed,
        clock: () => now,
      );
      await session.load();
      await reminders.setEnabled(true);
      expect(native.scheduled, hasLength(2));
      await session.recordCompletion('next');
      expect(native.scheduled, hasLength(1));
      await session.stopRecurringTask('rule');
      expect(native.scheduled, isEmpty);
      expect(session.tasks.map((t) => t.id), ['old', 'next']);
      expect(session.tasks.last.completion!.caregiverId, 'caregiver');
    },
  );

  testWidgets('completed occurrence still provides Stop repeating', (
    tester,
  ) async {
    await session.load();
    await session.recordCompletion('next');
    await show(tester, TaskDetailPage(session: session, taskId: 'next'));
    expect(key('detail-stop-repeating-rule'), findsOneWidget);
    expect(
      find.textContaining('each occurrence is completed separately'),
      findsOneWidget,
    );
  });

  testWidgets(
    'stopping leaves labeled original snapshots and Task deleted live status',
    (tester) async {
      backend.data = CircleData(
        patient: backend.data.patient,
        members: backend.data.members,
        tasks: backend.data.tasks,
        recurrences: backend.data.recurrences,
        handovers: [
          Handover(
            id: 'h',
            outgoingCaregiverId: 'caregiver',
            incomingCaregiverId: 'recipient',
            note: 'Original note',
            writtenAt: now,
            pendingTaskSnapshot: [
              occurrence('next', 7),
              occurrence('later', 8),
            ],
          ),
        ],
      );
      await session.load();
      await session.stopRecurringTask('rule');
      await show(tester, HandoverDetailPage(session: session, handoverId: 'h'));
      expect(find.text('Original note'), findsOneWidget);
      expect(find.textContaining('Recurring occurrence'), findsNWidgets(2));
      expect(find.text('Task deleted'), findsNWidgets(2));
      expect(session.handovers.single.pendingTaskSnapshot, hasLength(2));
    },
  );

  testWidgets(
    'recurring form fits 200 percent text and weekday targets stay accessible',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await show(tester, TaskEditorPage(session: session));
      await chooseRepeat(tester, 'Selected weekdays');
      await tester.ensureVisible(key('repeat-day-1'));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(key('repeat-day-1')).height,
        greaterThanOrEqualTo(48),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Realtime refresh restores a newly added repeating schedule', (
    tester,
  ) async {
    await show(tester, CareShell(session: session));
    await backend.createRecurringTask('circle', input());
    backend.subscriptions.last.onUpdate(const CircleUpdate('circle'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(session.recurrences, hasLength(2));
    await tester.pumpWidget(const SizedBox());
    session.dispose();
  });

  test('cloud and cache preserve recurring snapshots and old caches remain readable', () {
    final doc = {
      'circle': {'patient_id': 'patient', 'about': ''},
      'members': [
        {'id': 'patient', 'display_name': 'Patient', 'role': 'patient'},
        {'id': 'caregiver', 'display_name': 'Caregiver', 'role': 'caregiver'},
      ],
      'tasks': <dynamic>[],
      'recurrences': [rule.toJson()],
      'handovers': [
        {
          'id': 'h',
          'sender_id': 'caregiver',
          'recipient_id': 'recipient',
          'note': 'Original note',
          'sent_at': '2030-01-07T01:00Z',
          'acknowledged_at': null,
        },
      ],
      'snapshots': [
        {
          'handover_id': 'h',
          'task_id': 'deleted',
          'title': 'Original task',
          'instructions': 'Keep',
          'scheduled_at': '2030-01-08T01:00Z',
          'assigned_to': null,
          'recurrence_id': 'rule',
          'occurrence_date': '2030-01-08',
        },
      ],
    };
    final data = SupabaseCareRepository.decodeCircle(doc);
    final json = CachedCircle(
      userId: 'caregiver',
      circleId: 'circle',
      verifiedAt: now,
      data: data,
    ).toJson();
    final restored = CachedCircle.fromJson(json).data;
    expect(restored.tasks, isEmpty);
    expect(
      restored.handovers.single.pendingTaskSnapshot!.single.recurrenceId,
      'rule',
    );
    expect(restored.handovers.single.note, 'Original note');
    expect(restored.recurrences.single.timeZone, 'Asia/Manila');
    json.remove('recurrences');
    expect(CachedCircle.fromJson(json).data.recurrences, isEmpty);
  });
}
