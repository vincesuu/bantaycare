import '../../shared/data/offline_care_cache.dart';
import '../../shared/models/handover_draft.dart';
import 'reminder_controller.dart';

/// Hooks existing successful syncs and access cleanup without changing care RPCs.
class ReminderAwareCache implements OfflineCareCache {
  const ReminderAwareCache(this.inner, this.reminders);
  final OfflineCareCache inner;
  final ReminderController reminders;
  @override
  bool get supported => inner.supported;
  @override
  Future<void> bindUser(String? userId) async {
    final binding = inner.bindUser(userId);
    final notifications = reminders.bindUser(userId);
    await Future.wait([binding, notifications]);
    await reminders.reconcile();
  }

  @override
  Future<void> save(CachedCircle circle) async {
    await inner.save(circle);
    await reminders.circleSaved(circle);
  }

  @override
  Future<CachedCircle?> read(String userId, String circleId) =>
      inner.read(userId, circleId);
  @override
  Future<List<CachedCircle>> circles(String userId) => inner.circles(userId);
  @override
  Future<void> removeCircle(String userId, String circleId) async {
    final cleanup = inner.removeCircle(userId, circleId);
    final cancel = reminders.removeCircle(userId, circleId);
    await Future.wait([cleanup, cancel]);
  }

  @override
  Future<void> clearUser(String userId) async {
    final cleanup = inner.clearUser(userId);
    final cancel = reminders.userId == userId
        ? reminders.bindUser(null)
        : Future<void>.value();
    await Future.wait([cleanup, cancel]);
  }

  @override
  Future<HandoverDraft?> readDraft(
    String userId,
    String circleId, {
    required DateTime now,
  }) => inner.readDraft(userId, circleId, now: now);
  @override
  Future<void> saveDraft(HandoverDraft draft, {required DateTime now}) =>
      inner.saveDraft(draft, now: now);
  @override
  Future<void> deleteDraft(String userId, String circleId) =>
      inner.deleteDraft(userId, circleId);
}
