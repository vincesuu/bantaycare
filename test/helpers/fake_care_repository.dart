import 'dart:async';
import 'dart:convert';

import 'package:bantaycare/shared/data/care_repository.dart';
import 'package:bantaycare/shared/data/care_snapshot.dart';

/// Round-trips the actual document codec, with controllable I/O failures.
class FakeCareRepository implements CareRepository {
  String? storedJson;
  bool failReads = false;
  bool failSaves = false;
  bool failResets = false;
  int reads = 0;
  int saves = 0;
  int resets = 0;
  Completer<void>? readGate;
  Completer<void>? saveGate;

  @override
  Future<CareSnapshot?> load() async {
    reads++;
    await readGate?.future;
    if (failReads) throw StateError('Simulated read failure');
    return storedJson == null
        ? null
        : CareSnapshot.fromJson(jsonDecode(storedJson!));
  }

  @override
  Future<void> save(CareSnapshot snapshot) async {
    saves++;
    await saveGate?.future;
    if (failSaves) throw StateError('Simulated save failure');
    storedJson = jsonEncode(snapshot.toJson());
  }

  @override
  Future<void> reset(CareSnapshot snapshot) async {
    resets++;
    if (failResets) throw StateError('Simulated reset failure');
    await save(snapshot);
  }
}
