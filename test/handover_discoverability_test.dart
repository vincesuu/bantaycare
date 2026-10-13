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

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
  if (finder == _submit) {
    final send = find.byKey(const ValueKey('send-reviewed-handover'));
    if (send.evaluate().isNotEmpty) {
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();
    }
  }
}

Future<CloudCareSession> _start(
  WidgetTester tester,
  FakeCloudRepository repository,
) async {
  final session = CloudCareSession(
    repository: repository,
    userId: repository.userId,
    circleId: 'circle',
  );
  addTearDown(session.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: CareShell(session: session),
    ),
  );
  await tester.pumpAndSettle();
  await _tap(
    tester,
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Handover'),
    ),
  );
  return session;
}

Future<void> _fillHandover(WidgetTester tester) async {
  await _tap(tester, find.byKey(const ValueKey('create-handover')));
  await tester.enterText(
    find.byKey(const ValueKey('handover-note')),
    '  Please review this care plan.  ',
  );
  await _tap(tester, find.byKey(const ValueKey('handover-recipient')));
  await _tap(tester, find.text('Test Recipient').last);
}

CircleData _history(CircleData data, List<Handover> records) => CircleData(
  patient: data.patient,
  members: data.members,
  tasks: data.tasks,
  handovers: records,
);

Handover _received({String id = 'received'}) => Handover(
  id: id,
  outgoingCaregiverId: 'recipient',
  incomingCaregiverId: 'caregiver',
  note: 'A later handover',
  writtenAt: DateTime(2030, 1, 3),
  pendingTaskSnapshot: [],
  acknowledgment: CareRecord(
    caregiverId: 'caregiver',
    recordedAt: DateTime(2030, 1, 3, 10),
  ),
);

final _acknowledge = find.byKey(const ValueKey('acknowledge-handover'));
final _submit = find.byKey(const ValueKey('submit-handover'));

