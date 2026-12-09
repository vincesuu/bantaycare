import 'package:bantaycare/shared/widgets/care_composition.dart';

import 'dart:async';

import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/app/care_shell.dart';
import 'package:bantaycare/features/auth/auth_controller.dart';
import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/data/connection_failure.dart';
import 'package:bantaycare/shared/data/offline_care_cache.dart';
import 'package:bantaycare/shared/models/handover_draft.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_authenticated_backend.dart';
import 'helpers/fake_offline_cache.dart';

class _Repository extends FakeCloudRepository {
  Object? readFailure;
  bool removeRecipientOnSend = false;
  bool removeSenderOnSend = false;
  bool loseAuthOnSend = false;
  bool loseResponse = false;
  bool failConfirmation = false;
  @override
  Future<CircleData> readCircle(String circleId) async {
    if (readFailure != null) throw readFailure!;
    return super.readCircle(circleId);
  }

  @override
  Future<String> sendHandover(
    String circleId,
    String recipientId,
    String note,
  ) async {
    if (removeRecipientOnSend || removeSenderOnSend || loseAuthOnSend) {
      handoverCalls++;
      if (removeRecipientOnSend) data = withoutRecipient(data);
      if (removeSenderOnSend || loseAuthOnSend) {
        readFailure = CloudAccessFailure(
          'Test denied sender access',
          authentication: loseAuthOnSend,
        );
      }
      throw const CloudAccessFailure(
        'Test server rejected handover permissions',
      );
    }
    final id = await super.sendHandover(circleId, recipientId, note);
    if (failConfirmation) readFailure = const CloudConnectionFailure();
    if (loseResponse) throw TimeoutException('Test lost response');
    return id;
  }
}

