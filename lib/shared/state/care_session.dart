import 'dart:async';

import 'care_state.dart';

import '../data/care_repository.dart';
import '../data/care_snapshot.dart';
import '../models/care_models.dart';

/// Shared working state with serialized, retryable repository saves.
class CareSession extends CareState {
  CareSession({required this.repository, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final CareRepository repository;
  @override
  bool get isDemo => true;

  @override
  Future<String?> submitTask({
    String? id,
    required String title,
    required String details,
    required DateTime scheduledAt,
    required String assignedCaregiverId,
  }) async {
    if (id != null) {
      return updateTask(
            id: id,
            title: title,
            details: details,
            scheduledAt: scheduledAt,
            assignedCaregiverId: assignedCaregiverId,
          )
          ? id
          : null;
    }
    return addTask(
      title: title,
      details: details,
      scheduledAt: scheduledAt,
      assignedCaregiverId: assignedCaregiverId,
    ).id;
  }

  @override
  Future<bool> recordCompletion(String id) async {
    completeTask(id);
    return true;
  }

  @override
  Future<String?> sendHandover({
    required String note,
    required String receivingCaregiverId,
  }) async {
    final record = createHandover(
      note: note,
      receivingCaregiverId: receivingCaregiverId,
    );
    await savePendingChanges();
    return hasUnsavedChanges ? null : record.id;
  }

  @override
  Future<bool> recordAcknowledgment(String id) async {
    acknowledgeHandover(id);
    return true;
  }

  final DateTime Function() _clock;
  late DateTime _seededAt;
  late Patient _patient;
  late List<Caregiver> _caregivers;
  late List<CareTask> _tasks;
  late List<Handover> _handovers;
  late String _activeCaregiverId;
  int _nextTaskId = 1;
  int _nextHandoverId = 1;
  int _revision = 0;
  int _savedRevision = 0;
  bool _loaded = false;
  bool _loading = false;
  bool _saving = false;
  bool _resetting = false;
  bool _disposed = false;
  bool _onboardingCompleted = false;
  bool _completingOnboarding = false;
  String? _loadError;
  String? _saveError;
  String? _resetError;
  Future<void>? _saveFuture;

  @override
  DateTime get date => _clock();
  @override
  bool get isLoaded => _loaded;
  @override
  bool get isLoading => _loading;
  @override
  bool get isSaving => _saving;
  @override
  bool get isResetting => _resetting;
  @override
  bool get onboardingCompleted => _onboardingCompleted;
  @override
  bool get isCompletingOnboarding => _completingOnboarding;
  @override
  bool get hasUnsavedChanges => _revision != _savedRevision;
  @override
  String? get loadError => _loadError;
  @override
  String? get saveError => _saveError;
  @override
  String? get resetError => _resetError;
  @override
  Patient get patient => _patient;
  @override
  List<Caregiver> get caregivers => List.unmodifiable(_caregivers);
  @override
  List<CareTask> get tasks => List.unmodifiable(_tasks);
  @override
  List<CareTask> get pendingTasks =>
      List.unmodifiable(_tasks.where((task) => !task.isComplete));
  @override
  List<Handover> get handovers {
    final indexed = _handovers.indexed.toList()
      ..sort((first, second) {
        final byTime = second.$2.writtenAt.compareTo(first.$2.writtenAt);
        return byTime == 0 ? first.$1.compareTo(second.$1) : byTime;
      });
    return List.unmodifiable(indexed.map((entry) => entry.$2));
  }

  @override
  Handover get handover => handovers.first;
  @override
  Handover handoverById(String id) =>
      _handovers.firstWhere((item) => item.id == id);
  @override
  Caregiver get activeCaregiver => caregiverById(_activeCaregiverId);
  @override
  int get completedTaskCount => _tasks.length - pendingTasks.length;
  bool get canAcknowledgeHandover => canAcknowledge(handover.id);
  @override
  bool canAcknowledge(String id) => _handovers.any(
    (item) =>
        item.id == id &&
        item.incomingCaregiverId == _activeCaregiverId &&
        item.isAwaiting,
  );

  @override
  Caregiver caregiverById(String id) =>
      caregivers.firstWhere((caregiver) => caregiver.id == id);

  @override
  void selectCaregiver(String id) {
    _ensureReady();
    if (_activeCaregiverId == id ||
        !caregivers.any((caregiver) => caregiver.id == id)) {
      return;
    }
    _activeCaregiverId = id;
    _changed();
  }

  /// Enter the app only after the welcome preference is saved successfully.
  @override
  Future<bool> completeOnboarding() async {
    _ensureReady();
    if (_completingOnboarding) return false;
    if (_onboardingCompleted && !hasUnsavedChanges) return true;
    _completingOnboarding = true;
    _onboardingCompleted = true;
    _changed();
    try {
      await savePendingChanges();
      if (hasUnsavedChanges) {
        _onboardingCompleted = false;
        return false;
      }
      return true;
    } finally {
      _completingOnboarding = false;
      _notify();
    }
  }

  void completeTask(String id) {
    _ensureReady();
    final index = _tasks.indexWhere((task) => task.id == id);
    if (index == -1 || _tasks[index].isComplete) return;

    _tasks[index] = _tasks[index].complete(
      CareRecord(caregiverId: _activeCaregiverId, recordedAt: _clock()),
    );
    _changed();
  }

  CareTask addTask({
    required String title,
    String details = '',
    required DateTime scheduledAt,
    required String assignedCaregiverId,
  }) {
    _ensureReady();
    _validateTaskFields(title, assignedCaregiverId);
    String id;
    do {
      id = 'task-${_nextTaskId++}';
    } while (_tasks.any((task) => task.id == id));
    final task = CareTask(
      id: id,
      title: title.trim(),
      details: details.trim(),
      scheduledAt: scheduledAt,
      assignedCaregiverId: assignedCaregiverId,
    );
    _tasks.add(task);
    _sortTasks();
    _changed();
    return task;
  }

  /// Returns false if the task is missing or has already been completed.
  bool updateTask({
    required String id,
    required String title,
    String details = '',
    required DateTime scheduledAt,
    required String assignedCaregiverId,
  }) {
    _ensureReady();
    final index = _tasks.indexWhere((task) => task.id == id);
    if (index == -1 || _tasks[index].isComplete) return false;

    _validateTaskFields(title, assignedCaregiverId);
    _tasks[index] = CareTask(
      id: id,
      title: title.trim(),
      details: details.trim(),
      scheduledAt: scheduledAt,
      assignedCaregiverId: assignedCaregiverId,
    );
    _sortTasks();
    _changed();
    return true;
  }

  void _validateTaskFields(String title, String assignedCaregiverId) {
    if (title.trim().isEmpty) {
      throw ArgumentError.value(title, 'title', 'A task title is required.');
    }
    if (!caregivers.any((caregiver) => caregiver.id == assignedCaregiverId)) {
      throw ArgumentError.value(
        assignedCaregiverId,
        'assignedCaregiverId',
        'Choose a caregiver in the care circle.',
      );
    }
  }

  void _sortTasks() {
    _tasks.sort((first, second) {
      final bySchedule = first.scheduledAt.compareTo(second.scheduledAt);
      return bySchedule == 0 ? first.id.compareTo(second.id) : bySchedule;
    });
  }

  Handover createHandover({
    required String note,
    required String receivingCaregiverId,
  }) {
    _ensureReady();
    if (note.trim().isEmpty) {
      throw ArgumentError.value(note, 'note', 'A handover note is required.');
    }
    if (receivingCaregiverId == _activeCaregiverId ||
        !caregivers.any((item) => item.id == receivingCaregiverId)) {
      throw ArgumentError.value(
        receivingCaregiverId,
        'receivingCaregiverId',
        'Choose a different caregiver in the care circle.',
      );
    }
    String id;
    do {
      id = 'handover-${_nextHandoverId++}';
    } while (_handovers.any((item) => item.id == id));
    final record = Handover(
      id: id,
      outgoingCaregiverId: _activeCaregiverId,
      incomingCaregiverId: receivingCaregiverId,
      note: note.trim(),
      writtenAt: _clock(),
      pendingTaskSnapshot: pendingTasks,
    );
    _handovers.insert(0, record);
    _changed();
    return record;
  }

  /// A missing, already acknowledged, or other recipient's record is unchanged.
  void acknowledgeHandover([String? id]) {
    _ensureReady();
    final selectedId = id ?? handover.id;
    if (!canAcknowledge(selectedId)) return;
    final index = _handovers.indexWhere((item) => item.id == selectedId);

    _handovers[index] = _handovers[index].acknowledge(
      CareRecord(caregiverId: _activeCaregiverId, recordedAt: _clock()),
    );
    _changed();
  }

  @override
  Future<void> load() async {
    if (_loaded || _loading || _resetting) return;
    _loading = true;
    _loadError = null;
    _notify();
    var seeding = false;
    try {
      var snapshot = await repository.load();
      if (snapshot == null) {
        seeding = true;
        snapshot = CareSnapshot.demo(_clock());
        // Do not present a first-launch demo as saved until this succeeds.
        await repository.save(snapshot);
      }
      _apply(snapshot);
      _loaded = true;
      // Rewrite a successfully decoded legacy document through the same
      // retryable save queue. A failed migration never reseeds or loses edits.
      if (snapshot.needsMigration) _changed();
    } catch (error) {
      _loadError = seeding
          ? 'Could not save the initial demo data. Please retry.'
          : error is FormatException
          ? 'Saved data is unreadable or uses an unsupported format.'
          : 'Local storage could not be opened or read.';
    } finally {
      _loading = false;
      _notify();
    }
  }

  void _apply(CareSnapshot snapshot) {
    _seededAt = snapshot.seededAt;
    _patient = snapshot.patient;
    _caregivers = snapshot.caregivers;
    _tasks = List.of(snapshot.tasks);
    _handovers = List.of(snapshot.handovers);
    _activeCaregiverId = snapshot.activeCaregiverId;
    _nextTaskId = snapshot.nextTaskId;
    _nextHandoverId = snapshot.nextHandoverId;
    _onboardingCompleted = snapshot.onboardingCompleted;
    _sortTasks();
  }

  CareSnapshot get _snapshot => CareSnapshot(
    seededAt: _seededAt,
    patient: patient,
    caregivers: caregivers,
    tasks: tasks,
    handovers: handovers,
    activeCaregiverId: _activeCaregiverId,
    nextTaskId: _nextTaskId,
    nextHandoverId: _nextHandoverId,
    onboardingCompleted: _onboardingCompleted,
  );

  void _ensureReady() {
    if (!_loaded || _resetting || _disposed) {
      throw StateError('The care session is not ready for changes.');
    }
  }

  void _changed() {
    _revision++;
    _notify();
    unawaited(savePendingChanges());
  }

  /// Also serves as the explicit retry after a failed save.
  @override
  Future<void> savePendingChanges() {
    if (_saveFuture != null) return _saveFuture!;
    if (!_loaded || _resetting || !hasUnsavedChanges) {
      return Future.value();
    }
    final completion = Completer<void>();
    _saveFuture = completion.future;
    _saving = true;
    _notify();
    unawaited(_drainSaves(completion));
    return completion.future;
  }

  Future<void> _drainSaves(Completer<void> completion) async {
    try {
      while (hasUnsavedChanges) {
        final revision = _revision;
        final snapshot = _snapshot;
        try {
          await repository.save(snapshot);
          _savedRevision = revision;
          _saveError = null;
        } catch (_) {
          _saveError =
              'Changes could not be saved. They are still in this '
              'session. Retry saving before closing the app.';
          break;
        }
      }
    } finally {
      _saving = false;
      _saveFuture = null;
      completion.complete();
      _notify();
    }
  }

  /// The UI must ask for confirmation before calling this method.
  @override
  Future<bool> resetDemoData() async {
    if (_loading || _resetting || _disposed) return false;
    _resetting = true;
    _resetError = null;
    _notify();
    try {
      // An older in-flight write must never overwrite the new demo.
      await _saveFuture;
      final snapshot = CareSnapshot.demo(
        _clock(),
        onboardingCompleted: _onboardingCompleted,
      );
      await repository.reset(snapshot);
      _apply(snapshot);
      _loaded = true;
      _revision = 0;
      _savedRevision = 0;
      _loadError = null;
      _saveError = null;
      return true;
    } catch (_) {
      _resetError =
          'Demo data could not be reset. Please try again. '
          'The current session has not been replaced.';
      return false;
    } finally {
      _resetting = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    // In-flight writes may finish, but may no longer notify disposed widgets.
    _disposed = true;
    super.dispose();
  }
}
