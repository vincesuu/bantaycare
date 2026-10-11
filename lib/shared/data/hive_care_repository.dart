import 'dart:convert';

import 'package:hive_ce_flutter/hive_flutter.dart';

import 'care_repository.dart';
import 'care_snapshot.dart';

class HiveCareRepository implements CareRepository {
  HiveCareRepository({this.directory});

  /// Optional override for real file-backed repository tests.
  final String? directory;
  static const boxName = 'bantaycare_demo';
  static const documentKey = 'care_session';
  Box<dynamic>? _box;
  bool _initialized = false;

  Future<Box<dynamic>> _open() async {
    if (!_initialized) {
      if (directory == null) {
        await Hive.initFlutter('bantaycare');
      } else {
        Hive.init(directory!);
      }
      _initialized = true;
    }
    if (_box?.isOpen != true) {
      // Never let automatic crash recovery truncate unreadable user data.
      _box = await Hive.openBox<dynamic>(boxName, crashRecovery: false);
    }
    return _box!;
  }

  @override
  Future<CareSnapshot?> load() async {
    final box = await _open();
    if (!box.containsKey(documentKey)) {
      if (box.isEmpty) return null;
      throw const FormatException('The saved care document is missing.');
    }
    final encoded = box.get(documentKey);
    if (encoded is! String) {
      throw const FormatException('The saved care document is not text.');
    }
    return CareSnapshot.fromJson(jsonDecode(encoded));
  }

  @override
  Future<void> save(CareSnapshot snapshot) async {
    final box = await _open();
    await box.put(documentKey, jsonEncode(snapshot.toJson()));
    await box.flush();
  }

  @override
  Future<void> reset(CareSnapshot snapshot) async {
    try {
      await _open();
    } catch (_) {
      // This destructive recovery is only reached by a confirmed reset.
      await Hive.deleteBoxFromDisk(boxName);
      _box = null;
    }
    await save(snapshot);
  }

  Future<void> close() async {
    await _box?.close();
    _box = null;
  }
}
