import '../models/care_models.dart';
import 'demo_care_data.dart';

/// The complete, versioned document saved by a care repository.
class CareSnapshot {
  CareSnapshot({
    required this.seededAt,
    required this.patient,
    required List<Caregiver> caregivers,
    required List<CareTask> tasks,
    required List<Handover> handovers,
    required this.activeCaregiverId,
    required this.nextTaskId,
    required this.nextHandoverId,
    this.onboardingCompleted = true,
    this.needsMigration = false,
  }) : caregivers = List.unmodifiable(caregivers),
       tasks = List.unmodifiable(tasks),
       handovers = List.unmodifiable(handovers);

  factory CareSnapshot.demo(DateTime now, {bool onboardingCompleted = false}) =>
      CareSnapshot(
        seededAt: now,
        patient: DemoCareData.patient,
        caregivers: DemoCareData.caregivers,
        tasks: DemoCareData.tasksFor(now),
        handovers: [DemoCareData.handoverFor(now)],
        activeCaregiverId: 'marco',
        nextTaskId: 1,
        nextHandoverId: 1,
        onboardingCompleted: onboardingCompleted,
      );

  final DateTime seededAt;
  final Patient patient;
  final List<Caregiver> caregivers;
  final List<CareTask> tasks;
  final List<Handover> handovers;
  Handover get handover => handovers.first;
  final String activeCaregiverId;
  final int nextTaskId;
  final int nextHandoverId;
  final bool onboardingCompleted;

  /// Set only when decoding an older document; never written to storage.
  final bool needsMigration;

  Map<String, Object?> toJson() => {
    'version': 3,
    'onboardingCompleted': onboardingCompleted,
    'seededAt': _encodeDate(seededAt),
    'patient': {'id': patient.id, 'name': patient.name, 'about': patient.about},
    'caregivers': [
      for (final caregiver in caregivers)
        {'id': caregiver.id, 'name': caregiver.name, 'role': caregiver.role},
    ],
    'tasks': [for (final task in tasks) _encodeTask(task)],
    'handovers': [
      for (final handover in handovers)
        {
          'id': handover.id,
          'outgoingCaregiverId': handover.outgoingCaregiverId,
          'incomingCaregiverId': handover.incomingCaregiverId,
          'note': handover.note,
          'writtenAt': _encodeDate(handover.writtenAt),
          'acknowledgment': _encodeRecord(handover.acknowledgment),
          'pendingTaskSnapshot': handover.pendingTaskSnapshot == null
              ? null
              : [
                  for (final task in handover.pendingTaskSnapshot!)
                    _encodeTask(task),
                ],
        },
    ],
    'activeCaregiverId': activeCaregiverId,
    'nextTaskId': nextTaskId,
    'nextHandoverId': nextHandoverId,
  };

