import 'package:bantaycare/shared/state/care_session.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_care_repository.dart';

void main() {
  late DateTime now;
  late CareSession session;

  setUp(() async {
    now = DateTime(2026, 10, 11, 10, 15);
    session = CareSession(repository: FakeCareRepository(), clock: () => now);
    await session.load();
  });

  tearDown(() async {
    await session.savePendingChanges();
    session.dispose();
  });

  test('completion records are not overwritten by later actions', () {
    session.completeTask('drink');
    final completion = session.tasks[1].completion!;
    expect(completion.caregiverId, 'marco');
    expect(completion.recordedAt, now);

    now = now.add(const Duration(minutes: 20));
    session.selectCaregiver('ana');
    session.completeTask('drink');
    expect(session.tasks[1].completion, same(completion));
    expect(session.pendingTasks, hasLength(2));
    expect(session.handover.acknowledgment, isNull);
  });

  test('acknowledgment is restricted, independent, and recorded once', () {
    session.selectCaregiver('ana');
    session.acknowledgeHandover();
    expect(session.handover.acknowledgment, isNull);

    session.selectCaregiver('marco');
    session.acknowledgeHandover();
    final acknowledgment = session.handover.acknowledgment!;
    expect(acknowledgment.caregiverId, 'marco');
    expect(acknowledgment.recordedAt, now);
    expect(session.pendingTasks, hasLength(3));
    expect(session.completedTaskCount, 1);

    now = now.add(const Duration(minutes: 20));
    session.acknowledgeHandover();
    session.completeTask('drink');
    expect(session.handover.acknowledgment, same(acknowledgment));
  });

  test('all tasks can be completed without acknowledging the handover', () {
    for (final task in session.pendingTasks) {
      session.completeTask(task.id);
    }
    expect(session.pendingTasks, isEmpty);
    expect(session.completedTaskCount, 4);
    expect(session.handover.acknowledgment, isNull);
  });

  test('an empty repository starts with the fictional fixtures', () async {
    session.completeTask('drink');
    session.acknowledgeHandover();
    final freshSession = CareSession(
      repository: FakeCareRepository(),
      clock: () => now,
    );
    await freshSession.load();
    addTearDown(freshSession.dispose);
    expect(freshSession.pendingTasks, hasLength(3));
    expect(freshSession.handover.acknowledgment, isNull);
    expect(freshSession.caregivers, hasLength(2));
  });

  test(
    'new tasks have unique IDs, optional instructions, and sorted schedules',
    () {
      final later = session.addTask(
        title: '  Read together  ',
        scheduledAt: DateTime(2026, 10, 12, 11, 30),
        assignedCaregiverId: 'ana',
      );
      final earlier = session.addTask(
        title: 'Open the curtains',
        details: '  Ask Elena first.  ',
        scheduledAt: DateTime(2026, 10, 11, 8),
        assignedCaregiverId: 'marco',
      );

      expect(later.title, 'Read together');
      expect(later.details, isEmpty);
      expect(later.assignedCaregiverId, 'ana');
      expect(later.isComplete, isFalse);
      expect(earlier.details, 'Ask Elena first.');
      expect(earlier.id, isNot(later.id));
      expect(session.tasks.map((task) => task.id).toSet(), hasLength(6));
      expect(session.tasks[1].id, earlier.id);
      expect(session.tasks.last.id, later.id);
      expect(session.pendingTasks, containsAll([earlier, later]));
      expect(session.completedTaskCount, 1);
    },
  );

  test('invalid titles and unknown caregivers cannot create tasks', () {
    for (final title in ['', '   ']) {
      expect(
        () => session.addTask(
          title: title,
          scheduledAt: now,
          assignedCaregiverId: 'ana',
        ),
        throwsArgumentError,
      );
    }
    for (final caregiverId in ['', 'unknown']) {
      expect(
        () => session.addTask(
          title: 'Read together',
          scheduledAt: now,
          assignedCaregiverId: caregiverId,
        ),
        throwsArgumentError,
      );
    }
    expect(session.tasks, hasLength(4));
    expect(session.pendingTasks, hasLength(3));
  });

  test(
    'editing a pending task changes all fields without changing identity',
    () {
      expect(
        session.updateTask(
          id: 'drink',
          title: '  Offer warm tea  ',
          details: '  Ask about preference.  ',
          scheduledAt: DateTime(2026, 10, 12, 9, 5),
          assignedCaregiverId: 'ana',
        ),
        isTrue,
      );
      final edited = session.tasks.last;
      expect(edited.id, 'drink');
      expect(edited.title, 'Offer warm tea');
      expect(edited.details, 'Ask about preference.');
      expect(edited.scheduledAt, DateTime(2026, 10, 12, 9, 5));
      expect(edited.assignedCaregiverId, 'ana');
      expect(edited.completion, isNull);
      expect(session.pendingTasks.last, same(edited));
      expect(session.tasks, hasLength(4));
      expect(session.handover.acknowledgment, isNull);
    },
  );

  test('invalid edits leave the original pending task intact', () {
    final original = session.tasks.firstWhere((task) => task.id == 'drink');
    for (final input in [('   ', 'ana'), ('A valid title', 'unknown')]) {
      expect(
        () => session.updateTask(
          id: original.id,
          title: input.$1,
          scheduledAt: now,
          assignedCaregiverId: input.$2,
        ),
        throwsArgumentError,
      );
      expect(
        session.tasks.firstWhere((task) => task.id == original.id),
        same(original),
      );
    }
  });

  test(
    'completion uses the active caregiver and blocks repeat actions and edits',
    () {
      final task = session.addTask(
        title: 'Read together',
        scheduledAt: DateTime(2026, 10, 12, 11, 30),
        assignedCaregiverId: 'ana',
      );
      session.completeTask(task.id);
      final completed = session.tasks.firstWhere((item) => item.id == task.id);
      expect(completed.assignedCaregiverId, 'ana');
      expect(completed.completion!.caregiverId, 'marco');
      expect(completed.completion!.recordedAt, now);
      expect(session.pendingTasks.any((item) => item.id == task.id), isFalse);

      now = now.add(const Duration(hours: 1));
      session.selectCaregiver('ana');
      var notifications = 0;
      session.addListener(() => notifications++);
      session.completeTask(task.id);
      expect(
        session.updateTask(
          id: task.id,
          title: 'Changed after completion',
          scheduledAt: now,
          assignedCaregiverId: 'marco',
        ),
        isFalse,
      );
      expect(
        session.tasks.firstWhere((item) => item.id == task.id),
        same(completed),
      );
      expect(notifications, 0);
      expect(session.handover.acknowledgment, isNull);
    },
  );
}
