import 'care_models.dart';

/// Calendar dates and wall times are strings, never device-zone UTC instants.
class RecurringTaskInput {
  const RecurringTaskInput({
    required this.title,
    required this.details,
    required this.repeatKind,
    required this.weekdays,
    required this.startDate,
    required this.localTime,
    required this.timeZone,
    required this.endDate,
    required this.assignedCaregiverId,
  });
  final String title;
  final String details;
  final String repeatKind;
  final List<int> weekdays;
  final String startDate;
  final String localTime;
  final String timeZone;
  final String? endDate;
  final String assignedCaregiverId;
}

class TaskRecurrence {
  const TaskRecurrence({
    required this.id,
    required this.title,
    required this.repeatKind,
    required this.weekdays,
    required this.startDate,
    required this.localTime,
    required this.timeZone,
    required this.endDate,
    required this.assignedCaregiverId,
    this.stopped,
    this.generatedThrough,
  });
  final String id;
  final String title;
  final String repeatKind;
  final List<int> weekdays;
  final String startDate;
  final String localTime;
  final String timeZone;
  final String? endDate;
  final String? assignedCaregiverId;
  final CareRecord? stopped;
  final String? generatedThrough;
  static const dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  String get repeatLabel => repeatKind == 'daily'
      ? 'Daily'
      : weekdays.map((day) => dayNames[day - 1]).join(', ');
  String get summary =>
      '$repeatLabel · ${localTime.substring(0, 5)} · $timeZone';

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'repeat_kind': repeatKind,
    'weekdays': weekdays,
    'start_date': startDate,
    'local_time': localTime,
    'time_zone': timeZone,
    'end_date': endDate,
    'assigned_to': assignedCaregiverId,
    'generated_through': generatedThrough,
    'stopped_by': stopped?.caregiverId,
    'stopped_at': stopped?.recordedAt.toUtc().toIso8601String(),
  };
  factory TaskRecurrence.fromJson(Map<String, dynamic> json) => TaskRecurrence(
    id: json['id'],
    title: json['title'],
    repeatKind: json['repeat_kind'],
    weekdays: List<int>.from(json['weekdays']),
    startDate: json['start_date'],
    localTime: json['local_time'],
    timeZone: json['time_zone'],
    endDate: json['end_date'],
    assignedCaregiverId: json['assigned_to'],
    generatedThrough: json['generated_through'],
    stopped: json['stopped_at'] == null
        ? null
        : CareRecord(
            caregiverId: json['stopped_by'],
            recordedAt: DateTime.parse(json['stopped_at']).toLocal(),
          ),
  );
}

String scheduleDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
