import 'dart:async';

import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/features/auth/auth_controller.dart';
import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/data/connection_failure.dart';
import 'package:bantaycare/shared/data/offline_care_cache.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, AuthRetryableFetchException, PostgrestException;

import 'helpers/fake_authenticated_backend.dart';
import 'helpers/fake_offline_cache.dart';

class _NetworkRepository extends FakeCloudRepository {
  Object? failure;
  Object? writeFailure;
  @override
  Future<void> completeTask(String circleId, String id) async {
    if (writeFailure != null) {
      completionCalls++;
      throw writeFailure!;
    }
    return super.completeTask(circleId, id);
  }

  @override
  Future<AccountProfile> profile() async {
    if (failure != null) throw failure!;
    return super.profile();
  }

  @override
  Future<List<CircleSummary>> circles() async {
    if (failure != null) throw failure!;
    return super.circles();
  }

  @override
  Future<CircleData> readCircle(String circleId) async {
    if (failure != null) {
      readCount++;
      throw failure!;
    }
    return super.readCircle(circleId);
  }
}

void main() {
  late FakeOfflineCache cache;
  late _NetworkRepository repository;
  late DateTime now;
  CloudCareSession session({
    String circleId = 'circle',
    String userId = 'caregiver',
  }) {
    final result = CloudCareSession(
      repository: repository,
      userId: userId,
      circleId: circleId,
      cache: cache,
      clock: () => now,
    );
    addTearDown(result.dispose);
    return result;
  }

  setUp(() async {
    now = DateTime.utc(2030, 1, 2, 12);
    cache = FakeOfflineCache();
    await cache.bindUser('caregiver');
    repository = _NetworkRepository()..joined = true;
  });
  Future<void> seed({String circleId = 'circle', DateTime? at}) => cache.save(
    CachedCircle(
      userId: 'caregiver',
      circleId: circleId,
      verifiedAt: at ?? now,
      data: repository.data,
    ),
  );

  test(
    'only transport failures qualify; auth, permission and HTTP errors do not',
    () {
      for (final error in [
        const CloudConnectionFailure(),
        TimeoutException('offline'),
        ClientException('offline'),
        AuthRetryableFetchException(),
      ]) {
        expect(isConnectionFailure(error), isTrue);
      }
      for (final error in [
        const CloudAccessFailure('denied'),
        const AuthException('bad token', statusCode: '401'),
        AuthRetryableFetchException(statusCode: '503'),
        const PostgrestException(message: 'denied', code: '42501'),
        const FormatException('bad data'),
        StateError('unknown'),
      ]) {
        expect(isConnectionFailure(error), isFalse);
      }
    },
  );

  test('online reads save verified data; offline restart preserves snapshots and sync time', () async {
    final online = session();
    await online.load();
    expect(cache.entries.singleValue.verifiedAt, now);
    now = now.add(const Duration(hours: 23));
    repository.failure = const CloudConnectionFailure();
    final restarted = session();
    await restarted.load();
    expect(restarted.isLoaded, isTrue);
    expect(restarted.isOffline, isTrue);
    expect(restarted.isReadOnly, isTrue);
    expect(restarted.lastSyncedAt, cache.entries.singleValue.verifiedAt);
    expect(restarted.tasks.single.title, 'A care task');
    expect(
      restarted.handover.pendingTaskSnapshot!.single.title,
      'Original task',
    );
  });

  test(
    'cache expires at exactly 24 hours and rejects future timestamps',
    () async {
      for (final at in [
        now.subtract(const Duration(hours: 24)),
        now.add(const Duration(seconds: 1)),
      ]) {
        await seed(at: at);
        repository.failure = const CloudConnectionFailure();
        final state = session();
        await state.load();
        expect(state.isLoaded, isFalse);
        expect(state.loadError, contains('24-hour'));
      }
    },
  );

  testWidgets('an open offline view expires without another read', (
    tester,
  ) async {
    await seed(
      at: now.subtract(const Duration(hours: 23, minutes: 59, seconds: 59)),
    );
    repository.failure = const CloudConnectionFailure();
    final state = session();
    await state.load();
    expect(state.isLoaded, isTrue);
    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(state.isLoaded, isFalse);
    expect(state.loadError, contains('expired'));
  });

  test('offline actions never call commands or queue writes', () async {
    await seed();
    repository.failure = const CloudConnectionFailure();
    final state = session();
    await state.load();
    expect(state.canCompleteTasks, isFalse);
    expect(state.canSendHandover, isFalse);
    expect(state.canDeleteTask('task'), isFalse);
    expect(state.canCancelHandover('handover'), isFalse);
    expect(await state.recordCompletion('task'), isFalse);
    expect(await state.deleteTask('task'), isFalse);
    expect(await state.recordAcknowledgment('handover'), isFalse);
    expect(await state.cancelHandover('handover', reason: 'Reason'), isFalse);
    expect(await state.removeCaregiver('recipient'), isFalse);
    expect(
      await state.submitTask(
        title: 'Offline edit',
        details: '',
        scheduledAt: now,
        assignedCaregiverId: 'recipient',
      ),
      isNull,
    );
    expect(
      await state.sendHandover(
        note: 'Offline note',
        receivingCaregiverId: 'recipient',
      ),
      isNull,
    );
    expect(
      repository.completionCalls +
          repository.deletionCalls +
          repository.acknowledgmentCalls +
          repository.handoverCalls +
          repository.cancellationCalls +
          repository.removalCalls,
      0,
    );
    repository.failure = null;
    await state.load();
    expect(state.isReadOnly, isFalse);
    expect(state.tasks.single.title, 'A care task');
  });

  test('wrong user/circle and web online-only sessions never reuse cached care data', () async {
    await seed();
    repository.failure = const CloudConnectionFailure();
    for (final state in [
      session(circleId: 'other'),
      session(userId: 'recipient'),
      CloudCareSession(
        repository: repository,
        userId: 'caregiver',
        circleId: 'circle',
      ),
    ]) {
      await state.load();
      expect(state.isLoaded, isFalse);
      state.dispose();
    }
  });

  test('confirmed removal purges this circle and never falls back on later network failure', () async {
    await seed();
    await seed(circleId: 'other');
    final state = session();
    await state.load();
    repository.failure = const CloudAccessFailure('membership revoked');
    await state.load();
    expect(state.isLoaded, isFalse);
    expect(cache.entries.containsKey('circle'), isFalse);
    expect(cache.entries.containsKey('other'), isTrue);
    repository.failure = const CloudConnectionFailure();
    await state.load();
    expect(state.isLoaded, isFalse);
  });

  test('authentication denial clears every cached circle; unknown errors do not fall back', () async {
    await seed();
    await seed(circleId: 'other');
    final state = session();
    repository.failure = StateError('server failure');
    await state.load();
    expect(state.isLoaded, isFalse);
    repository.failure = const CloudAccessFailure(
      'bad session',
      authentication: true,
    );
    await state.load();
    expect(cache.entries, isEmpty);
    expect(state.isLoaded, isFalse);
  });

  testWidgets(
    'reconnect stays read-only until verified and refreshes server changes',
    (tester) async {
      await seed();
      repository.failure = const CloudConnectionFailure();
      final state = session();
      await state.load();
      repository.failure = null;
      repository.pendingRead = Completer<CircleData>();
      repository.subscriptions.single.onConnection(CircleConnection.connected);
      await tester.pump(const Duration(milliseconds: 250));
      expect(state.isReadOnly, isTrue);
      repository.pendingRead!.complete(repository.data);
      await tester.pump();
      expect(state.isOffline, isFalse);
      expect(state.canCompleteTasks, isTrue);
      expect(cache.entries['circle']!.verifiedAt, now);
    },
  );

  testWidgets(
    'Realtime removal invalidates an in-flight read and preserves other circles',
    (tester) async {
      await seed(circleId: 'other');
      final state = session();
      await state.load();
      repository.pendingRead = Completer<CircleData>();
      final read = state.load();
      repository.subscriptions.single.onUpdate(
        const CircleUpdate('circle', membershipRevoked: true),
      );
      repository.pendingRead!.complete(repository.data);
      await read;
      expect(state.isLoaded, isFalse);
      expect(cache.entries.keys, ['other']);
    },
  );

  test('late account response cannot save after account change', () async {
    final state = session();
    repository.pendingRead = Completer<CircleData>();
    final read = state.load();
    state.dispose();
    await cache.bindUser('recipient');
    repository.pendingRead!.complete(repository.data);
    await read;
    expect(cache.entries, isEmpty);
    expect(state.isLoaded, isFalse);
  });

  test(
    'failed cache writes keep confirmed live data; unreadable cache is visible',
    () async {
      cache.failSave = true;
      final state = session();
      await state.load();
      expect(state.isLoaded, isTrue);
      expect(state.isOffline, isFalse);
      expect(state.cacheError, contains('could not be updated'));
      cache.failRead = true;
      repository.failure = const CloudConnectionFailure();
      await state.load();
      expect(state.isLoaded, isFalse);
      expect(state.cacheError, contains('unreadable'));
    },
  );

  test('offline auth restoration requires an existing SDK identity and fresh verified cache', () async {
    await seed();
    final auth = FakeAuthRepository()
      ..user = const AuthIdentity('caregiver', 'test@example.test')
      ..failure = const CloudConnectionFailure();
    final controller = AuthController(auth, cache: cache, clock: () => now);
    addTearDown(controller.dispose);
    addTearDown(auth.events.close);
    await controller.start();
    expect(controller.identity?.id, 'caregiver');
    now = now.add(const Duration(hours: 24));
    await controller.start();
    expect(controller.identity, isNull);
    expect(controller.restorationFailed, isTrue);
  });

  test(
    'logout and account changes purge cached care, including failed sign-out',
    () async {
      await seed();
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'test@example.test');
      final controller = AuthController(auth, cache: cache, clock: () => now);
      addTearDown(controller.dispose);
      addTearDown(auth.events.close);
      await controller.start();
      auth.emit(const AuthIdentity('recipient', 'other@example.test'));
      expect(cache.entries, isEmpty);
      await cache.save(
        CachedCircle(
          userId: 'recipient',
          circleId: 'circle',
          verifiedAt: now,
          data: repository.data,
        ),
      );
      auth.failure = const CloudConnectionFailure();
      expect(await controller.logout(), isFalse);
      expect(cache.entries, isEmpty);
      expect(controller.identity, isNull);
    },
  );

  test(
    'initial SDK identity announcement cannot hide confirmed Auth denial',
    () async {
      await seed();
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'test@example.test')
        ..restoration = Completer<AuthIdentity?>();
      final controller = AuthController(auth, cache: cache, clock: () => now);
      addTearDown(controller.dispose);
      addTearDown(auth.events.close);
      final restoring = controller.start();
      auth.events.add(AuthNotice(auth.user, initial: true));
      auth.restoration!.completeError(
        const AuthException('Invalid session', statusCode: '401'),
      );
      await restoring;
      expect(controller.identity, isNull);
      expect(cache.entries, isEmpty);
      expect(controller.restorationFailed, isTrue);
    },
  );

  test(
    'failed network write shows the last confirmed cache and never retries it',
    () async {
      final state = session();
      await state.load();
      repository.writeFailure = const CloudConnectionFailure();
      expect(await state.recordCompletion('task'), isFalse);
      expect(state.isOffline, isTrue);
      expect(state.tasks.single.isComplete, isFalse);
      expect(state.saveError, contains('could not be confirmed'));
      repository.writeFailure = null;
      await state.load();
      expect(state.isOffline, isFalse);
      expect(repository.completionCalls, 1);
      expect(state.tasks.single.isComplete, isFalse);
    },
  );

  testWidgets(
    'reconnect denial removes cached access instead of restoring live data',
    (tester) async {
      await seed();
      await seed(circleId: 'other');
      repository.failure = const CloudConnectionFailure();
      final state = session();
      await state.load();
      repository.failure = const CloudAccessFailure('revoked');
      repository.subscriptions.single.onConnection(CircleConnection.connected);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      expect(state.isLoaded, isFalse);
      expect(state.loadError, contains('no longer have access'));
      expect(cache.entries.keys, ['other']);
    },
  );

  testWidgets(
    'real auth routing restores an offline circle, details work and editing is disabled',
    (tester) async {
      await seed();
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'test@example.test')
        ..failure = const CloudConnectionFailure();
      addTearDown(auth.events.close);
      repository.failure = const CloudConnectionFailure();
      await tester.pumpWidget(
        BantayCareApp(
          auth: auth,
          cloudFactory: (_) => repository,
          offlineCache: cache,
          clock: () => now,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Offline — read-only'), findsOneWidget);
      expect(find.textContaining('Last successful sync:'), findsOneWidget);
      final add = tester.widget<TextButton>(
        find.byKey(const ValueKey('add-task')),
      );
      expect(add.onPressed, isNull);
      await tester.tap(find.text('Handover').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('open-handover-handover')),
      );
      await tester.tap(find.byKey(const ValueKey('open-handover-handover')));
      await tester.pumpAndSettle();
      expect(find.text('Handover details'), findsOneWidget);
      expect(find.text('Original task'), findsOneWidget);
      expect(find.byKey(const ValueKey('cancel-handover')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'offline circle picker clears expired names while it remains open',
    (tester) async {
      await seed();
      await seed(circleId: 'other');
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'test@example.test')
        ..failure = const CloudConnectionFailure();
      addTearDown(auth.events.close);
      repository.failure = const CloudConnectionFailure();
      await tester.pumpWidget(
        BantayCareApp(
          auth: auth,
          cloudFactory: (_) => repository,
          offlineCache: cache,
          clock: () => now,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Open cached care circle'), findsNWidgets(2));
      now = now.add(const Duration(hours: 24));
      await tester.pump(const Duration(hours: 24));
      expect(find.text('Open cached care circle'), findsNothing);
      expect(find.textContaining('Offline access expired'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'offline notice fits a small screen with large text and keyboard insets',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await seed();
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'test@example.test')
        ..failure = const CloudConnectionFailure();
      addTearDown(auth.events.close);
      repository.failure = const CloudConnectionFailure();
      await tester.pumpWidget(
        BantayCareApp(
          auth: auth,
          cloudFactory: (_) => repository,
          offlineCache: cache,
          clock: () => now,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Offline — read-only'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}

extension on Map<String, CachedCircle> {
  CachedCircle get singleValue => values.single;
}
