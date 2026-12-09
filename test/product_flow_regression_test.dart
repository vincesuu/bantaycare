import 'dart:async';

import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/features/account_deletion/deletion_repository.dart';
import 'package:bantaycare/features/account_deletion/deletion_local_store.dart';
import 'package:bantaycare/features/auth/auth_controller.dart';
import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:bantaycare/features/today/task_editor_page.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/data/connection_failure.dart';
import 'package:bantaycare/shared/data/offline_care_cache.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:flutter/material.dart';
import 'package:bantaycare/shared/widgets/care_notebook.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import 'helpers/fake_authenticated_backend.dart';
import 'helpers/fake_offline_cache.dart';

class _OfflineCloud extends FakeCloudRepository {
  bool offline = false;
  @override
  Future<AccountProfile> profile() {
    if (offline) throw const CloudConnectionFailure();
    return super.profile();
  }

  @override
  Future<List<CircleSummary>> circles() {
    if (offline) throw const CloudConnectionFailure();
    return super.circles();
  }

  @override
  Future<CircleData> readCircle(String circleId) {
    if (offline) throw const CloudConnectionFailure();
    return super.readCircle(circleId);
  }
}

class _AccountStatus extends NoDeletionRepository {
  _AccountStatus(this.cloud);
  final _OfflineCloud cloud;
  @override
  bool get supported => true;
  @override
  Future<DeletionStatus> status(String userId) async {
    if (cloud.offline) throw const CloudConnectionFailure();
    return const DeletionStatus(state: 'active', role: 'caregiver');
  }
}

void main() {
  testWidgets(
    'offline-started account actions recover after verified online sync',
    (t) async {
      final now = DateTime.utc(2030, 1, 2);
      final cloud = _OfflineCloud()
        ..joined = true
        ..offline = true;
      final cache = FakeOfflineCache();
      await cache.bindUser('caregiver');
      await cache.save(
        CachedCircle(
          userId: 'caregiver',
          circleId: 'circle',
          verifiedAt: now,
          data: cloud.data,
        ),
      );
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'care@example.test')
        ..failure = const CloudConnectionFailure();
      addTearDown(auth.events.close);
      await t.pumpWidget(
        BantayCareApp(
          auth: auth,
          cloudFactory: (_) => cloud,
          offlineCache: cache,
          deletionRepository: _AccountStatus(cloud),
          deletionLocalStore: MemoryDeletionLocalStore(),
          clock: () => now,
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Care Circle').last);
      await t.pumpAndSettle();
      final setting = find.byKey(const ValueKey('delete-account-setting'));
      await t.ensureVisible(setting);
      expect(t.widget<CareNotebookAction>(setting).onTap, isNull);
      cloud.offline = false;
      auth.failure = null;
      await t.tap(find.byTooltip('Refresh care data'));
      await t.pumpAndSettle();
      await t.ensureVisible(setting);
      expect(t.widget<CareNotebookAction>(setting).onTap, isNotNull);
      await t.tap(setting);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('deletion-password')), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('expired email links retain the existing authorized session', (
    t,
  ) async {
    final auth = FakeAuthRepository()
      ..user = const AuthIdentity('caregiver', 'care@example.test');
    final cache = FakeOfflineCache();
    final controller = AuthController(auth, cache: cache);
    addTearDown(controller.dispose);
    addTearDown(auth.events.close);
    await controller.start();
    auth.events.addError(
      const AuthException(
        'Expired link',
        statusCode: '403',
        code: 'otp_expired',
      ),
    );
    await t.pump();
    expect(controller.identity?.id, 'caregiver');
    expect(cache.owner, 'caregiver');
    expect(controller.error, contains('expired'));
    auth.events.addError(
      const AuthException(
        'Revoked session',
        statusCode: '403',
        code: 'session_not_found',
      ),
    );
    await t.pump();
    expect(controller.identity, isNull);
    expect(cache.owner, isNull);
  });

  testWidgets('switching accounts does not carry over password recovery', (
    t,
  ) async {
    final auth = FakeAuthRepository()
      ..user = const AuthIdentity('caregiver', 'care@example.test');
    final controller = AuthController(auth);
    addTearDown(controller.dispose);
    addTearDown(auth.events.close);
    await controller.start();
    auth.emit(auth.user, recovery: true);
    await t.pump();
    expect(controller.recovery, isTrue);
    auth.emit(const AuthIdentity('another-user', 'another@example.test'));
    await t.pump();
    expect(controller.recovery, isFalse);
  });

  testWidgets('completion arriving while editing replaces the mutable form', (
    t,
  ) async {
    final repository = FakeCloudRepository()..joined = true;
    final session = CloudCareSession(
      repository: repository,
      userId: 'caregiver',
      circleId: 'circle',
    );
    addTearDown(session.dispose);
    await session.load();
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: TaskEditorPage(session: session, task: session.tasks.single),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Edit task'), findsOneWidget);
    await repository.completeTask('circle', 'task');
    await session.load();
    await t.pumpAndSettle();
    expect(find.text('Edit task'), findsNothing);
    expect(find.text('Task details'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    expect(session.tasks.single.isComplete, isTrue);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a disconnected live view cannot exceed the offline allowance', (
    t,
  ) async {
    var now = DateTime.utc(2030, 1, 2);
    final repository = _OfflineCloud()..joined = true;
    final cache = FakeOfflineCache();
    await cache.bindUser('caregiver');
    final session = CloudCareSession(
      repository: repository,
      userId: 'caregiver',
      circleId: 'circle',
      cache: cache,
      clock: () => now,
    );
    addTearDown(session.dispose);
    await session.load();
    now = now.add(const Duration(hours: 24));
    repository.offline = true;
    repository.subscriptions.single.onConnection(CircleConnection.disconnected);
    expect(session.isLoaded, isFalse);
    expect(session.canEditHandoverDraft, isFalse);
    expect(await session.recordCompletion('task'), isFalse);
    await t.pump(const Duration(milliseconds: 251));
    await t.pump();
    expect(session.isLoaded, isFalse);
    expect(session.loadError, isNotNull);
    expect(repository.completionCalls, 0);
  });

  testWidgets('foreground verification blocks writes and rechecks membership', (
    t,
  ) async {
    final repository = FakeCloudRepository()..joined = true;
    final session = CloudCareSession(
      repository: repository,
      userId: 'caregiver',
      circleId: 'circle',
    );
    addTearDown(session.dispose);
    await session.load();
    repository.pendingRead = Completer<CircleData>();
    session.reverify();
    expect(session.isReadOnly, isTrue);
    expect(await session.recordCompletion('task'), isFalse);
    await t.pump(const Duration(milliseconds: 251));
    repository.pendingRead!.complete(repository.data);
    await t.pump();
    expect(session.isReadOnly, isFalse);
    expect(repository.readCount, 2);
  });
}
