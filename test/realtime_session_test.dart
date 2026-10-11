import 'dart:async';

import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/models/care_models.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_authenticated_backend.dart';

CloudCareSession _session(
  FakeCloudRepository repository, {
  String circleId = 'circle',
}) => CloudCareSession(
  repository: repository,
  userId: repository.userId,
  circleId: circleId,
);

CircleData _changed(CircleData original, String title) => CircleData(
  patient: original.patient,
  members: original.members,
  tasks: [
    CareTask(
      id: 'task',
      title: title,
      details: '',
      scheduledAt: DateTime(2030),
      assignedCaregiverId: 'recipient',
    ),
  ],
  handovers: original.handovers,
);

Future<void> _flush(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pump();
}

Future<void> _tap(
  WidgetTester tester,
  Finder finder, {
  bool settle = true,
}) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

void main() {
  testWidgets(
    'one subscription per active circle; unrelated hints are ignored',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      final session = _session(repository);
      addTearDown(session.dispose);
      await session.load();
      await session.load();
      expect(repository.subscriptions, hasLength(1));
      final watch = repository.subscriptions.single;
      expect(watch.circleId, 'circle');
      expect(watch.userId, 'caregiver');
      watch.onUpdate(const CircleUpdate('another-circle'));
      await _flush(tester);
      expect(repository.readCount, 2);
      expect(session.tasks.single.title, 'A care task');
    },
  );

  testWidgets(
    'bursts refresh tasks, handovers and memberships in one verified read',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      final session = _session(repository);
      addTearDown(session.dispose);
      await session.load();
      final before = repository.data;
      final record = CareRecord(
        caregiverId: 'recipient',
        recordedAt: DateTime.utc(2030, 1, 3),
      );
      repository.data = CircleData(
        patient: before.patient,
        members: [
          ...before.members,
          const Caregiver(
            id: 'new-member',
            name: 'New Caregiver',
            role: 'caregiver',
          ),
        ],
        tasks: [before.tasks.single.complete(record)],
        handovers: [before.handovers.single.acknowledge(record)],
      );
      for (var i = 0; i < 30; i++) {
        repository.subscriptions.single.onUpdate(const CircleUpdate('circle'));
      }
      await tester.pump(const Duration(milliseconds: 249));
      expect(repository.readCount, 1);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(repository.readCount, 2);
      expect(session.pendingTasks, isEmpty);
      expect(session.handover.acknowledgment!.recordedAt, record.recordedAt);
      expect(
        session.caregivers.map((member) => member.id),
        contains('new-member'),
      );
      expect(
        session.handover.pendingTaskSnapshot!.single.title,
        'Original task',
      );
      expect(repository.completionCalls, 0);
      expect(repository.acknowledgmentCalls, 0);
    },
  );

  testWidgets(
    'events during a read queue one follow-up instead of being lost',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      final session = _session(repository);
      addTearDown(session.dispose);
      await session.load();
      final old = repository.data;
      final delayed = Completer<CircleData>();
      repository.pendingRead = delayed;
      repository.subscriptions.single.onUpdate(const CircleUpdate('circle'));
      await _flush(tester);
      expect(session.isLoading, isTrue);
      for (var i = 0; i < 10; i++) {
        repository.subscriptions.single.onUpdate(const CircleUpdate('circle'));
      }
      await _flush(tester);
      expect(repository.readCount, 2);
      repository.data = _changed(old, 'Latest task');
      repository.pendingRead = null;
      delayed.complete(old);
      await tester.pump();
      await _flush(tester);
      expect(repository.readCount, 3);
      expect(session.tasks.single.title, 'Latest task');
    },
  );

  testWidgets('events and manual refresh wait for the current write', (
    tester,
  ) async {
    final repository = _PausedWriteRepository()..joined = true;
    final session = _session(repository);
    addTearDown(session.dispose);
    await session.load();
    final write = session.recordCompletion('task');
    for (var i = 0; i < 10; i++) {
      repository.subscriptions.single.onUpdate(const CircleUpdate('circle'));
    }
    await session.load();
    await _flush(tester);
    expect(repository.readCount, 1);
    expect(session.isSaving, isTrue);
    repository.writeReady.complete();
    expect(await write, isTrue);
    await _flush(tester);
    expect(repository.readCount, 3); // write confirmation, then one queued read
    expect(repository.completionCalls, 1);
    expect(session.tasks.single.isComplete, isTrue);
  });

  testWidgets(
    'reconnect refreshes missed changes even without a change event',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      final session = _session(repository);
      addTearDown(session.dispose);
      await session.load();
      final watch = repository.subscriptions.single;
      watch.onConnection(CircleConnection.disconnected);
      expect(session.realtimeError, contains('disconnected'));
      repository.data = _changed(repository.data, 'Changed while disconnected');
      watch.onConnection(CircleConnection.connected);
      watch.onConnection(CircleConnection.connected);
      await _flush(tester);
      expect(session.realtimeError, isNull);
      expect(session.tasks.single.title, 'Changed while disconnected');
      expect(repository.readCount, 2);
      expect(repository.subscriptions, hasLength(1));
    },
  );

  testWidgets(
    'manual refresh retries a failed subscription and ignores its late callbacks',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      final session = _session(repository);
      addTearDown(session.dispose);
      await session.load();
      final previous = repository.subscriptions.single;
      previous.onConnection(CircleConnection.disconnected);
      repository.data = _changed(repository.data, 'Manually refreshed');
      await session.load();
      expect(previous.closed, isTrue);
      expect(previous.closeCalls, 1);
      expect(repository.subscriptions, hasLength(2));
      previous.onUpdate(const CircleUpdate('circle', membershipRevoked: true));
      previous.onConnection(CircleConnection.connected);
      expect(session.isLoaded, isTrue);
      expect(session.tasks.single.title, 'Manually refreshed');
      repository.subscriptions.last.onConnection(CircleConnection.connected);
      await _flush(tester);
      expect(session.realtimeError, isNull);
    },
  );

  testWidgets(
    'revocation clears immediately and an in-flight read cannot restore access',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      final session = _session(repository);
      addTearDown(session.dispose);
      await session.load();
      final watch = repository.subscriptions.single;
      repository.pendingRead = Completer<CircleData>();
      final read = session.load();
      watch.onUpdate(const CircleUpdate('circle', membershipRevoked: true));
      expect(session.isLoaded, isFalse);
      expect(session.isLoading, isFalse);
      expect(session.loadError, contains('no longer have access'));
      expect(watch.closed, isTrue);
      repository.pendingRead!.complete(repository.data);
      await read;
      expect(session.isLoaded, isFalse);
      expect(await session.recordCompletion('task'), isFalse);
      expect(await session.recordAcknowledgment('handover'), isFalse);
      expect(
        await session.sendHandover(
          note: 'Old access',
          receivingCaregiverId: 'recipient',
        ),
        isNull,
      );
      watch.onUpdate(const CircleUpdate('circle'));
      await _flush(tester);
      expect(repository.readCount, 2);
    },
  );

  testWidgets('revocation invalidates a write response without applying it', (
    tester,
  ) async {
    final repository = _PausedWriteRepository()..joined = true;
    final session = _session(repository);
    addTearDown(session.dispose);
    await session.load();
    final write = session.recordCompletion('task');
    repository.subscriptions.single.onUpdate(
      const CircleUpdate('circle', membershipRevoked: true),
    );
    repository.writeReady.complete();
    expect(await write, isFalse);
    expect(session.isLoaded, isFalse);
    expect(repository.readCount, 1);
  });

  testWidgets('automatic refresh cannot hide an unconfirmed cloud write', (
    tester,
  ) async {
    final repository = FakeCloudRepository()
      ..joined = true
      ..failWrite = true;
    final session = _session(repository);
    addTearDown(session.dispose);
    await session.load();
    expect(await session.recordCompletion('task'), isFalse);
    repository.failWrite = false;
    repository.subscriptions.single.onUpdate(const CircleUpdate('circle'));
    await _flush(tester);
    expect(session.saveError, contains('could not be confirmed'));
    expect(await session.recordCompletion('task'), isFalse);
    expect(repository.completionCalls, 0);
    await session.load();
    expect(session.saveError, isNull);
    expect(await session.recordCompletion('task'), isTrue);
  });

  testWidgets(
    'an unverifiable background read clears care data and manual retry restores it',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      final session = _session(repository);
      addTearDown(session.dispose);
      await session.load();
      repository.joined = false;
      repository.subscriptions.single.onUpdate(const CircleUpdate('circle'));
      await _flush(tester);
      expect(session.isLoaded, isFalse);
      expect(session.loadError, isNotNull);
      repository.joined = true;
      await session.load();
      expect(session.isLoaded, isTrue);
    },
  );

  testWidgets(
    'disposal cancels pending refresh and suppresses late socket callbacks',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      final session = _session(repository);
      await session.load();
      final watch = repository.subscriptions.single;
      watch.onUpdate(const CircleUpdate('circle'));
      session.dispose();
      watch.onUpdate(const CircleUpdate('circle'));
      watch.onConnection(CircleConnection.connected);
      await _flush(tester);
      expect(watch.closed, isTrue);
      expect(watch.closeCalls, 1);
      expect(repository.readCount, 1);
      expect(session.isLoaded, isFalse);
    },
  );

  testWidgets(
    'circle switching closes old subscription; late responses and logout cannot restore it',
    (tester) async {
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'care@example.test');
      addTearDown(auth.events.close);
      final repository = _TwoCircleRepository()..joined = true;
      await tester.pumpWidget(
        BantayCareApp(auth: auth, cloudFactory: (_) => repository),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Test Patient'));
      final oldWatch = repository.subscriptions.single;
      repository.pendingRead = Completer<CircleData>();
      await _tap(tester, find.byTooltip('Refresh care data'), settle: false);
      await _tap(tester, find.text('Care Circle'), settle: false);
      await _tap(tester, find.text('Your care circles'));
      expect(oldWatch.closed, isTrue);
      final delayed = repository.pendingRead!;
      repository.pendingRead = null;
      await _tap(tester, find.text('Other Patient'));
      expect(repository.subscriptions.last.circleId, 'other-circle');
      delayed.complete(repository.data);
      oldWatch.onUpdate(const CircleUpdate('circle'));
      await _flush(tester);
      expect(find.text('Other Patient'), findsOneWidget);
      expect(find.text('Test Patient'), findsNothing);
      await _tap(tester, find.text('Care Circle'));
      await _tap(tester, find.text('Sign out'));
      expect(repository.subscriptions.every((watch) => watch.closed), isTrue);
      repository.subscriptions.last.onConnection(CircleConnection.connected);
      await _flush(tester);
      expect(find.text('Get started'), findsOneWidget);
      expect(find.text('Other Patient'), findsNothing);
    },
  );

  testWidgets(
    'an auth identity change replaces subscriptions and discards a delayed old read',
    (tester) async {
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'care@example.test');
      addTearDown(auth.events.close);
      final oldRepository = FakeCloudRepository()..joined = true;
      final newRepository = FakeCloudRepository(userId: 'recipient')
        ..joined = true;
      newRepository.data = _changed(
        newRepository.data,
        'Recipient account task',
      );
      await tester.pumpWidget(
        BantayCareApp(
          auth: auth,
          cloudFactory: (id) =>
              id == 'caregiver' ? oldRepository : newRepository,
        ),
      );
      await tester.pumpAndSettle();
      final oldWatch = oldRepository.subscriptions.single;
      oldRepository.pendingRead = Completer<CircleData>();
      await _tap(tester, find.byTooltip('Refresh care data'), settle: false);
      auth.emit(const AuthIdentity('recipient', 'recipient@example.test'));
      await tester.pumpAndSettle();
      expect(oldWatch.closed, isTrue);
      expect(newRepository.subscriptions.single.userId, 'recipient');
      oldRepository.pendingRead!.complete(oldRepository.data);
      oldWatch.onUpdate(const CircleUpdate('circle', membershipRevoked: true));
      await _flush(tester);
      expect(find.text('Recipient account task'), findsOneWidget);
      expect(find.text('A care task'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(newRepository.subscriptions.single.closed, isTrue);
    },
  );

  testWidgets(
    'Realtime revocation clears an open detail; disconnected UI keeps manual refresh',
    (tester) async {
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'care@example.test');
      addTearDown(auth.events.close);
      final repository = FakeCloudRepository()..joined = true;
      await tester.pumpWidget(
        BantayCareApp(auth: auth, cloudFactory: (_) => repository),
      );
      await tester.pumpAndSettle();
      final watch = repository.subscriptions.single;
      watch.onConnection(CircleConnection.disconnected);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Live updates are disconnected'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton &&
                    widget.tooltip == 'Refresh care data',
              ),
            )
            .onPressed,
        isNotNull,
      );
      await _tap(tester, find.byKey(const ValueKey('view-next-task')));
      watch.onUpdate(const CircleUpdate('circle', membershipRevoked: true));
      await tester.pumpAndSettle();
      expect(find.text('Care data unavailable'), findsOneWidget);
      expect(find.text('A care task'), findsNothing);
      expect(find.textContaining('no longer have access'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _PausedWriteRepository extends FakeCloudRepository {
  final writeReady = Completer<void>();
  @override
  Future<void> completeTask(String circleId, String id) async {
    await writeReady.future;
    await super.completeTask(circleId, id);
  }
}

class _TwoCircleRepository extends FakeCloudRepository {
  @override
  Future<List<CircleSummary>> circles() async => const [
    CircleSummary(id: 'circle', patientName: 'Test Patient'),
    CircleSummary(id: 'other-circle', patientName: 'Other Patient'),
  ];
  @override
  Future<CircleData> readCircle(String circleId) async {
    if (circleId == 'circle') return super.readCircle(circleId);
    readCount++;
    return CircleData(
      patient: const Patient(id: 'patient', name: 'Other Patient', about: ''),
      members: data.members,
      tasks: [],
      handovers: [],
    );
  }
}
