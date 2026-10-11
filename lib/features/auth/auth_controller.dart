import 'dart:async';

import 'package:flutter/foundation.dart';

import 'auth_repository.dart';

class AuthController extends ChangeNotifier {
  AuthController(this.repository);
  final AuthRepository repository;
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

  Future<void> start() async {
    _subscription ??= repository.changes.listen(
      (notice) {
        _generation++;
        identity = notice.identity;
        recovery = notice.identity != null && (notice.recovery || recovery);
        if (notice.identity == null) recovery = false;
        error = null;
        _notify();
      },
      onError: (Object issue) {
        error = authError(issue);
        _notify();
      },
    );
    restoring = true;
    restorationFailed = false;
    error = null;
    _notify();
    final generation = _generation;
    try {
      final restored = await repository.restore();
      if (generation == _generation && !_disposed) identity = restored;
    } catch (issue) {
      if (!_disposed) {
        identity = null;
        restorationFailed = true;
        error = authError(issue);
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
      identity = result;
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
      identity = result;
    }
  });
  Future<bool> updatePassword(String password) => perform(() async {
    await repository.updatePassword(password);
    recovery = false;
  });
  Future<bool> logout() => perform(() async {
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
