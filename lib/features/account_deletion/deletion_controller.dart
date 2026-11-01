import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../shared/data/cloud_repository.dart';
import '../../shared/data/connection_failure.dart';
import '../../shared/data/offline_care_cache.dart';
import 'deletion_local_store.dart';
import 'deletion_repository.dart';

class DeletionController extends ChangeNotifier with WidgetsBindingObserver {
  DeletionController({
    required this.repository,
    required this.local,
    required this.cache,
    required this.cleanup,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now {
    WidgetsBinding.instance.addObserver(this);
  }
  final DeletionRepository repository;
  final DeletionLocalStore local;
  final OfflineCareCache cache;
  final Future<void> Function(String user) cleanup;
  final DateTime Function() clock;
  String? userId;
  DeletionStatus? status;
  String? error;
  String? cleanupError;
  bool checking = false;
  bool busy = false;
  bool _blocked = false;
  bool _disposed = false;
  int _epoch = 0;
  StreamSubscription<bool?>? _watch;
  Timer? _poll;
  Future<void>? _refresh;
  int _statusRevision = 0;
  bool _refreshAgain = false;
  bool get supported => repository.supported;
  bool get restricted =>
      userId != null &&
      (_blocked || status?.restricted == true || status == null);
  bool _current(int epoch, String user) =>
      !_disposed && epoch == _epoch && userId == user;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<bool> locallyRestricted(String user) async {
    try {
      return await local.restricted(user);
    } catch (_) {
      return true;
    }
  }

  Future<void> bindUser(String? user) async {
    if (_disposed) return;
    if (userId == user) return;
    _epoch++;
    userId = user;
    status = null;
    error = cleanupError = null;
    _blocked = false;
    _refresh = null;
    _statusRevision++;
    _refreshAgain = false;
    busy = checking = false;
    unawaited(_watch?.cancel());
    _poll?.cancel();
    _notify();
    if (user == null) return;
    if (!supported) {
      status = const DeletionStatus(state: 'active');
      _notify();
      return;
    }
    final epoch = _epoch;
    _watch = repository
        .watch(user)
        .listen(
          (restricted) {
            if (!_current(epoch, user)) return;
            _statusRevision++;
            _refreshAgain = true;
            if (restricted == true) {
              _blocked = true;
              _notify();
              unawaited(_restrict(user, epoch));
            }
            unawaited(refresh());
          },
          onError: (Object _) {
            if (_current(epoch, user)) unawaited(refresh());
          },
        );
    _poll = Timer.periodic(
      const Duration(minutes: 1),
      (_) => unawaited(refresh()),
    );
    await refresh();
  }

  Future<void> _restrict(String user, int epoch) async {
    _blocked = true;
    _notify();
    var markerSaved = true;
    try {
      await local.setRestricted(user, true);
    } catch (_) {
      markerSaved = false;
      if (_current(epoch, user)) cleanupError = 'Local restriction could not be saved. Care access stays blocked; retry cleanup online.';
    }
    // Always attempt care/draft/reminder cleanup, including after marker failure.
    try {
      await cleanup(user);
      if (_current(epoch, user) && markerSaved) cleanupError = null;
    } catch (_) {
      if (_current(epoch, user)) cleanupError = 'Local care, draft or reminder cleanup was not confirmed. Existing device data/notifications may remain. Retry cleanup.';
    }
    _notify();
  }

  Future<void> refresh() {
    if (busy) {
      _refreshAgain = true;
      return Future.value();
    }
    if (_refresh != null) return _refresh!;
    final user = userId;
    if (user == null || !supported || _disposed) return Future.value();
    final epoch = _epoch;
    _refreshAgain = false;
    final work = _check(user, epoch, _statusRevision);
    _refresh = work;
    return work.whenComplete(() {
      if (_current(epoch, user)) {
        _refresh = null;
        if (_refreshAgain && !busy) unawaited(refresh());
      }
    });
  }

  Future<void> _check(String user, int epoch, int revision) async {
    bool current() =>
        _current(epoch, user) && revision == _statusRevision && !busy;
    checking = true;
    _notify();
    try {
      if (await local.restricted(user)) {
        if (!_current(epoch, user)) return;
        await _restrict(user, epoch);
      }
      final next = await repository
          .status(user)
          .timeout(const Duration(seconds: 15));
      if (!_current(epoch, user) || revision != _statusRevision || busy) return;
      if (next.restricted) {
        status = next;
        await _restrict(user, epoch);
      } else {
        if (_blocked || status?.restricted == true) {
          await cleanup(user);
          if (!current()) return;
          await local.setRestricted(user, false);
          if (!current()) return;
          await cache.bindUser(user);
        }
        if (!current()) return;
        status = next;
        _blocked = false;
        cleanupError = null;
      }
      error = null;
    } catch (issue) {
      if (!_current(epoch, user) || revision != _statusRevision || busy) return;
      var offline = false;
      if (isConnectionFailure(issue) &&
          !_blocked &&
          status?.restricted != true &&
          cache.supported) {
        try {
          offline = (await cache.circles(user)).any((c) => c.validAt(clock()));
        } catch (_) {}
      }
      if (!current()) return;
      if (offline) {
        status ??= const DeletionStatus(state: 'active');
      } else {
        _blocked = true;
        if (issue is CloudAccessFailure) await _restrict(user, epoch);
      }
      error = issue is CloudRuleFailure ? issue.message : 'Could not verify account deletion status. Connect and refresh. No deletion or cancellation is assumed successful.';
    } finally {
      if (_current(epoch, user)) {
        checking = false;
        _notify();
      }
    }
  }

  Future<bool> request(String password, String confirmation) async {
    final user = userId;
    if (user == null || busy || restricted || !supported) return false;
    busy = true;
    _statusRevision++;
    _blocked = true;
    error = null;
    _notify();
    final epoch = _epoch;
    var requestStarted = false;
    try {
      // Persist the restriction before sending, so an uncertain network response
      // and an offline restart cannot expose old care contents on this device.
      await local.setRestricted(user, true);
      await cleanup(user);
      if (!_current(epoch, user)) return false;
      requestStarted = true;
      final next = await repository.request(user, password, confirmation);
      if (!_current(epoch, user)) return false;
      status = next;
      if (!next.restricted) throw StateError('Request not pending');
      cleanupError = null;
      return true;
    } catch (issue) {
      if (_current(epoch, user)) {
        error = !requestStarted
            ? 'Local privacy cleanup failed. The deletion request was not sent. Refresh status and retry cleanup.'
            : issue is CloudRuleFailure
            ? issue.message
            : 'Deletion was not confirmed. Check status before retrying. Local care access remains blocked.';
      }
      return false;
    } finally {
      if (_current(epoch, user)) {
        busy = false;
        _notify();
        if (_refreshAgain) unawaited(refresh());
      }
    }
  }

  Future<bool> cancel() async {
    final user = userId;
    if (user == null || busy || status?.canCancel != true) return false;
    busy = true;
    _statusRevision++;
    error = null;
    _notify();
    final epoch = _epoch;
    try {
      final next = await repository.cancel(user);
      if (!_current(epoch, user)) return false;
      if (next.state != 'canceled') {
        throw StateError('Cancellation not confirmed');
      }
      await cleanup(user);
      if (!_current(epoch, user)) return false;
      await local.setRestricted(user, false);
      if (!_current(epoch, user)) return false;
      await cache.bindUser(user);
      if (!_current(epoch, user)) return false;
      status = next;
      _blocked = false;
      cleanupError = null;
      return true;
    } catch (issue) {
      if (_current(epoch, user)) {
        error = issue is CloudRuleFailure
            ? issue.message
            : 'Cancellation was not confirmed. Refresh status before retrying.';
      }
      return false;
    } finally {
      if (_current(epoch, user)) {
        busy = false;
        _notify();
        if (_refreshAgain) unawaited(refresh());
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refresh());
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _epoch++;
    _poll?.cancel();
    unawaited(_watch?.cancel());
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
