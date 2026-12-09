import 'package:bantaycare/shared/widgets/care_composition.dart';
import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/app/care_shell.dart';
import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:bantaycare/features/handover/handover_detail_page.dart';
import 'package:bantaycare/features/handover/handover_editor_page.dart';
import 'package:bantaycare/features/today/task_editor_page.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/models/care_models.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_authenticated_backend.dart';

final _remove = find.byKey(const ValueKey('remove-caregiver-recipient'));
final _confirm = find.byKey(const ValueKey('confirm-remove-caregiver'));

Future<void> _settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await _settle(tester);
}

Future<void> _tab(WidgetTester tester, String label) => _tap(
  tester,
  find.descendant(
    of: find.byType(CareFloatingNavigation),
    matching: find.text(label),
  ),
);

CloudCareSession _session(
  _Repository repository, {
  String circleId = 'circle',
}) {
  final session = CloudCareSession(
    repository: repository,
    userId: repository.userId,
    circleId: circleId,
  );
  addTearDown(session.dispose);
  return session;
}

Future<void> _show(
  WidgetTester tester,
  Widget page, {
  bool largeText = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: largeText
          ? (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            )
          : null,
      home: page,
    ),
  );
  await _settle(tester);
}

void main() {
  test('only owner can remove current caregivers, never owner, strangers or duplicates', () async {
    final store = _Store();
    for (final id in ['patient', 'caregiver', 'recipient']) {
      final repository = store.repository(id);
      final session = _session(repository);
      await session.load();
      expect(session.canRemoveCaregiver('recipient'), id == 'patient');
      expect(session.canRemoveCaregiver('patient'), isFalse);
      expect(session.canRemoveCaregiver('missing'), isFalse);
      if (id != 'patient') {
        expect(await session.removeCaregiver('recipient'), isFalse);
        expect(repository.removalCalls, 0);
      }
    }
    final owner = _session(store.repository('patient'));
    await owner.load();
    expect(await owner.removeCaregiver('recipient'), isTrue);
    expect(await owner.removeCaregiver('recipient'), isFalse);
    expect(owner.caregivers.map((m) => m.id), ['caregiver']);
    expect(owner.caregiverById('recipient').name, 'Test Recipient');
  });

  testWidgets(
    'owner confirmation names caregiver and counts only pending assignments',
    (tester) async {
      final store = _Store();
      final repository = store.repository('patient');
      final session = _session(repository);
      await _show(tester, CareShell(session: session));
      final original = session.handover;
      final completed = session.tasks.last;
      await _tab(tester, 'Care Circle');
      expect(
        find.byKey(const ValueKey('remove-caregiver-patient')),
        findsNothing,
      );
      await _tap(tester, _remove);
      expect(find.text('Remove Test Recipient?'), findsOneWidget);
      expect(
        find.text('1 pending assignment will need reassignment.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Keep caregiver'));
      expect(repository.removalCalls, 0);
      expect(session.isCircleMember('recipient'), isTrue);
      await _tap(tester, _remove);
      await _tap(tester, _confirm);
      expect(repository.removalCalls, 1);
      expect(session.tasks.first.assignedCaregiverId, isNull);
      expect(session.tasks.last, same(completed));
      expect(session.handover, same(original));
      expect(
        find.byKey(const ValueKey('caregiver-card-recipient')),
        findsNothing,
      );
      expect(
        find.text('Test Recipient removed. Pending tasks need assignment.'),
        findsOneWidget,
      );
      await _tab(tester, 'Today');
      expect(find.text('Needs assignment'), findsWidgets);
      expect(
        find.textContaining('Completed by Test Recipient'),
        findsOneWidget,
      );
      await _tab(tester, 'Handover');
      expect(find.textContaining('Recipient no longer a member'), findsWidgets);
      expect(find.byKey(const ValueKey('acknowledge-handover')), findsNothing);
      expect(find.text('Needs your review (1)'), findsNothing);
    },
  );

  testWidgets(
    'failed removal leaves membership and assignments with honest write warning',
    (tester) async {
      final repository = _Store().repository('patient')..failWrite = true;
      final session = _session(repository);
      await _show(tester, CareShell(session: session));
      await _tab(tester, 'Care Circle');
      await _tap(tester, _remove);
      await _tap(tester, _confirm);
      expect(session.isCircleMember('recipient'), isTrue);
      expect(session.tasks.first.assignedCaregiverId, 'recipient');
      expect(session.saveError, contains('could not be confirmed'));
      expect(find.textContaining('Removal was not confirmed'), findsOneWidget);
      expect(
        find.text('Test Recipient removed. Pending tasks need assignment.'),
        findsNothing,
      );
      expect(session.canRemoveCaregiver('recipient'), isFalse);
    },
  );

  testWidgets(
    'remaining sender opens history and can cancel unavailable-recipient handover',
    (tester) async {
      final store = _Store();
      await store.repository('patient').removeCaregiver('circle', 'recipient');
      final repository = store.repository('caregiver');
      final session = _session(repository);
      await session.load();
      await _show(
        tester,
        HandoverDetailPage(session: session, handoverId: 'handover'),
      );
      expect(find.text('Recipient no longer a member'), findsWidgets);
      expect(find.byKey(const ValueKey('acknowledge-handover')), findsNothing);
      expect(find.text('Assigned to Test Recipient'), findsOneWidget);
      expect(find.text('Needs assignment'), findsOneWidget);
      await _tap(
        tester,
        find.byKey(const ValueKey('cancel-handover-handover')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('cancellation-reason')),
        'Recipient left the circle.',
      );
      await _tap(tester, find.byKey(const ValueKey('confirm-cancel-handover')));
      expect(find.text('Handover canceled'), findsOneWidget);
      expect(
        session.handover.pendingTaskSnapshot!.single.assignedCaregiverId,
        'recipient',
      );
      expect(session.tasks.first.assignedCaregiverId, isNull);
      expect(await session.recordCompletion('task'), isTrue);
      await _settle(tester);
      final unassignedCompletion = session.tasks.firstWhere(
        (t) => t.id == 'task',
      );
      expect(unassignedCompletion.assignedCaregiverId, isNull);
      expect(unassignedCompletion.completion!.caregiverId, 'caregiver');
      expect(
        session.taskAssignmentLabel(unassignedCompletion),
        'Unassigned when completed',
      );
      final restored = _session(store.repository('caregiver'));
      await restored.load();
      expect(restored.handover.isCanceled, isTrue);
      expect(restored.caregiverById('recipient').name, 'Test Recipient');
    },
  );

  testWidgets(
    'removed active circle clears through Realtime and other circle stays usable',
    (tester) async {
      final store = _Store(twoCircles: true);
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('recipient', 'recipient@example.test');
      addTearDown(auth.events.close);
      await tester.pumpWidget(
        BantayCareApp(auth: auth, cloudFactory: store.repository),
      );
      await _settle(tester);
      await _tap(tester, find.text('Test Patient'));
      final old =
          tester.widget<CareShell>(find.byType(CareShell)).session!
              as CloudCareSession;
      final repository = store.repositories.single;
      final oldWatch = repository.subscriptions.single;
      await store.repository('patient').removeCaregiver('circle', 'recipient');
      await _settle(tester);
      expect(old.isLoaded, isFalse);
      expect(oldWatch.closed, isTrue);
      expect(find.textContaining('no longer have access'), findsOneWidget);
      expect(find.text('A care task'), findsNothing);
      expect(await old.recordCompletion('task'), isFalse);
      expect(await old.recordAcknowledgment('handover'), isFalse);
      await _tap(tester, find.text('Your care circles'));
      final other =
          tester.widget<CareShell>(find.byType(CareShell)).session!
              as CloudCareSession;
      expect(other.circleId, 'other-circle');
      expect(other.isLoaded, isTrue);
      expect(other.patient.name, 'Other Patient');
      expect(other.tasks.single.assignedCaregiverId, 'recipient');
      expect(await other.recordCompletion('other-task'), isTrue);
      oldWatch.onUpdate(const CircleUpdate('circle'));
      await _settle(tester);
      expect(old.isLoaded, isFalse);
      expect(other.circleId, 'other-circle');
      expect(other.tasks.single.isComplete, isTrue);
    },
  );

  testWidgets(
    'open task editor clears a removed selection and requires current caregiver',
    (tester) async {
      final store = _Store();
      final repository = store.repository('patient');
      final session = _session(repository);
      await session.load();
      await _show(
        tester,
        TaskEditorPage(session: session, task: session.tasks.first),
      );
      await store.repository('patient').removeCaregiver('circle', 'recipient');
      await _settle(tester);
      expect(tester.takeException(), isNull);
      await _tap(tester, find.byKey(const ValueKey('save-task')));
      expect(find.text('Choose an assigned caregiver.'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('task-caregiver')));
      await _tap(tester, find.text('Test Caregiver').last);
      await _tap(tester, find.byKey(const ValueKey('save-task')));
      expect(
        store.data['circle']!.tasks
            .firstWhere((t) => t.id == 'task')
            .assignedCaregiverId,
        'caregiver',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('open handover editor clears recipient removed by Realtime', (
    tester,
  ) async {
    final store = _Store();
    final session = _session(store.repository('caregiver'));
    await session.load();
    await _show(tester, HandoverEditorPage(session: session));
    await tester.enterText(
      find.byKey(const ValueKey('handover-note')),
      'Review the pending care.',
    );
    await _tap(tester, find.byKey(const ValueKey('handover-recipient')));
    await _tap(tester, find.text('Test Recipient').last);
    await store.repository('patient').removeCaregiver('circle', 'recipient');
    await _settle(tester);
    expect(tester.takeException(), isNull);
    await _tap(tester, find.byKey(const ValueKey('submit-handover')));
    expect(
      find.text('Choose a different receiving caregiver.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'removal confirmation fits a small screen with large text and 48dp actions',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final session = _session(_Store().repository('patient'));
      await _show(tester, CareShell(session: session), largeText: true);
      await _tab(tester, 'Care Circle');
      await _tap(tester, _remove);
      await tester.ensureVisible(_confirm);
      await tester.pumpAndSettle();
      expect(tester.getSize(_confirm).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text('Keep caregiver'));
      expect(session.isCircleMember('recipient'), isTrue);
    },
  );
}

// Shared server state/Realtime test doubles; database tests enforce actual SQL rules.
class _Store {
  _Store({bool twoCircles = false}) {
    final initial = FakeCloudRepository().data;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 9);
    data['circle'] = CircleData(
      patient: initial.patient,
      members: initial.members,
      handovers: initial.handovers,
      tasks: [
        CareTask(
          id: 'task',
          title: initial.tasks.first.title,
          details: initial.tasks.first.details,
          scheduledAt: today,
          assignedCaregiverId: 'recipient',
        ),
        CareTask(
          id: 'completed',
          title: 'Completed care',
          details: '',
          scheduledAt: DateTime(today.year, today.month, today.day, 8),
          assignedCaregiverId: 'recipient',
          completion: CareRecord(
            caregiverId: 'recipient',
            recordedAt: DateTime(2030, 1, 2, 8, 5),
          ),
        ),
      ],
    );
    if (twoCircles) {
      data['other-circle'] = CircleData(
        patient: const Patient(
          id: 'other-patient',
          name: 'Other Patient',
          about: '',
        ),
        members: const [
          Caregiver(
            id: 'other-patient',
            name: 'Other Patient',
            role: 'patient',
          ),
          Caregiver(id: 'recipient', name: 'Test Recipient', role: 'caregiver'),
        ],
        tasks: [
          CareTask(
            id: 'other-task',
            title: 'Other circle care',
            details: '',
            scheduledAt: DateTime(2030, 1, 2, 9),
            assignedCaregiverId: 'recipient',
          ),
        ],
        handovers: [],
      );
    }
  }
  final data = <String, CircleData>{};
  final repositories = <_Repository>[];
  _Repository repository(String userId) {
    final repository = _Repository(this, userId);
    repositories.add(repository);
    return repository;
  }

  void notify(String circleId, {String? removed}) {
    for (final repository in repositories) {
      for (final watch in repository.subscriptions) {
        if (!watch.closed && watch.circleId == circleId) {
          watch.onUpdate(
            CircleUpdate(
              circleId,
              membershipRevoked: removed == repository.userId,
            ),
          );
        }
      }
    }
  }
}

class _Repository extends FakeCloudRepository {
  _Repository(this.store, String userId)
    : super(
        userId: userId,
        role: userId == 'patient' ? 'patient' : 'caregiver',
      ) {
    joined = true;
  }
  final _Store store;
  @override
  Future<List<CircleSummary>> circles() async => [
    for (final entry in store.data.entries)
      if (entry.value.members.any((m) => m.id == userId))
        CircleSummary(id: entry.key, patientName: entry.value.patient.name),
  ];
  @override
  Future<CircleData> readCircle(String circleId) async {
    final value = store.data[circleId];
    if (value == null || !value.members.any((m) => m.id == userId)) {
      throw const CloudRuleFailure(
        'You do not have access to this care circle.',
      );
    }
    return data = value;
  }

  @override
  Future<void> removeCaregiver(String circleId, String caregiverId) async {
    await readCircle(circleId);
    await super.removeCaregiver(circleId, caregiverId);
    store.data[circleId] = data;
    store.notify(circleId, removed: caregiverId);
  }

  @override
  Future<void> cancelHandover(String circleId, String id, String reason) async {
    await readCircle(circleId);
    await super.cancelHandover(circleId, id, reason);
    store.data[circleId] = data;
    store.notify(circleId);
  }

  @override
  Future<void> completeTask(String circleId, String id) async {
    await readCircle(circleId);
    await super.completeTask(circleId, id);
    store.data[circleId] = data;
    store.notify(circleId);
  }

  @override
  Future<String> saveTask(
    String circleId, {
    String? id,
    required String title,
    required String details,
    required DateTime scheduledAt,
    required String assignedCaregiverId,
  }) async {
    await readCircle(circleId);
    await super.saveTask(
      circleId,
      id: id,
      title: title,
      details: details,
      scheduledAt: scheduledAt,
      assignedCaregiverId: assignedCaregiverId,
    );
    if (!data.members.any(
      (m) => m.id == assignedCaregiverId && m.role == 'caregiver',
    )) {
      throw const CloudRuleFailure('Assign a current caregiver.');
    }
    final savedId = id ?? 'new-task';
    store.data[circleId] = CircleData(
      patient: data.patient,
      members: data.members,
      identities: data.identities,
      handovers: data.handovers,
      tasks: [
        for (final t in data.tasks)
          if (t.id != savedId) t,
        CareTask(
          id: savedId,
          title: title,
          details: details,
          scheduledAt: scheduledAt,
          assignedCaregiverId: assignedCaregiverId,
        ),
      ],
    );
    return savedId;
  }
}
