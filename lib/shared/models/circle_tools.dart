class EmergencyContact {
  const EmergencyContact({
    required this.id,
    required this.name,
    required this.relationship,
    required this.phone,
  });
  final String id, name, relationship, phone;
  factory EmergencyContact.fromJson(Map<String, dynamic> json) =>
      EmergencyContact(
        id: json['id'],
        name: json['name'],
        relationship: json['relationship'],
        phone: json['phone'],
      );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'relationship': relationship,
    'phone': phone,
  };
  String get dialNumber => phone.replaceAll(RegExp(r'[^+0-9]'), '');
  static bool validPhone(String value) =>
      value.length <= 40 &&
      RegExp(r'^\+?[0-9() .-]+$').hasMatch(value.trim()) &&
      value.replaceAll(RegExp(r'[^0-9]'), '').length >= 3 &&
      value.replaceAll(RegExp(r'[^0-9]'), '').length <= 15;
}

class CareActivity {
  const CareActivity({
    required this.id,
    required this.timestamp,
    required this.kind,
    required this.actorName,
    required this.entityId,
    this.actorId,
    this.targetId,
    this.targetName,
    this.title,
  });
  final String id, timestamp, kind, actorName, entityId;
  final String? actorId, targetId, targetName, title;
  DateTime get recordedAt => DateTime.parse(timestamp);
  factory CareActivity.fromJson(Map<String, dynamic> row) => CareActivity(
    id: row['id'],
    timestamp: row['recorded_at'],
    kind: row['kind'],
    actorName: row['actor_name'],
    actorId: row['actor_id'],
    entityId: row['entity_id'],
    targetId: row['target_id'],
    targetName: row['target_name'],
    title: row['details']?['title'],
  );
  String get label => switch (kind) {
    'task_created' => 'Task created',
    'task_edited' => 'Task edited',
    'task_completed' => 'Task completed',
    'task_deleted' => 'Task deleted',
    'recurrence_stopped' => 'Repeating schedule stopped',
    'handover_created' => 'Handover sent',
    'handover_acknowledged' => 'Handover acknowledged',
    'handover_canceled' => 'Handover canceled',
    'caregiver_joined' => 'Caregiver joined',
    'caregiver_removed' => 'Caregiver removed',
    _ => 'Care activity',
  };
}

class ActivityPageData {
  const ActivityPageData(this.events, this.hasMore);
  final List<CareActivity> events;
  final bool hasMore;
  factory ActivityPageData.fromJson(Map<String, dynamic> row) {
    final size = row['page_size'] as int;
    final all = (row['events'] as List)
        .map((e) => CareActivity.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return ActivityPageData(
      List.unmodifiable(all.take(size)),
      all.length > size,
    );
  }
}
