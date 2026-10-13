import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../shared/data/offline_care_cache.dart';
import 'reminder_models.dart';
import 'reminder_repository.dart';

class ReminderController extends ChangeNotifier with WidgetsBindingObserver {
  ReminderController({
    required this.cache,
    required this.repository,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now {
    WidgetsBinding.instance.addObserver(this);
  }
  final OfflineCareCache cache;
  final ReminderRepository repository;
  final DateTime Function() clock;
  bool get supported => repository.supported;
  String? userId;
  bool enabled = false;
  bool permissionGranted = false;
  bool canEnable = false;
  bool busy = false;
  bool _bound = false;
  bool _ready = false;
  bool _disposed = false;
  int scheduledCount = 0;
  int deferredCount = 0;
  String? error;
  String? navigationMessage;
  ReminderTarget? _pendingTap;
  final _blocked = <String>{};
  final _known = <int, String>{};
  int _epoch = 0;
  Future<void>? _tail;
  Future<void>? _reconciling;
  Future<void>? _binding;
  bool _again = false;
  Timer? _expiry;
  Timer? _tick;
  bool _current(int epoch) => !_disposed && epoch == _epoch;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _serial(Future<void> Function() operation) {
    final work = (_tail ?? Future<void>.value()).then((_) async {
      if (_disposed) return;
      try {
        await operation();
      } catch (_) {
        if (!_disposed) error = 'Local reminders could not be updated or canceled. Open Reminders and retry; existing notifications may remain.';
      } finally {
        _notify();
      }
    });
    _tail = work;
    return work;
  }

  /// Invalidate old-user scheduling synchronously, before awaiting platform IO.
  Future<void> bindUser(String? next) {
    if (_bound && userId == next) {
      if (_ready) return Future.value();
      if (_binding != null) return _binding!;
    }
    _bound = true;
    userId = next;
    final epoch = ++_epoch;
    _ready = false;
    enabled = canEnable = permissionGranted = false;
    scheduledCount = deferredCount = 0;
    _pendingTap = null;
    navigationMessage = null;
    _blocked.clear();
    _expiry?.cancel();
    _tick?.cancel();
    _notify();
    if (!supported) {
      _ready = true;
      return Future.value();
    }
    final binding = _serial(() async {
      await repository.initialize(_onTap);
      await repository.cancelAll();
      _known.clear();
      if (!_current(epoch)) return;
      enabled = next != null && await repository.readEnabled(next);
      if (!_current(epoch)) return;
      await repository.saveEnabled(next, enabled);
      if (!_current(epoch)) return;
      _ready = true;
      error = null;
    });
    _binding = binding.whenComplete(() {
      if (_current(epoch)) _binding = null;
    });
    return _binding!;
  }

  Future<void> reconcile() {
    if (!supported || !_ready || _disposed) return Future.value();
    if (_reconciling != null) {
      _again = true;
      return _reconciling!;
    }
    final epoch = _epoch;
    final work = _serial(() => _reconcile(epoch));
    final result = work.then((_) async {
      _reconciling = null;
      if (_again) {
        _again = false;
        await reconcile();
      }
    });
    _reconciling = result;
    return result;
  }

  Future<void> _reconcile(int epoch) async {
    if (!_current(epoch)) return;
    _expiry?.cancel();
    final user = userId;
    List<CachedCircle> saved;
    try {
      saved = user == null ? <CachedCircle>[] : await cache.circles(user);
    } catch (_) {
      await repository.cancelAll();
      _known.clear();
      scheduledCount = deferredCount = 0;
      rethrow;
    }
    if (!_current(epoch)) return;
    final now = clock().toUtc();
    final valid = saved
        .where(
          (c) =>
              c.userId == user &&
              !_blocked.contains(c.circleId) &&
              c.validAt(now),
        )
        .toList();
    canEnable = valid.any(
      (c) => c.data.members.any((m) => m.id == user && m.role == 'caregiver'),
    );
    permissionGranted = await repository.permissionGranted();
    if (!_current(epoch)) return;
    if (!enabled || !permissionGranted || !canEnable) {
      await repository.cancelAll();
      _known.clear();
      scheduledCount = deferredCount = 0;
      _tick?.cancel();
      _tick = null;
      error = null;
      return;
    }
    final zone = await repository.timezone();
    if (!_current(epoch)) return;
    final all = planReminders(
      userId: user!,
      circles: valid,
      now: now,
      zone: zone,
      limit: 1 << 30,
    );
    final pending = await repository.pending();
    if (!_current(epoch)) return;
    final existing = {
      for (final reminder in pending) reminder.id: reminder.payload,
    };
    // Standard alarms can arrive late. Retain an existing due alarm for up to
    // one hour, bounded by its original expiry, without scheduling it again.
    final late = <int, ReminderTarget>{};
    for (final item in pending) {
      final target = ReminderTarget.parse(item.payload);
      if (target != null &&
          !target.dueAt.isAfter(now) &&
          now.difference(target.dueAt) < const Duration(hours: 1) &&
          _stillAssigned(target, valid, now) &&
          late.length < 60) {
        late[item.id] = target;
      }
    }
    final delivered = <int>{};
    for (final entry in _known.entries) {
      final target = ReminderTarget.parse(entry.value);
      if (!existing.containsKey(entry.key) &&
          target != null &&
          !target.dueAt.isAfter(now) &&
          _stillAssigned(target, valid, now)) {
        delivered.add(entry.key);
      }
    }
    final desired = planReminders(
      userId: user,
      circles: valid,
      now: now,
      zone: zone,
      limit: 60 - late.length,
      reservedIds: {...late.keys, ...delivered},
    );
    final byId = {
      for (final entry in late.entries)
        entry.key: ScheduledReminder(entry.key, entry.value),
      for (final reminder in desired) reminder.id: reminder,
    };
    for (final id in {...existing.keys, ..._known.keys}) {
      if (!byId.containsKey(id) && !delivered.contains(id) ||
          byId.containsKey(id) &&
              existing[id] != null &&
              existing[id] != byId[id]!.target.payload) {
        await repository.cancel(id);
        _known.remove(id);
      }
      if (!_current(epoch)) return;
    }
    for (final reminder in desired) {
      if (!_current(epoch)) return;
      if (_blocked.contains(reminder.target.circleId) ||
          !reminder.target.dueAt.isAfter(clock().toUtc()) ||
          !reminder.target.expiresAt.isAfter(clock().toUtc())) {
        continue;
      }
      if (existing[reminder.id] != reminder.target.payload) {
        await repository.schedule(reminder);
      }
      if (!_current(epoch)) return;
      _known[reminder.id] = reminder.target.payload;
    }
    scheduledCount = desired.length + late.length;
    deferredCount = all.length - desired.length;
    error = null;
    _tick ??= Timer.periodic(
      const Duration(minutes: 1),
      (_) => unawaited(reconcile()),
    );
    final expiries =
        valid
            .map((c) => c.verifiedAt.toUtc().add(CachedCircle.lifetime))
            .toList()
          ..sort();
    if (expiries.isNotEmpty) {
      final delay = expiries.first.difference(clock().toUtc());
      _expiry = Timer(
        delay.isNegative ? Duration.zero : delay,
        () => unawaited(reconcile()),
      );
    }
  }

  bool _stillAssigned(
    ReminderTarget target,
    List<CachedCircle> circles,
    DateTime now,
  ) {
    if (target.userId != userId ||
        !target.expiresAt.isAfter(now) ||
        _blocked.contains(target.circleId)) {
      return false;
    }
    return circles.any(
      (circle) =>
          circle.circleId == target.circleId &&
          circle.data.members.any(
            (m) => m.id == userId && m.role == 'caregiver',
          ) &&
          circle.data.tasks.any(
            (task) =>
                task.id == target.taskId &&
                !task.isComplete &&
                task.assignedCaregiverId == userId &&
                task.scheduledAt.toUtc() == target.dueAt.toUtc(),
          ),
    );
  }

  Future<void> circleSaved(CachedCircle circle) async {
    if (circle.userId != userId) return;
    _blocked.remove(circle.circleId);
    await reconcile();
  }

  Future<void> removeCircle(String user, String circle) async {
    if (user != userId) return;
    _blocked.add(circle);
    if (_pendingTap?.circleId == circle) _pendingTap = null;
    _notify();
    final epoch = _epoch;
    await _serial(() async {
      if (!_current(epoch)) return;
      final pending = await repository.pending();
      final entries = {..._known, for (final p in pending) p.id: p.payload};
      for (final entry in entries.entries) {
        if (!_current(epoch)) return;
        final target = ReminderTarget.parse(entry.value);
        if (target?.userId == user && target?.circleId == circle) {
          await repository.cancel(entry.key);
          _known.remove(entry.key);
        }
      }
    });
    await reconcile();
  }

  Future<bool> setEnabled(bool value) async {
    if (!supported || !_ready || busy || userId == null) return false;
    busy = true;
    _notify();
    final epoch = _epoch;
    final user = userId;
    var success = false;
    await _serial(() async {
      if (!_current(epoch)) return;
      await _reconcile(epoch);
      if (!_current(epoch)) return;
      if (value && !canEnable) {
        error = 'Sync a care circle with your caregiver membership before enabling reminders.';
        return;
      }
      if (value) {
        permissionGranted = await repository.permissionGranted();
        if (!permissionGranted) {
          await repository.requestPermission();
          permissionGranted = await repository.permissionGranted();
        }
        if (!_current(epoch)) return;
        if (!permissionGranted) {
          enabled = false;
          await repository.saveEnabled(user, false);
          await repository.cancelAll();
          _known.clear();
          return;
        }
      }
      await repository.saveEnabled(user, value);
      if (!_current(epoch)) return;
      enabled = value;
      await _reconcile(epoch);
      success = true;
    });
    busy = false;
    _notify();
    return success;
  }

  Future<void> openSettings() => _serial(repository.openSettings);
  bool circleBlocked(String circle) => _blocked.contains(circle);
  Future<void> retry() async {
    if (!_ready) await bindUser(userId);
    await reconcile();
  }

  void _onTap(String? payload) {
    if (_disposed) return;
    final target = ReminderTarget.parse(payload);
    if (target == null ||
        target.userId != userId ||
        _blocked.contains(target.circleId)) {
      navigationMessage = 'This reminder is unavailable for the current account. Open your care circles to check your tasks.';
    } else {
      _pendingTap = target;
      navigationMessage = null;
    }
    _notify();
  }

  ReminderTarget? takeTap() {
    final target = _pendingTap;
    _pendingTap = null;
    return target;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(reconcile());
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _epoch++;
    _expiry?.cancel();
    _tick?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
