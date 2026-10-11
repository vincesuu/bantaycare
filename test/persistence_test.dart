import 'dart:async';
import 'dart:convert';

import 'package:bantaycare/shared/data/care_snapshot.dart';
import 'package:bantaycare/shared/state/care_session.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_care_repository.dart';

final _now = DateTime(2026, 10, 11, 10, 15, 42, 123, 456);

Future<CareSession> _load(FakeCareRepository repository) async {
  final session = CareSession(repository: repository, clock: () => _now);
  addTearDown(() async {
    await session.savePendingChanges();
    session.dispose();
  });
  await session.load();
  return session;
}

void main() {
  test(
    'first launch seeds once; restarting restores without saving or reseeding',
    () async {
      final repository = FakeCareRepository();
      final session = await _load(repository);
      expect(session.isLoaded, isTrue);
      expect(session.tasks, hasLength(4));
      expect(repository.saves, 1);

      final task = session.addTask(
        title: 'Read together',
        details: 'A fictional instruction.',
        scheduledAt: DateTime.utc(2026, 10, 12, 11, 30, 5, 123, 456),
        assignedCaregiverId: 'ana',
      );
      session.completeTask(task.id);
      session.acknowledgeHandover();
      session.selectCaregiver('ana');
      await session.savePendingChanges();
      final saved = repository.storedJson;
      final saveCount = repository.saves;

      final restored = await _load(repository);
      final restoredTask = restored.tasks.firstWhere(
        (item) => item.id == task.id,
      );
      expect(restoredTask.title, task.title);
      expect(restoredTask.details, task.details);
      expect(restoredTask.scheduledAt, task.scheduledAt);
      expect(restoredTask.assignedCaregiverId, 'ana');
      expect(restoredTask.completion!.caregiverId, 'marco');
      expect(restoredTask.completion!.recordedAt, _now);
      expect(restored.handover.note, session.handover.note);
      expect(restored.handover.writtenAt, session.handover.writtenAt);
      expect(restored.handover.acknowledgment!.recordedAt, _now);
      expect(restored.activeCaregiver.id, 'ana');
      expect(repository.storedJson, saved);
      expect(repository.saves, saveCount);

      final next = restored.addTask(
        title: 'Another task',
        scheduledAt: _now,
        assignedCaregiverId: 'marco',
      );
      expect(next.id, isNot(task.id));
      expect(restored.tasks.map((item) => item.id).toSet(), hasLength(6));
    },
  );

  test('failed saves keep working changes and the last saved document; retry persists them', () async {
    final repository = FakeCareRepository();
    final session = await _load(repository);
    final original = repository.storedJson;
    repository.failSaves = true;
    session.completeTask('drink');
    await session.savePendingChanges();

    expect(session.tasks[1].isComplete, isTrue);
    expect(session.saveError, isNotNull);
    expect(session.hasUnsavedChanges, isTrue);
    expect(repository.storedJson, original);
    final readCount = repository.reads;
    await session.load();
    expect(repository.reads, readCount);
    expect(session.tasks[1].isComplete, isTrue);

    repository.failSaves = false;
    await session.savePendingChanges();
    expect(session.saveError, isNull);
    expect(session.hasUnsavedChanges, isFalse);
    final restored = await _load(repository);
    expect(restored.tasks[1].completion!.recordedAt, _now);
  });

  test(
    'serialized saves include changes made while an earlier write is pending',
    () async {
      final repository = FakeCareRepository();
      final session = await _load(repository);
      repository.saveGate = Completer<void>();
      session.completeTask('drink');
      expect(session.isSaving, isTrue);
      session.acknowledgeHandover();
      session.selectCaregiver('ana');
      final task = session.addTask(
        title: 'Read together',
        scheduledAt: _now,
        assignedCaregiverId: 'ana',
      );
      repository.saveGate!.complete();
      await session.savePendingChanges();

      final saved = await repository.load();
      expect(saved!.activeCaregiverId, 'ana');
      expect(saved.tasks.any((item) => item.id == task.id), isTrue);
      expect(
        saved.tasks.firstWhere((item) => item.id == 'drink').isComplete,
        isTrue,
      );
      expect(saved.handover.acknowledgment!.caregiverId, 'marco');
      expect(session.hasUnsavedChanges, isFalse);
    },
  );

  test('unreadable data is retained through load retries and requires explicit reset', () async {
    final repository = FakeCareRepository()..storedJson = '{broken';
    final session = await _load(repository);
    expect(session.isLoaded, isFalse);
    expect(session.loadError, contains('unreadable'));
    expect(repository.saves, 0);
    await session.load();
    expect(repository.storedJson, '{broken');
    expect(repository.saves, 0);
    expect(await session.resetDemoData(), isTrue);
    expect(session.isLoaded, isTrue);
    expect(session.loadError, isNull);
    expect(repository.resets, 1);
    expect((await repository.load())!.tasks, hasLength(4));
  });

  test('read failures do not seed or overwrite an existing document', () async {
    final repository = FakeCareRepository()
      ..storedJson = jsonEncode(CareSnapshot.demo(_now).toJson())
      ..failReads = true;
    final original = repository.storedJson;
    final session = await _load(repository);
    expect(session.isLoaded, isFalse);
    expect(session.loadError, contains('could not be opened or read'));
    expect(repository.saves, 0);
    expect(repository.storedJson, original);
    repository.failReads = false;
    await session.load();
    expect(session.isLoaded, isTrue);
    expect(repository.saves, 0);
  });

  test(
    'failed first-launch saving blocks initialization and can be retried',
    () async {
      final repository = FakeCareRepository()..failSaves = true;
      final session = await _load(repository);
      expect(session.isLoaded, isFalse);
      expect(session.loadError, contains('initial demo data'));
      expect(repository.storedJson, isNull);
      repository.failSaves = false;
      await session.load();
      expect(session.isLoaded, isTrue);
      expect(session.tasks, hasLength(4));
      expect(repository.storedJson, isNotNull);
    },
  );

  test(
    'reset waits for older writes and persists a fresh demo across restart',
    () async {
      final repository = FakeCareRepository();
      final session = await _load(repository);
      repository.saveGate = Completer<void>();
      session.completeTask('drink');
      session.acknowledgeHandover();
      session.selectCaregiver('ana');
      final reset = session.resetDemoData();
      expect(session.isResetting, isTrue);
      expect(repository.resets, 0);
      expect(() => session.completeTask('lunch'), throwsStateError);
      repository.saveGate!.complete();
      expect(await reset, isTrue);

      final restored = await _load(repository);
      expect(restored.tasks, hasLength(4));
      expect(restored.pendingTasks, hasLength(3));
      expect(restored.handover.acknowledgment, isNull);
      expect(restored.activeCaregiver.id, 'marco');
      expect(session.hasUnsavedChanges, isFalse);
    },
  );

  test(
    'failed reset leaves the current working and saved data intact',
    () async {
      final repository = FakeCareRepository();
      final session = await _load(repository);
      session.completeTask('drink');
      await session.savePendingChanges();
      final saved = repository.storedJson;
      final completed = session.tasks[1].completion;
      repository.failResets = true;
      expect(await session.resetDemoData(), isFalse);
      expect(session.resetError, isNotNull);
      expect(session.tasks[1].completion, same(completed));
      expect(repository.storedJson, saved);
      repository.failResets = false;
      expect(await session.resetDemoData(), isTrue);
      expect(session.resetError, isNull);
      expect(session.pendingTasks, hasLength(3));
    },
  );

  test('unknown versions, missing records, duplicate IDs, and bad references are rejected', () {
    final mutations = <void Function(Map<String, dynamic>)>[
      (json) => json['version'] = 999,
      (json) => (json['tasks'] as List).first.remove('completion'),
      (json) =>
          (json['tasks'] as List)[1]['id'] = (json['tasks'] as List)[0]['id'],
      (json) => (json['tasks'] as List)[1]['assignedCaregiverId'] = 'unknown',
      (json) => json['activeCaregiverId'] = 'unknown',
      (json) => json['tasks'] = null,
      (json) => (json['handovers'] as List).first.remove('acknowledgment'),
      (json) => (json['handovers'] as List).first.remove('pendingTaskSnapshot'),
      (json) =>
          (json['handovers'] as List).add((json['handovers'] as List).first),
      (json) =>
          (json['handovers'] as List).first['incomingCaregiverId'] = 'ana',
      (json) =>
          ((json['handovers'] as List).first['pendingTaskSnapshot'] as List)
                  .first['completion'] =
              (json['tasks'] as List).first['completion'],
    ];
    for (final mutate in mutations) {
      final json = jsonDecode(
        jsonEncode(CareSnapshot.demo(_now).toJson()),
      ) as Map<String, dynamic>;
      mutate(json);
      expect(() => CareSnapshot.fromJson(json), throwsFormatException);
    }
  });
}
