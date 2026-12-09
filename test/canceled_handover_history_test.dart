import 'package:bantaycare/shared/widgets/care_composition.dart';
import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/app/care_shell.dart';
import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:bantaycare/features/handover/handover_detail_page.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/data/supabase_care_repository.dart';
import 'package:bantaycare/shared/formatters.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_authenticated_backend.dart';

const _sender = '90000000-0000-0000-0000-000000000001';
const _recipient = '90000000-0000-0000-0000-000000000002';
const _patient = '90000000-0000-0000-0000-000000000003';
const _reason = 'A newer care plan replaces this handover.';
final _history = find.byKey(const ValueKey('view-handover-history'));
final _canceledEntry = find.byKey(const ValueKey('handover-history-to-cancel'));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tab(WidgetTester tester, String label) => _tap(
  tester,
  find.descendant(
    of: find.byType(CareFloatingNavigation),
    matching: find.text(label),
  ),
);

CloudCareSession _session(WidgetTester tester) =>
    tester.widget<CareShell>(find.byType(CareShell)).session!
        as CloudCareSession;

Future<void> _start(
  WidgetTester tester,
  _Store store,
  _AccountAuth auth,
) async {
  addTearDown(auth.events.close);
  await tester.pumpWidget(
    BantayCareApp(auth: auth, cloudFactory: store.repository),
  );
  await tester.pumpAndSettle();
}