  factory CareSnapshot.fromJson(Object? value) {
    try {
      final json = _map(value);
      final version = json['version'];
      if (version is! int || version < 1 || version > 3) {
        throw const FormatException('Unsupported saved data version.');
      }
      final patientJson = _map(json['patient']);
      final patient = Patient(
        id: _requiredString(patientJson['id']),
        name: _requiredString(patientJson['name']),
        about: patientJson['about'] as String,
      );
      final caregivers = [
        for (final item in json['caregivers'] as List)
          Caregiver(
            id: _requiredString(_map(item)['id']),
            name: _requiredString(_map(item)['name']),
            role: _requiredString(_map(item)['role']),
          ),
      ];
      final caregiverIds = caregivers.map((item) => item.id).toSet();
      if (caregivers.isEmpty || caregiverIds.length != caregivers.length) {
        throw const FormatException('Invalid caregiver IDs.');
      }
      String caregiverId(Object? value) {
        final id = _requiredString(value);
        if (!caregiverIds.contains(id)) {
          throw const FormatException('Unknown caregiver ID.');
        }
        return id;
      }

      CareRecord? record(Map<String, dynamic> json, String key) {
        // Missing records must not silently become pending/unacknowledged.
        if (!json.containsKey(key)) {
          throw const FormatException('Missing care record.');
        }
        if (json[key] == null) return null;
        final data = _map(json[key]);
        return CareRecord(
          caregiverId: caregiverId(data['caregiverId']),
          recordedAt: _decodeDate(data['recordedAt']),
        );
      }

      List<CareTask> decodeTasks(Object? value) {
        final tasks = [
          for (final item in value as List)
            CareTask(
              id: _requiredString(_map(item)['id']),
              title: _requiredString(_map(item)['title']),
              details: _map(item)['details'] as String,
              scheduledAt: _decodeDate(_map(item)['scheduledAt']),
              assignedCaregiverId: caregiverId(
                _map(item)['assignedCaregiverId'],
              ),
              completion: record(_map(item), 'completion'),
            ),
        ];
        if (tasks.map((task) => task.id).toSet().length != tasks.length) {
          throw const FormatException('Duplicate task IDs.');
        }
        return tasks;
      }

      final tasks = decodeTasks(json['tasks']);
      final handovers = <Handover>[];
      final savedHandovers = version == 1
          ? [json['handover']]
          : json['handovers'] as List;
      for (final item in savedHandovers) {
        final handoverJson = _map(item);
        if (version >= 2 && !handoverJson.containsKey('pendingTaskSnapshot')) {
          throw const FormatException('Missing task snapshot.');
        }
        final pendingSnapshot =
            version == 1 || handoverJson['pendingTaskSnapshot'] == null
            ? null
            : decodeTasks(handoverJson['pendingTaskSnapshot']);
        if (pendingSnapshot != null &&
            pendingSnapshot.any((task) => task.isComplete)) {
          throw const FormatException(
            'A pending snapshot contains completed tasks.',
          );
        }
        final handover = Handover(
          id: version == 1
              ? 'handover-legacy-1'
              : _requiredString(handoverJson['id']),
          outgoingCaregiverId: caregiverId(handoverJson['outgoingCaregiverId']),
          incomingCaregiverId: caregiverId(handoverJson['incomingCaregiverId']),
          note: handoverJson['note'] as String,
          writtenAt: _decodeDate(handoverJson['writtenAt']),
          acknowledgment: record(handoverJson, 'acknowledgment'),
          pendingTaskSnapshot: pendingSnapshot,
        );
        if (handover.incomingCaregiverId == handover.outgoingCaregiverId ||
            (handover.acknowledgment != null &&
                handover.acknowledgment!.caregiverId !=
                    handover.incomingCaregiverId)) {
          throw const FormatException('Invalid handover caregivers.');
        }
        handovers.add(handover);
      }
      if (handovers.isEmpty ||
          handovers.map((item) => item.id).toSet().length != handovers.length) {
        throw const FormatException('Invalid handover IDs.');
      }
      final nextTaskId = json['nextTaskId'] as int;
      if (nextTaskId < 1) throw const FormatException('Invalid next task ID.');
      final nextHandoverId = version == 1 ? 1 : json['nextHandoverId'] as int;
      if (nextHandoverId < 1) {
        throw const FormatException('Invalid next handover ID.');
      }

      return CareSnapshot(
        seededAt: _decodeDate(json['seededAt']),
        patient: patient,
        caregivers: caregivers,
        tasks: tasks,
        handovers: handovers,
        activeCaregiverId: caregiverId(json['activeCaregiverId']),
        nextTaskId: nextTaskId,
        nextHandoverId: nextHandoverId,
        // Existing installations have already entered the care app.
        onboardingCompleted: version < 3
            ? true
            : json['onboardingCompleted'] as bool,
        needsMigration: version < 3,
      );
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('The saved care document is unreadable.');
    }
  }

  static Map<String, dynamic> _map(Object? value) =>
      Map<String, dynamic>.from(value as Map);

  static Map<String, Object?> _encodeTask(CareTask task) => {
    'id': task.id,
    'title': task.title,
    'details': task.details,
    'scheduledAt': _encodeDate(task.scheduledAt),
    'assignedCaregiverId': task.assignedCaregiverId,
    'completion': _encodeRecord(task.completion),
  };

  static String _requiredString(Object? value) {
    final text = value as String;
    if (text.trim().isEmpty) {
      throw const FormatException('Missing required text.');
    }
    return text;
  }

  // Preserve the exact instant, microseconds, and UTC/local representation.
  static Map<String, Object> _encodeDate(DateTime date) => {
    'microsecondsSinceEpoch': date.microsecondsSinceEpoch,
    'isUtc': date.isUtc,
  };

  static DateTime _decodeDate(Object? value) {
    final data = _map(value);
    return DateTime.fromMicrosecondsSinceEpoch(
      data['microsecondsSinceEpoch'] as int,
      isUtc: data['isUtc'] as bool,
    );
  }

  static Map<String, Object>? _encodeRecord(CareRecord? record) =>
      record == null
      ? null
      : {
          'caregiverId': record.caregiverId,
          'recordedAt': _encodeDate(record.recordedAt),
        };
}
