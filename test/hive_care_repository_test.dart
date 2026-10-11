import 'dart:convert';
import 'dart:io';

import 'package:bantaycare/shared/data/care_snapshot.dart';
import 'package:bantaycare/shared/data/hive_care_repository.dart';
import 'package:bantaycare/shared/state/care_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';

import 'helpers/legacy_care_document.dart';

void main() {
  late Directory directory;
  late HiveCareRepository repository;
  final now = DateTime(2026, 10, 11, 10, 15, 42, 123, 456);

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('bantaycare_repository_');
    repository = HiveCareRepository(directory: directory.path);
  });

  tearDown(() async {
    await repository.close();
    // Only remove the unique temporary directory created by this test.
    expect(directory.parent.absolute.path, Directory.systemTemp.absolute.path);
    expect(directory.path.contains('bantaycare_repository_'), isTrue);
    await directory.delete(recursive: true);
  });

  test('a closed and reopened Hive store restores edits, records, notes, and selection', () async {
    final session = CareSession(repository: repository, clock: () => now);
    await session.load();
    expect(session.onboardingCompleted, isFalse);
    expect(await session.completeOnboarding(), isTrue);
    final task = session.addTask(
      title: 'Read together',
      scheduledAt: DateTime.utc(2026, 10, 12, 11, 30, 5, 123, 456),
      assignedCaregiverId: 'ana',
    );
    session.updateTask(
      id: task.id,
      title: 'Read a favorite book',
      details: 'A fictional instruction.',
      scheduledAt: task.scheduledAt,
      assignedCaregiverId: 'ana',
    );
    final handover = session.createHandover(
      note: 'A distinct saved fictional note.',
      receivingCaregiverId: 'ana',
    );
    session.completeTask(task.id);
    session.acknowledgeHandover('handover-demo');
    session.selectCaregiver('ana');
    session.acknowledgeHandover(handover.id);
    await session.savePendingChanges();
    session.dispose();

    final originalJson = jsonEncode((await repository.load())!.toJson());
    await repository.close();
    repository = HiveCareRepository(directory: directory.path);

    final restored = CareSession(
      repository: repository,
      clock: () => DateTime(2026, 10, 13),
    );
    await restored.load();
    expect(restored.isLoaded, isTrue);
    expect(restored.onboardingCompleted, isTrue);
    expect(restored.tasks, hasLength(5));
    final savedTask = restored.tasks.firstWhere((item) => item.id == task.id);
    expect(savedTask.title, 'Read a favorite book');
    expect(savedTask.details, 'A fictional instruction.');
    expect(savedTask.assignedCaregiverId, 'ana');
    expect(savedTask.scheduledAt, task.scheduledAt);
    expect(savedTask.completion!.caregiverId, 'marco');
    expect(savedTask.completion!.recordedAt, now);
    expect(restored.handover.acknowledgment!.recordedAt, now);
    expect(restored.handover.id, handover.id);
    expect(restored.handover.acknowledgment!.caregiverId, 'ana');
    expect(restored.handovers, hasLength(2));
    expect(
      restored.handoverById('handover-demo').acknowledgment!.caregiverId,
      'marco',
    );
    final frozenTask = restored.handover.pendingTaskSnapshot!.firstWhere(
      (item) => item.id == task.id,
    );
    expect(frozenTask.title, savedTask.title);
    expect(frozenTask.details, savedTask.details);
    expect(frozenTask.scheduledAt, task.scheduledAt);
    expect(frozenTask.assignedCaregiverId, 'ana');
    expect(frozenTask.completion, isNull);
    expect(restored.handover.note, 'A distinct saved fictional note.');
    expect(restored.activeCaregiver.id, 'ana');
    expect(jsonEncode((await repository.load())!.toJson()), originalJson);
    restored.dispose();
  });

  test('a legacy Hive document migrates once and restores after a real close and reopen', () async {
    await repository.save(CareSnapshot.demo(now));
    final legacy = legacyCareDocument();
    final box = Hive.box<dynamic>(HiveCareRepository.boxName);
    await box.put(HiveCareRepository.documentKey, jsonEncode(legacy));
    await box.flush();
    await repository.close();
    repository = HiveCareRepository(directory: directory.path);
    final migrated = CareSession(repository: repository, clock: () => now);
    await migrated.load();
    await migrated.savePendingChanges();
    expect(migrated.isLoaded, isTrue);
    expect(migrated.tasks, hasLength(2));
    expect(migrated.handover.pendingTaskSnapshot, isNull);
    final encoded = Hive.box<dynamic>(
      HiveCareRepository.boxName,
    ).get(HiveCareRepository.documentKey) as String;
    final saved = jsonDecode(encoded) as Map;
    expect(saved['version'], 3);
    expect(saved['tasks'], legacy['tasks']);
    expect(
      (saved['handovers'] as List).single['acknowledgment'],
      (legacy['handover'] as Map)['acknowledgment'],
    );
    migrated.dispose();
    await repository.close();
    repository = HiveCareRepository(directory: directory.path);
    final restored = CareSession(repository: repository);
    await restored.load();
    expect(restored.handover.id, 'handover-legacy-1');
    expect(restored.handover.note, 'A saved note from the first version.');
    expect(restored.handover.acknowledgment!.caregiverId, 'marco');
    expect(restored.activeCaregiver.id, 'ana');
    expect(
      Hive.box<dynamic>(HiveCareRepository.boxName)
          .get(HiveCareRepository.documentKey),
      encoded,
    );
    restored.dispose();
  });

  test(
    'invalid stored JSON remains unchanged until an explicit reset',
    () async {
      await repository.save(CareSnapshot.demo(now));
      final box = Hive.box<dynamic>(HiveCareRepository.boxName);
      await box.put(HiveCareRepository.documentKey, '{invalid');
      await expectLater(repository.load(), throwsFormatException);
      expect(box.get(HiveCareRepository.documentKey), '{invalid');
      await repository.reset(CareSnapshot.demo(now));
      expect((await repository.load())!.tasks, hasLength(4));
    },
  );

  test('physical corruption is not silently recovered; explicit reset can replace it', () async {
    await repository.save(CareSnapshot.demo(now));
    final path = Hive.box<dynamic>(HiveCareRepository.boxName).path!;
    await repository.close();
    final file = File(path);
    const damaged = [1, 2, 3, 4, 5];
    await file.writeAsBytes(damaged, flush: true);
    await expectLater(repository.load(), throwsA(anything));
    expect(await file.readAsBytes(), damaged);
    await repository.reset(CareSnapshot.demo(now));
    expect((await repository.load())!.activeCaregiverId, 'marco');
  });
}
