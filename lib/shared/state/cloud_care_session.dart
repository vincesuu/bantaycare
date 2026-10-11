import 'dart:async';

import '../data/cloud_repository.dart';
import '../models/care_models.dart';
import 'care_state.dart';

/// A user AND circle scoped, memory-only view. Never touches the Hive demo box.
class CloudCareSession extends CareState {
  CloudCareSession({
    required this.repository,
    required this.userId,
    required this.circleId,
  });
  final CloudRepository repository;
  final String userId;
  final String circleId;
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
  DateTime get date => DateTime.now();
  @override
  bool get isLoaded => _data != null;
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
      handovers.any(
        (h) => h.id == id && h.incomingCaregiverId == userId && h.isAwaiting,
      );
  @override
  bool get canCompleteTasks => isLoaded && activeCaregiver.role == 'caregiver';

  @override
  bool canCancelHandover(String id) =>
      isLoaded &&
      !_disposed &&
      !_saving &&
      !_loading &&
      !_needsRefresh &&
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
          _realtimeError = _disconnected
              ? 'Live updates are disconnected. Use Refresh care data to check for changes or retry the connection.'
              : null;
          _notify();
          // Every successful join, including reconnect, closes the read/subscribe gap.
          if (!_disconnected) _requestRefresh();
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
    final data = await repository.readCircle(circleId);
    if (!data.members.any((member) => member.id == userId)) {
      throw StateError('Membership missing');
    }
    return data;
  }

  @override
  Future<void> load() => _refresh(manual: true);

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
      _data = data;
      // Automatic reads must not erase an unconfirmed-write warning.
      if (manual || !_needsRefresh) {
        _saveError = null;
        _needsRefresh = false;
      }
    } catch (_) {
      if (!_current(generation)) return;
      // Clear a stale view when membership can no longer be verified.
      _data = null;
      _loadError = 'Could not load this care circle. Check your connection and membership, then retry.';
    } finally {
      if (_current(generation)) {
        _loading = false;
        _notify();
        if (_refreshRequested) _requestRefresh();
      }
    }
  }

  Future<T?> _write<T>(Future<T> Function() action) async {
    if (_saving || _loading || _disposed || !isLoaded || _needsRefresh) {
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
        _data = refreshed;
      } catch (_) {
        if (_current(generation)) {
          _data = null;
          _loadError = 'Could not verify access after saving. Check your connection and membership, then refresh care data.';
        }
        rethrow;
      }
      return result;
    } catch (error) {
      if (!_current(generation)) return null;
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
    _disposed = true;
    _generation++;
    _refreshTimer?.cancel();
    _stopWatching();
    _data = null;
    super.dispose();
  }
}
