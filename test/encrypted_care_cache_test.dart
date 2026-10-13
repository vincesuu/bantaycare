import 'dart:convert';
import 'dart:io';

import 'package:bantaycare/shared/data/encrypted_care_cache.dart';
import 'package:bantaycare/shared/data/offline_care_cache.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/models/care_models.dart';
import 'package:bantaycare/shared/models/handover_draft.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';

import 'helpers/fake_authenticated_backend.dart';

class _Keys implements CacheKeyStore {
  String? value;
  bool failWrite = false;
  bool failDelete = false;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async {
    if (failWrite) throw StateError('Test locked key store');
    this.value = value;
  }

  @override
  Future<void> delete() async {
    if (failDelete) throw StateError('Test locked key store');
    value = null;
  }
}

void main() {
  late Directory directory;
  late _Keys keys;
  final opened = <EncryptedCareCache>[];
  EncryptedCareCache store({String project = 'project'}) {
    final cache = EncryptedCareCache(
      keys: keys,
      project: project,
      directory: directory.path,
    );
    opened.add(cache);
    return cache;
  }

  CachedCircle entry({String circle = 'circle'}) {
    final data = FakeCloudRepository().data;
    return CachedCircle(
      userId: 'caregiver',
      circleId: circle,
      verifiedAt: DateTime.utc(2030, 1, 2, 1, 2, 3, 456, 789),
      data: CircleData(
        patient: data.patient,
        members: data.members,
        identities: const [
          Caregiver(id: 'former', name: 'Historical Name', role: 'caregiver'),
        ],
        tasks: [
          data.tasks.single.complete(
            CareRecord(
              caregiverId: 'former',
              recordedAt: DateTime.utc(2030, 1, 2, 1, 3, 4, 567, 890),
            ),
          ),
        ],
        handovers: [
          data.handovers.single.cancel(
            HandoverCancellation(
              caregiverId: 'caregiver',
              recordedAt: DateTime.utc(2030, 1, 2, 1, 4, 5, 678, 901),
              reason: 'Original reason',
            ),
          ),
        ],
      ),
    );
  }

  setUp(() async {
    directory = await Directory.systemTemp.createTemp(
      'bantaycare_encrypted_cache_',
    );
    keys = _Keys();
  });
  tearDown(() async {
    for (final cache in opened.reversed) {
      await cache.close();
    }
    opened.clear();
    await directory.delete(recursive: true);
  });

  test('encrypted file restart retains exact IDs, times, cancellation and snapshots', () async {
    final cache = store();
    await cache.bindUser('caregiver');
    final original = entry();
    await cache.save(original);
    final key = keys.value;
    await cache.close();
    final files = await directory
        .list()
        .where((f) => f.path.endsWith('.hive'))
        .toList();
    final ciphertext = latin1.decode(
      await File(files.single.path).readAsBytes(),
    );
    expect(ciphertext.contains('Original task'), isFalse);
    expect(ciphertext.contains('Historical Name'), isFalse);
    expect(ciphertext.contains('Original reason'), isFalse);
    final restarted = store();
    await restarted.bindUser('caregiver');
    expect(keys.value, key);
    final restored = await restarted.read('caregiver', 'circle');
    expect(restored!.toJson(), original.toJson());
    expect(restored.data.tasks.single.completion!.caregiverId, 'former');
    expect(
      restored.data.handovers.single.pendingTaskSnapshot!.single.title,
      'Original task',
    );
  });

  test(
    'user/circle/project isolation and logout destroy earlier cached access',
    () async {
      final cache = store();
      await cache.bindUser('caregiver');
      await cache.save(entry());
      await cache.save(entry(circle: 'other'));
      expect((await cache.circles('caregiver')).length, 2);
      expect(await cache.read('recipient', 'circle'), isNull);
      expect(await cache.read('caregiver', 'unknown'), isNull);
      await cache.bindUser('recipient');
      expect(await cache.circles('recipient'), isEmpty);
      await cache.bindUser('caregiver');
      expect(await cache.read('caregiver', 'circle'), isNull);
      await cache.save(entry());
      await cache.bindUser(null);
      expect(keys.value, isNull);
      await cache.close();
      final restarted = store();
      await restarted.bindUser('caregiver');
      expect(await restarted.circles('caregiver'), isEmpty);
      await restarted.save(entry());
      await restarted.close();
      final otherProject = store(project: 'different-project');
      await otherProject.bindUser('caregiver');
      expect(await otherProject.circles('caregiver'), isEmpty);
    },
  );

  test('revocation survives restart and retains other circles; verified rejoin can cache again', () async {
    final cache = store();
    await cache.bindUser('caregiver');
    await cache.save(entry());
    await cache.save(entry(circle: 'other'));
    await cache.removeCircle('caregiver', 'circle');
    await cache.close();
    final restarted = store();
    await restarted.bindUser('caregiver');
    expect(await restarted.read('caregiver', 'circle'), isNull);
    expect(await restarted.read('caregiver', 'other'), isNotNull);
    await restarted.save(entry());
    expect(await restarted.read('caregiver', 'circle'), isNotNull);
  });

  test(
    'queued saves cannot resurrect revoked circles or previous accounts',
    () async {
      final cache = store();
      await cache.bindUser('caregiver');
      final saving = cache.save(entry());
      final removing = cache.removeCircle('caregiver', 'circle');
      await saving;
      await removing;
      expect(await cache.read('caregiver', 'circle'), isNull);
      final lateSave = cache.save(entry());
      final switching = cache.bindUser('recipient');
      await lateSave;
      await switching;
      expect(await cache.circles('recipient'), isEmpty);
      expect(await cache.circles('caregiver'), isEmpty);
    },
  );

  test(
    'failed secure revocation marker destroys key and disables cached access',
    () async {
      final cache = store();
      await cache.bindUser('caregiver');
      await cache.save(entry());
      keys.failWrite = true;
      await expectLater(
        cache.removeCircle('caregiver', 'circle'),
        throwsStateError,
      );
      expect(keys.value, isNull);
      expect(await cache.circles('caregiver'), isEmpty);
      await cache.close();
      keys.failWrite = false;
      final restarted = store();
      await restarted.bindUser('caregiver');
      expect(await restarted.circles('caregiver'), isEmpty);
      await restarted.save(entry());
      keys.failWrite = true;
      keys.failDelete = true;
      await expectLater(
        restarted.removeCircle('caregiver', 'circle'),
        throwsStateError,
      );
      expect(await restarted.circles('caregiver'), isEmpty);
      expect(
        await directory.list().where((f) => f.path.endsWith('.hive')).toList(),
        isEmpty,
      );
      keys.failWrite = false;
      keys.failDelete = false;
      await restarted.bindUser('caregiver');
      expect(await restarted.circles('caregiver'), isEmpty);
    },
  );

  test(
    'unreadable data is reported; logout can clear malformed key metadata',
    () async {
      final cache = store();
      await cache.bindUser('caregiver');
      await cache.save(entry());
      final key = base64Decode((jsonDecode(keys.value!) as Map)['key']);
      await cache.close();
      final box = await Hive.openBox<String>(
        EncryptedCareCache.boxName,
        path: directory.path,
        encryptionCipher: HiveAesCipher(key),
        crashRecovery: false,
      );
      await box.put(jsonEncode(['caregiver', 'circle']), 'invalid json');
      await box.close();
      final unreadable = store();
      await unreadable.bindUser('caregiver');
      await expectLater(
        unreadable.read('caregiver', 'circle'),
        throwsFormatException,
      );
      keys.value = 'malformed secure metadata';
      await unreadable.bindUser(null);
      expect(keys.value, isNull);
    },
  );

  test(
    'secure storage failures remain visible and binding can be retried',
    () async {
      final cache = store();
      keys.failWrite = true;
      final first = cache.bindUser('caregiver');
      final same = cache.bindUser('caregiver');
      await Future.wait([
        expectLater(first, throwsStateError),
        expectLater(same, throwsStateError),
      ]);
      keys.failWrite = false;
      await cache.bindUser('caregiver');
      await cache.save(entry());
      keys.failDelete = true;
      await expectLater(cache.bindUser(null), throwsStateError);
      expect(await cache.circles('caregiver'), isEmpty);
      expect(
        await directory.list().where((f) => f.path.endsWith('.hive')).toList(),
        isEmpty,
      );
      await expectLater(cache.bindUser(null), throwsStateError);
      keys.failDelete = false;
      await cache.bindUser(null);
      expect(keys.value, isNull);
    },
  );

  test('web and desktop factories are online-only without opening storage', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(platformCareCache(project: 'project').supported, isFalse);
  });

  HandoverDraft draft({String circle = 'circle'}) => HandoverDraft(
    userId: 'caregiver',
    circleId: circle,
    note: 'Private unsent draft text',
    recipientId: 'recipient',
    updatedAt: entry().verifiedAt,
    checkHistoryBeforeRetry: true,
  );

  test('draft uses existing encrypted key and restores without changing care entries', () async {
    final cache = store();
    final saved = entry();
    await cache.bindUser('caregiver');
    await cache.save(
      saved,
    ); // Compatible with care boxes created before drafts.
    expect(
      await cache.readDraft('caregiver', 'circle', now: saved.verifiedAt),
      isNull,
    );
    await cache.saveDraft(draft(), now: saved.verifiedAt);
    final key = keys.value;
    await cache.close();
    final files = await directory
        .list()
        .where((f) => f.path.endsWith('.hive'))
        .toList();
    expect(
      latin1.decode(await File(files.single.path).readAsBytes()),
      isNot(contains('Private unsent draft text')),
    );
    final restarted = store();
    await restarted.bindUser('caregiver');
    expect(keys.value, key);
    expect(
      (await restarted.readDraft(
        'caregiver',
        'circle',
        now: saved.verifiedAt,
      ))!.toJson(),
      draft().toJson(),
    );
    expect(
      (await restarted.read('caregiver', 'circle'))!.toJson(),
      saved.toJson(),
    );
    expect((await restarted.circles('caregiver')).length, 1);
  });

  test(
    'draft expiry follows membership verification; editing never renews it',
    () async {
      final cache = store();
      final saved = entry();
      await cache.bindUser('caregiver');
      await cache.save(saved);
      await cache.saveDraft(
        draft(),
        now: saved.verifiedAt.add(const Duration(hours: 23)),
      );
      final expired = saved.verifiedAt.add(const Duration(hours: 24));
      expect(
        await cache.readDraft('caregiver', 'circle', now: expired),
        isNull,
      );
      await expectLater(
        cache.saveDraft(draft(), now: expired),
        throwsStateError,
      );
      expect(
        (await cache.read('caregiver', 'circle'))!.verifiedAt,
        saved.verifiedAt,
      );
      // Only another verified online care read can restore access to retained text.
      await cache.save(
        CachedCircle(
          userId: 'caregiver',
          circleId: 'circle',
          verifiedAt: expired,
          data: saved.data,
        ),
      );
      expect(
        await cache.readDraft('caregiver', 'circle', now: expired),
        isNotNull,
      );
    },
  );

  test(
    'draft circle isolation, revocation, account change and logout cleanup',
    () async {
      final cache = store();
      final now = entry().verifiedAt;
      await cache.bindUser('caregiver');
      await cache.save(entry());
      await cache.save(entry(circle: 'other'));
      await cache.saveDraft(draft(), now: now);
      await cache.saveDraft(draft(circle: 'other'), now: now);
      expect(await cache.readDraft('recipient', 'circle', now: now), isNull);
      await cache.removeCircle('caregiver', 'circle');
      expect(await cache.readDraft('caregiver', 'circle', now: now), isNull);
      expect(await cache.readDraft('caregiver', 'other', now: now), isNotNull);
      await cache.close();
      final restarted = store();
      await restarted.bindUser('caregiver');
      expect(
        await restarted.readDraft('caregiver', 'circle', now: now),
        isNull,
      );
      expect(
        await restarted.readDraft('caregiver', 'other', now: now),
        isNotNull,
      );
      await restarted.bindUser('recipient');
      await restarted.bindUser('caregiver');
      expect(await restarted.readDraft('caregiver', 'other', now: now), isNull);
      await restarted.save(entry());
      await restarted.saveDraft(draft(), now: now);
      await restarted.clearUser('caregiver');
      await restarted.bindUser('caregiver');
      expect(
        await restarted.readDraft('caregiver', 'circle', now: now),
        isNull,
      );
    },
  );

  test('discard and revocation reject queued stale draft saves', () async {
    final cache = store();
    final now = entry().verifiedAt;
    await cache.bindUser('caregiver');
    await cache.save(entry());
    final saving = cache.saveDraft(draft(), now: now);
    final savedOutcome = expectLater(saving, throwsStateError);
    final deleting = cache.deleteDraft('caregiver', 'circle');
    await savedOutcome;
    await deleting;
    expect(await cache.readDraft('caregiver', 'circle', now: now), isNull);
    final savingAgain = cache.saveDraft(draft(), now: now);
    final nextOutcome = expectLater(savingAgain, throwsStateError);
    await cache.removeCircle('caregiver', 'circle');
    await nextOutcome;
    expect(await cache.readDraft('caregiver', 'circle', now: now), isNull);
  });
}
