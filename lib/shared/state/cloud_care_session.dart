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
  String? _loadError;
  String? _saveError;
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
      _data!.members.firstWhere((m) => m.id == id);
  @override
  Handover handoverById(String id) => handovers.firstWhere((h) => h.id == id);
  @override
  bool canAcknowledge(String id) =>
      !_saving &&
      !_loading &&
      !_needsRefresh &&
      handovers.any(
        (h) =>
            h.id == id &&
            h.incomingCaregiverId == userId &&
            h.acknowledgment == null,
      );

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  Future<void> load() async {
    if (_loading || _disposed) return;
    _loading = true;
    _loadError = null;
    _notify();
    try {
      final data = await repository.readCircle(circleId);
      if (_disposed) return;
      if (!data.members.any((m) => m.id == userId)) {
        throw StateError('Membership missing');
      }
      _data = data;
      _saveError = null;
      _needsRefresh = false;
    } catch (_) {
      // Clear a stale view when membership can no longer be verified.
      _data = null;
      _loadError = 'Could not load this care circle. Check your connection and membership, then retry.';
    } finally {
      _loading = false;
      _notify();
    }
  }

  Future<T?> _write<T>(Future<T> Function() action) async {
    if (_saving || _loading || _disposed || !isLoaded || _needsRefresh) {
      return null;
    }
    _saving = true;
    _saveError = null;
    _notify();
    try {
      final result = await action();
      if (_disposed) return null;
      final refreshed = await repository.readCircle(circleId);
      if (_disposed) return null;
      _data = refreshed;
      return result;
    } catch (error) {
      _needsRefresh = true;
      _saveError = error is CloudRuleFailure
          ? '${error.message} Refresh care data before trying again.'
          : 'Cloud update could not be confirmed. Check your connection and refresh care data before trying again. No offline changes are queued.';
      return null;
    } finally {
      _saving = false;
      _notify();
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
    if (!canCompleteTasks || !tasks.any((t) => t.id == id && !t.isComplete)) {
      return false;
    }
    return await _write(() async {
          await repository.completeTask(circleId, id);
          return true;
        }) ??
        false;
  }

  @override
  Future<bool> sendHandover({
    required String note,
    required String receivingCaregiverId,
  }) async {
    if (!canSendHandover) return false;
    return await _write(() async {
          await repository.sendHandover(circleId, receivingCaregiverId, note);
          return true;
        }) ??
        false;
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
    _data = null;
    super.dispose();
  }
}
