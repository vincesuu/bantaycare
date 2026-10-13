import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive.dart';
import 'package:path_provider/path_provider.dart';

import 'offline_care_cache.dart';
import '../models/handover_draft.dart';

abstract class CacheKeyStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

class PlatformCacheKeyStore implements CacheKeyStore {
  static const _key = 'bantaycare.authenticated.cache.v1';
  final _storage = const FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);
  @override
  Future<void> delete() => _storage.delete(key: _key);
}

OfflineCareCache platformCareCache({required String project}) =>
    !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)
    ? EncryptedCareCache(keys: PlatformCacheKeyStore(), project: project)
    : const NoOfflineCareCache();

/// Separate encrypted box, explicit path, and secure-store namespace. Never
/// initializes Hive's global demo directory or opens bantaycare_demo.
class EncryptedCareCache implements OfflineCareCache {
  EncryptedCareCache({
    required this.keys,
    required this.project,
    this.directory,
  });
  static const boxName = 'bantaycare_authenticated_cache_v1';
  final CacheKeyStore keys;
  final String project;
  final String? directory;
  Box<String>? _box;
  String? _userId;
  bool _bound = false;
  bool _ready = false;
  bool _bindSucceeded = false;
  Future<void>? _binding;
  int _epoch = 0;
  Map<String, dynamic>? _credential;
  final Map<String, int> _circleEpochs = {};
  Future<void> _tail = Future.value();
  @override
  bool get supported => true;

