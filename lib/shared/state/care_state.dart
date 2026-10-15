import 'package:flutter/foundation.dart';

import '../models/care_models.dart';
import '../models/task_recurrence.dart';
import '../models/handover_draft.dart';
import '../models/handover_review.dart';

/// UI contract shared by the isolated legacy demo and authenticated cloud state.
abstract class CareState extends ChangeNotifier {
  bool get isDemo => false;
  DateTime get date;
  bool get isLoaded;
  bool get isLoading;
  bool get isSaving;
  String? get loadError;
  String? get saveError;
  String? get realtimeError => null;
  bool get isReadOnly => false;
  bool get isOffline => false;
  DateTime? get lastSyncedAt => null;
  String? get cacheError => null;
  Patient get patient;
  List<Caregiver> get caregivers;
  List<CareTask> get tasks;
  bool get supportsRecurrence => false;
  List<TaskRecurrence> get recurrences => const [];
  Future<String?> createRecurringTask(RecurringTaskInput input) async => null;
  bool canStopRecurringTask(String id) => false;
  Future<bool> stopRecurringTask(String id) async => false;
  List<CareTask> get pendingTasks;
  List<Handover> get handovers;
  Caregiver get activeCaregiver;
  Caregiver caregiverById(String id);
  bool isCircleMember(String id) =>
      isLoaded && (patient.id == id || caregivers.any((c) => c.id == id));
  String taskAssignmentLabel(CareTask task) => task.assignedCaregiverId == null
      ? task.isComplete
            ? 'Unassigned when completed'
            : 'Needs assignment'
      : 'Assigned to ${caregiverById(task.assignedCaregiverId!).name}';
  bool handoverNeedsReview(Handover record) =>
      record.isAwaiting && isCircleMember(record.incomingCaregiverId);
  int pendingAssignmentCount(String id) =>
      pendingTasks.where((t) => t.assignedCaregiverId == id).length;
  bool canRemoveCaregiver(String id) => false;
  Future<bool> removeCaregiver(String id) async => false;
  Handover handoverById(String id);
  bool canAcknowledge(String id);
  bool get canCompleteTasks => isDemo || activeCaregiver.role == 'caregiver';
  bool get canSendHandover => canCompleteTasks && caregivers.length > 1;
  bool get canComposeHandover => isLoaded && canCompleteTasks && !isReadOnly;
  bool get supportsHandoverDrafts => false;
  bool get canEditHandoverDraft => false;
  bool get handoverDraftLoaded => true;
  bool get isDraftSaving => false;
  bool get hasUnsavedDraft => false;
  HandoverDraft? get handoverDraft => null;
  String? get draftError => null;
  Future<void> loadHandoverDraft() async {}
  void updateHandoverDraft(String note, String? recipientId) {}
  Future<bool> flushHandoverDraft() async => true;
  Future<bool> discardHandoverDraft() async => false;
  Future<HandoverReview?> reviewHandover({
    required String note,
    required String recipientId,
  }) async {
    if (!canSendHandover || isReadOnly) return null;
    return HandoverReview(
      userId: activeCaregiver.id,
      circleId: '',
      note: note,
      recipientId: recipientId,
      tasks: pendingTasks,
    );
  }

  Future<String?> sendReviewedHandover(HandoverReview review) =>
      sendHandover(note: review.note, receivingCaregiverId: review.recipientId);
  int get completedTaskCount => tasks.length - pendingTasks.length;
  Handover get handover => handovers.first;
  Future<void> load();
  Future<String?> submitTask({
    String? id,
    required String title,
    required String details,
    required DateTime scheduledAt,
    required String assignedCaregiverId,
  });
  Future<bool> recordCompletion(String id);
  bool canDeleteTask(String id) => false;
  Future<bool> deleteTask(String id) async => false;

  /// Returns the saved record's ID after confirmation, or null on failure.
  Future<String?> sendHandover({
    required String note,
    required String receivingCaregiverId,
  });
  Future<bool> recordAcknowledgment(String id);
  bool canCancelHandover(String id) => false;
  Future<bool> cancelHandover(String id, {required String reason}) async =>
      false;

  // Legacy demo controls are never shown by authenticated routes.
  bool get isResetting => false;
  bool get onboardingCompleted => true;
  bool get isCompletingOnboarding => false;
  bool get hasUnsavedChanges => false;
  String? get resetError => null;
  void selectCaregiver(String id) => throw UnsupportedError('Demo only');
  Future<bool> completeOnboarding() async => true;
  Future<bool> resetDemoData() async => false;
  Future<void> savePendingChanges() => load();
}
