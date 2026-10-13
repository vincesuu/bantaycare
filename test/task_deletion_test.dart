import 'dart:async';

import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/app/care_shell.dart';
import 'package:bantaycare/features/handover/handover_detail_page.dart';
import 'package:bantaycare/features/today/task_detail_page.dart';
import 'package:bantaycare/features/today/task_editor_page.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_authenticated_backend.dart';

CloudCareSession _session(FakeCloudRepository repository) => CloudCareSession(
  repository: repository,
  userId: repository.userId,
  circleId: 'circle',
);

Future<void> _show(WidgetTester tester, Widget page) async {
  await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: page));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

final _delete = find.byKey(const ValueKey('detail-delete-task'));
final _confirm = find.byKey(const ValueKey('confirm-delete-task'));

void main() {
  for (final role in ['patient', 'caregiver']) {
    test(
      '$role deletes pending task through shared state without changing history',
      () async {
        final repository = FakeCloudRepository(userId: role, role: role)
          ..joined = true;
        final session = _session(repository);
        addTearDown(session.dispose);
        await session.load();
        final handover = session.handovers.single;
        expect(session.canDeleteTask('task'), isTrue);
        expect(await session.deleteTask('task'), isTrue);
        expect(session.tasks, isEmpty);
        expect(session.pendingTasks, isEmpty);
        expect(session.handovers.single, same(handover));
        expect(handover.pendingTaskSnapshot!.single.title, 'Original task');
        expect(repository.deletionCalls, 1);
        expect(await session.deleteTask('task'), isFalse);
        expect(repository.deletionCalls, 1);
        await session.load();
        expect(session.tasks, isEmpty);
        expect(session.handovers.single.pendingTaskSnapshot!.single.id, 'task');
      },
    );
  }

  test(
    'unloaded, completed, nonmember and disposed sessions cannot delete',
    () async {
      final repository = FakeCloudRepository()..joined = true;
      final session = _session(repository);
      expect(await session.deleteTask('task'), isFalse);
      await session.load();
      expect(await session.recordCompletion('task'), isTrue);
      expect(session.canDeleteTask('task'), isFalse);
      expect(await session.deleteTask('task'), isFalse);
      expect(repository.deletionCalls, 0);
      session.dispose();
      expect(await session.deleteTask('task'), isFalse);
      final outsider = FakeCloudRepository(userId: 'outsider')..joined = true;
      final inaccessible = _session(outsider);
      addTearDown(inaccessible.dispose);
      await inaccessible.load();
      expect(inaccessible.isLoaded, isFalse);
      expect(await inaccessible.deleteTask('task'), isFalse);
      expect(outsider.deletionCalls, 0);
    },
  );

  test(
    'server completion wins over a stale deletion; failed write stays honest',
    () async {
      final repository = FakeCloudRepository()..joined = true;
      final session = _session(repository);
      addTearDown(session.dispose);
      await session.load();
      await repository.completeTask(
        'circle',
        'task',
      ); // Other session, before our RPC.
      expect(session.tasks.single.isComplete, isFalse);
      expect(await session.deleteTask('task'), isFalse);
      expect(session.saveError, contains('already complete'));
      expect(repository.data.tasks.single.isComplete, isTrue);
      expect(
        await session.deleteTask('task'),
        isFalse,
      ); // Refresh required; no replay.
      expect(repository.deletionCalls, 1);
      await session.load();
      expect(session.tasks.single.isComplete, isTrue);
      expect(session.saveError, isNull);
    },
  );

  test(
    'lost response after committed deletion requires refresh, never replay',
    () async {
      final repository = _LostDeletionResponse()..joined = true;
      final session = _session(repository);
      addTearDown(session.dispose);
      await session.load();
      expect(await session.deleteTask('task'), isFalse);
      expect(repository.data.tasks, isEmpty);
      expect(
        session.isLoaded,
        isFalse,
      ); // Online-only session has no mobile cache.
      expect(session.saveError, contains('could not be confirmed'));
      expect(await session.deleteTask('task'), isFalse);
      expect(repository.deletionCalls, 1);
      await session.load();
      expect(session.tasks, isEmpty);
      expect(session.saveError, isNull);
      expect(session.handovers.single.pendingTaskSnapshot!.single.id, 'task');
    },
  );

  testWidgets(
    'Realtime removes deleted tasks in another session and keeps snapshot',
    (tester) async {
      final senderRepository = FakeCloudRepository()..joined = true;
      final recipientRepository = FakeCloudRepository(userId: 'recipient')
        ..joined = true;
      recipientRepository.data = senderRepository.data;
      final sender = _session(senderRepository);
      final recipient = _session(recipientRepository);
      addTearDown(sender.dispose);
      addTearDown(recipient.dispose);
      await sender.load();
      await recipient.load();
      expect(await sender.deleteTask('task'), isTrue);
      // Simulated transport invalidation; actual SQL signal is tested in pgTAP.
      recipientRepository.data = senderRepository.data;
      recipientRepository.subscriptions.single.onUpdate(
        const CircleUpdate('circle'),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      expect(recipient.tasks, isEmpty);
      expect(recipient.handovers.single.pendingTaskSnapshot!.single.id, 'task');
      expect(await recipient.recordAcknowledgment('handover'), isTrue);
      expect(recipient.tasks, isEmpty);
      expect(
        recipient.handovers.single.acknowledgment!.caregiverId,
        'recipient',
      );
    },
  );

  test(
    'late deletion response cannot restore revoked or disposed circle data',
    () async {
      final repository = _DelayedDeletion()..joined = true;
      final session = _session(repository);
      await session.load();
      final deletion = session.deleteTask('task');
      repository.subscriptions.single.onUpdate(
        const CircleUpdate('circle', membershipRevoked: true),
      );
      expect(session.isLoaded, isFalse);
      repository.release.complete();
      expect(await deletion, isFalse);
      expect(session.isLoaded, isFalse);
      expect(repository.readCount, 1);
      session.dispose();
    },
  );

  testWidgets('confirmation displays task title; cancel preserves task', (
    tester,
  ) async {
    final repository = FakeCloudRepository()..joined = true;
    final session = _session(repository);
    addTearDown(session.dispose);
    await session.load();
    await _show(tester, TaskDetailPage(session: session, taskId: 'task'));
    await _tap(tester, _delete);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('A care task'),
      ),
      findsOneWidget,
    );
    expect(repository.deletionCalls, 0);
    await _tap(tester, find.text('Cancel'));
    expect(session.tasks, hasLength(1));
    expect(repository.deletionCalls, 0);
  });

  testWidgets(
    'confirmed deletion refreshes Today and Handover, preserving history',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      final session = _session(repository);
      addTearDown(session.dispose);
      await _show(tester, CareShell(session: session));
      await _tap(tester, find.byKey(const ValueKey('view-next-task')));
      await _tap(tester, _delete);
      await _tap(tester, _confirm);
      expect(repository.deletionCalls, 1);
      expect(find.text('Task deleted.'), findsOneWidget);
      expect(find.text('A care task'), findsNothing);
      await _tap(tester, find.text('Handover').last);
      expect(find.text('Pending tasks (0)'), findsOneWidget);
      await _tap(
        tester,
        find.byKey(const ValueKey('handover-history-handover')),
      );
      expect(find.text('Task deleted'), findsOneWidget);
      expect(find.byKey(const ValueKey('snapshot-task')), findsOneWidget);
      expect(find.text('Pending when sent'), findsOneWidget);
      expect(
        session.handovers.single.pendingTaskSnapshot!.single.title,
        'Original task',
      );
    },
  );

  testWidgets(
    'failed deletion keeps task and shows unconfirmed cloud write warning',
    (tester) async {
      final repository = FakeCloudRepository()
        ..joined = true
        ..failWrite = true;
      final session = _session(repository);
      addTearDown(session.dispose);
      await session.load();
      await _show(tester, TaskDetailPage(session: session, taskId: 'task'));
      await _tap(tester, _delete);
      await _tap(tester, _confirm);
      expect(session.tasks, hasLength(1));
      expect(find.text('Task deleted.'), findsNothing);
      expect(
        find.textContaining('Deletion was not confirmed.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Cloud update could not be confirmed.'),
        findsOneWidget,
      );
      expect(tester.widget<OutlinedButton>(_delete).onPressed, isNull);
    },
  );

  testWidgets('completion while confirmation is open prevents deletion', (
    tester,
  ) async {
    final repository = FakeCloudRepository()..joined = true;
    final session = _session(repository);
    addTearDown(session.dispose);
    await session.load();
    await _show(tester, TaskDetailPage(session: session, taskId: 'task'));
    await _tap(tester, _delete);
    await repository.completeTask('circle', 'task');
    await session.load();
    await tester.pumpAndSettle();
    await _tap(tester, _confirm);
    expect(repository.deletionCalls, 0);
    expect(session.tasks.single.isComplete, isTrue);
    expect(find.textContaining('Deletion was not confirmed.'), findsOneWidget);
    expect(_delete, findsNothing);
  });

  for (final editor in [false, true]) {
    testWidgets(
      'remote deletion replaces open ${editor ? 'editor' : 'detail'} safely',
      (tester) async {
        final repository = FakeCloudRepository()..joined = true;
        final session = _session(repository);
        addTearDown(session.dispose);
        await session.load();
        await _show(
          tester,
          editor
              ? TaskEditorPage(session: session, task: session.tasks.single)
              : TaskDetailPage(session: session, taskId: 'task'),
        );
        await repository.deleteTask('circle', 'task');
        repository.subscriptions.single.onUpdate(const CircleUpdate('circle'));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pumpAndSettle();
        expect(find.text('Task deleted'), findsOneWidget);
        expect(find.text('Save task'), findsNothing);
        expect(_delete, findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'confirmation fits small screen and large text with 48dp buttons',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = FakeCloudRepository()..joined = true;
      final session = _session(repository);
      addTearDown(session.dispose);
      await session.load();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: TaskDetailPage(session: session, taskId: 'task'),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, _delete);
      expect(tester.getSize(_confirm).height, greaterThanOrEqualTo(48));
      await _tap(tester, find.text('Cancel'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'handover current status is distinct from the unchanged snapshot',
    (tester) async {
      final repository = FakeCloudRepository()..joined = true;
      final session = _session(repository);
      addTearDown(session.dispose);
      await session.load();
      await session.deleteTask('task');
      await _show(
        tester,
        HandoverDetailPage(session: session, handoverId: 'handover'),
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('snapshot-task')),
          matching: find.text('Pending when sent'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('current-task')),
          matching: find.text('Task deleted'),
        ),
        findsOneWidget,
      );
      expect(session.handovers.single.acknowledgment, isNull);
    },
  );
}

class _DelayedDeletion extends FakeCloudRepository {
  final release = Completer<void>();
  @override
  Future<void> deleteTask(String circleId, String id) async {
    await release.future;
    await super.deleteTask(circleId, id);
  }
}

class _LostDeletionResponse extends FakeCloudRepository {
  @override
  Future<void> deleteTask(String circleId, String id) async {
    await super.deleteTask(circleId, id);
    throw TimeoutException('Response lost');
  }
}
