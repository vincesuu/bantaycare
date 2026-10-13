import 'dart:convert';

import '../../shared/data/offline_care_cache.dart';

class ReminderTarget {
  const ReminderTarget({
    required this.userId,
    required this.circleId,
    required this.taskId,
    required this.dueAt,
    required this.expiresAt,
    required this.zone,
  });
  final String userId;
  final String circleId;
  final String taskId;
  final DateTime dueAt;
  final DateTime expiresAt;
  final String zone;
  String get key => jsonEncode([userId, circleId, taskId]);
  String get payload => jsonEncode({
    'version': 1,
    'user': userId,
    'circle': circleId,
    'task': taskId,
    'due': dueAt.toUtc().toIso8601String(),
    'expires': expiresAt.toUtc().toIso8601String(),
    'zone': zone,
  });
  static ReminderTarget? parse(String? payload) {
    try {
      final value = jsonDecode(payload!) as Map<String, dynamic>;
      if (value['version'] != 1) return null;
      final target = ReminderTarget(
        userId: value['user'] as String,
        circleId: value['circle'] as String,
        taskId: value['task'] as String,
        dueAt: DateTime.parse(value['due']),
        expiresAt: DateTime.parse(value['expires']),
        zone: value['zone'] as String,
      );
      if ([
        target.userId,
        target.circleId,
        target.taskId,
        target.zone,
      ].any((v) => v.isEmpty)) {
        return null;
      }
      return target;
    } catch (_) {
      return null;
    }
  }
}

class ScheduledReminder {
  const ScheduledReminder(this.id, this.target);
  final int id;
  final ReminderTarget target;
  static const title = 'BantayCare reminder';
  static const body =
      'You have a scheduled care task. Open BantayCare to check it.';
}

class PendingReminder {
  const PendingReminder(this.id, this.payload);
  final int id;
  final String? payload;
}

/// A bounded set of one-shot reminders, never a care write or recurring alarm.
List<ScheduledReminder> planReminders({
  required String userId,
  required List<CachedCircle> circles,
  required DateTime now,
  required String zone,
  int limit = 60,
  Set<int> reservedIds = const {},
}) {
  final targets = <String, ReminderTarget>{};
  for (final circle in circles) {
    if (circle.userId != userId ||
        !circle.validAt(now) ||
        !circle.data.members.any(
          (m) => m.id == userId && m.role == 'caregiver',
        )) {
      continue;
    }
    final expiry = circle.verifiedAt.toUtc().add(CachedCircle.lifetime);
    for (final task in circle.data.tasks) {
      final due = task.scheduledAt.toUtc();
      if (task.isComplete ||
          task.assignedCaregiverId != userId ||
          !due.isAfter(now.toUtc()) ||
          !due.isBefore(expiry)) {
        continue;
      }
      final target = ReminderTarget(
        userId: userId,
        circleId: circle.circleId,
        taskId: task.id,
        dueAt: due,
        expiresAt: expiry,
        zone: zone,
      );
      targets[target.key] = target;
    }
  }
  final sorted = targets.values.toList()
    ..sort((a, b) {
      final time = a.dueAt.compareTo(b.dueAt);
      return time == 0 ? a.key.compareTo(b.key) : time;
    });
  final ids = <int>{...reservedIds};
  return [
    for (final target in sorted.take(limit))
      ScheduledReminder(_id(target.key, ids), target),
  ];
}

int _id(String key, Set<int> used) {
  var value = 0x811c9dc5;
  for (final byte in utf8.encode(key)) {
    value = ((value ^ byte) * 0x01000193) & 0x7fffffff;
  }
  while (value == 0 || used.contains(value)) {
    value = (value + 1) & 0x7fffffff;
  }
  used.add(value);
  return value;
}
