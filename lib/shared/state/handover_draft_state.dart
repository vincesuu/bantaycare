import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/offline_care_cache.dart';
import '../models/handover_draft.dart';

class HandoverDraftState extends ChangeNotifier {
  HandoverDraftState({
    required this.cache,
    required this.userId,
    required this.circleId,
    required this.clock,
    required this.canEdit,
  });
  final OfflineCareCache cache;
  final String userId;
  final String circleId;
  final DateTime Function() clock;
  final bool Function() canEdit;
  HandoverDraft? draft;
  bool loaded = false;
  bool loading = false;
  bool saving = false;
  String? error;
  int _revision = 0;
  int _savedRevision = 0;
  int _generation = 0;
  bool _disposed = false;
  Timer? _timer;
  Future<bool>? _work;
  bool get hasUnsavedChanges => _revision != _savedRevision;
  bool _current(int generation) => !_disposed && generation == _generation;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    if (loaded || loading || !canEdit()) return;
    final generation = _generation;
    loading = true;
    _notify();
    try {
      final restored = await cache.readDraft(userId, circleId, now: clock());
      if (!_current(generation) || !canEdit()) return;
      draft = restored;
      loaded = true;
      error = null;
    } catch (_) {
      if (_current(generation)) error = 'Your local draft could not be restored. Retry before editing; saved text has not been replaced.';
    } finally {
      if (_current(generation)) {
        loading = false;
        _notify();
      }
    }
  }

  void update(
    String note,
    String? recipientId, {
    bool? checkHistoryBeforeRetry,
  }) {
    if (!loaded || !canEdit() || note.length > 10000) return;
    final historyWarning =
        checkHistoryBeforeRetry ?? draft?.checkHistoryBeforeRetry ?? false;
    if (draft?.note == note &&
        draft?.recipientId == recipientId &&
        draft?.checkHistoryBeforeRetry == historyWarning) {
      return;
    }
    draft = HandoverDraft(
      userId: userId,
      circleId: circleId,
      note: note,
      recipientId: recipientId,
      updatedAt: clock().toUtc(),
      checkHistoryBeforeRetry: historyWarning,
    );
    _revision++;
    error = null;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 400), () => unawaited(flush()));
    _notify();
  }

  Future<bool> flush() async {
    _timer?.cancel();
    if (_work case final Future<bool> work) {
      if (!await work) return false;
      return flush();
    }
    if (!hasUnsavedChanges) return true;
    if (!canEdit() || draft == null) return false;
    final generation = _generation;
    final revision = _revision;
    final savingDraft = draft!;
    saving = true;
    _notify();
    final work = () async {
      try {
        await cache.saveDraft(savingDraft, now: clock());
        if (!_current(generation) || !canEdit()) return false;
        _savedRevision = revision;
        error = null;
        return true;
      } catch (_) {
        if (_current(generation)) error = 'Draft could not be saved on this device. Keep this screen open and retry; your latest changes are not safely stored.';
        return false;
      } finally {
        if (_current(generation)) {
          saving = false;
          _notify();
        }
      }
    }();
    _work = work;
    final saved = await work;
    if (identical(_work, work)) _work = null;
    if (!_current(generation)) return false;
    return saved && hasUnsavedChanges ? flush() : saved;
  }

  Future<bool> discard({bool sent = false}) async {
    if (!canEdit()) return false;
    _timer?.cancel();
    final generation = ++_generation;
    saving = true;
    _notify();
    try {
      await cache.deleteDraft(userId, circleId);
      if (!_current(generation)) return false;
      draft = null;
      loaded = true;
      _revision = _savedRevision = 0;
      _work = null;
      error = null;
      return true;
    } catch (_) {
      if (_current(generation)) {
        error = sent
            ? 'Handover was sent, but its local draft could not be cleared. Check history before sending again.'
            : 'Draft could not be discarded. Retry; it remains saved on this device.';
      }
      return false;
    } finally {
      if (_current(generation)) {
        saving = false;
        _notify();
      }
    }
  }

  void invalidate() {
    _generation++;
    _timer?.cancel();
    draft = null;
    loaded = loading = saving = false;
    error = null;
    _revision = _savedRevision = 0;
    _work = null;
  }

  @override
  void dispose() {
    invalidate();
    _disposed = true;
    super.dispose();
  }
}
