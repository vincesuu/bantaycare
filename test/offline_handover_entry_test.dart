import 'dart:async';

import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:bantaycare/features/handover/handover_page.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/data/connection_failure.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_authenticated_backend.dart';
import 'helpers/fake_offline_cache.dart';

class _OfflineCloud extends FakeCloudRepository {
  _OfflineCloud({super.userId, super.role});
  bool offline = false;
  Completer<CircleData>? readGate;

  @override
  Future<AccountProfile> profile() async {
    if (offline) throw const CloudConnectionFailure();
    return super.profile();
  }

  @override
  Future<List<CircleSummary>> circles() async {
    if (offline) throw const CloudConnectionFailure();
    return super.circles();
  }

  @override
  Future<CircleData> readCircle(String circleId) async {
    if (readGate != null) {
      readCount++;
      return readGate!.future;
    }
    if (offline) {
      readCount++;
      throw const CloudConnectionFailure();
    }
    return super.readCircle(circleId);
  }
}

const _entry = ValueKey('create-handover');
const _note = ValueKey('handover-note');
const _review = ValueKey('submit-handover');

Future<void> tap(
  WidgetTester tester,
  Finder finder, {
  bool busy = false,
}) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  if (busy) {
    // A real offline request can remain pending until its 15-second timeout.
    // Do not hide that state by waiting for all network/loading work to settle.
    await tester.pump(const Duration(milliseconds: 400));
  } else {
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'caregiver login, online refresh, pending offline read, draft save and restart',
    (tester) async {
      var now = DateTime.utc(2030, 1, 2, 12);
      final auth = FakeAuthRepository();
      addTearDown(auth.events.close);
      final cloud = _OfflineCloud()..joined = true;
      final cache = FakeOfflineCache();
      Widget app(String key) => BantayCareApp(
        key: ValueKey(key),
        auth: auth,
        cloudFactory: (_) => cloud,
        offlineCache: cache,
        clock: () => now,
      );

      await tester.pumpWidget(app('login'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Log in'));
      await tester.enterText(
        find.byKey(const ValueKey('auth-email')),
        'caregiver@example.test',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth-password')),
        'fictional-password-123',
      );
      await tap(tester, find.byKey(const ValueKey('auth-submit')));
      expect(auth.user!.id, 'caregiver');
      expect(cache.entries['circle']!.userId, 'caregiver');
      now = now.add(const Duration(minutes: 1));
      final reads = cloud.readCount;
      await tap(tester, find.byTooltip('Refresh care data'));
      expect(cloud.readCount, greaterThan(reads));
      expect(cache.entries['circle']!.verifiedAt, now);

      cloud.offline = true;
      final pending = Completer<CircleData>();
      cloud.readGate = pending;
      cloud.subscriptions.single.onConnection(CircleConnection.disconnected);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      await tap(tester, find.text('Handover').last, busy: true);
      final session = tester
          .widget<HandoverPage>(find.byType(HandoverPage))
          .session;
      expect(session.isLoading, isTrue);
      expect(session.isReadOnly, isTrue);
      expect(session.canEditHandoverDraft, isTrue);
      expect(session.canComposeHandover, isTrue);
      expect(
        tester.widget<FilledButton>(find.byKey(_entry)).onPressed,
        isNotNull,
      );
      expect(find.text('Write draft'), findsOneWidget);
      await tap(tester, find.byKey(_entry), busy: true);
      expect(find.text('Draft — not sent'), findsOneWidget);
      expect(tester.widget<TextFormField>(find.byKey(_note)).enabled, isTrue);
      expect(
        tester.widget<FilledButton>(find.byKey(_review)).onPressed,
        isNull,
      );
      await tester.enterText(find.byKey(_note), 'Saved while disconnected.');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(cache.drafts['circle']!.note, 'Saved while disconnected.');
      expect(cache.entries['circle']!.verifiedAt, now);
      expect(session.canCompleteTasks, isFalse);
      expect(session.canDeleteTask('task'), isFalse);
      expect(session.canCancelHandover('handover'), isFalse);
      expect(session.canAcknowledge('handover'), isFalse);
      await tap(tester, find.text('Save and close'), busy: true);
      expect(find.text('Continue draft'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byKey(_entry)).onPressed,
        isNotNull,
      );
      cloud.readGate = null;
      pending.completeError(const CloudConnectionFailure());
      await tester.pumpAndSettle();
      expect(session.isOffline, isTrue);
      expect(cloud.handoverCalls, 0);
      expect(cloud.completionCalls, 0);

      await tester.pumpWidget(const SizedBox());
      auth.failure = const CloudConnectionFailure();
      await tester.pumpWidget(app('reopened-offline'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Handover').last);
      expect(find.text('Continue draft'), findsOneWidget);
      await tap(tester, find.byKey(_entry));
      expect(
        tester.widget<TextFormField>(find.byKey(_note)).controller!.text,
        'Saved while disconnected.',
      );
      expect(
        tester.widget<FilledButton>(find.byKey(_review)).onPressed,
        isNull,
      );
      expect(cloud.handoverCalls, 0);
      expect(find.textContaining('Draft saved on this device'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('patient cannot open a local draft during an offline refresh', (
    tester,
  ) async {
    final auth = FakeAuthRepository()
      ..user = const AuthIdentity('patient', 'patient@example.test');
    addTearDown(auth.events.close);
    final cloud = _OfflineCloud(userId: 'patient', role: 'patient')
      ..joined = true;
    final cache = FakeOfflineCache();
    await tester.pumpWidget(
      BantayCareApp(
        auth: auth,
        cloudFactory: (_) => cloud,
        offlineCache: cache,
        clock: () => DateTime.utc(2030, 1, 2, 12),
      ),
    );
    await tester.pumpAndSettle();
    cloud.offline = true;
    final pending = Completer<CircleData>();
    cloud.readGate = pending;
    cloud.subscriptions.single.onConnection(CircleConnection.disconnected);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    await tap(tester, find.text('Handover').last, busy: true);
    final session = tester
        .widget<HandoverPage>(find.byType(HandoverPage))
        .session;
    expect(session.isReadOnly, isTrue);
    expect(session.canEditHandoverDraft, isFalse);
    expect(tester.widget<FilledButton>(find.byKey(_entry)).onPressed, isNull);
    expect(find.byKey(_note), findsNothing);
    expect(cache.drafts, isEmpty);
    cloud.readGate = null;
    pending.completeError(const CloudConnectionFailure());
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });
}
