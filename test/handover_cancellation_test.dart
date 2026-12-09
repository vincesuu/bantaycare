import 'package:bantaycare/shared/widgets/care_composition.dart';

import 'dart:async';

import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/app/care_shell.dart';
import 'package:bantaycare/features/handover/handover_detail_page.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/formatters.dart';
import 'package:bantaycare/shared/models/care_models.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_authenticated_backend.dart';

final _cancel = find.byKey(const ValueKey('cancel-handover-handover'));
final _confirm = find.byKey(const ValueKey('confirm-cancel-handover'));
final _reason = find.byKey(const ValueKey('cancellation-reason'));
final _acknowledge = find.byKey(const ValueKey('acknowledge-handover'));

Future<CloudCareSession> _load(FakeCloudRepository repository) async {
  final session = CloudCareSession(
    repository: repository,
    userId: repository.userId,
    circleId: 'circle',
  );
  addTearDown(session.dispose);
  await session.load();
  return session;
}

Future<void> _details(WidgetTester tester, CloudCareSession session) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: HandoverDetailPage(session: session, handoverId: 'handover'),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

CircleData _history(CircleData data, List<Handover> records) => CircleData(
  patient: data.patient,
  members: data.members,
  tasks: data.tasks,
  handovers: records,
);

void main() {
  test(
    'only loaded sender can cancel, never recipient or patient owner',
    () async {
      for (final id in ['caregiver', 'recipient', 'patient']) {
        final repository = FakeCloudRepository(userId: id)..joined = true;
        final session = await _load(repository);
        expect(session.canCancelHandover('handover'), id == 'caregiver');
        expect(session.canCancelHandover('missing'), isFalse);
        if (id != 'caregiver') {
          expect(
            await session.cancelHandover('handover', reason: 'Wrong sender'),
            isFalse,
          );
          expect(repository.cancellationCalls, 0);
        }
      }
      final outsider = await _load(FakeCloudRepository(userId: 'outsider'));
      expect(outsider.isLoaded, isFalse);
      expect(
        await outsider.cancelHandover('handover', reason: 'No access'),
        isFalse,
      );
    },
  );

  test('cancel records server result, preserves history/tasks and prevents repeats', () async {
    final repository = FakeCloudRepository()..joined = true;
    final session = await _load(repository);
    final original = session.handover;
    final task = session.tasks.single;
    expect(await session.cancelHandover('handover', reason: ' \n\t '), isFalse);
    expect(repository.cancellationCalls, 0);
    expect(
      await session.cancelHandover('handover', reason: '  Wrong recipient  '),
      isTrue,
    );
    final canceled = session.handover;
    expect(canceled.isCanceled, isTrue);
    expect(canceled.isAwaiting, isFalse);
    expect(canceled.cancellation!.caregiverId, 'caregiver');
    expect(
      canceled.cancellation!.recordedAt,
      DateTime.utc(2030, 1, 2, 3, 4, 5, 123, 456),
    );
    expect(canceled.cancellation!.reason, 'Wrong recipient');
    expect(canceled.note, original.note);
    expect(canceled.writtenAt, original.writtenAt);
    expect(
      canceled.pendingTaskSnapshot,
      orderedEquals(original.pendingTaskSnapshot!),
    );
    expect(session.tasks.single, same(task));
    expect(session.pendingTasks, hasLength(1));
    expect(await session.cancelHandover('handover', reason: 'Again'), isFalse);
    expect(repository.cancellationCalls, 1);
    expect(() => canceled.cancel(canceled.cancellation!), throwsStateError);
    expect(
      () => canceled.acknowledge(
        CareRecord(caregiverId: 'recipient', recordedAt: DateTime(2030)),
      ),
      throwsStateError,
    );
    final recipient = await _load(
      FakeCloudRepository(userId: 'recipient')
        ..joined = true
        ..data = repository.data,
    );
    expect(recipient.canAcknowledge('handover'), isFalse);
    expect(await recipient.recordAcknowledgment('handover'), isFalse);
  });

  test(
    'acknowledgment committed before stale cancellation is preserved',
    () async {
      final repository = FakeCloudRepository()..joined = true;
      final session = await _load(repository);
      final recipient = FakeCloudRepository(userId: 'recipient')
        ..joined = true
        ..data = repository.data;
      await recipient.acknowledge('circle', 'handover');
      repository.data = recipient.data;
      expect(
        session.canCancelHandover('handover'),
        isTrue,
      ); // Stale client view.
      expect(
        await session.cancelHandover('handover', reason: 'Too late'),
        isFalse,
      );
      expect(
        session.saveError,
        contains('Only the sender can cancel an awaiting'),
      );
      expect(
        repository.data.handovers.single.acknowledgment!.caregiverId,
        'recipient',
      );
      expect(repository.data.handovers.single.cancellation, isNull);
      await session.load();
      expect(session.canCancelHandover('handover'), isFalse);
      expect(session.handover.acknowledgment, isNotNull);
    },
  );

  test(
    'cancellation committed before stale acknowledgment is preserved',
    () async {
      final sender = FakeCloudRepository()..joined = true;
      final recipient = FakeCloudRepository(userId: 'recipient')
        ..joined = true
        ..data = sender.data;
      final session = await _load(recipient);
      await sender.cancelHandover('circle', 'handover', 'Wrong recipient');
      recipient.data = sender.data;
      expect(session.canAcknowledge('handover'), isTrue);
      expect(await session.recordAcknowledgment('handover'), isFalse);
      expect(session.saveError, isNotNull);
      await session.load();
      expect(session.handover.isCanceled, isTrue);
      expect(session.handover.acknowledgment, isNull);
    },
  );

  testWidgets(
    'sender confirmation requires reason; keep leaves history untouched',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      final session = await _load(repository);
      await _details(tester, session);
      await _tap(tester, _cancel);
      expect(find.text('Cancel handover?'), findsOneWidget);
      expect(find.text('Review care'), findsNWidgets(2));
      expect(find.textContaining('To Test Recipient'), findsOneWidget);
      await _tap(tester, _confirm);
      expect(find.text('Enter a cancellation reason.'), findsOneWidget);
      await tester.enterText(_reason, '   ');
      await _tap(tester, _confirm);
      expect(find.text('Enter a cancellation reason.'), findsOneWidget);
      expect(repository.cancellationCalls, 0);
      await _tap(tester, find.text('Keep handover'));
      expect(session.handover.isAwaiting, isTrue);
      expect(find.text('Cancel handover?'), findsNothing);
    },
  );

  testWidgets(
    'confirmed cancellation shows audit details and preserves deleted snapshot',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      await repository.deleteTask('circle', 'task');
      final session = await _load(repository);
      await _details(tester, session);
      await _tap(tester, _cancel);
      await tester.enterText(_reason, '  A revised plan was sent.  ');
      await _tap(tester, _confirm);
      expect(repository.cancellationCalls, 1);
      expect(find.text('Handover canceled.'), findsOneWidget);
      expect(find.text('Canceled'), findsOneWidget);
      expect(find.text('A revised plan was sent.'), findsOneWidget);
      expect(
        find.text(
          'Canceled by Test Caregiver\n${timestampLabel(session.handover.cancellation!.recordedAt)}',
        ),
        findsOneWidget,
      );
      expect(find.text('Review care'), findsOneWidget);
      expect(find.text('Original task'), findsNWidgets(2));
      expect(find.text('Task deleted'), findsOneWidget);
      expect(_cancel, findsNothing);
      expect(_acknowledge, findsNothing);
      expect(session.handover.acknowledgment, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('recipient has acknowledgment but no cancellation action', (
    tester,
  ) async {
    final session = await _load(
      FakeCloudRepository(userId: 'recipient')..joined = true,
    );
    await _details(tester, session);
    expect(_cancel, findsNothing);
    expect(tester.widget<FilledButton>(_acknowledge).onPressed, isNotNull);
    await _tap(tester, _acknowledge);
    expect(session.handover.acknowledgment!.caregiverId, 'recipient');
    expect(_cancel, findsNothing);
    expect(_acknowledge, findsNothing);
  });

  testWidgets(
    'canceled history is readable and excluded from both awaiting counts',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      await repository.cancelHandover('circle', 'handover', 'Duplicate plan');
      final canceled = repository.data.handovers.single;
      repository.data = _history(repository.data, [
        canceled,
        Handover(
          id: 'still-awaiting',
          outgoingCaregiverId: 'recipient',
          incomingCaregiverId: 'caregiver',
          note: 'Still needs review',
          writtenAt: DateTime(2030, 1, 3),
          pendingTaskSnapshot: [],
        ),
      ]);
      final session = await _load(repository);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: CareShell(session: session),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('1 handover awaits your acknowledgment.'),
        findsOneWidget,
      );
      await _tap(
        tester,
        find.descendant(
          of: find.byType(CareFloatingNavigation),
          matching: find.text('Handover'),
        ),
      );
      expect(find.text('Needs your review (1)'), findsOneWidget);
      final history = find.byKey(const ValueKey('handover-history-handover'));
      expect(
        find.descendant(of: history, matching: find.text('Canceled')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: history,
          matching: find.text('Reason: Duplicate plan'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: history,
          matching: find.textContaining('Canceled by Test Caregiver'),
        ),
        findsOneWidget,
      );
      await _tap(tester, history);
      expect(find.text('Handover canceled'), findsOneWidget);
      expect(_acknowledge, findsNothing);
    },
  );

  testWidgets('canceled-only circle has honest review empty state', (
    tester,
  ) async {
    final repository = FakeCloudRepository()..joined = true;
    await repository.cancelHandover('circle', 'handover', 'Replaced');
    final session = await _load(repository);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: CareShell(session: session),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Care notes and handover history, in one place.'),
      findsOneWidget,
    );
    await _tap(
      tester,
      find.descendant(
        of: find.byType(CareFloatingNavigation),
        matching: find.text('Handover'),
      ),
    );
    expect(find.text('No handovers awaiting your review'), findsOneWidget);
    expect(find.text('All handovers acknowledged'), findsNothing);
    expect(find.textContaining('Needs your review'), findsNothing);
  });

  testWidgets(
    'Realtime cancellation refreshes recipient and reconnect retains status',
    (tester) async {
      final sender = FakeCloudRepository()..joined = true;
      final recipient = FakeCloudRepository(userId: 'recipient')
        ..joined = true
        ..data = sender.data;
      final session = await _load(recipient);
      await _details(tester, session);
      await sender.cancelHandover(
        'circle',
        'handover',
        'Please use the new plan',
      );
      recipient.data = sender.data;
      final watch = recipient.subscriptions.single;
      for (var i = 0; i < 10; i++) {
        watch.onUpdate(const CircleUpdate('circle'));
      }
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(recipient.readCount, 2);
      expect(find.text('Canceled'), findsOneWidget);
      expect(_acknowledge, findsNothing);
      expect(session.pendingTasks, hasLength(1));
      watch.onConnection(CircleConnection.disconnected);
      watch.onConnection(CircleConnection.connected);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(recipient.readCount, 3);
      expect(session.handover.isCanceled, isTrue);
    },
  );

  testWidgets(
    'failed cancellation has no success or optimistic update and requires refresh',
    (tester) async {
      final repository = FakeCloudRepository()
        ..joined = true
        ..failWrite = true;
      final session = await _load(repository);
      await _details(tester, session);
      await _tap(tester, _cancel);
      await tester.enterText(_reason, 'Change of plan');
      await _tap(tester, _confirm);
      expect(find.text('Handover canceled.'), findsNothing);
      expect(
        find.textContaining('Cancellation was not confirmed.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Cloud update could not be confirmed.'),
        findsOneWidget,
      );
      expect(session.handover.isAwaiting, isTrue);
      expect(tester.widget<OutlinedButton>(_cancel).onPressed, isNull);
      expect(repository.cancellationCalls, 1);
      repository.failWrite = false;
      await session
          .savePendingChanges(); // Refresh, never replay the cancellation.
      await tester.pumpAndSettle();
      expect(repository.cancellationCalls, 1);
      expect(tester.widget<OutlinedButton>(_cancel).onPressed, isNotNull);
    },
  );

  test('lost response preserves warning until refresh reveals committed cancellation', () async {
    final repository = _LostCancellationResponse()..joined = true;
    final session = await _load(repository);
    expect(
      await session.cancelHandover('handover', reason: 'Replaced'),
      isFalse,
    );
    expect(
      session.isLoaded,
      isFalse,
    ); // Online-only session has no mobile cache.
    expect(repository.data.handovers.single.isCanceled, isTrue);
    expect(session.saveError, isNotNull);
    expect(await session.cancelHandover('handover', reason: 'Retry'), isFalse);
    expect(repository.cancellationCalls, 1);
    await session.load();
    expect(session.handover.isCanceled, isTrue);
    expect(session.saveError, isNull);
  });

  testWidgets(
    'acknowledgment arriving during confirmation prevents stale cancellation',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      final session = await _load(repository);
      await _details(tester, session);
      await _tap(tester, _cancel);
      await tester.enterText(_reason, 'Too late');
      final recipient = FakeCloudRepository(userId: 'recipient')
        ..joined = true
        ..data = repository.data;
      await recipient.acknowledge('circle', 'handover');
      repository.data = recipient.data;
      await session.load();
      await tester.pumpAndSettle();
      await _tap(tester, _confirm);
      expect(repository.cancellationCalls, 0);
      expect(session.handover.acknowledgment, isNotNull);
      expect(session.handover.cancellation, isNull);
      expect(
        find.textContaining('Cancellation was not confirmed.'),
        findsOneWidget,
      );
      expect(_cancel, findsNothing);
    },
  );

  testWidgets(
    'revocation during cancellation cannot restore inaccessible data',
    (tester) async {
      final repository = _DelayedCancellation()..joined = true;
      final session = await _load(repository);
      final result = session.cancelHandover('handover', reason: 'Replaced');
      expect(session.isSaving, isTrue);
      repository.subscriptions.single.onUpdate(
        const CircleUpdate('circle', membershipRevoked: true),
      );
      repository.finish.complete();
      expect(await result, isFalse);
      expect(session.isLoaded, isFalse);
      expect(session.canCancelHandover('handover'), isFalse);
      expect(session.loadError, contains('no longer have access'));
      expect(repository.subscriptions.single.closed, isTrue);
    },
  );

  testWidgets('confirmation fits 320dp with 200% text and keyboard inset', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final session = await _load(FakeCloudRepository()..joined = true);
    await _details(tester, session);
    await _tap(tester, _cancel);
    tester.view.viewInsets = const FakeViewPadding(bottom: 180);
    await tester.pumpAndSettle();
    await tester.ensureVisible(_reason);
    await tester.enterText(_reason, 'Replaced with a new handover');
    expect(tester.getSize(_confirm).height, greaterThanOrEqualTo(48));
    await _tap(tester, _confirm);
    expect(session.handover.isCanceled, isTrue);
    expect(tester.takeException(), isNull);
  });
}

class _LostCancellationResponse extends FakeCloudRepository {
  @override
  Future<void> cancelHandover(String circleId, String id, String reason) async {
    await super.cancelHandover(circleId, id, reason);
    throw TimeoutException('Response lost');
  }
}

class _DelayedCancellation extends FakeCloudRepository {
  final finish = Completer<void>();
  @override
  Future<void> cancelHandover(String circleId, String id, String reason) async {
    await finish.future;
    await super.cancelHandover(circleId, id, reason);
  }
}
