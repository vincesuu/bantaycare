class Patient {
  const Patient({required this.id, required this.name, required this.about});

  final String id;
  final String name;
  final String about;
}

class Caregiver {
  const Caregiver({required this.id, required this.name, required this.role});

  final String id;
  final String name;
  final String role;
}

class CareRecord {
  const CareRecord({required this.caregiverId, required this.recordedAt});

  final String caregiverId;
  final DateTime recordedAt;
}

class HandoverCancellation {
  const HandoverCancellation({
    required this.caregiverId,
    required this.recordedAt,
    required this.reason,
  });
  final String caregiverId;
  final DateTime recordedAt;
  final String reason;
}

class CareTask {
  const CareTask({
    required this.id,
    required this.title,
    required this.details,
    required this.scheduledAt,
    required this.assignedCaregiverId,
    this.completion,
    this.recurrenceId,
    this.occurrenceDate,
  });

  final String id;
  final String title;
  final String details;
  final DateTime scheduledAt;
  final String? assignedCaregiverId;
  final CareRecord? completion;
  final String? recurrenceId;
  final String? occurrenceDate;
  bool get isRecurring => recurrenceId != null;

  bool get isComplete => completion != null;

  CareTask complete(CareRecord record) => CareTask(
    id: id,
    title: title,
    details: details,
    scheduledAt: scheduledAt,
    assignedCaregiverId: assignedCaregiverId,
    completion: record,
    recurrenceId: recurrenceId,
    occurrenceDate: occurrenceDate,
  );
}

class Handover {
  Handover({
    required this.id,
    required this.outgoingCaregiverId,
    required this.incomingCaregiverId,
    required this.note,
    required this.writtenAt,
    required List<CareTask>? pendingTaskSnapshot,
    this.acknowledgment,
    this.cancellation,
  }) : pendingTaskSnapshot = pendingTaskSnapshot == null
           ? null
           : List.unmodifiable(pendingTaskSnapshot);

  final String id;
  final String outgoingCaregiverId;
  final String incomingCaregiverId;
  final String note;
  final DateTime writtenAt;

  /// Null only for migrated handovers whose original snapshot was not stored.
  final List<CareTask>? pendingTaskSnapshot;
  final CareRecord? acknowledgment;
  final HandoverCancellation? cancellation;
  bool get isAwaiting => acknowledgment == null && cancellation == null;
  bool get isCanceled => cancellation != null;

  Handover acknowledge(CareRecord record) {
    if (!isAwaiting) throw StateError('Handover is already resolved.');
    return Handover(
      id: id,
      outgoingCaregiverId: outgoingCaregiverId,
      incomingCaregiverId: incomingCaregiverId,
      note: note,
      writtenAt: writtenAt,
      pendingTaskSnapshot: pendingTaskSnapshot,
      acknowledgment: record,
    );
  }

  Handover cancel(HandoverCancellation record) {
    if (!isAwaiting) throw StateError('Handover is already resolved.');
    return Handover(
      id: id,
      outgoingCaregiverId: outgoingCaregiverId,
      incomingCaregiverId: incomingCaregiverId,
      note: note,
      writtenAt: writtenAt,
      pendingTaskSnapshot: pendingTaskSnapshot,
      cancellation: record,
    );
  }
}
