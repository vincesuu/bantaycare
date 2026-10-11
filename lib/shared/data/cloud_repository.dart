import '../models/care_models.dart';

class CloudRuleFailure implements Exception {
  const CloudRuleFailure(this.message);
  final String message;
}

class AccountProfile {
  const AccountProfile({
    required this.id,
    required this.name,
    required this.role,
  });
  final String id;
  final String name;
  final String role;
}

class CircleSummary {
  const CircleSummary({required this.id, required this.patientName});
  final String id;
  final String patientName;
}

class CircleData {
  const CircleData({
    required this.patient,
    required this.members,
    required this.tasks,
    required this.handovers,
  });
  final Patient patient;
  final List<Caregiver> members;
  final List<CareTask> tasks;
  final List<Handover> handovers;
}

class CircleInvite {
  const CircleInvite(this.code, this.expiresAt);
  final String code;
  final DateTime expiresAt;
}

/// Commands, rather than whole-document uploads, preserve server authority.
abstract class CloudRepository {
  Future<AccountProfile> profile();
  Future<List<CircleSummary>> circles();
  Future<String> createCircle(String about);
  Future<String> redeemInvite(String code);
  Future<CircleInvite> createInvite(String circleId);
  Future<CircleData> readCircle(String circleId);
  Future<String> saveTask(
    String circleId, {
    String? id,
    required String title,
    required String details,
    required DateTime scheduledAt,
    required String assignedCaregiverId,
  });
  Future<void> completeTask(String circleId, String id);
  Future<void> sendHandover(String circleId, String recipientId, String note);
  Future<void> acknowledge(String circleId, String id);
}