  Future<T> _serial<T>(Future<T> Function() operation) {
    final next = _tail.then((_) => operation());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  Future<String> _path() async =>
      directory ??
      '${(await getApplicationSupportDirectory()).path}/authenticated_care';

  @override
  Future<void> bindUser(String? userId) {
    if (_bound && _userId == userId) {
      final binding = _binding;
      if (binding != null) return binding;
      if (_ready || (userId == null && _bindSucceeded)) return Future.value();
    }
    _bound = true;
    _userId = userId;
    _ready = false;
    _bindSucceeded = false;
    final epoch = ++_epoch;
    _circleEpochs.clear();
    _draftEpochs.clear();
    final work = _serial(() async {
      if (userId == null) {
        try {
          await keys.delete();
        } finally {
          // Try physical cleanup even when secure storage is unavailable.
          await _box?.close();
          _box = null;
          await Hive.deleteBoxFromDisk(boxName, path: await _path());
          _credential = null;
        }
        return;
      }
      await _box?.close();
      _box = null;
      final path = await _path();
      final encoded = await keys.read();
      final credential = encoded == null
          ? null
          : jsonDecode(encoded) as Map<String, dynamic>;
      if (credential?['userId'] != userId ||
          credential?['project'] != project) {
        // Destroy the old key before attempting physical ciphertext cleanup.
        await keys.delete();
        await Hive.deleteBoxFromDisk(boxName, path: path);
      }
      if (epoch != _epoch) return;
      final key =
          credential?['userId'] == userId && credential?['project'] == project
          ? base64Decode(credential!['key'] as String)
          : Hive.generateSecureKey();
      if (key.length != 32) {
        throw const FormatException('Invalid offline encryption key.');
      }
      _credential = {
        'userId': userId,
        'project': project,
        'key': base64Encode(key),
        'blocked':
            credential?['userId'] == userId && credential?['project'] == project
            ? (credential?['blocked'] ?? [])
            : [],
      };
      await keys.write(jsonEncode(_credential));
      final box = await Hive.openBox<String>(
        boxName,
        path: path,
        encryptionCipher: HiveAesCipher(key),
        crashRecovery: false,
      );
      if (epoch != _epoch) {
        await box.close();
        return;
      }
      _box = box;
      for (final id in _credential!['blocked'] as List) {
        _circleEpochs[_key(userId, id as String)] = 1;
      }
      _ready = true;
    });
    final binding = work.then<void>(
      (_) {
        if (epoch == _epoch) {
          _binding = null;
          _bindSucceeded = true;
        }
      },
      onError: (Object error, StackTrace stack) {
        if (epoch == _epoch) {
          _binding = null;
          _bindSucceeded = false;
        }
        Error.throwWithStackTrace(error, stack);
      },
    );
    _binding = binding;
    return binding;
  }

  bool _active(String userId, int epoch) =>
      _ready && _userId == userId && epoch == _epoch;
  String _key(String userId, String circleId) => jsonEncode([userId, circleId]);
  String _draftKey(String userId, String circleId) =>
      'draft:${_key(userId, circleId)}';
  final Map<String, int> _draftEpochs = {};

  @override
  Future<void> save(CachedCircle circle) {
    final epoch = _epoch;
    final key = _key(circle.userId, circle.circleId);
    final revision = _circleEpochs[key] ?? 0;
    return _serial(() async {
      if (_userId == circle.userId && epoch == _epoch && !_ready) {
        throw StateError('Offline storage unavailable.');
      }
      if (!_active(circle.userId, epoch) ||
          revision != (_circleEpochs[key] ?? 0)) {
        return;
      }
      if (!circle.data.members.any((m) => m.id == circle.userId)) {
        throw const FormatException('Unverified cache membership.');
      }
      await _box!.put(key, jsonEncode(circle.toJson()));
      await _box!.flush();
      if (revision > 0) {
        final blocked = List<String>.from(_credential!['blocked'] as List)
          ..remove(circle.circleId);
        await keys.write(jsonEncode({..._credential!, 'blocked': blocked}));
        _credential!['blocked'] = blocked;
        _circleEpochs[key] = 0;
      }
    });
  }

  @override
  Future<CachedCircle?> read(String userId, String circleId) async =>
      (await circles(userId)).where((c) => c.circleId == circleId).firstOrNull;

  @override
  Future<List<CachedCircle>> circles(String userId) {
    final epoch = _epoch;
    return _serial(() async {
      if (!_active(userId, epoch)) return [];
      final result = <CachedCircle>[];
      for (final key in _box!.keys) {
        if ((key as String).startsWith('draft:')) continue;
        final circle = CachedCircle.fromJson(
          jsonDecode(_box!.get(key)!) as Map<String, dynamic>,
        );
        if (circle.userId != userId || key != _key(userId, circle.circleId)) {
          throw const FormatException('Offline cache scope mismatch.');
        }
        if ((_circleEpochs[key] ?? 0) > 0) continue;
        result.add(circle);
      }
      return _active(userId, epoch) ? result : [];
    });
  }

  @override
  Future<void> removeCircle(String userId, String circleId) {
    final key = _key(userId, circleId);
    _circleEpochs[key] = (_circleEpochs[key] ?? 0) + 1;
    final epoch = _epoch;
    return _serial(() async {
      if (!_active(userId, epoch)) return;
      final blocked = {
        ...List<String>.from(_credential!['blocked'] as List),
        circleId,
      }.toList();
      try {
        await keys.write(jsonEncode({..._credential!, 'blocked': blocked}));
        _credential!['blocked'] = blocked;
      } catch (_) {
        _ready = false;
        try {
          await keys.delete();
        } finally {
          // Even a failed key-store delete must attempt ciphertext cleanup.
          await _box?.close();
          _box = null;
          await Hive.deleteBoxFromDisk(boxName, path: await _path());
        }
        rethrow;
      }
      await _box!.delete(key);
      await _box!.delete(_draftKey(userId, circleId));
      await _box!.flush();
    });
  }

  @override
  Future<void> clearUser(String userId) {
    if (_userId != userId) return Future.value();
    return bindUser(null);
  }

  bool _draftAccess(String userId, String circleId, DateTime now) {
    if (!_ready ||
        _userId != userId ||
        (_circleEpochs[_key(userId, circleId)] ?? 0) > 0) {
      return false;
    }
    final encoded = _box!.get(_key(userId, circleId));
    if (encoded == null) return false;
    final circle = CachedCircle.fromJson(
      jsonDecode(encoded) as Map<String, dynamic>,
    );
    return circle.userId == userId &&
        circle.circleId == circleId &&
        circle.validAt(now) &&
        circle.data.members.any((m) => m.id == userId && m.role == 'caregiver');
  }

  @override
  Future<HandoverDraft?> readDraft(
    String userId,
    String circleId, {
    required DateTime now,
  }) {
    final epoch = _epoch;
    return _serial(() async {
      if (!_active(userId, epoch) || !_draftAccess(userId, circleId, now)) {
        return null;
      }
      final encoded = _box!.get(_draftKey(userId, circleId));
      if (encoded == null) return null;
      final draft = HandoverDraft.fromJson(
        jsonDecode(encoded) as Map<String, dynamic>,
      );
      if (draft.userId != userId || draft.circleId != circleId) {
        throw const FormatException('Draft scope mismatch.');
      }
      return draft;
    });
  }

  @override
  Future<void> saveDraft(HandoverDraft draft, {required DateTime now}) {
    final epoch = _epoch;
    final key = _key(draft.userId, draft.circleId);
    final circleRevision = _circleEpochs[key] ?? 0;
    final draftRevision = _draftEpochs[key] ?? 0;
    return _serial(() async {
      if (!_active(draft.userId, epoch) ||
          circleRevision != (_circleEpochs[key] ?? 0) ||
          draftRevision != (_draftEpochs[key] ?? 0) ||
          !_draftAccess(draft.userId, draft.circleId, now)) {
        throw StateError(
          'Draft access expired or changed. Reconnect to verify membership.',
        );
      }
      if (draft.note.length > 10000) {
        throw const FormatException('Draft note is too long.');
      }
      await _box!.put(
        _draftKey(draft.userId, draft.circleId),
        jsonEncode(draft.toJson()),
      );
      await _box!.flush();
    });
  }

  @override
  Future<void> deleteDraft(String userId, String circleId) {
    final epoch = _epoch;
    final key = _key(userId, circleId);
    _draftEpochs[key] = (_draftEpochs[key] ?? 0) + 1;
    return _serial(() async {
      if (!_active(userId, epoch)) {
        throw StateError('Draft storage is unavailable.');
      }
      await _box!.delete(_draftKey(userId, circleId));
      await _box!.flush();
    });
  }

  Future<void> close() => _serial(() async {
    await _box?.close();
    _box = null;
    _ready = false;
  });
}
