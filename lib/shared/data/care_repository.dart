import 'care_snapshot.dart';

abstract interface class CareRepository {
  /// Null means no saved session exists. Unreadable data must throw.
  Future<CareSnapshot?> load();

  /// Save one complete document; failures must be reported to the caller.
  Future<void> save(CareSnapshot snapshot);

  /// Explicitly replace the demo, including an unreadable store if necessary.
  Future<void> reset(CareSnapshot snapshot);
}
