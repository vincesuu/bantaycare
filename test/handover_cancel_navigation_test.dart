import 'package:bantaycare/shared/widgets/care_composition.dart';
import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:bantaycare/features/handover/handover_detail_page.dart';
import 'package:bantaycare/shared/data/supabase_care_repository.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_authenticated_backend.dart';

const _sender = '80000000-0000-0000-0000-000000000001';
const _recipient = '80000000-0000-0000-0000-000000000002';
const _patient = '80000000-0000-0000-0000-000000000003';
const _record = '81000000-0000-0000-0000-000000000001';
final _cancel = find.byKey(const ValueKey('cancel-handover-$_record'));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

// Exercise the production routing and Supabase document decoder with fictional
// UUIDs. Auth/cloud transport is injected; no hosted account is contacted.
Future<FakeCloudRepository> _open(
  WidgetTester tester, {
  String userId = _sender,
  bool acknowledged = false,
  bool canceled = false,
  bool fromHistory = true,
}) async {
  final auth = FakeAuthRepository()
    ..user = AuthIdentity(userId, 'navigation@example.test');
  addTearDown(auth.events.close);
  final repository = FakeCloudRepository(
    userId: userId,
    role: userId == _patient ? 'patient' : 'caregiver',
  )..joined = true;
  repository.data = SupabaseCareRepository.decodeCircle({
    'circle': {'id': 'circle', 'patient_id': _patient, 'about': ''},
    'members': [
      {'id': _patient, 'display_name': 'Patient', 'role': 'patient'},
      // Identical display names must never substitute for ID comparison.
      {'id': _sender, 'display_name': 'Alex Reyes', 'role': 'caregiver'},
      {'id': _recipient, 'display_name': 'Alex Reyes', 'role': 'caregiver'},
    ],
    'tasks': [],
    'handovers': [
      {
        'id': _record,
        'sender_id': _sender,
        'recipient_id': _recipient,
        'note': List.filled(
          24,
          'Please review the pending care plan and follow the original instructions.',
        ).join('\n'),
        'sent_at': '2030-01-02T01:00:00.123456Z',
        'acknowledged_by': acknowledged ? _recipient : null,
        'acknowledged_at': acknowledged ? '2030-01-02T02:00:00.123456Z' : null,
        'canceled_by': canceled ? _sender : null,
        'canceled_at': canceled ? '2030-01-02T03:00:00.123456Z' : null,
        'cancellation_reason': canceled ? 'Replaced by a newer plan.' : null,
      },
    ],
    'snapshots': [],
  });
  await tester.pumpWidget(
    BantayCareApp(
      auth: auth,
      cloudFactory: (id) {
        expect(id, userId);
        return repository;
      },
    ),
  );
  await tester.pumpAndSettle();
  await _tap(
    tester,
    find.descendant(
      of: find.byType(CareFloatingNavigation),
      matching: find.text('Handover'),
    ),
  );
  await _tap(
    tester,
    find.byKey(
      ValueKey(
        fromHistory ? 'handover-history-$_record' : 'open-handover-$_record',
      ),
    ),
  );
  final details = tester.widget<HandoverDetailPage>(
    find.byType(HandoverDetailPage),
  );
  final session = details.session as CloudCareSession;
  expect(details.handoverId, _record);
  expect(session.userId, userId);
  expect(session.activeCaregiver.id, userId);
  expect(session.isDemo, isFalse);
  expect(session.handoverById(_record).outgoingCaregiverId, _sender);
  expect(session.handoverById(_record).isAwaiting, !acknowledged && !canceled);
  return repository;
}

void main() {
  testWidgets(
    'sender can discover cancellation immediately after opening history details',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = await _open(tester);
      // Do not scroll/ensureVisible: the action must be discoverable on arrival,
      // even when the original note extends far below the screen.
      expect(_cancel, findsOneWidget);
      expect(tester.widget<OutlinedButton>(_cancel).onPressed, isNotNull);
      expect(_cancel.hitTestable(), findsOneWidget);
      expect(tester.getSize(_cancel).height, greaterThanOrEqualTo(48));
      await tester.tap(_cancel);
      await tester.pumpAndSettle();
      expect(find.text('Cancel handover?'), findsOneWidget);
      final confirm = find.byKey(const ValueKey('confirm-cancel-handover'));
      await _tap(tester, confirm);
      expect(find.text('Enter a cancellation reason.'), findsOneWidget);
      expect(repository.cancellationCalls, 0);
      await tester.enterText(
        find.byKey(const ValueKey('cancellation-reason')),
        'The updated plan replaces this.',
      );
      await _tap(tester, confirm);
      expect(repository.cancellationCalls, 1);
      expect(
        repository.data.handovers.single.cancellation!.caregiverId,
        _sender,
      );
      expect(find.text('Handover canceled.'), findsOneWidget);
      expect(_cancel, findsNothing);
      expect(find.byKey(const ValueKey('acknowledge-handover')), findsNothing);
    },
  );

  for (final id in [_recipient, _patient]) {
    testWidgets(
      'other member $id cannot cancel from the actual details route',
      (tester) async {
        final repository = await _open(tester, userId: id);
        expect(_cancel, findsNothing);
        expect(repository.cancellationCalls, 0);
        final acknowledge = find.byKey(const ValueKey('acknowledge-handover'));
        expect(acknowledge, id == _recipient ? findsOneWidget : findsNothing);
      },
    );
  }

  for (final acknowledged in [true, false]) {
    testWidgets(
      '${acknowledged ? 'acknowledged' : 'canceled'} handover never offers sender cancellation',
      (tester) async {
        await _open(
          tester,
          acknowledged: acknowledged,
          canceled: !acknowledged,
        );
        expect(_cancel, findsNothing);
        expect(
          find.byKey(const ValueKey('acknowledge-handover')),
          findsNothing,
        );
        expect(
          find.text(
            acknowledged ? 'Handover acknowledged' : 'Handover canceled',
          ),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets(
    'featured details keep cancellation visible at 320dp and 200% text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _open(tester, fromHistory: false);
      expect(_cancel.hitTestable(), findsOneWidget);
      expect(tester.getSize(_cancel).height, greaterThanOrEqualTo(48));
      await tester.drag(
        find.byType(SingleChildScrollView).last,
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      expect(_cancel.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
