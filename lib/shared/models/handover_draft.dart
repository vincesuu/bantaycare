/// Local composition only. These fields never represent a sent handover.
class HandoverDraft {
  const HandoverDraft({
    required this.userId,
    required this.circleId,
    required this.note,
    required this.updatedAt,
    this.recipientId,
    this.checkHistoryBeforeRetry = false,
  });
  final String userId;
  final String circleId;
  final String note;
  final String? recipientId;
  final DateTime updatedAt;
  final bool checkHistoryBeforeRetry;

  Map<String, dynamic> toJson() => {
    'version': 1,
    'userId': userId,
    'circleId': circleId,
    'note': note,
    'recipientId': recipientId,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'checkHistoryBeforeRetry': checkHistoryBeforeRetry,
  };

  factory HandoverDraft.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1 || (json['note'] as String).length > 10000) {
      throw const FormatException('Unsupported handover draft.');
    }
    return HandoverDraft(
      userId: json['userId'],
      circleId: json['circleId'],
      note: json['note'],
      recipientId: json['recipientId'],
      updatedAt: DateTime.parse(json['updatedAt']),
      checkHistoryBeforeRetry: json['checkHistoryBeforeRetry'] ?? false,
    );
  }
}