Future<void> _cancelAndLogOut(WidgetTester tester) async {
  await _tab(tester, 'Handover');
  await _tap(tester, _canceledEntry);
  await _tap(tester, find.byKey(const ValueKey('cancel-handover-to-cancel')));
  await tester.enterText(
    find.byKey(const ValueKey('cancellation-reason')),
    _reason,
  );
  await _tap(tester, find.byKey(const ValueKey('confirm-cancel-handover')));
  expect(find.text('Handover canceled.'), findsOneWidget);
  await _tap(tester, find.byTooltip('Back'));
  await _tab(tester, 'Care Circle');
  await _tap(tester, find.text('Sign out'));
  expect(find.text('Get started'), findsOneWidget);
  // Allow the prior cancellation snackbar to finish before using the welcome
  // actions. It belongs to the app-level ScaffoldMessenger across auth routes.
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

Future<void> _loginRecipient(WidgetTester tester) async {
  await _tap(tester, find.byKey(const ValueKey('welcome-log-in')));
  await tester.enterText(
    find.byKey(const ValueKey('auth-email')),
    'recipient@example.test',
  );
  await tester.enterText(
    find.byKey(const ValueKey('auth-password')),
    'test-password-123',
  );
  await _tap(tester, find.byKey(const ValueKey('auth-submit')));
}

void main() {
  testWidgets(
    'sender cancels then recipient logs in and opens canceled received history',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = _Store();
      final auth = _AccountAuth()
        ..user = const AuthIdentity(_sender, 'sender@example.test');
      await _start(tester, store, auth);
      final senderSession = _session(tester);
      final senderRepository = store.repositories.single;
      await _cancelAndLogOut(tester);
      expect(senderSession.isLoaded, isFalse);
      expect(senderRepository.subscriptions.single.closed, isTrue);
      await _loginRecipient(tester);
      final recipientSession = _session(tester);
      final recipientRepository = store.repositories.last;
      expect(auth.user!.id, _recipient);
      expect(recipientSession.userId, _recipient);
      expect(recipientSession.circleId, 'circle');
      expect(recipientRepository.reads, ['circle']);
      expect(recipientSession.handoverById('to-cancel').isCanceled, isTrue);
      expect(recipientSession.canAcknowledge('to-cancel'), isFalse);
      expect(recipientSession.pendingTasks, hasLength(1));
      expect(
        find.text('Care notes and handover history, in one place.'),
        findsOneWidget,
      );
      await _tab(tester, 'Handover');
      expect(find.textContaining('Needs your review'), findsNothing);
      expect(find.text('No handovers awaiting your review'), findsOneWidget);
      // Another caregiver's awaiting note stays in history without becoming
      // this recipient's review count. Canceled received history stays reachable.
      expect(_canceledEntry, findsOneWidget);
      expect(_history.hitTestable(), findsOneWidget);
      await tester.tap(_history);
      await tester.pumpAndSettle();
      await _tap(
        tester,
        find.byKey(const ValueKey('handover-history-filter-received')),
      );
      expect(_canceledEntry, findsOneWidget);
      expect(
        find.byKey(const ValueKey('handover-history-acknowledged')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('handover-history-awaiting')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: _canceledEntry,
          matching: find.text('Received by you'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _canceledEntry, matching: find.text('Canceled')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: _canceledEntry,
          matching: find.text('Reason: $_reason'),
        ),
        findsOneWidget,
      );
      final cancellation = recipientSession
          .handoverById('to-cancel')
          .cancellation!;
      expect(
        find.descendant(
          of: _canceledEntry,
          matching: find.text(
            'Canceled by Sender\n${timestampLabel(cancellation.recordedAt)}',
          ),
        ),
        findsOneWidget,
      );
      await _tap(tester, _canceledEntry);
      expect(find.byType(HandoverDetailPage), findsOneWidget);
      expect(find.text('Handover canceled'), findsOneWidget);
      expect(find.text(_reason), findsOneWidget);
      expect(
        find.text(
          'Canceled by Sender\n${timestampLabel(cancellation.recordedAt)}',
        ),
        findsOneWidget,
      );
      expect(find.text('Original note for the recipient.'), findsOneWidget);
      expect(find.text('Original care task'), findsOneWidget);
      expect(find.byKey(const ValueKey('acknowledge-handover')), findsNothing);
      expect(
        find.byKey(const ValueKey('cancel-handover-to-cancel')),
        findsNothing,
      );
      expect(await recipientSession.recordAcknowledgment('to-cancel'), isFalse);
      expect(recipientRepository.acknowledgmentCalls, 0);
      senderRepository.subscriptions.single.onUpdate(
        const CircleUpdate('circle'),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(senderSession.isLoaded, isFalse);
      expect(recipientSession.handoverById('to-cancel').isCanceled, isTrue);
    },
  );

  testWidgets(
    'recipient selects the matching circle and history scope resets on circle change',
    (tester) async {
      final store = _Store(twoCircles: true);
      final auth = _AccountAuth()
        ..user = const AuthIdentity(_sender, 'sender@example.test');
      await _start(tester, store, auth);
      await _cancelAndLogOut(tester);
      await _loginRecipient(tester);
      expect(find.byType(CareShell), findsNothing);
      await _tap(tester, find.text('Other Patient'));
      final otherSession = _session(tester);
      expect(otherSession.circleId, 'other-circle');
      await _tab(tester, 'Handover');
      expect(_canceledEntry, findsNothing);
      await _tap(tester, _history);
      await _tap(
        tester,
        find.byKey(const ValueKey('handover-history-filter-sent')),
      );
      await _tab(tester, 'Care Circle');
      await _tap(tester, find.text('Your care circles'));
      expect(otherSession.isLoaded, isFalse);
      await _tap(tester, find.text('Primary Patient'));
      final primarySession = _session(tester);
      expect(primarySession.circleId, 'circle');
      expect(primarySession.handoverById('to-cancel').isCanceled, isTrue);
      expect(
        primarySession.handovers.any((h) => h.id == 'other-record'),
        isFalse,
      );
      await _tab(tester, 'Handover');
      await _tap(tester, _history);
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const ValueKey('handover-history-filter-all')),
            )
            .selected,
        isTrue,
      );
      await _tap(tester, _canceledEntry);
      expect(find.text('Handover canceled'), findsOneWidget);
      expect(find.byKey(const ValueKey('acknowledge-handover')), findsNothing);
    },
  );

  testWidgets(
    'patient member can read canceled history and filters fit 320dp at 200% text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final store = _Store();
      await store
          .repository(_sender)
          .cancelHandover('circle', 'to-cancel', _reason);
      final auth = _AccountAuth()
        ..user = const AuthIdentity(_patient, 'patient@example.test');
      await _start(tester, store, auth);
      await _tab(tester, 'Handover');
      await _tap(tester, _history);
      final received = find.byKey(
        const ValueKey('handover-history-filter-received'),
      );
      await _tap(tester, received);
      expect(tester.getSize(received).height, greaterThanOrEqualTo(48));
      expect(_canceledEntry, findsNothing);
      expect(find.text('No received handovers'), findsOneWidget);
      await _tap(
        tester,
        find.byKey(const ValueKey('handover-history-filter-all')),
      );
      expect(_canceledEntry, findsOneWidget);
      // At large text the whole tile can be taller than the viewport. Its
      // visible details label is part of the same tappable history entry.
      await _tap(
        tester,
        find.descendant(
          of: _canceledEntry,
          matching: find.text('View handover'),
        ),
      );
      expect(find.text('Canceled'), findsOneWidget);
      expect(find.text(_reason), findsOneWidget);
      expect(find.byKey(const ValueKey('acknowledge-handover')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

class _AccountAuth extends FakeAuthRepository {
  @override
  Future<AuthIdentity> login(String email, String password) async {
    if (email != 'recipient@example.test') {
      throw StateError('Unknown test account');
    }
    user = AuthIdentity(_recipient, email);
    return user!;
  }
}

// Shared server-shaped documents survive repository/account replacement. Reads
// use the production decoder; transport/Auth/server clock are test doubles.
class _Store {
  _Store({bool twoCircles = false}) {
    documents['circle'] = {
      'circle': {'id': 'circle', 'patient_id': _patient, 'about': ''},
      'members': [
        {'id': _patient, 'display_name': 'Primary Patient', 'role': 'patient'},
        {'id': _sender, 'display_name': 'Sender', 'role': 'caregiver'},
        {'id': _recipient, 'display_name': 'Recipient', 'role': 'caregiver'},
      ],
      'tasks': [
        {
          'id': 'task',
          'title': 'Live care task',
          'instructions': '',
          'assigned_to': _recipient,
          'scheduled_at': '2030-01-02T01:00:00Z',
          'completed_at': null,
        },
      ],
      'handovers': [
        _handover(
          'to-cancel',
          '2030-01-02T01:00:00Z',
          'Original note for the recipient.',
        ),
        _handover(
          'awaiting',
          '2030-01-03T01:00:00Z',
          List.filled(
            16,
            'Please review the new care plan and check the pending tasks.',
          ).join('\n'),
          sender: _recipient,
          recipient: _sender,
        ),
        _handover('acknowledged', '2030-01-01T01:00:00Z', 'Prior handover.')
          ..addAll({
            'acknowledged_by': _recipient,
            'acknowledged_at': '2030-01-01T02:00:00Z',
          }),
      ],
      'snapshots': [
        {
          'handover_id': 'to-cancel',
          'task_id': 'task',
          'title': 'Original care task',
          'instructions': 'Keep original instructions.',
          'assigned_to': _recipient,
          'scheduled_at': '2030-01-02T01:00:00Z',
        },
      ],
    };
    if (twoCircles) {
      documents['other-circle'] = {
        'circle': {
          'id': 'other-circle',
          'patient_id': 'other-patient',
          'about': '',
        },
        'members': [
          {
            'id': 'other-patient',
            'display_name': 'Other Patient',
            'role': 'patient',
          },
          {'id': _recipient, 'display_name': 'Recipient', 'role': 'caregiver'},
          {
            'id': 'other-caregiver',
            'display_name': 'Other Caregiver',
            'role': 'caregiver',
          },
        ],
        'tasks': [],
        'handovers': [
          _handover(
            'other-record',
            '2030-01-02T01:00:00Z',
            'Separate circle note.',
            sender: 'other-caregiver',
          ),
        ],
        'snapshots': [],
      };
    }
  }
  final documents = <String, Map<String, dynamic>>{};
  final repositories = <_Repository>[];
  _Repository repository(String userId) {
    final repository = _Repository(this, userId);
    repositories.add(repository);
    return repository;
  }

  static Map<String, dynamic> _handover(
    String id,
    String time,
    String note, {
    String sender = _sender,
    String recipient = _recipient,
  }) => {
    'id': id,
    'sender_id': sender,
    'recipient_id': recipient,
    'sent_at': time,
    'note': note,
    'acknowledged_by': null,
    'acknowledged_at': null,
    'canceled_by': null,
    'canceled_at': null,
    'cancellation_reason': null,
  };
}

class _Repository extends FakeCloudRepository {
  _Repository(this.store, String userId)
    : super(
        userId: userId,
        role: userId == _patient ? 'patient' : 'caregiver',
      ) {
    joined = true;
  }
  final _Store store;
  final reads = <String>[];
  bool _member(Map<String, dynamic> document) =>
      (document['members'] as List).any((m) => m['id'] == userId);
  @override
  Future<List<CircleSummary>> circles() async => [
    for (final entry in store.documents.entries)
      if (_member(entry.value))
        CircleSummary(
          id: entry.key,
          patientName: (entry.value['members'] as List).first['display_name'],
        ),
  ];
  @override
  Future<CircleData> readCircle(String circleId) async {
    final document = store.documents[circleId];
    if (document == null || !_member(document)) {
      throw StateError('Access unavailable');
    }
    reads.add(circleId);
    return data = SupabaseCareRepository.decodeCircle(document);
  }

  @override
  Future<void> cancelHandover(String circleId, String id, String reason) async {
    await readCircle(circleId);
    await super.cancelHandover(circleId, id, reason);
    final cancellation = data.handovers
        .firstWhere((h) => h.id == id)
        .cancellation!;
    final record = (store.documents[circleId]!['handovers'] as List).firstWhere(
      (h) => h['id'] == id,
    ) as Map<String, dynamic>;
    record.addAll({
      'canceled_by': cancellation.caregiverId,
      'canceled_at': cancellation.recordedAt.toUtc().toIso8601String(),
      'cancellation_reason': cancellation.reason,
    });
  }
}
