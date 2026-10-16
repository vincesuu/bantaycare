import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class DeletionLocalStore {
  Future<bool> restricted(String userId);
  Future<void> setRestricted(String userId, bool restricted);
}

class MemoryDeletionLocalStore implements DeletionLocalStore {
  final users = <String>{};
  @override
  Future<bool> restricted(String userId) async => users.contains(userId);
  @override
  Future<void> setRestricted(String userId, bool restricted) async {
    restricted ? users.add(userId) : users.remove(userId);
  }
}

DeletionLocalStore platformDeletionLocalStore(String project) =>
    !kIsWeb &&
        [
          TargetPlatform.android,
          TargetPlatform.iOS,
        ].contains(defaultTargetPlatform)
    ? SecureDeletionLocalStore(project)
    : MemoryDeletionLocalStore();

class SecureDeletionLocalStore implements DeletionLocalStore {
  SecureDeletionLocalStore(this.project);
  final String project;
  final _storage = const FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  String _key(String user) =>
      'bantaycare.deletion.v1.${base64Url.encode(utf8.encode('$project|$user'))}';
  @override
  Future<bool> restricted(String userId) async =>
      await _storage.read(key: _key(userId)) == 'restricted';
  @override
  Future<void> setRestricted(String userId, bool restricted) => restricted
      ? _storage.write(key: _key(userId), value: 'restricted')
      : _storage.delete(key: _key(userId));
}
