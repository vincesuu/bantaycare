import 'package:bantaycare/shared/data/offline_care_cache.dart';

class FakeOfflineCache implements OfflineCareCache {
  String? owner;
  bool failSave = false;
  bool failRead = false;
  final entries = <String, CachedCircle>{};
  @override
  bool get supported => true;
  @override
  Future<void> bindUser(String? userId) async {
    if (owner != userId) entries.clear();
    owner = userId;
  }

  @override
  Future<void> save(CachedCircle circle) async {
    if (failSave) throw StateError('Test storage failure');
    if (owner == circle.userId) entries[circle.circleId] = circle;
  }

  @override
  Future<List<CachedCircle>> circles(String userId) async {
    if (failRead) throw const FormatException('Test unreadable cache');
    return owner == userId ? entries.values.toList() : [];
  }

  @override
  Future<CachedCircle?> read(String userId, String circleId) async =>
      (await circles(userId)).where((c) => c.circleId == circleId).firstOrNull;
  @override
  Future<void> removeCircle(String userId, String circleId) async {
    if (owner == userId) entries.remove(circleId);
  }

  @override
  Future<void> clearUser(String userId) async {
    if (owner == userId) entries.clear();
  }
}
