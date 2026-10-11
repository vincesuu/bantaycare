import 'dart:convert';

import 'package:bantaycare/shared/data/care_snapshot.dart';
import 'package:bantaycare/shared/state/care_session.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_care_repository.dart';
import 'helpers/legacy_care_document.dart';

void main() {
  late FakeCareRepository repository;
  late CareSession session;
  late DateTime now;

  setUp(() async {
    now = DateTime.utc(2026, 10, 11, 10, 15, 42, 123, 456);
    repository = FakeCareRepository();
    session = CareSession(repository: repository, clock: () => now);
    await session.load();
  });
  tearDown(() async {
    await session.savePendingChanges();
    session.dispose();
  });

  test('creation validates note and a different known recipient without adding records', () {
    for (final note in ['', ' \n ']) {
      expect(
        () => session.createHandover(note: note, receivingCaregiverId: 'ana'),
        throwsArgumentError,
      );
    }
    for (final recipient in ['marco', 'unknown', '']) {
      expect(
        () => session.createHandover(
          note: 'A note',
          receivingCaregiverId: recipient,
        ),
        throwsArgumentError,
      );
    }
    expect(session.handovers, hasLength(1));
  });

  test('creation records active sender, recipient, exact timestamp and only pending tasks', () {
    final pending = session.pendingTasks;
    final record = session.createHandover(
      note: '  Ready for the afternoon.  ',
      receivingCaregiverId: 'ana',
    );
    expect(record.outgoingCaregiverId, 'marco');
    expect(record.incomingCaregiverId, 'ana');
    expect(record.writtenAt, now);
    expect(record.note, 'Ready for the afternoon.');
    expect(record.acknowledgment, isNull);
    expect(record.pendingTaskSnapshot, orderedEquals(pending));
    expect(
      record.pendingTaskSnapshot!.every((task) => !task.isComplete),
      isTrue,
    );
    expect(session.handovers.first, same(record));
    expect(() => record.pendingTaskSnapshot!.clear(), throwsUnsupportedError);
    expect(() => session.handovers.clear(), throwsUnsupportedError);
  });

  test('snapshot keeps task details, schedule and assignment through edits, additions and completion', () {
    final record = session.createHandover(
      note: 'Original task details',
      receivingCaregiverId: 'ana',
    );
    final original = record.pendingTaskSnapshot!.firstWhere(
      (task) => task.id == 'drink',
    );
    session.updateTask(
      id: 'drink',
      title: 'Changed title',
      details: 'Changed instructions',
      scheduledAt: now.add(const Duration(days: 1)),
      assignedCaregiverId: 'ana',
    );
    final added = session.addTask(
      title: 'Added later',
      scheduledAt: now,
      assignedCaregiverId: 'marco',
    );
    session.completeTask('drink');
    final frozen = session.handoverById(record.id).pendingTaskSnapshot!;
    expect(frozen.firstWhere((task) => task.id == 'drink'), same(original));
    expect(original.title, 'Offer a drink');
    expect(original.details, 'Ask Elena what she would like to drink.');
    expect(original.assignedCaregiverId, 'marco');
    expect(original.scheduledAt, DateTime(2026, 10, 11, 9));
    expect(original.isComplete, isFalse);
    expect(frozen.any((task) => task.id == added.id), isFalse);
    expect(session.pendingTasks.any((task) => task.id == 'drink'), isFalse);
  });

  test('only the named recipient acknowledges a specific record once, without completing tasks', () {
    final older = session.handover;
    final record = session.createHandover(
      note: 'For Ana',
      receivingCaregiverId: 'ana',
    );
    final tasks = session.tasks;
    expect(session.canAcknowledge(record.id), isFalse);
    session.acknowledgeHandover(record.id);
    session.acknowledgeHandover('missing');
    expect(session.handoverById(record.id).acknowledgment, isNull);
    // The active Marco can still acknowledge the older record addressed to him.
    session.acknowledgeHandover(older.id);
    expect(session.handoverById(older.id).acknowledgment!.caregiverId, 'marco');
    session.selectCaregiver('ana');
    expect(session.canAcknowledge(record.id), isTrue);
    now = now.add(const Duration(minutes: 5));
    session.acknowledgeHandover(record.id);
    final acknowledged = session.handoverById(record.id);
    expect(acknowledged.acknowledgment!.caregiverId, 'ana');
    expect(acknowledged.acknowledgment!.recordedAt, now);
    expect(acknowledged.note, record.note);
    expect(acknowledged.writtenAt, record.writtenAt);
    expect(
      acknowledged.pendingTaskSnapshot,
      orderedEquals(record.pendingTaskSnapshot!),
    );
    now = now.add(const Duration(hours: 1));
    session.acknowledgeHandover(record.id);
    session.selectCaregiver('marco');
    session.acknowledgeHandover(record.id);
    expect(session.handoverById(record.id), same(acknowledged));
    expect(session.tasks, orderedEquals(tasks));
    expect(session.pendingTasks, hasLength(3));
  });

  test(
    'history uses newest timestamp first and newest submission first for ties',
    () {
      final first = session.createHandover(
        note: 'First',
        receivingCaregiverId: 'ana',
      );
      final second = session.createHandover(
        note: 'Second',
        receivingCaregiverId: 'ana',
      );
      now = now.subtract(const Duration(minutes: 1));
      final third = session.createHandover(
        note: 'Earlier device time',
        receivingCaregiverId: 'ana',
      );
      expect(session.handovers.take(3).map((item) => item.id), [
        second.id,
        first.id,
        third.id,
      ]);
    },
  );

  test('failed handover save retains working record and can be retried and restored', () async {
    final saved = repository.storedJson;
    repository.failSaves = true;
    final record = session.createHandover(
      note: 'Keep this on retry',
      receivingCaregiverId: 'ana',
    );
    session.selectCaregiver('ana');
    session.acknowledgeHandover(record.id);
    await session.savePendingChanges();
    expect(repository.storedJson, saved);
    expect(session.saveError, isNotNull);
    repository.failSaves = false;
    await session.savePendingChanges();
    final restored = CareSession(
      repository: repository,
      clock: () => now.add(const Duration(days: 2)),
    );
    addTearDown(restored.dispose);
    await restored.load();
    final restoredRecord = restored.handoverById(record.id);
    expect(restoredRecord.note, record.note);
    expect(restoredRecord.writtenAt, record.writtenAt);
    expect(restoredRecord.acknowledgment!.recordedAt, now);
    expect(restoredRecord.acknowledgment!.caregiverId, 'ana');
    expect(
      restoredRecord.pendingTaskSnapshot!.map((task) => task.id),
      record.pendingTaskSnapshot!.map((task) => task.id),
    );
    expect(restored.activeCaregiver.id, 'ana');
    final next = restored.createHandover(
      note: 'Unique after restart',
      receivingCaregiverId: 'marco',
    );
    expect(next.id, isNot(record.id));
    await restored.savePendingChanges();
  });

  test('v1 migration preserves tasks, completion, note, acknowledgment, IDs and dates across restart', () async {
    final legacy = legacyCareDocument();
    repository.storedJson = jsonEncode(legacy);
    final migrated = CareSession(repository: repository, clock: () => now);
    addTearDown(migrated.dispose);
    await migrated.load();
    await migrated.savePendingChanges();
    final saved = jsonDecode(repository.storedJson!) as Map<String, dynamic>;
    expect(saved['version'], 3);
    for (final key in [
      'seededAt',
      'patient',
      'caregivers',
      'tasks',
      'activeCaregiverId',
      'nextTaskId',
    ]) {
      expect(saved[key], legacy[key], reason: key);
    }
    final oldHandover = legacy['handover']! as Map;
    final newHandover = (saved['handovers'] as List).single as Map;
    for (final key in oldHandover.keys) {
      expect(newHandover[key], oldHandover[key], reason: '$key');
    }
    expect(migrated.handover.pendingTaskSnapshot, isNull);
    final restored = CareSession(repository: repository);
    addTearDown(restored.dispose);
    final saveCount = repository.saves;
    await restored.load();
    expect(repository.saves, saveCount);
    expect(restored.handover.id, 'handover-legacy-1');
    expect(restored.handover.acknowledgment!.recordedAt.isUtc, isTrue);
    expect(restored.handover.acknowledgment!.recordedAt.microsecond, 5);
    restored.selectCaregiver('marco');
    restored.acknowledgeHandover(restored.handover.id);
    expect(
      restored.handover.acknowledgment!.recordedAt,
      migrated.handover.acknowledgment!.recordedAt,
    );
    final task = restored.addTask(
      title: 'Next task',
      scheduledAt: now,
      assignedCaregiverId: 'ana',
    );
    expect(task.id, 'task-9');
    await restored.savePendingChanges();
  });

  test('unacknowledged legacy handover remains recipient restricted after migration', () async {
    repository.storedJson = jsonEncode(legacyCareDocument(acknowledged: false));
    final migrated = CareSession(repository: repository, clock: () => now);
    addTearDown(migrated.dispose);
    await migrated.load();
    expect(migrated.canAcknowledgeHandover, isFalse);
    migrated.acknowledgeHandover();
    expect(migrated.handover.acknowledgment, isNull);
    migrated.selectCaregiver('marco');
    migrated.acknowledgeHandover();
    expect(migrated.handover.acknowledgment!.recordedAt, now);
    expect(migrated.pendingTasks, hasLength(1));
    await migrated.savePendingChanges();
  });

  test('failed migration save preserves old document, exposes retry, and never seeds', () async {
    final oldDocument = jsonEncode(legacyCareDocument());
    repository.storedJson = oldDocument;
    repository.failSaves = true;
    final migrated = CareSession(repository: repository);
    addTearDown(migrated.dispose);
    await migrated.load();
    await migrated.savePendingChanges();
    expect(migrated.isLoaded, isTrue);
    expect(migrated.tasks, hasLength(2));
    expect(migrated.handover.acknowledgment, isNotNull);
    expect(migrated.saveError, isNotNull);
    expect(migrated.hasUnsavedChanges, isTrue);
    expect(repository.storedJson, oldDocument);
    repository.failSaves = false;
    await migrated.savePendingChanges();
    expect(jsonDecode(repository.storedJson!)['version'], 3);
    expect(migrated.hasUnsavedChanges, isFalse);
  });

  test('malformed legacy acknowledgment blocks migration and leaves saved data intact', () async {
    final legacy = legacyCareDocument();
    ((legacy['handover'] as Map)['acknowledgment'] as Map)['caregiverId'] =
        'ana';
    final encoded = jsonEncode(legacy);
    repository.storedJson = encoded;
    final migrated = CareSession(repository: repository);
    addTearDown(migrated.dispose);
    final saveCount = repository.saves;
    await migrated.load();
    expect(migrated.isLoaded, isFalse);
    expect(migrated.loadError, contains('unreadable'));
    expect(repository.storedJson, encoded);
    expect(repository.saves, saveCount);
    expect(() => CareSnapshot.fromJson(legacy), throwsFormatException);
  });
}
