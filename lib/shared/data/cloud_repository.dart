import '../models/care_models.dart';
import '../models/task_recurrence.dart';
import '../models/circle_tools.dart';

class CloudRuleFailure implements Exception {
  const CloudRuleFailure(this.message);
  final String message;
}

class CloudAccessFailure extends CloudRuleFailure {
  const CloudAccessFailure(super.message, {this.authentication = false});
  final bool authentication;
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
    this.identities = const [],
    this.recurrences = const [],
    this.contacts = const [],
  });
  final Patient patient;
  final List<Caregiver> members;
  final List<CareTask> tasks;
  final List<TaskRecurrence> recurrences;
  final List<Handover> handovers;
  final List<EmergencyContact> contacts;

  /// Minimal circle-scoped display identities, including former members.
  final List<Caregiver> identities;
}

class CircleInvite {
  const CircleInvite(this.code, this.expiresAt);
  final String code;
  final DateTime expiresAt;
}

enum CircleConnection { connected, disconnected }

/// An invalidation hint, never a replacement for a membership-checked read.
class CircleUpdate {
  const CircleUpdate(this.circleId, {this.membershipRevoked = false});
  final String circleId;
  final bool membershipRevoked;
}

abstract class CircleSubscription {
  Future<void> close();
}

/// Commands, rather than whole-document uploads, preserve server authority.
abstract class CloudRepository {
  Future<AccountProfile> profile();
  Future<List<CircleSummary>> circles();
  Future<String> createCircle(String about);
  Future<String> redeemInvite(String code);
  Future<CircleInvite> createInvite(String circleId);
  Future<CircleData> readCircle(String circleId);
  CircleSubscription watchCircle(
    String circleId, {
    required void Function(CircleUpdate update) onUpdate,
    required void Function(CircleConnection connection) onConnection,
  });
  Future<String> saveTask(
    String circleId, {
    String? id,
    required String title,
    required String details,
    required DateTime scheduledAt,
    required String assignedCaregiverId,
  });
  Future<void> completeTask(String circleId, String id);
  Future<void> deleteTask(String circleId, String id);
  Future<String> sendHandover(String circleId, String recipientId, String note);
  Future<void> acknowledge(String circleId, String id);
  Future<void> cancelHandover(String circleId, String id, String reason);
  Future<void> removeCaregiver(String circleId, String caregiverId);
  Future<String> createRecurringTask(String circleId, RecurringTaskInput input);
  Future<void> stopRecurringTask(String circleId, String recurrenceId);
}
