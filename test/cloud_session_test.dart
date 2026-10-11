import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';

import 'helpers/fake_authenticated_backend.dart';

void main() {
  CloudCareSession session(FakeCloudRepository repo) => CloudCareSession(
    repository: repo,
    userId: repo.userId,
    circleId: 'circle',
  );
  test('uninvited account cannot load a known circle', () async {
    final state = session(FakeCloudRepository());
    await state.load();
    expect(state.isLoaded, isFalse);
    expect(state.loadError, isNotNull);
    state.dispose();
  });
  test('recipient acknowledges once, without completing tasks', () async {
    final repo = FakeCloudRepository(userId: 'recipient')..joined = true;
    final state = session(repo);
    await state.load();
    expect(await state.recordAcknowledgment('handover'), isTrue);
    final timestamp = state.handover.acknowledgment!.recordedAt;
    expect(state.handover.acknowledgment!.caregiverId, 'recipient');
    expect(state.pendingTasks, hasLength(1));
    expect(await state.recordAcknowledgment('handover'), isFalse);
    expect(repo.acknowledgmentCalls, 1);
    state.dispose();
    final restored = session(repo);
    await restored.load();
    expect(restored.handover.acknowledgment!.recordedAt, timestamp);
    expect(
      restored.handover.pendingTaskSnapshot!.single.title,
      'Original task',
    );
    restored.dispose();
  });
  test(
    'sender and patient cannot acknowledge; patient cannot complete',
    () async {
      for (final id in ['caregiver', 'patient']) {
        final repo = FakeCloudRepository(userId: id)..joined = true;
        final state = session(repo);
        await state.load();
        expect(await state.recordAcknowledgment('handover'), isFalse);
        expect(repo.acknowledgmentCalls, 0);
        if (id == 'patient') {
          expect(await state.recordCompletion('task'), isFalse);
          expect(state.canSendHandover, isFalse);
        }
        state.dispose();
      }
    },
  );
  test('completion uses authenticated actor, prevents duplicates, preserves snapshot', () async {
    final repo = FakeCloudRepository()..joined = true;
    final state = session(repo);
    await state.load();
    expect(await state.recordCompletion('task'), isTrue);
    expect(state.tasks.single.completion!.caregiverId, 'caregiver');
    expect(state.pendingTasks, isEmpty);
    expect(state.handover.pendingTaskSnapshot!.single.title, 'Original task');
    expect(state.handover.acknowledgment, isNull);
    expect(await state.recordCompletion('task'), isFalse);
    expect(repo.completionCalls, 1);
    state.dispose();
  });
  test(
    'cloud write failure does not optimistically complete or acknowledge',
    () async {
      final repo = FakeCloudRepository(userId: 'recipient')
        ..joined = true
        ..failWrite = true;
      final state = session(repo);
      await state.load();
      expect(await state.recordCompletion('task'), isFalse);
      expect(state.pendingTasks, hasLength(1));
      expect(state.saveError, contains('could not be confirmed'));
      expect(await state.recordAcknowledgment('handover'), isFalse);
      expect(state.handover.acknowledgment, isNull);
      repo.failWrite = false;
      await state.load();
      expect(state.saveError, isNull);
      state.dispose();
    },
  );
  test('failed refresh clears an unverified membership view', () async {
    final repo = FakeCloudRepository()..joined = true;
    final state = session(repo);
    await state.load();
    repo.joined = false;
    await state.load();
    expect(state.isLoaded, isFalse);
    expect(state.loadError, isNotNull);
    state.dispose();
  });
  test(
    'late response cannot repopulate disposed account/circle cache',
    () async {
      final repo = FakeCloudRepository()..joined = true;
      final state = session(repo);
      repo.pendingRead = Completer<CircleData>();
      final load = state.load();
      state.dispose();
      repo.pendingRead!.complete(repo.data);
      await load;
      expect(state.isLoaded, isFalse);
    },
  );
}