void main() {
  for (final id in ['caregiver', 'recipient', 'patient']) {
    testWidgets(
      '$id can open the featured handover independently of acknowledgment',
      (tester) async {
        final repository = FakeCloudRepository(
          userId: id,
          role: id == 'patient' ? 'patient' : 'caregiver',
        )..joined = true;
        await _start(tester, repository);
        await _tap(
          tester,
          find.byKey(const ValueKey('open-handover-handover')),
        );
        expect(find.text('Handover details'), findsOneWidget);
        expect(find.text('Review care'), findsOneWidget);
        expect(
          find.text('From Test Caregiver to Test Recipient'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Written ${timestampLabel(repository.data.handovers.single.writtenAt)}',
          ),
          findsOneWidget,
        );
        expect(find.text('Awaiting acknowledgment'), findsOneWidget);
        expect(
          tester.widget<FilledButton>(_acknowledge).onPressed != null,
          id == 'recipient',
        );
        expect(find.text('Original task snapshot'), findsOneWidget);
        expect(find.text('Current task status'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'sent and received history is newest first, labeled, and tappable',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      repository.data = _history(repository.data, [
        repository.data.handovers.single,
        _received(),
      ]); // Deliberately unsorted.
      await _start(tester, repository);
      final tiles = tester
          .widgetList<ListTile>(find.byType(ListTile))
          .map((tile) => tile.key)
          .whereType<ValueKey<String>>()
          .where((key) => key.value.startsWith('handover-history-'))
          .map((key) => key.value);
      expect(tiles, ['handover-history-received', 'handover-history-handover']);
      final received = find.byKey(const ValueKey('handover-history-received'));
      final sent = find.byKey(const ValueKey('handover-history-handover'));
      expect(
        find.descendant(of: sent, matching: find.text('Sent by you')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: received, matching: find.text('Received by you')),
        findsOneWidget,
      );
      for (final entry in [sent, received]) {
        expect(
          find.descendant(of: entry, matching: find.text('View details')),
          findsOneWidget,
        );
        expect(tester.widget<ListTile>(entry).onTap, isNotNull);
      }
      expect(
        find.descendant(of: sent, matching: find.text('Not yet acknowledged')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: received, matching: find.text('Acknowledged')),
        findsOneWidget,
      );
      await _tap(tester, received);
      expect(find.text('A later handover'), findsOneWidget);
      expect(
        find.textContaining('Acknowledged by Test Caregiver'),
        findsOneWidget,
      );
      expect(_acknowledge, findsNothing);
      await _tap(tester, find.byTooltip('Back'));
      await _tap(tester, sent);
      expect(find.text('Review care'), findsOneWidget);
      expect(tester.widget<FilledButton>(_acknowledge).onPressed, isNull);
    },
  );

  testWidgets('recipient acknowledges once in details without completing tasks', (
    tester,
  ) async {
    final repository = FakeCloudRepository(userId: 'recipient')..joined = true;
    final session = await _start(tester, repository);
    final snapshot = session.handover.pendingTaskSnapshot;
    final pendingTask = session.tasks.single;
    await _tap(tester, find.byKey(const ValueKey('handover-history-handover')));
    await _tap(tester, _acknowledge);
    expect(_acknowledge, findsNothing);
    expect(find.text('Handover acknowledged'), findsOneWidget);
    expect(
      find.text(
        'Acknowledged by Test Recipient\n${timestampLabel(repository.data.handovers.single.acknowledgment!.recordedAt)}',
      ),
      findsOneWidget,
    );
    expect(session.tasks.single, same(pendingTask));
    expect(session.pendingTasks, hasLength(1));
    expect(session.handover.pendingTaskSnapshot, orderedEquals(snapshot!));
    expect(await session.recordAcknowledgment('handover'), isFalse);
    expect(repository.acknowledgmentCalls, 1);
  });

  testWidgets(
    'creation confirms once and opens the exact saved ID, even with a newer incoming record',
    (tester) async {
      final repository = _NewerIncomingHandover()..joined = true;
      final session = await _start(tester, repository);
      await _fillHandover(tester);
      await tester.ensureVisible(_submit);
      await tester.tap(_submit);
      await tester.tap(_submit, warnIfMissed: false);
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('send-reviewed-handover')));
      expect(repository.handoverCalls, 1);
      expect(find.text('Handover sent to Test Recipient.'), findsOneWidget);
      expect(
        tester
            .widget<HandoverDetailPage>(find.byType(HandoverDetailPage))
            .handoverId,
        'server-handover-1',
      );
      expect(find.text('Please review this care plan.'), findsOneWidget);
      expect(find.text('A later handover'), findsNothing);
      expect(
        session
            .handoverById('server-handover-1')
            .pendingTaskSnapshot!
            .single
            .id,
        'task',
      );
      expect(tester.widget<FilledButton>(_acknowledge).onPressed, isNull);
      await _tap(tester, find.byTooltip('Back'));
      expect(find.byKey(const ValueKey('handover-note')), findsNothing);
      expect(
        find.byKey(const ValueKey('handover-history-server-handover-1')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'failed creation stays on the form with honest feedback and no automatic replay',
    (tester) async {
      final repository = FakeCloudRepository()
        ..joined = true
        ..failWrite = true;
      final session = await _start(tester, repository);
      await _fillHandover(tester);
      await _tap(tester, _submit);
      expect(find.text('Handover details'), findsNothing);
      expect(find.byKey(const ValueKey('handover-note')), findsOneWidget);
      expect(
        find.textContaining('Handover was not confirmed sent.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Cloud update could not be confirmed.'),
        findsOneWidget,
      );
      expect(session.handovers, hasLength(1));
      expect(repository.handoverCalls, 1);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(_submit);
      await tester.pumpAndSettle();
      expect(_submit.hitTestable(), findsOneWidget);
      await _tap(tester, _submit);
      expect(repository.handoverCalls, 1);
    },
  );

  testWidgets('lost response never claims success or opens guessed details', (
    tester,
  ) async {
    final repository = _LostHandoverResponse()..joined = true;
    final session = await _start(tester, repository);
    await _fillHandover(tester);
    await _tap(tester, _submit);
    expect(repository.data.handovers, hasLength(2));
    expect(
      session.isLoaded,
      isFalse,
    ); // Online-only session has no mobile cache.
    expect(find.text('Handover sent to Test Recipient.'), findsNothing);
    expect(find.text('Handover details'), findsNothing);
    expect(
      find.textContaining('Handover was not confirmed sent.'),
      findsOneWidget,
    );
    await session.load();
    await tester.pumpAndSettle();
    expect(session.handovers, hasLength(2));
    expect(find.byKey(const ValueKey('handover-note')), findsOneWidget);
  });

  testWidgets(
    'sender can read deleted-task snapshot without invented deletion details',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      await repository.deleteTask('circle', 'task');
      final session = await _start(tester, repository);
      final record = session.handover;
      await _tap(
        tester,
        find.byKey(const ValueKey('handover-history-handover')),
      );
      final original = find.byKey(const ValueKey('snapshot-task'));
      final current = find.byKey(const ValueKey('current-task'));
      expect(
        find.descendant(of: original, matching: find.text('Original task')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: original,
          matching: find.text('Original instructions'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: original, matching: find.text('Pending when sent')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: current, matching: find.text('Task deleted')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: current,
          matching: find.textContaining('Deleted by'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: current,
          matching: find.textContaining('Deleted at'),
        ),
        findsNothing,
      );
      expect(session.handover, same(record));
      expect(session.tasks, isEmpty);
      expect(tester.widget<FilledButton>(_acknowledge).onPressed, isNull);
    },
  );

  testWidgets(
    'deleted-task snapshot remains readable after its assignee leaves',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      final original = repository.data.handovers.single;
      final snapshot = original.pendingTaskSnapshot!.single;
      repository.data = CircleData(
        patient: repository.data.patient,
        members: repository.data.members,
        identities: const [
          Caregiver(
            id: 'former-assignee',
            name: 'Historical Caregiver',
            role: 'caregiver',
          ),
        ],
        tasks: [],
        handovers: [
          Handover(
            id: original.id,
            outgoingCaregiverId: original.outgoingCaregiverId,
            incomingCaregiverId: original.incomingCaregiverId,
            note: original.note,
            writtenAt: original.writtenAt,
            pendingTaskSnapshot: [
              CareTask(
                id: snapshot.id,
                title: snapshot.title,
                details: snapshot.details,
                scheduledAt: snapshot.scheduledAt,
                assignedCaregiverId: 'former-assignee',
              ),
            ],
          ),
        ],
      );
      final session = await _start(tester, repository);
      await _tap(tester, find.byKey(const ValueKey('open-handover-handover')));
      expect(find.text('Handover details'), findsOneWidget);
      expect(find.text('Assigned to Historical Caregiver'), findsOneWidget);
      expect(find.text('Original instructions'), findsOneWidget);
      expect(find.text('Task deleted'), findsOneWidget);
      expect(
        session.handover.pendingTaskSnapshot!.single.assignedCaregiverId,
        'former-assignee',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('featured details and history actions fit 320dp at 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _start(tester, FakeCloudRepository()..joined = true);
    final open = find.byKey(const ValueKey('open-handover-handover'));
    await tester.ensureVisible(open);
    expect(tester.getSize(open).height, greaterThanOrEqualTo(48));
    await _tap(tester, open);
    expect(find.text('Handover details'), findsOneWidget);
    await _tap(tester, find.byTooltip('Back'));
    final history = find.byKey(const ValueKey('handover-history-handover'));
    // A naturally sized tile may be taller than the viewport at 200% text.
    // Scroll its explicit details label into view instead of tapping the
    // off-screen center of the entire tile.
    final details = find.descendant(
      of: history,
      matching: find.text('View details'),
    );
    await tester.ensureVisible(details);
    await tester.pumpAndSettle();
    expect(details.hitTestable(), findsOneWidget);
    await _tap(tester, details);
    expect(find.text('Handover details'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _NewerIncomingHandover extends FakeCloudRepository {
  @override
  Future<String> sendHandover(
    String circleId,
    String recipientId,
    String note,
  ) async {
    final id = await super.sendHandover(circleId, recipientId, note);
    data = _history(data, [_received(), ...data.handovers]);
    return id;
  }
}

class _LostHandoverResponse extends FakeCloudRepository {
  @override
  Future<String> sendHandover(
    String circleId,
    String recipientId,
    String note,
  ) async {
    await super.sendHandover(circleId, recipientId, note);
    throw TimeoutException('Response lost');
  }
}
