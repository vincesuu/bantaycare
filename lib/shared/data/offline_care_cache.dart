import '../models/care_models.dart';
import '../models/task_recurrence.dart';
import '../models/handover_draft.dart';
import '../models/circle_tools.dart';
import 'cloud_repository.dart';

class CachedCircle {
  const CachedCircle({
    required this.userId,
    required this.circleId,
    required this.verifiedAt,
    required this.data,
  });
  static const lifetime = Duration(hours: 24);
  final String userId;
  final String circleId;
  final DateTime verifiedAt;
  final CircleData data;

  bool validAt(DateTime now) {
    final age = now.toUtc().difference(verifiedAt.toUtc());
    return age >= Duration.zero &&
        age < lifetime &&
        data.members.any((member) => member.id == userId);
  }

  Map<String, dynamic> toJson() => {
    'version': 1,
    'userId': userId,
    'circleId': circleId,
    'verifiedAt': verifiedAt.toUtc().toIso8601String(),
    'patient': {
      'id': data.patient.id,
      'name': data.patient.name,
      'about': data.patient.about,
    },
    'members': data.members.map(_identity).toList(),
    'identities': data.identities.map(_identity).toList(),
    'tasks': data.tasks.map(_task).toList(),
    'recurrences': data.recurrences.map((r) => r.toJson()).toList(),
    'contacts': data.contacts.map((c) => c.toJson()).toList(),
    'handovers': [
      for (final h in data.handovers)
        {
          'id': h.id,
          'sender': h.outgoingCaregiverId,
          'recipient': h.incomingCaregiverId,
          'note': h.note,
          'writtenAt': h.writtenAt.toUtc().toIso8601String(),
          'acknowledgment': _record(h.acknowledgment),
          'cancellation': h.cancellation == null
              ? null
              : {
                  'actor': h.cancellation!.caregiverId,
                  'at': h.cancellation!.recordedAt.toUtc().toIso8601String(),
                  'reason': h.cancellation!.reason,
                },
          'snapshot': h.pendingTaskSnapshot?.map(_task).toList(),
        },
    ],
  };

  factory CachedCircle.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1) {
      throw const FormatException('Unsupported offline cache.');
    }
    final p = json['patient'];
    List<Caregiver> identities(String key) => [
      for (final i in json[key])
        Caregiver(id: i['id'], name: i['name'], role: i['role']),
    ];
    return CachedCircle(
      userId: json['userId'],
      circleId: json['circleId'],
      verifiedAt: DateTime.parse(json['verifiedAt']),
      data: CircleData(
        contacts: [
          for (final c in json['contacts'] as List? ?? [])
            EmergencyContact.fromJson(Map<String, dynamic>.from(c)),
        ],
        patient: Patient(id: p['id'], name: p['name'], about: p['about']),
        members: identities('members'),
        identities: identities('identities'),
        tasks: [for (final t in json['tasks']) _decodeTask(t)],
        recurrences: [
          for (final r in json['recurrences'] as List? ?? [])
            TaskRecurrence.fromJson(Map<String, dynamic>.from(r)),
        ],
        handovers: [
          for (final h in json['handovers'])
            Handover(
              id: h['id'],
              outgoingCaregiverId: h['sender'],
              incomingCaregiverId: h['recipient'],
              note: h['note'],
              writtenAt: DateTime.parse(h['writtenAt']).toLocal(),
              acknowledgment: _decodeRecord(h['acknowledgment']),
              cancellation: h['cancellation'] == null
                  ? null
                  : HandoverCancellation(
                      caregiverId: h['cancellation']['actor'],
                      recordedAt: DateTime.parse(h['cancellation']['at'])
                          .toLocal(),
                      reason: h['cancellation']['reason'],
                    ),
              pendingTaskSnapshot: h['snapshot'] == null
                  ? null
                  : [for (final t in h['snapshot']) _decodeTask(t)],
            ),
        ],
      ),
    );
  }

  static Map<String, dynamic> _identity(Caregiver i) => {
    'id': i.id,
    'name': i.name,
    'role': i.role,
  };
  static Map<String, dynamic>? _record(CareRecord? r) => r == null
      ? null
      : {'actor': r.caregiverId, 'at': r.recordedAt.toUtc().toIso8601String()};
  static Map<String, dynamic> _task(CareTask t) => {
    'id': t.id,
    'title': t.title,
    'details': t.details,
    'scheduledAt': t.scheduledAt.toUtc().toIso8601String(),
    'assignedTo': t.assignedCaregiverId,
    'completion': _record(t.completion),
    'recurrenceId': t.recurrenceId,
    'occurrenceDate': t.occurrenceDate,
  };
  static CareRecord? _decodeRecord(dynamic r) => r == null
      ? null
      : CareRecord(
          caregiverId: r['actor'],
          recordedAt: DateTime.parse(r['at']).toLocal(),
        );
  static CareTask _decodeTask(dynamic t) => CareTask(
    id: t['id'],
    title: t['title'],
    details: t['details'],
    scheduledAt: DateTime.parse(t['scheduledAt']).toLocal(),
    assignedCaregiverId: t['assignedTo'],
    completion: _decodeRecord(t['completion']),
    recurrenceId: t['recurrenceId'],
    occurrenceDate: t['occurrenceDate'],
  );
}

/// Stores membership-checked care reads and private local handover drafts.
/// Shared care writes and legacy demo data never enter this store.
/// Implementations invalidate pending operations synchronously on scope changes.
abstract class OfflineCareCache {
  bool get supported;
  Future<void> bindUser(String? userId);
  Future<void> save(CachedCircle circle);
  Future<CachedCircle?> read(String userId, String circleId);
  Future<List<CachedCircle>> circles(String userId);
  Future<void> removeCircle(String userId, String circleId);
  Future<void> clearUser(String userId);
  Future<HandoverDraft?> readDraft(
    String userId,
    String circleId, {
    required DateTime now,
  });
  Future<void> saveDraft(HandoverDraft draft, {required DateTime now});
  Future<void> deleteDraft(String userId, String circleId);
}

class NoOfflineCareCache implements OfflineCareCache {
  const NoOfflineCareCache();
  @override
  bool get supported => false;
  @override
  Future<void> bindUser(String? userId) async {}
  @override
  Future<void> save(CachedCircle circle) async {}
  @override
  Future<CachedCircle?> read(String userId, String circleId) async => null;
  @override
  Future<List<CachedCircle>> circles(String userId) async => [];
  @override
  Future<void> removeCircle(String userId, String circleId) async {}
  @override
  Future<void> clearUser(String userId) async {}
  @override
  Future<HandoverDraft?> readDraft(
    String userId,
    String circleId, {
    required DateTime now,
  }) async => null;
  @override
  Future<void> saveDraft(HandoverDraft draft, {required DateTime now}) async =>
      throw UnsupportedError('Local drafts require mobile encrypted storage.');
  @override
  Future<void> deleteDraft(String userId, String circleId) async {}
}
