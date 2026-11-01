import 'dart:async';

import '../data/cloud_repository.dart';
import '../data/connection_failure.dart';
import '../data/offline_care_cache.dart';
import '../models/care_models.dart';
import '../models/task_recurrence.dart';
import '../models/handover_draft.dart';
import '../models/handover_review.dart';
import '../models/circle_tools.dart';
import 'care_state.dart';
import 'handover_draft_state.dart';

/// User/circle scoped live data with optional verified, read-only mobile cache.
class CloudCareSession extends CareState {
  CloudCareSession({
    required this.repository,
    required this.userId,
    required this.circleId,
    this.cache = const NoOfflineCareCache(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _drafts = HandoverDraftState(
      cache: cache,
      userId: userId,
      circleId: circleId,
      clock: _clock,
      canEdit: () => canEditHandoverDraft,
    )..addListener(_notify);
  }
  late final HandoverDraftState _drafts;
  final CloudRepository repository;
  final String userId;
  final String circleId;
  final OfflineCareCache cache;
  final DateTime Function() _clock;
  bool _offline = false;
  bool _verificationPending = false;
  DateTime? _lastSyncedAt;
  String? _cacheError;
  Timer? _expiryTimer;
  Timer? _reconnectTimer;
  @override
  bool get isOffline => _offline;
  @override
  bool get isReadOnly => _offline || _verificationPending;
  @override
  DateTime? get lastSyncedAt => _lastSyncedAt;
  @override
  String? get cacheError => _cacheError;
  CircleData? _data;
  int syncRevision = 0;
  List<EmergencyContact> get emergencyContacts =>
      List.unmodifiable(_data!.contacts);
  Future<void> rejectAccess(CloudAccessFailure failure) async {
    invalidateCircleAccess(authentication: failure.authentication);
    await _purgeCache(authentication: failure.authentication);
  }

  bool _loading = false;
  bool _saving = false;
  bool _disposed = false;
  bool _needsRefresh = false;
  CircleSubscription? _subscription;
  Timer? _refreshTimer;
  bool _refreshRequested = false;
  bool _manualRefreshRequested = false;
  bool _disconnected = false;
  int _generation = 0;
  int _watchGeneration = 0;
  String? _loadError;
  String? _saveError;
  String? _realtimeError;
  @override
  DateTime get date => _clock();
  @override
  bool get isLoaded =>
      _data != null &&
      ((!_offline && !_verificationPending) ||
          (_lastSyncedAt != null &&
              _clock().toUtc().difference(_lastSyncedAt!.toUtc()) >=
                  Duration.zero &&
              _clock().toUtc().difference(_lastSyncedAt!.toUtc()) <
                  CachedCircle.lifetime));
  @override
  bool get isLoading => _loading;
  @override
  bool get isSaving => _saving;
  @override
  String? get loadError => _loadError;
  @override
  String? get saveError => _saveError;
  @override
  String? get realtimeError => _realtimeError;
  @override
  Patient get patient => _data!.patient;
  @override
  List<Caregiver> get caregivers =>
      List.unmodifiable(_data!.members.where((m) => m.role == 'caregiver'));
  @override
  List<CareTask> get tasks => List.unmodifiable(_data!.tasks);
  @override
  bool get supportsRecurrence => true;
  @override
  List<TaskRecurrence> get recurrences => List.unmodifiable(_data!.recurrences);
  @override
  Future<String?> createRecurringTask(RecurringTaskInput input) =>
      _write(() => repository.createRecurringTask(circleId, input));
  @override
  bool canStopRecurringTask(String id) =>
      isLoaded &&
      !_disposed &&
      !isReadOnly &&
      !_saving &&
      !_loading &&
      !_needsRefresh &&
      recurrences.any((r) => r.id == id && r.stopped == null);
  @override
  Future<bool> stopRecurringTask(String id) async {
    if (!canStopRecurringTask(id)) return false;
    return await _write(() async {
          await repository.stopRecurringTask(circleId, id);
          return true;
        }) ??
        false;
  }

  @override
  List<CareTask> get pendingTasks =>
      List.unmodifiable(tasks.where((t) => !t.isComplete));
  @override
  List<Handover> get handovers => List.unmodifiable(_data!.handovers);
  @override
  Caregiver get activeCaregiver => caregiverById(userId);
  @override
  Caregiver caregiverById(String id) =>
      _data!.members.where((m) => m.id == id).firstOrNull ??
      _data!.identities.where((m) => m.id == id).firstOrNull ??
      Caregiver(id: id, name: 'Former circle member', role: 'caregiver');
  @override
  bool isCircleMember(String id) =>
      isLoaded && _data!.members.any((m) => m.id == id);
  @override
  bool canRemoveCaregiver(String id) =>
      isLoaded &&
      !_disposed &&
      !_saving &&
      !_loading &&
      !_needsRefresh &&
      !isReadOnly &&
      userId == patient.id &&
      id != patient.id &&
      caregivers.any((c) => c.id == id);

  @override
  Future<bool> removeCaregiver(String id) async {
    if (!canRemoveCaregiver(id)) return false;
    return await _write(() async {
          await repository.removeCaregiver(circleId, id);
          return true;
        }) ??
        false;
  }

  @override
  Handover handoverById(String id) => handovers.firstWhere((h) => h.id == id);
  @override
  bool canAcknowledge(String id) =>
      isLoaded &&
      !_disposed &&
      !_saving &&
      !_loading &&
      !_needsRefresh &&
      !isReadOnly &&
      handovers.any(
        (h) => h.id == id && h.incomingCaregiverId == userId && h.isAwaiting,
      );
  @override
  bool get canCompleteTasks =>
      isLoaded && !isReadOnly && activeCaregiver.role == 'caregiver';

  @override
  bool get supportsHandoverDrafts => cache.supported;
  @override
  bool get canEditHandoverDraft =>
      supportsHandoverDrafts &&
      !_disposed &&
      isLoaded &&
      activeCaregiver.role == 'caregiver' &&
      _lastSyncedAt != null &&
      _clock().toUtc().difference(_lastSyncedAt!.toUtc()) >= Duration.zero &&
      _clock().toUtc().difference(_lastSyncedAt!.toUtc()) <
          CachedCircle.lifetime;
  @override
  bool get canComposeHandover =>
      isLoaded &&
      !_disposed &&
      activeCaregiver.role == 'caregiver' &&
      (supportsHandoverDrafts ? canEditHandoverDraft : !isReadOnly);
  @override
  bool get handoverDraftLoaded => !supportsHandoverDrafts || _drafts.loaded;
  @override
  bool get isDraftSaving => _drafts.saving;
  @override
  bool get hasUnsavedDraft => _drafts.hasUnsavedChanges;
  @override
  HandoverDraft? get handoverDraft =>
      canEditHandoverDraft ? _drafts.draft : null;
  @override
  String? get draftError => _drafts.error;
  @override
  Future<void> loadHandoverDraft() => _drafts.load();
  @override
  void updateHandoverDraft(String note, String? recipientId) =>
      _drafts.update(note, recipientId);
  @override
  Future<bool> flushHandoverDraft() =>
      supportsHandoverDrafts ? _drafts.flush() : Future.value(true);
  @override
  Future<bool> discardHandoverDraft() => _drafts.discard();

  @override
  Future<HandoverReview?> reviewHandover({
    required String note,
    required String recipientId,
  }) async {
    if (_disposed || _saving || _loading || _needsRefresh) return null;
    final generation = _generation;
    await load();
    if (!_current(generation) || !isLoaded || isReadOnly || _loading) {
      return null;
    }
    if (!canSendHandover ||
        note.trim().isEmpty ||
        note.length > 10000 ||
        recipientId == userId ||
        !caregivers.any((c) => c.id == recipientId)) {
      _saveError = 'Choose a different current caregiver and enter a note before reviewing.';
      _notify();
      return null;
    }
    return HandoverReview(
      userId: userId,
      circleId: circleId,
      note: note,
      recipientId: recipientId,
      tasks: pendingTasks,
    );
  }

  @override
  Future<String?> sendReviewedHandover(HandoverReview review) async {
    if (review.userId != userId || review.circleId != circleId) return null;
    final generation = _generation;
    final fresh = await reviewHandover(
      note: review.note,
      recipientId: review.recipientId,
    );
    if (!_current(generation) || fresh == null) return null;
    if (!review.matchesTasks(fresh.tasks)) {
      _saveError = 'Pending tasks changed. Review the current tasks again before sending.';
      _notify();
      return null;
    }
    if (supportsHandoverDrafts) {
      if (!_drafts.loaded) return null;
      _drafts.update(
        review.note,
        review.recipientId,
        checkHistoryBeforeRetry: true,
      );
      if (!await _drafts.flush() || !_current(generation)) return null;
    }
    final id = await sendHandover(
      note: review.note,
      receivingCaregiverId: review.recipientId,
    );
    if (id != null && _current(generation) && supportsHandoverDrafts) {
      await _drafts.discard(sent: true);
    }
    return _current(generation) ? id : null;
  }

  @override
  bool canCancelHandover(String id) =>
      isLoaded &&
      !_disposed &&
      !_saving &&
      !_loading &&
      !_needsRefresh &&
      !isReadOnly &&
      handovers.any(
        (h) => h.id == id && h.outgoingCaregiverId == userId && h.isAwaiting,
      );

  @override
  Future<bool> cancelHandover(String id, {required String reason}) async {
    if (!canCancelHandover(id) || reason.trim().isEmpty) return false;
    return await _write(() async {
          await repository.cancelHandover(circleId, id, reason.trim());
          return true;
        }) ??
        false;
  }

  @override
  bool canDeleteTask(String id) =>
      isLoaded &&
      !_disposed &&
      !_saving &&
      !_loading &&
      !_needsRefresh &&
      !isReadOnly &&
      (userId == patient.id || activeCaregiver.role == 'caregiver') &&
      tasks.any((task) => task.id == id && !task.isComplete);

  @override
  Future<bool> deleteTask(String id) async {
    if (!canDeleteTask(id)) return false;
    return await _write(() async {
          await repository.deleteTask(circleId, id);
          return true;
        }) ??
        false;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Clear a view after another authorized route confirms this circle's denial.
  /// Cache cleanup is performed by the caller that observed the server result.
  void invalidateCircleAccess({bool authentication = false}) {
    if (_disposed) return;
    _generation++;
    _data = null;
    _drafts.invalidate();
    _offline = false;
    _expiryTimer?.cancel();
    _reconnectTimer?.cancel();
    _loading = _saving = _refreshRequested = _manualRefreshRequested = false;
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _loadError = authentication
        ? 'Your session is no longer authorized. Sign out and sign in online again.'
        : 'You no longer have access to this care circle. Return to Your care circles, or retry if you have been invited again.';
    _stopWatching();
    _notify();
  }

  bool _current(int generation) => !_disposed && generation == _generation;

  void _stopWatching() {
    _watchGeneration++;
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) unawaited(subscription.close());
  }

  void _watch() {
    if (_subscription != null || _disposed) return;
    final generation = ++_watchGeneration;
    bool active() => !_disposed && generation == _watchGeneration;
    try {
      final subscription = repository.watchCircle(
        circleId,
        onUpdate: (update) {
          if (!active() || update.circleId != circleId) return;
          if (update.membershipRevoked) {
            // Invalidate reads/writes already in flight before clearing the view.
            invalidateCircleAccess();
            unawaited(_purgeCache(authentication: false));
          } else {
            _requestRefresh();
          }
        },
        onConnection: (connection) {
          if (!active()) return;
          _disconnected = connection == CircleConnection.disconnected;
          if (_disconnected) {
            _verificationPending = true;
            if (cache.supported && _lastSyncedAt != null) _armAccessExpiry();
          }
          _realtimeError = _disconnected
              ? 'Live updates are disconnected. Use Refresh care data to check for changes or retry the connection.'
              : null;
          _notify();
          // Every successful join, including reconnect, closes the read/subscribe gap.
          _requestRefresh();
        },
      );
      if (active()) {
        _subscription = subscription;
      } else {
        unawaited(subscription.close());
      }
    } catch (_) {
      _disconnected = true;
      _realtimeError = 'Live updates could not connect. Use Refresh care data to retry, and check the Realtime migration/setup.';
    }
  }

  void _requestRefresh({bool manual = false}) {
    if (_disposed) return;
    _refreshRequested = true;
    _manualRefreshRequested |= manual;
    if (_loading || _saving || _refreshTimer != null) return;
    // A fixed coalescing window avoids both request storms and starvation.
    _refreshTimer = Timer(const Duration(milliseconds: 250), () {
      _refreshTimer = null;
      unawaited(_refresh(manual: _manualRefreshRequested));
    });
  }

  Future<CircleData> _readVerified() async {
    final data = await repository
        .readCircle(circleId)
        .timeout(const Duration(seconds: 15));
    if (!data.members.any((member) => member.id == userId)) {
      throw const CloudAccessFailure(
        'You no longer have access to this care circle.',
      );
    }
    return data;
  }

  @override
  Future<void> load() => _refresh(manual: true);

  /// A foreground return must verify membership before enabling shared writes.
  void reverify() {
    if (_disposed) return;
    _verificationPending = true;
    _notify();
    _requestRefresh(manual: true);
  }

  void _armAccessExpiry() {
    _expiryTimer?.cancel();
    if (_lastSyncedAt == null) return;
    final remaining = _lastSyncedAt!
        .toUtc()
        .add(CachedCircle.lifetime)
        .difference(_clock().toUtc());
    _expiryTimer = Timer(remaining.isNegative ? Duration.zero : remaining, () {
      if (_disposed) return;
      _verificationPending = true;
      _data = null;
      _drafts.invalidate();
      _reconnectTimer?.cancel();
      _loadError = 'Offline access expired after 24 hours. Connect to the internet to verify membership and sync again.';
      if (!_offline) _requestRefresh();
      _notify();
    });
  }

  Future<void> _purgeCache({required bool authentication}) async {
    try {
      if (authentication) {
        await cache.clearUser(userId);
      } else {
        await cache.removeCircle(userId, circleId);
      }
    } catch (_) {
      _cacheError = 'Offline storage cleanup failed. Cached access is disabled; reconnect and retry.';
      _notify();
    }
  }

  Future<void> _acceptOnline(CircleData data, int generation) async {
    if (!_current(generation)) return;
    final synced = _clock().toUtc();
    _data = data;
    syncRevision++;
    _offline = false;
    _verificationPending = false;
    _lastSyncedAt = synced;
    _expiryTimer?.cancel();
    _reconnectTimer?.cancel();
    _cacheError = null;
    try {
      await cache.save(
        CachedCircle(
          userId: userId,
          circleId: circleId,
          verifiedAt: synced,
          data: data,
        ),
      );
    } catch (_) {
      if (_current(generation)) _cacheError = 'Care data is live, but encrypted offline storage could not be updated. Offline access may be unavailable.';
    }
    if (_current(generation)) await _drafts.load();
  }

  Future<void> _handleReadFailure(Object error, int generation) async {
    if (!_current(generation)) return;
    _data = null;
    _offline = false;
    _expiryTimer?.cancel();
    _reconnectTimer?.cancel();
    if (error is CloudAccessFailure) {
      _drafts.invalidate();
      _loadError = error.authentication
          ? 'Your session is no longer authorized. Sign out and sign in online again.'
          : 'You no longer have access to this care circle. Return to Your care circles.';
      _notify();
      await _purgeCache(authentication: error.authentication);
      return;
    }
    if (isConnectionFailure(error) && cache.supported) {
      try {
        final saved = await cache.read(userId, circleId);
        if (!_current(generation)) return;
        if (saved != null &&
            saved.userId == userId &&
            saved.circleId == circleId &&
            saved.validAt(_clock())) {
          _data = saved.data;
          _lastSyncedAt = saved.verifiedAt;
          _offline = true;
          _loadError = null;
          _armAccessExpiry();
          _reconnectTimer = Timer.periodic(
            const Duration(seconds: 30),
            (_) => _requestRefresh(),
          );
          await _drafts.load();
          return;
        }
        _loadError = 'Internet is required. No verified offline data is available for this account and circle within the 24-hour limit.';
        _drafts.invalidate();
        return;
      } catch (_) {
        if (!_current(generation)) return;
        _cacheError = 'Encrypted offline storage is unreadable or unavailable. Reconnect to load care data.';
      }
    }
    _loadError = isConnectionFailure(error)
        ? 'Could not connect. Check your internet connection and retry.'
        : 'Could not load this care circle. Check your connection and membership, then retry.';
    // A server/storage error hides the view without discarding unflushed local
    // text. A later verified read can restore it; denial/expiry purges above.
  }

  Future<void> _refresh({required bool manual}) async {
    if (_disposed) return;
    if (_loading || _saving) {
      _requestRefresh(manual: manual);
      return;
    }
    manual |= _manualRefreshRequested;
    _refreshRequested = false;
    _manualRefreshRequested = false;
    _refreshTimer?.cancel();
    _refreshTimer = null;
    final generation = _generation;
    _loading = true;
    _loadError = null;
    if (manual && _disconnected) _stopWatching();
    _watch();
    if (!_current(generation)) return;
    _notify();
    try {
      final data = await _readVerified();
      if (!_current(generation)) return;
      await _acceptOnline(data, generation);
      if (!_current(generation)) return;
      // Automatic reads must not erase an unconfirmed-write warning.
      if (manual || !_needsRefresh) {
        _saveError = null;
        _needsRefresh = false;
      }
    } catch (error) {
      if (!_current(generation)) return;
      await _handleReadFailure(error, generation);
    } finally {
      if (_current(generation)) {
        _loading = false;
        _notify();
        if (_refreshRequested) _requestRefresh();
      }
    }
  }

  Future<T?> _write<T>(Future<T> Function() action) async {
    if (_saving ||
        _loading ||
        _disposed ||
        !isLoaded ||
        _needsRefresh ||
        isReadOnly) {
      return null;
    }
    _saving = true;
    _saveError = null;
    final generation = _generation;
    _notify();
    try {
      final result = await action();
      if (!_current(generation)) return null;
      try {
        final refreshed = await _readVerified();
        if (!_current(generation)) return null;
        await _acceptOnline(refreshed, generation);
      } catch (error) {
        if (_current(generation)) {
          await _handleReadFailure(error, generation);
        }
        rethrow;
      }
      return result;
    } catch (error) {
      if (!_current(generation)) return null;
      if (error is CloudAccessFailure || isConnectionFailure(error)) {
        await _handleReadFailure(error, generation);
        if (!_current(generation)) return null;
      }
      _needsRefresh = true;
      _saveError = error is CloudRuleFailure
          ? '${error.message} Refresh care data before trying again.'
          : 'Cloud update could not be confirmed. Check your connection and refresh care data before trying again. No offline changes are queued.';
      return null;
    } finally {
      if (_current(generation)) {
        _saving = false;
        _notify();
        if (_refreshRequested) _requestRefresh();
      }
    }
  }

  @override
  Future<String?> submitTask({
    String? id,
    required String title,
    required String details,
    required DateTime scheduledAt,
    required String assignedCaregiverId,
  }) => _write(
    () => repository.saveTask(
      circleId,
      id: id,
      title: title,
      details: details,
      scheduledAt: scheduledAt,
      assignedCaregiverId: assignedCaregiverId,
    ),
  );
  @override
  Future<bool> recordCompletion(String id) async {
    if (!isLoaded ||
        !canCompleteTasks ||
        !tasks.any((t) => t.id == id && !t.isComplete)) {
      return false;
    }
    return await _write(() async {
          await repository.completeTask(circleId, id);
          return true;
        }) ??
        false;
  }

  @override
  Future<String?> sendHandover({
    required String note,
    required String receivingCaregiverId,
  }) async {
    if (!isLoaded || !canSendHandover) return null;
    final generation = _generation;
    return _write(() async {
      try {
        return await repository.sendHandover(
          circleId,
          receivingCaregiverId,
          note,
        );
      } on CloudAccessFailure catch (error) {
        if (error.authentication) rethrow;
        // The send RPC also uses 42501 for a recipient removed after review.
        // Only a successful membership read distinguishes that command denial
        // from revoked access; never fall back to cache to make this decision.
        CircleData verified;
        try {
          verified = await _readVerified();
        } on CloudAccessFailure {
          // Preserve a confirmed Auth denial so every user cache is purged.
          rethrow;
        } catch (_) {
          throw error;
        }
        await _acceptOnline(verified, generation);
        throw CloudRuleFailure(error.message);
      }
    });
  }

  @override
  Future<bool> recordAcknowledgment(String id) async {
    if (!canAcknowledge(id)) return false;
    return await _write(() async {
          await repository.acknowledge(circleId, id);
          return true;
        }) ??
        false;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _refreshTimer?.cancel();
    _expiryTimer?.cancel();
    _reconnectTimer?.cancel();
    _stopWatching();
    _drafts.dispose();
    _data = null;
    super.dispose();
  }
}