void main() {
  late FakeOfflineCache cache;
  late _Repository repository;
  late DateTime now;
  CloudCareSession state({
    String userId = 'caregiver',
    String circleId = 'circle',
    bool mobile = true,
  }) {
    final session = CloudCareSession(
      repository: repository,
      userId: userId,
      circleId: circleId,
      cache: mobile ? cache : const NoOfflineCareCache(),
      clock: () => now,
    );
    addTearDown(session.dispose);
    return session;
  }

  Future<CloudCareSession> loaded() async {
    final session = state();
    await session.load();
    return session;
  }

  Future<void> compose(CloudCareSession session) async {
    session.updateHandoverDraft('Please review care.', 'recipient');
    expect(await session.flushHandoverDraft(), isTrue);
  }

  Future<void> show(WidgetTester tester, CloudCareSession session) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: CareShell(session: session),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(CareFloatingNavigation),
        matching: find.text('Handover'),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const ValueKey('create-handover')));
  }

  setUp(() async {
    now = DateTime.utc(2030, 1, 2, 12);
    cache = FakeOfflineCache();
    await cache.bindUser('caregiver');
    repository = _Repository()..joined = true;
  });

  testWidgets(
    'autosave coalesces edits, optional recipient and offline restart restore',
    (tester) async {
      final session = await loaded();
      session.updateHandoverDraft('First', null);
      session.updateHandoverDraft('Latest local note', null);
      expect(session.hasUnsavedDraft, isTrue);
      expect(cache.drafts, isEmpty);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(session.hasUnsavedDraft, isFalse);
      expect(cache.drafts['circle']!.note, 'Latest local note');
      session.dispose();
      repository.readFailure = const CloudConnectionFailure();
      final restarted = await loaded();
      expect(restarted.isOffline, isTrue);
      expect(restarted.canEditHandoverDraft, isTrue);
      expect(restarted.handoverDraft!.recipientId, isNull);
      expect(restarted.handoverDraft!.note, 'Latest local note');
      restarted.updateHandoverDraft('Edited offline', 'recipient');
      expect(await restarted.flushHandoverDraft(), isTrue);
      expect(repository.handoverCalls, 0);
      expect(restarted.tasks.single.title, 'A care task');
      restarted.dispose();
    },
  );

  test('web and patient accounts cannot persist offline drafts', () async {
    final web = state(mobile: false);
    await web.load();
    expect(web.supportsHandoverDrafts, isFalse);
    web.updateHandoverDraft('Never cached on web', null);
    expect(cache.drafts, isEmpty);
    final patient = state(userId: 'patient');
    await patient.load();
    expect(patient.canComposeHandover, isFalse);
    patient.updateHandoverDraft('Not a caregiver', null);
    expect(cache.drafts, isEmpty);
  });

  test(
    'failed autosave retains previous saved text and allows explicit retry',
    () async {
      final session = await loaded();
      await compose(session);
      cache.failDraftSave = true;
      session.updateHandoverDraft('Unsaved latest text', null);
      expect(await session.flushHandoverDraft(), isFalse);
      expect(session.draftError, contains('could not be saved'));
      expect(session.hasUnsavedDraft, isTrue);
      expect(cache.drafts['circle']!.note, 'Please review care.');
      cache.failDraftSave = false;
      expect(await session.flushHandoverDraft(), isTrue);
      expect(cache.drafts['circle']!.note, 'Unsaved latest text');
      expect(session.draftError, isNull);
    },
  );

  test('unreadable draft is not overwritten by loading or typing', () async {
    var session = await loaded();
    await compose(session);
    session.dispose();
    cache.failDraftRead = true;
    session = await loaded();
    expect(session.handoverDraftLoaded, isFalse);
    expect(session.draftError, contains('could not be restored'));
    session.updateHandoverDraft('Must not replace saved data', null);
    expect(cache.drafts['circle']!.note, 'Please review care.');
    cache.failDraftRead = false;
    await session.loadHandoverDraft();
    expect(session.handoverDraft!.note, 'Please review care.');
  });

  testWidgets(
    'revocation invalidates delayed autosave and preserves other circles',
    (tester) async {
      final session = await loaded();
      await compose(session);
      await cache.save(
        CachedCircle(
          userId: 'caregiver',
          circleId: 'other',
          verifiedAt: now,
          data: repository.data,
        ),
      );
      final other = HandoverDraft(
        userId: 'caregiver',
        circleId: 'other',
        note: 'Other circle draft',
        updatedAt: now,
      );
      await cache.saveDraft(other, now: now);
      session.updateHandoverDraft('Queued edit', null);
      repository.subscriptions.single.onUpdate(
        const CircleUpdate('circle', membershipRevoked: true),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(session.handoverDraft, isNull);
      expect(cache.drafts.keys, ['other']);
      expect(cache.drafts['other']!.note, 'Other circle draft');
      expect(cache.entries.keys, ['other']);
      expect(session.isLoaded, isFalse);
    },
  );

  testWidgets(
    'expiry blocks editing and does not extend verification on draft saves',
    (tester) async {
      final session = await loaded();
      await compose(session);
      final verified = cache.entries['circle']!.verifiedAt;
      repository.readFailure = const CloudConnectionFailure();
      await session.load();
      now = now.add(const Duration(hours: 23));
      session.updateHandoverDraft('Offline later', null);
      expect(await session.flushHandoverDraft(), isTrue);
      expect(cache.entries['circle']!.verifiedAt, verified);
      now = now.add(const Duration(hours: 1));
      await tester.pump(const Duration(hours: 24));
      expect(session.canEditHandoverDraft, isFalse);
      expect(session.handoverDraft, isNull);
      session.updateHandoverDraft('Expired edit', null);
      expect(cache.drafts['circle']!.note, 'Offline later');
    },
  );

  test('draft access needs fresh verification after 24 hours, even in an idle online session', () async {
    final session = await loaded();
    await compose(session);
    now = now.add(const Duration(hours: 24));
    expect(session.canEditHandoverDraft, isFalse);
    expect(session.canComposeHandover, isFalse);
    expect(session.handoverDraft, isNull);
    session.updateHandoverDraft('Expired edit', null);
    expect(cache.drafts['circle']!.note, 'Please review care.');
    await session.load();
    expect(session.canEditHandoverDraft, isTrue);
    expect(session.handoverDraft!.note, 'Please review care.');
  });

  test(
    'transient server errors hide care without replacing unsaved draft text',
    () async {
      final session = await loaded();
      await compose(session);
      session.updateHandoverDraft('Latest private text', null);
      repository.readFailure = StateError('Test HTTP server failure');
      await session.load();
      expect(session.isLoaded, isFalse);
      expect(session.handoverDraft, isNull);
      expect(session.hasUnsavedDraft, isTrue);
      repository.readFailure = null;
      await session.load();
      expect(session.handoverDraft!.note, 'Latest private text');
      expect(await session.flushHandoverDraft(), isTrue);
      expect(cache.drafts['circle']!.note, 'Latest private text');
    },
  );

  test('logout and account changes clear all draft scopes', () async {
    final session = await loaded();
    await compose(session);
    final auth = FakeAuthRepository()
      ..user = const AuthIdentity('caregiver', 'test@example.test');
    final controller = AuthController(auth, cache: cache, clock: () => now);
    addTearDown(controller.dispose);
    addTearDown(auth.events.close);
    await controller.start();
    auth.emit(const AuthIdentity('recipient', 'other@example.test'));
    expect(cache.drafts, isEmpty);
    await cache.bindUser('caregiver');
    await session.load();
    session.updateHandoverDraft('Before logout', null);
    await session.flushHandoverDraft();
    await controller.logout();
    expect(cache.drafts, isEmpty);
  });

  test(
    'fresh reads reject an invalid recipient without sending or clearing draft',
    () async {
      final session = await loaded();
      await compose(session);
      final review = await session.reviewHandover(
        note: 'Please review care.',
        recipientId: 'recipient',
      );
      repository.data = withoutRecipient(repository.data);
      expect(await session.sendReviewedHandover(review!), isNull);
      expect(repository.handoverCalls, 0);
      expect(session.draftError, isNull);
      expect(cache.drafts['circle']!.recipientId, 'recipient');
      expect(session.saveError, contains('current caregiver'));
    },
  );

  test(
    'changed pending tasks require another review and preserve the draft',
    () async {
      final session = await loaded();
      await compose(session);
      final review = await session.reviewHandover(
        note: 'Please review care.',
        recipientId: 'recipient',
      );
      repository.data = CircleData(
        patient: repository.data.patient,
        members: repository.data.members,
        tasks: [],
        handovers: repository.data.handovers,
      );
      expect(await session.sendReviewedHandover(review!), isNull);
      expect(session.saveError, contains('Pending tasks changed'));
      expect(repository.handoverCalls, 0);
      expect(cache.drafts, isNotEmpty);
    },
  );

  test('recipient removed during send retains draft after online membership recheck', () async {
    final session = await loaded();
    await compose(session);
    final review = await session.reviewHandover(
      note: 'Please review care.',
      recipientId: 'recipient',
    );
    repository.removeRecipientOnSend = true;
    expect(await session.sendReviewedHandover(review!), isNull);
    expect(repository.handoverCalls, 1);
    expect(session.isLoaded, isTrue);
    expect(session.isCircleMember('caregiver'), isTrue);
    expect(session.isCircleMember('recipient'), isFalse);
    expect(cache.drafts['circle']!.note, 'Please review care.');
    expect(cache.drafts['circle']!.checkHistoryBeforeRetry, isTrue);
  });

  test('sender removed during send purges draft after failed online membership recheck', () async {
    final session = await loaded();
    await compose(session);
    final review = await session.reviewHandover(
      note: 'Please review care.',
      recipientId: 'recipient',
    );
    repository.removeSenderOnSend = true;
    expect(await session.sendReviewedHandover(review!), isNull);
    expect(repository.handoverCalls, 1);
    expect(session.isLoaded, isFalse);
    expect(cache.drafts, isEmpty);
    expect(session.handoverDraft, isNull);
  });

  test(
    'confirmed send clears only its draft and retains server snapshot rules',
    () async {
      final session = await loaded();
      await compose(session);
      final review = await session.reviewHandover(
        note: 'Please review care.',
        recipientId: 'recipient',
      );
      final reads = repository.readCount;
      final id = await session.sendReviewedHandover(review!);
      expect(repository.readCount, greaterThan(reads));
      expect(id, 'server-handover-1');
      expect(session.handoverById(id!).pendingTaskSnapshot!.single.id, 'task');
      expect(cache.drafts, isEmpty);
      expect(session.handoverDraft, isNull);
      expect(session.tasks.single.isComplete, isFalse);
    },
  );

  test(
    'Auth denial during send recheck clears drafts in every user circle',
    () async {
      final session = await loaded();
      await compose(session);
      await cache.save(
        CachedCircle(
          userId: 'caregiver',
          circleId: 'other',
          verifiedAt: now,
          data: repository.data,
        ),
      );
      await cache.saveDraft(
        HandoverDraft(
          userId: 'caregiver',
          circleId: 'other',
          note: 'Other private draft',
          updatedAt: now,
        ),
        now: now,
      );
      final review = await session.reviewHandover(
        note: 'Please review care.',
        recipientId: 'recipient',
      );
      repository.loseAuthOnSend = true;
      expect(await session.sendReviewedHandover(review!), isNull);
      expect(session.isLoaded, isFalse);
      expect(cache.drafts, isEmpty);
      expect(cache.entries, isEmpty);
    },
  );

  for (final outcome in ['failure', 'lost', 'confirmation']) {
    test(
      '$outcome send keeps the draft and a durable check-history warning',
      () async {
        final session = await loaded();
        await compose(session);
        final review = await session.reviewHandover(
          note: 'Please review care.',
          recipientId: 'recipient',
        );
        repository.failWrite = outcome == 'failure';
        repository.loseResponse = outcome == 'lost';
        repository.failConfirmation = outcome == 'confirmation';
        expect(await session.sendReviewedHandover(review!), isNull);
        expect(cache.drafts['circle']!.note, 'Please review care.');
        expect(cache.drafts['circle']!.checkHistoryBeforeRetry, isTrue);
        expect(repository.handoverCalls, 1);
        expect(await session.sendReviewedHandover(review), isNull);
        expect(repository.handoverCalls, 1);
        session.dispose();
        repository.failWrite = repository.loseResponse =
            repository.failConfirmation = false;
        repository.readFailure = null;
        final restarted = await loaded();
        expect(restarted.handoverDraft!.checkHistoryBeforeRetry, isTrue);
        expect(
          repository.handoverCalls,
          1,
        ); // Reconnect never sends or clears drafts.
      },
    );
  }

  test('failed draft save blocks send; failed cleanup honestly retains a confirmed draft', () async {
    final session = await loaded();
    await compose(session);
    var review = await session.reviewHandover(
      note: 'Please review care.',
      recipientId: 'recipient',
    );
    cache.failDraftSave = true;
    expect(await session.sendReviewedHandover(review!), isNull);
    expect(repository.handoverCalls, 0);
    cache.failDraftSave = false;
    expect(await session.flushHandoverDraft(), isTrue);
    review = await session.reviewHandover(
      note: 'Please review care.',
      recipientId: 'recipient',
    );
    cache.failDraftDelete = true;
    expect(await session.sendReviewedHandover(review!), 'server-handover-1');
    expect(session.draftError, contains('was sent'));
    expect(cache.drafts, isNotEmpty);
    expect(repository.handoverCalls, 1);
  });

  testWidgets(
    'real navigation edits offline draft, restores and confirms discard',
    (tester) async {
      final session = await loaded();
      repository.readFailure = const CloudConnectionFailure();
      await show(tester, session);
      expect(find.text('Draft — not sent'), findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('handover-note')))
            .enabled,
        isTrue,
      );
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('submit-handover')))
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byKey(const ValueKey('handover-note')),
        'Offline draft only',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.textContaining('Draft saved on this device'), findsOneWidget);
      await tap(tester, find.text('Save and close'));
      expect(repository.handoverCalls, 0);
      await tap(tester, find.byKey(const ValueKey('create-handover')));
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('handover-note')))
            .controller!
            .text,
        'Offline draft only',
      );
      await tap(tester, find.byKey(const ValueKey('discard-handover-draft')));
      await tap(tester, find.text('Keep draft'));
      expect(cache.drafts, isNotEmpty);
      await tap(tester, find.byKey(const ValueKey('discard-handover-draft')));
      await tap(tester, find.byKey(const ValueKey('confirm-discard-draft')));
      expect(cache.drafts, isEmpty);
      expect(find.byKey(const ValueKey('handover-note')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      session.dispose();
    },
  );

  testWidgets(
    'online review shows real tasks and only explicit send clears draft',
    (tester) async {
      final session = await loaded();
      await compose(session);
      await show(tester, session);
      await tap(tester, find.byKey(const ValueKey('submit-handover')));
      expect(find.text('Current pending tasks (1)'), findsOneWidget);
      expect(find.text('A care task'), findsOneWidget);
      expect(
        find.textContaining('server captures the final immutable snapshot'),
        findsOneWidget,
      );
      expect(repository.handoverCalls, 0);
      await tap(tester, find.text('Back to edit'));
      expect(cache.drafts, isNotEmpty);
      await tap(tester, find.byKey(const ValueKey('submit-handover')));
      await tap(tester, find.byKey(const ValueKey('send-reviewed-handover')));
      expect(find.text('Handover details'), findsOneWidget);
      expect(repository.handoverCalls, 1);
      expect(cache.drafts, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'unavailable saved recipient requires replacement; failed saves show retry',
    (tester) async {
      final session = await loaded();
      await compose(session);
      repository.data = withoutRecipient(repository.data);
      await show(tester, session);
      expect(
        find.textContaining('Saved recipient is unavailable'),
        findsOneWidget,
      );
      await tap(tester, find.byKey(const ValueKey('submit-handover')));
      expect(
        find.text('Choose a different receiving caregiver.'),
        findsOneWidget,
      );
      cache.failDraftSave = true;
      await tester.enterText(
        find.byKey(const ValueKey('handover-note')),
        'Unsaved edit',
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('retry-draft-save')), findsOneWidget);
      cache.failDraftSave = false;
      await tap(tester, find.byKey(const ValueKey('retry-draft-save')));
      expect(cache.drafts['circle']!.note, 'Unsaved edit');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('offline draft editor fits 320dp and large text with keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final session = await loaded();
    await compose(session);
    repository.readFailure = const CloudConnectionFailure();
    await show(tester, session);
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byKey(const ValueKey('submit-handover'))).height,
      greaterThanOrEqualTo(48),
    );
    await tester.pumpWidget(const SizedBox());
    session.dispose();
  });

  test(
    'confirmed access denial purges draft instead of restoring cached access',
    () async {
      final session = await loaded();
      await compose(session);
      final review = await session.reviewHandover(
        note: 'Please review care.',
        recipientId: 'recipient',
      );
      repository.readFailure = const CloudAccessFailure(
        'Test removed membership',
      );
      expect(await session.sendReviewedHandover(review!), isNull);
      expect(session.isLoaded, isFalse);
      expect(session.handoverDraft, isNull);
      expect(cache.drafts, isEmpty);
      expect(repository.handoverCalls, 0);
    },
  );

  test('competing send taps cannot submit the same review twice', () async {
    final session = await loaded();
    await compose(session);
    final review = await session.reviewHandover(
      note: 'Please review care.',
      recipientId: 'recipient',
    );
    final sending = session.sendReviewedHandover(review!);
    final competing = session.sendReviewedHandover(review);
    expect(await competing, isNull);
    expect(await sending, 'server-handover-1');
    expect(repository.handoverCalls, 1);
  });
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

CircleData withoutRecipient(CircleData data) => CircleData(
  patient: data.patient,
  members: data.members.where((m) => m.id != 'recipient').toList(),
  identities: data.members,
  tasks: data.tasks,
  handovers: data.handovers,
);
