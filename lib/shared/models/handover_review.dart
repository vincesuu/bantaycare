import 'dart:convert';

import 'care_models.dart';

/// A client review, never the server's final immutable snapshot.
class HandoverReview {
  HandoverReview({
    required this.userId,
    required this.circleId,
    required this.note,
    required this.recipientId,
    required List<CareTask> tasks,
  }) : tasks = List.unmodifiable(tasks);
  final String userId;
  final String circleId;
  final String note;
  final String recipientId;
  final List<CareTask> tasks;

  bool matchesTasks(List<CareTask> current) =>
      _contents(tasks) == _contents(current);
  static String _contents(List<CareTask> tasks) {
    final sorted = tasks.toList()..sort((a, b) => a.id.compareTo(b.id));
    return jsonEncode([
      for (final t in sorted)
        [
          t.id,
          t.title,
          t.details,
          t.scheduledAt.toUtc().toIso8601String(),
          t.assignedCaregiverId,
        ],
    ]);
  }
}
