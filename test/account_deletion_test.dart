import 'package:bantaycare/shared/widgets/care_composition.dart';

import 'dart:async';

import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/features/account_deletion/deletion_controller.dart';
import 'package:bantaycare/features/account_deletion/deletion_local_store.dart';
import 'package:bantaycare/features/account_deletion/deletion_pages.dart';
import 'package:bantaycare/features/account_deletion/deletion_repository.dart';
import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:bantaycare/features/auth/auth_controller.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/data/connection_failure.dart';
import 'package:bantaycare/shared/data/offline_care_cache.dart';
import 'package:bantaycare/shared/models/handover_draft.dart';
import 'package:bantaycare/shared/models/care_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_authenticated_backend.dart';
import 'helpers/fake_offline_cache.dart';
import 'helpers/fake_reminder_repository.dart';

final now = DateTime.utc(2030, 1, 2);
DeletionStatus pending([String role = 'caregiver']) => DeletionStatus(
  state: 'pending',
  role: role,
  requestedAt: now,
  deadline: now.add(const Duration(days: 7)),
  serverNow: now,
  canCancel: true,
);

class _Repository implements DeletionRepository {
  @override
  bool get supported => true;
  final events = StreamController<bool?>.broadcast(sync: true);
  DeletionStatus value = const DeletionStatus(
    state: 'active',
    role: 'caregiver',
  );
  Object? failure;
  Completer<DeletionStatus>? delayed;
  Completer<void>? requestHold;
  int requests = 0, cancels = 0, reads = 0;
  String? password;
  String? requestedUser;
  void Function()? onRequested;
  @override
  Future<DeletionStatus> status(String userId) async {
    reads++;
    if (failure != null) throw failure!;
    return delayed == null ? value : await delayed!.future;
  }

  @override
  Future<DeletionStatus> request(
    String userId,
    String password,
    String confirmation,
  ) async {
    requests++;
    this.password = password;
    requestedUser = userId;
    await requestHold?.future;
    if (failure != null) throw failure!;
    value = pending(value.role!);
    onRequested?.call();
    return value;
  }

  @override
  Future<DeletionStatus> cancel(String userId) async {
    cancels++;
    if (failure != null) throw failure!;
    value = DeletionStatus(state: 'canceled', role: value.role);
    return value;
  }

  @override
  Stream<bool?> watch(String userId) => events.stream;
}

