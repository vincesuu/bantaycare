import 'package:bantaycare/shared/data/offline_care_cache.dart';
import 'package:bantaycare/shared/models/handover_draft.dart';

class FakeOfflineCache implements OfflineCareCache {
  String? owner;
  bool failSave = false;
  bool failRead = false;
  bool failDraftSave = false;
  bool failDraftRead = false;
  bool failDraftDelete = false;
  final drafts = <String, HandoverDraft>{};
  final entries = <String, CachedCircle>{};
  @override
  bool get supported => true;
  @override
  Future<void> bindUser(String? userId) async {
    if (owner != userId) {
      entries.clear();
      drafts.clear();
    }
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
    if (owner == userId) {
      entries.remove(circleId);
      drafts.remove(circleId);
    }
  }

  @override
  Future<void> clearUser(String userId) async {
    if (owner == userId) {
      entries.clear();
      drafts.clear();
    }
  }

  @override
  Future<HandoverDraft?> readDraft(
    String userId,
    String circleId, {
    required DateTime now,
  }) async {
    if (failDraftRead) throw const FormatException('Test unreadable draft');
    return owner == userId && entries[circleId]?.validAt(now) == true
        ? drafts[circleId]
        : null;
  }

  @override
  Future<void> saveDraft(HandoverDraft draft, {required DateTime now}) async {
    if (failDraftSave) throw StateError('Test draft storage failure');
    if (owner != draft.userId ||
        entries[draft.circleId]?.validAt(now) != true) {
      throw StateError('Test draft access denied');
    }
    drafts[draft.circleId] = draft;
  }

  @override
  Future<void> deleteDraft(String userId, String circleId) async {
    if (failDraftDelete) throw StateError('Test draft deletion failure');
    if (owner == userId) drafts.remove(circleId);
  }
}
