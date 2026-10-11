import 'package:flutter_test/flutter_test.dart';
import 'package:bantaycare/shared/data/supabase_care_repository.dart';

void main() {
  Map<String, dynamic> document() => {
    'circle': {
      'id': 'circle',
      'patient_id': 'patient',
      'about': 'Patient summary',
    },
    'members': [
      {'id': 'patient', 'display_name': 'Test Patient', 'role': 'patient'},
      {'id': 'sender', 'display_name': 'Test Sender', 'role': 'caregiver'},
      {
        'id': 'recipient',
        'display_name': 'Test Recipient',
        'role': 'caregiver',
      },
    ],
    'tasks': [
      {
        'id': 'task',
        'title': 'Edited task',
        'instructions': 'Current instructions',
        'scheduled_at': '2030-01-02T01:00:00.123456+00:00',
        'assigned_to': 'sender',
        'completed_by': 'recipient',
        'completed_at': '2030-01-02T02:01:02.654321+00:00',
      },
    ],
    'handovers': [
      <String, dynamic>{
        'id': 'handover',
        'sender_id': 'sender',
        'recipient_id': 'recipient',
        'note': 'Original note',
        'sent_at': '2030-01-01T12:00:00.111222+00:00',
        'acknowledged_by': 'recipient',
        'acknowledged_at': '2030-01-02T02:00:00.222333+00:00',
      },
    ],
    'snapshots': [
      {
        'handover_id': 'handover',
        'task_id': 'task',
        'title': 'Original task',
        'instructions': 'Original instructions',
        'scheduled_at': '2030-01-02T01:00:00.123456+00:00',
        'assigned_to': 'recipient',
      },
    ],
  };
  test(
    'cloud document restores IDs, assignments and precise timestamp instants',
    () {
      final state = SupabaseCareRepository.decodeCircle(document());
      expect(state.patient.id, 'patient');
      expect(state.tasks.single.id, 'task');
      expect(state.tasks.single.assignedCaregiverId, 'sender');
      expect(
        state.tasks.single.scheduledAt.toUtc(),
        DateTime.utc(2030, 1, 2, 1, 0, 0, 123, 456),
      );
      expect(state.tasks.single.completion!.caregiverId, 'recipient');
      expect(
        state.tasks.single.completion!.recordedAt.toUtc(),
        DateTime.utc(2030, 1, 2, 2, 1, 2, 654, 321),
      );
      final handover = state.handovers.single;
      expect(handover.id, 'handover');
      expect(
        handover.writtenAt.toUtc(),
        DateTime.utc(2030, 1, 1, 12, 0, 0, 111, 222),
      );
      expect(
        handover.acknowledgment!.recordedAt.toUtc(),
        DateTime.utc(2030, 1, 2, 2, 0, 0, 222, 333),
      );
      final snapshot = handover.pendingTaskSnapshot!.single;
      expect(snapshot.id, 'task');
      expect(snapshot.title, 'Original task');
      expect(snapshot.assignedCaregiverId, 'recipient');
      expect(snapshot.isComplete, isFalse);
      expect(state.tasks.single.title, 'Edited task');
      expect(state.tasks.single.isComplete, isTrue);
      expect(
        () => handover.pendingTaskSnapshot!.clear(),
        throwsUnsupportedError,
      );
    },
  );

  test('removed identity and unassigned live/snapshot tasks restore without profile access', () {
    final json = document();
    (json['members'] as List).removeWhere((m) => m['id'] == 'recipient');
    json['identities'] = [
      {
        'id': 'recipient',
        'display_name': 'Historical Recipient',
        'role': 'caregiver',
      },
    ];
    json['tasks'] = List<dynamic>.of(json['tasks'] as List);
    json['snapshots'] = List<dynamic>.of(json['snapshots'] as List);
    (json['tasks'] as List).add({
      'id': 'unassigned',
      'title': 'Unassigned care',
      'instructions': '',
      'scheduled_at': '2030-01-02T01:00:00.123456Z',
      'assigned_to': null,
      'completed_at': null,
    });
    (json['snapshots'] as List).add({
      'handover_id': 'handover',
      'task_id': 'unassigned',
      'title': 'Unassigned when sent',
      'instructions': '',
      'scheduled_at': '2030-01-02T01:00:00.123456Z',
      'assigned_to': null,
    });
    final restored = SupabaseCareRepository.decodeCircle(json);
    expect(restored.members.any((m) => m.id == 'recipient'), isFalse);
    expect(restored.identities.single.name, 'Historical Recipient');
    expect(restored.tasks.last.assignedCaregiverId, isNull);
    expect(restored.tasks.first.completion!.caregiverId, 'recipient');
    expect(
      restored.handovers.single.pendingTaskSnapshot!.last.assignedCaregiverId,
      isNull,
    );
    expect(
      restored.handovers.single.pendingTaskSnapshot!.first.assignedCaregiverId,
      'recipient',
    );
  });
  test('empty saved cloud records stay empty, without any demo seeding', () {
    final data = document()
      ..['tasks'] = []
      ..['handovers'] = []
      ..['snapshots'] = [];
    final state = SupabaseCareRepository.decodeCircle(data);
    expect(state.tasks, isEmpty);
    expect(state.handovers, isEmpty);
  });
  test('restart restores cancellation with precise server time and deleted snapshot', () {
    final data = document()..['tasks'] = [];
    final record = (data['handovers'] as List).single as Map<String, dynamic>;
    record.addAll({
      'acknowledged_by': null,
      'acknowledged_at': null,
      'canceled_by': 'sender',
      'canceled_at': '2030-01-02T03:04:05.123456+00:00',
      'cancellation_reason': 'A new plan replaces this handover.',
    });
    final state = SupabaseCareRepository.decodeCircle(data);
    final handover = state.handovers.single;
    expect(handover.id, 'handover');
    expect(handover.isAwaiting, isFalse);
    expect(handover.acknowledgment, isNull);
    expect(handover.cancellation!.caregiverId, 'sender');
    expect(
      handover.cancellation!.recordedAt.toUtc(),
      DateTime.utc(2030, 1, 2, 3, 4, 5, 123, 456),
    );
    expect(handover.cancellation!.reason, 'A new plan replaces this handover.');
    expect(handover.note, 'Original note');
    expect(handover.pendingTaskSnapshot!.single.title, 'Original task');
    expect(
      handover.pendingTaskSnapshot!.single.assignedCaregiverId,
      'recipient',
    );
    expect(state.tasks, isEmpty);
  });
  test(
    'pre-cancellation document still restores pending and acknowledged history',
    () {
      final data = document();
      expect(
        SupabaseCareRepository.decodeCircle(data).handovers.single.cancellation,
        isNull,
      );
      final record = (data['handovers'] as List).single as Map<String, dynamic>;
      record['acknowledged_at'] = null;
      record['acknowledged_by'] = null;
      final handover = SupabaseCareRepository.decodeCircle(data)
          .handovers
          .single;
      expect(handover.isAwaiting, isTrue);
      expect(handover.cancellation, isNull);
    },
  );
  test('restoration retains immutable snapshot and acknowledgment after task deletion', () {
    final data = document()..['tasks'] = [];
    final state = SupabaseCareRepository.decodeCircle(data);
    expect(state.tasks, isEmpty);
    final handover = state.handovers.single;
    expect(handover.pendingTaskSnapshot!.single.id, 'task');
    expect(handover.pendingTaskSnapshot!.single.title, 'Original task');
    expect(handover.acknowledgment!.caregiverId, 'recipient');
    expect(
      handover.acknowledgment!.recordedAt.toUtc(),
      DateTime.utc(2030, 1, 2, 2, 0, 0, 222, 333),
    );
  });
}