class _Local extends MemoryDeletionLocalStore {
  bool fail = false;
  @override
  Future<void> setRestricted(String userId, bool restricted) async {
    if (fail) throw StateError('Test secure-store failure');
    await super.setRestricted(userId, restricted);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Repository repository;
  late _Local local;
  late FakeOfflineCache cache;
  late DeletionController controller;
  late List<String> cleaned;
  late bool failCleanup;
  setUp(() {
    repository = _Repository();
    local = _Local();
    cache = FakeOfflineCache();
    cleaned = [];
    failCleanup = false;
    controller = DeletionController(
      repository: repository,
      local: local,
      cache: cache,
      clock: () => now,
      cleanup: (user) async {
        cleaned.add(user);
        if (failCleanup) throw StateError('Test cleanup failure');
        await cache.clearUser(user);
      },
    );
  });
  tearDown(() async {
    controller.dispose();
    await repository.events.close();
  });
  Future<void> seed([String user = 'caregiver']) async {
    final data = FakeCloudRepository().data;
    await cache.bindUser(user);
    await cache.save(
      CachedCircle(
        userId: user,
        circleId: 'circle',
        verifiedAt: now,
        data: data,
      ),
    );
    cache.drafts['circle'] = HandoverDraft(
      userId: user,
      circleId: 'circle',
      note: 'Private draft',
      recipientId: null,
      updatedAt: now,
    );
  }

  test('request persists restriction and clears care/drafts before contacting server', () async {
    await seed();
    await controller.bindUser('caregiver');
    expect(await controller.request('current-password', 'DELETE'), isTrue);
    expect(repository.requests, 1);
    expect(repository.requestedUser, 'caregiver');
    expect(repository.password, 'current-password');
    expect(controller.restricted, isTrue);
    expect(await local.restricted('caregiver'), isTrue);
    expect(cache.entries, isEmpty);
    expect(cache.drafts, isEmpty);
    expect(controller.status!.deadline, now.add(const Duration(days: 7)));
  });
  test('pending detection clears every local circle and draft', () async {
    await seed();
    repository.value = pending();
    await controller.bindUser('caregiver');
    expect(controller.restricted, isTrue);
    expect(cleaned, contains('caregiver'));
    expect(cache.entries, isEmpty);
    expect(cache.drafts, isEmpty);
  });
  test(
    'uncertain response remains restricted after an offline restart',
    () async {
      await seed();
      await controller.bindUser('caregiver');
      repository.failure = const CloudConnectionFailure();
      expect(await controller.request('password', 'DELETE'), isFalse);
      expect(controller.restricted, isTrue);
      controller.dispose();
      controller = DeletionController(
        repository: repository,
        local: local,
        cache: cache,
        cleanup: (user) => cache.clearUser(user),
        clock: () => now,
      );
      await controller.bindUser('caregiver');
      expect(controller.restricted, isTrue);
      expect(controller.error, isNotNull);
      expect(cache.entries, isEmpty);
    },
  );
  test(
    'verified active/canceled status unlocks only after successful cleanup',
    () async {
      await seed();
      repository.value = pending('patient');
      await controller.bindUser('caregiver');
      expect(await controller.cancel(), isTrue);
      expect(controller.restricted, isFalse);
      expect(await local.restricted('caregiver'), isFalse);
      expect(cache.entries, isEmpty);
    },
  );
  test('failed cancellation never claims restored access', () async {
    repository.value = pending();
    await controller.bindUser('caregiver');
    repository.failure = const CloudConnectionFailure();
    expect(await controller.cancel(), isFalse);
    expect(controller.status!.state, 'pending');
    expect(controller.restricted, isTrue);
    expect(controller.error, isNotNull);
  });
  test(
    'server can_cancel false prevents a client cancellation attempt',
    () async {
      repository.value = const DeletionStatus(
        state: 'pending',
        role: 'patient',
        canCancel: false,
      );
      await controller.bindUser('patient');
      expect(await controller.cancel(), isFalse);
      expect(repository.cancels, 0);
    },
  );
  test(
    'marker and cleanup failure stop request before any server mutation',
    () async {
      await controller.bindUser('caregiver');
      local.fail = true;
      expect(await controller.request('password', 'DELETE'), isFalse);
      expect(repository.requests, 0);
      expect(controller.error, contains('not sent'));
      local.fail = false;
      repository.value = const DeletionStatus(
        state: 'active',
        role: 'caregiver',
      );
      await controller.refresh();
      failCleanup = true;
      expect(await controller.request('password', 'DELETE'), isFalse);
      expect(repository.requests, 0);
    },
  );
  test(
    'confirmed permission denial clears cache and never falls back offline',
    () async {
      await seed();
      repository.failure = const CloudAccessFailure('Denied');
      await controller.bindUser('caregiver');
      expect(controller.restricted, isTrue);
      expect(cache.entries, isEmpty);
      expect(cache.drafts, isEmpty);
      repository.failure = const CloudConnectionFailure();
      await controller.refresh();
      expect(controller.restricted, isTrue);
    },
  );
  test(
    'active offline user keeps only existing verified offline access',
    () async {
      await seed();
      repository.failure = const CloudConnectionFailure();
      await controller.bindUser('caregiver');
      expect(controller.restricted, isFalse);
      expect(cache.entries, isNotEmpty);
    },
  );
  test(
    'expired cache cannot authorize an unknown account status offline',
    () async {
      await seed();
      final old = cache.entries['circle']!;
      cache.entries['circle'] = CachedCircle(
        userId: old.userId,
        circleId: old.circleId,
        verifiedAt: now.subtract(CachedCircle.lifetime),
        data: old.data,
      );
      repository.failure = const CloudConnectionFailure();
      await controller.bindUser('caregiver');
      expect(controller.restricted, isTrue);
    },
  );
  test('late old-account status cannot restrict the new account', () async {
    repository.delayed = Completer<DeletionStatus>();
    final old = controller.bindUser('first');
    final result = repository.delayed!;
    repository.delayed = null;
    await controller.bindUser('second');
    result.complete(pending());
    await old;
    expect(controller.userId, 'second');
    expect(controller.restricted, isFalse);
    expect(cleaned, isEmpty);
  });
  test(
    'logout removes status subscription and old events cannot restore access',
    () async {
      await controller.bindUser('caregiver');
      expect(repository.events.hasListener, isTrue);
      await controller.bindUser(null);
      expect(repository.events.hasListener, isFalse);
      repository.events.add(true);
      expect(controller.userId, isNull);
    },
  );
  test('completed and finalizing states stay restricted; retry does not imply success', () async {
    repository.value = const DeletionStatus(
      state: 'finalizing',
      role: 'caregiver',
      retryPending: true,
    );
    await controller.bindUser('caregiver');
    expect(controller.restricted, isTrue);
    expect(controller.status!.state, 'finalizing');
    repository.value = const DeletionStatus(
      state: 'completed',
      role: 'caregiver',
    );
    await controller.refresh();
    expect(controller.restricted, isTrue);
    expect(controller.status!.state, 'completed');
  });
  test(
    'account change purges cache and drafts before a delayed marker lookup',
    () async {
      await seed();
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'test@example.test');
      final gate = Completer<bool>();
      final authController = AuthController(
        auth,
        cache: cache,
        clock: () => now,
        locallyRestricted: (user) =>
            user == 'recipient' ? gate.future : Future.value(false),
      );
      addTearDown(authController.dispose);
      addTearDown(auth.events.close);
      await authController.start();
      auth.emit(const AuthIdentity('recipient', 'second@example.test'));
      expect(cache.entries, isEmpty);
      expect(cache.drafts, isEmpty);
      gate.complete(false);
      await Future<void>.delayed(Duration.zero);
      expect(cache.owner, 'recipient');
    },
  );

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'real caregiver navigation confirms password and purges drafts/reminders into status-only route',
    (tester) async {
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'caregiver@example.test');
      addTearDown(auth.events.close);
      final cloud = FakeCloudRepository()..joined = true;
      cloud.data = CircleData(
        patient: cloud.data.patient,
        members: cloud.data.members,
        handovers: cloud.data.handovers,
        tasks: [
          CareTask(
            id: 'task',
            title: 'Care task',
            details: '',
            scheduledAt: now.add(const Duration(hours: 1)),
            assignedCaregiverId: 'caregiver',
          ),
        ],
      );
      repository.onRequested = () => cloud.joined = false;
      final reminders = FakeReminderRepository()
        ..preferenceUser = 'caregiver'
        ..preferenceEnabled = true;
      await seed();
      await tester.pumpWidget(
        BantayCareApp(
          auth: auth,
          cloudFactory: (_) => cloud,
          offlineCache: cache,
          reminderRepository: reminders,
          deletionRepository: repository,
          deletionLocalStore: local,
          clock: () => now,
        ),
      );
      await tester.pumpAndSettle();
      expect(reminders.scheduled, isNotEmpty);
      await tap(
        tester,
        find.descendant(
          of: find.byType(CareFloatingNavigation),
          matching: find.text('Care Circle'),
        ),
      );
      await tap(tester, find.byKey(const ValueKey('delete-account-setting')));
      expect(find.textContaining('Free-text task titles'), findsOneWidget);
      await tap(
        tester,
        find.byKey(const ValueKey('deletion-impact-confirmation')),
      );
      await tap(tester, find.byKey(const ValueKey('request-account-deletion')));
      expect(find.text('Enter your current password.'), findsOneWidget);
      expect(repository.requests, 0);
      await tester.enterText(
        find.byKey(const ValueKey('deletion-password')),
        'test-password',
      );
      await tester.enterText(
        find.byKey(const ValueKey('deletion-confirmation')),
        'DELETE',
      );
      await tap(tester, find.byKey(const ValueKey('request-account-deletion')));
      expect(find.text('Deletion requested'), findsOneWidget);
      expect(find.byType(CareFloatingNavigation), findsNothing);
      expect(cache.entries, isEmpty);
      expect(cache.drafts, isEmpty);
      expect(reminders.scheduled, isEmpty);
      await tap(tester, find.byKey(const ValueKey('cancel-account-deletion')));
      expect(find.textContaining('will not be restored'), findsOneWidget);
      await tap(
        tester,
        find.byKey(const ValueKey('confirm-cancel-account-deletion')),
      );
      expect(repository.cancels, 1);
      expect(find.byType(CareFloatingNavigation), findsNothing);
      expect(find.text('Your care circles'), findsOneWidget);
      expect(find.text('Join circle'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'pending patient login shows suspension summary and no care navigation',
    (tester) async {
      repository.value = pending('patient');
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('patient', 'patient@example.test');
      addTearDown(auth.events.close);
      final cloud = FakeCloudRepository(userId: 'patient', role: 'patient')
        ..joined = true;
      await tester.pumpWidget(
        BantayCareApp(
          auth: auth,
          cloudFactory: (_) => cloud,
          offlineCache: cache,
          deletionRepository: repository,
          deletionLocalStore: local,
          clock: () => now,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('owned circle is suspended'), findsOneWidget);
      expect(find.byType(CareFloatingNavigation), findsNothing);
      expect(cloud.readCount, 0);
      expect(
        find.byKey(const ValueKey('cancel-account-deletion')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Realtime detection discards an already open care-details route',
    (tester) async {
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'caregiver@example.test');
      addTearDown(auth.events.close);
      final cloud = FakeCloudRepository()..joined = true;
      await tester.pumpWidget(
        BantayCareApp(
          auth: auth,
          cloudFactory: (_) => cloud,
          offlineCache: cache,
          deletionRepository: repository,
          deletionLocalStore: local,
          clock: () => now,
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const ValueKey('view-next-task')));
      expect(find.text('Task details'), findsOneWidget);
      repository.value = pending();
      repository.events.add(true);
      await tester.pumpAndSettle();
      expect(find.text('Task details'), findsNothing);
      expect(find.text('Deletion requested'), findsOneWidget);
      expect(cache.entries, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'offline restart with protected marker restores only restricted status',
    (tester) async {
      await seed();
      await local.setRestricted('caregiver', true);
      repository.failure = const CloudConnectionFailure();
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'caregiver@example.test')
        ..failure = const CloudConnectionFailure();
      addTearDown(auth.events.close);
      final cloud = FakeCloudRepository()..joined = true;
      await tester.pumpWidget(
        BantayCareApp(
          auth: auth,
          cloudFactory: (_) => cloud,
          offlineCache: cache,
          deletionRepository: repository,
          deletionLocalStore: local,
          clock: () => now,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Verify deletion status'), findsOneWidget);
      expect(find.byType(CareFloatingNavigation), findsNothing);
      expect(cache.entries, isEmpty);
      expect(cloud.readCount, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test(
    'a stale active read cannot override a newer restriction signal',
    () async {
      await controller.bindUser('caregiver');
      final stale = Completer<DeletionStatus>();
      repository.delayed = stale;
      final read = controller.refresh();
      await Future<void>.delayed(Duration.zero);
      repository.delayed = null;
      repository.value = pending();
      repository.events.add(true);
      expect(controller.restricted, isTrue);
      stale.complete(const DeletionStatus(state: 'active'));
      await read;
      await controller.refresh();
      expect(controller.restricted, isTrue);
      expect(controller.status?.state, 'pending');
      expect(await local.restricted('caregiver'), isTrue);
    },
  );

  test('status polling cannot unblock an in-flight deletion request', () async {
    await controller.bindUser('caregiver');
    repository.requestHold = Completer<void>();
    final sent = controller.request('test-password', 'DELETE');
    await Future<void>.delayed(Duration.zero);
    final reads = repository.reads;
    await controller.refresh();
    expect(repository.reads, reads);
    expect(controller.restricted, isTrue);
    repository.requestHold!.complete();
    expect(await sent, isTrue);
    await controller.refresh();
    expect(controller.status?.state, 'pending');
    expect(controller.restricted, isTrue);
  });

  test('a pre-cancellation read cannot reinstate the pending state', () async {
    repository.value = pending();
    await controller.bindUser('caregiver');
    final stale = Completer<DeletionStatus>();
    repository.delayed = stale;
    final read = controller.refresh();
    await Future<void>.delayed(Duration.zero);
    repository.delayed = null;
    expect(await controller.cancel(), isTrue);
    stale.complete(pending());
    await read;
    expect(controller.status?.state, 'canceled');
    expect(controller.restricted, isFalse);
    expect(await local.restricted('caregiver'), isFalse);
  });

  testWidgets('role impact summary fits a narrow screen with large text', (
    tester,
  ) async {
    await controller.bindUser('caregiver');
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: DeleteAccountPage(deletion: controller),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('request-account-deletion')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
