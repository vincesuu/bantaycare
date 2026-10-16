import 'dart:async';

import 'package:flutter/foundation.dart';

import 'auth_repository.dart';
import '../../shared/data/offline_care_cache.dart';
import '../../shared/data/connection_failure.dart';

import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

class AuthController extends ChangeNotifier {
  AuthController(
    this.repository, {
    this.cache = const NoOfflineCareCache(),
    DateTime Function()? clock,
    this.locallyRestricted,
  }) : clock = clock ?? DateTime.now;
  final AuthRepository repository;
  final OfflineCareCache cache;
  final DateTime Function() clock;
  final Future<bool> Function(String user)? locallyRestricted;
  String? cacheWarning;
  StreamSubscription<AuthNotice>? _subscription;
  AuthIdentity? identity;
  bool restoring = true;
  bool restorationFailed = false;
  bool busy = false;
  bool recovery = false;
  String? error;
  bool _disposed = false;
  int _generation = 0;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _useIdentity(AuthIdentity? next) async {
    final previous = identity;
    identity = next;
    final generation = _generation;
    try {
      final restrictionCheck = locallyRestricted;
      if (restrictionCheck != null &&
          previous != null &&
          previous.id != next?.id) {
        // Invalidate the old scope synchronously, before secure-storage IO.
        final purge = cache.bindUser(null);
        _notify();
        await purge;
        if (generation != _generation || identity?.id != next?.id) return;
      }
      final restricted = next != null && restrictionCheck != null
          ? await restrictionCheck(next.id)
          : false;
      if (generation != _generation || identity?.id != next?.id) return;
      final ready = cache.bindUser(restricted ? null : next?.id);
      _notify();
      await ready;
      if (generation == _generation && identity?.id == next?.id) {
        cacheWarning = null;
      }
    } catch (_) {
      if (generation == _generation && identity?.id == next?.id) {
        cacheWarning = 'Offline storage could not be prepared or cleared. Cached access is disabled; reconnect and retry.';
      }
    }
    _notify();
  }

  Future<void> start() async {
    _subscription ??= repository.changes.listen(
      (notice) {
        // The SDK's persisted-session announcement does not supersede the
        // online validation in progress. Its 401 must still clear cached care.
        if (!notice.initial || !restoring) _generation++;
        unawaited(_useIdentity(notice.identity));
        recovery = notice.identity != null && (notice.recovery || recovery);
        if (notice.identity == null) recovery = false;
        error = null;
        _notify();
      },
      onError: (Object issue) {
        error = authError(issue);
        if (issue is AuthException &&
            !isConnectionFailure(issue) &&
            ['400', '401', '403'].contains(issue.statusCode)) {
          _generation++;
          unawaited(_useIdentity(null));
        }
        _notify();
      },
    );
    restoring = true;
    restorationFailed = false;
    error = null;
    _notify();
    final generation = _generation;
    try {
      final restored = await repository.restore().timeout(
        const Duration(seconds: 15),
      );
      if (generation == _generation && !_disposed) await _useIdentity(restored);
    } catch (issue) {
      if (!_disposed && generation == _generation) {
        final local = repository.localIdentity;
        var offlineAvailable = false;
        if (isConnectionFailure(issue) && cache.supported && local != null) {
          try {
            final restricted = await locallyRestricted?.call(local.id) == true;
            await cache.bindUser(restricted ? null : local.id);
            offlineAvailable =
                restricted ||
                (await cache.circles(local.id)).any((c) => c.validAt(clock()));
          } catch (_) {
            cacheWarning = 'Offline storage is unreadable or unavailable. Reconnect to load care data.';
          }
        }
        if (_disposed || generation != _generation) return;
        if (offlineAvailable) {
          await _useIdentity(local);
          return;
        }
        identity = null;
        restorationFailed = true;
        if (!isConnectionFailure(issue) &&
            issue is AuthException &&
            ['400', '401', '403'].contains(issue.statusCode)) {
          await _useIdentity(null);
        }
        error = isConnectionFailure(issue)
            ? 'Internet is required to sign in or restore access. No verified offline care data is available within the 24-hour limit.'
            : authError(issue);
      }
    } finally {
      restoring = false;
      _notify();
    }
  }

  Future<bool> perform(Future<void> Function() action) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    _notify();
    try {
      await action();
      return !_disposed;
    } catch (issue) {
      error = authError(issue);
      return false;
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<bool> login(String email, String password) => perform(() async {
    final generation = _generation;
    final result = await repository.login(email.trim(), password);
    if (!_disposed &&
        (generation == _generation || identity?.id == result.id)) {
      await _useIdentity(result);
    }
  });
  Future<bool> signup(
    String email,
    String password,
    String name,
    String role,
  ) => perform(() async {
    final generation = _generation;
    final result = await repository.signup(
      email.trim(),
      password,
      name.trim(),
      role,
    );
    if (!_disposed &&
        (generation == _generation || identity?.id == result?.id)) {
      await _useIdentity(result);
    }
  });
  Future<bool> updatePassword(String password) => perform(() async {
    await repository.updatePassword(password);
    recovery = false;
  });
  Future<bool> logout() => perform(() async {
    // Purge cached access even if contacting Auth sign-out subsequently fails.
    await _useIdentity(null);
    await repository.logout();
    identity = null;
    recovery = false;
    restorationFailed = false;
  });
  @override
  void dispose() {
    _disposed = true;
    _generation++;
    unawaited(_subscription?.cancel());
    identity = null;
    super.dispose();
  }
}
