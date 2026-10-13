import 'dart:async';

import '../data/cloud_repository.dart';
import '../data/connection_failure.dart';
import '../data/offline_care_cache.dart';
import '../models/care_models.dart';
import 'care_state.dart';

/// User/circle scoped live data with optional verified, read-only mobile cache.
class CloudCareSession extends CareState {
  CloudCareSession({
    required this.repository,
    required this.userId,
    required this.circleId,
    this.cache = const NoOfflineCareCache(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;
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
      (!_offline ||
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
            _generation++;
            _data = null;
            _offline = false;
            _expiryTimer?.cancel();
            _reconnectTimer?.cancel();
            unawaited(_purgeCache(authentication: false));
            _loading = false;
            _saving = false;
            _refreshRequested = false;
            _manualRefreshRequested = false;
            _refreshTimer?.cancel();
            _refreshTimer = null;
            _loadError = 'You no longer have access to this care circle. Return to Your care circles, or retry if you have been invited again.';
            _stopWatching();
            _notify();
          } else {
            _requestRefresh();
          }
        },
        onConnection: (connection) {
          if (!active()) return;
          _disconnected = connection == CircleConnection.disconnected;
          if (_disconnected) _verificationPending = true;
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
  }

  Future<void> _handleReadFailure(Object error, int generation) async {
    if (!_current(generation)) return;
    _data = null;
    _offline = false;
    _expiryTimer?.cancel();
    _reconnectTimer?.cancel();
    if (error is CloudAccessFailure) {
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
          _expiryTimer = Timer(
            saved.verifiedAt
                .toUtc()
                .add(CachedCircle.lifetime)
                .difference(_clock().toUtc()),
            () {
              if (!_disposed && _offline) {
                _data = null;
                _loadError = 'Offline access expired after 24 hours. Connect to the internet to verify membership and sync again.';
                _reconnectTimer?.cancel();
                _notify();
              }
            },
          );
          _reconnectTimer = Timer.periodic(
            const Duration(seconds: 30),
            (_) => _requestRefresh(),
          );
          return;
        }
        _loadError = 'Internet is required. No verified offline data is available for this account and circle within the 24-hour limit.';
        return;
      } catch (_) {
        if (!_current(generation)) return;
        _cacheError = 'Encrypted offline storage is unreadable or unavailable. Reconnect to load care data.';
      }
    }
    _loadError = isConnectionFailure(error)
        ? 'Could not connect. Check your internet connection and retry.'
        : 'Could not load this care circle. Check your connection and membership, then retry.';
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
    return _write(
      () => repository.sendHandover(circleId, receivingCaregiverId, note),
    );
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
    _data = null;
    super.dispose();
  }
}
