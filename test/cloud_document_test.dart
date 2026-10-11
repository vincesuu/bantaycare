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
      {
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
  test('empty saved cloud records stay empty, without any demo seeding', () {
    final data = document()
      ..['tasks'] = []
      ..['handovers'] = []
      ..['snapshots'] = [];
    final state = SupabaseCareRepository.decodeCircle(data);
    expect(state.tasks, isEmpty);
    expect(state.handovers, isEmpty);
  });
}
