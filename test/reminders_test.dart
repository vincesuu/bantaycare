import 'dart:async';

import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:bantaycare/features/reminders/reminder_aware_cache.dart';
import 'package:bantaycare/features/reminders/reminder_controller.dart';
import 'package:bantaycare/features/reminders/reminder_models.dart';
import 'package:bantaycare/features/reminders/reminders_page.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/data/connection_failure.dart';
import 'package:bantaycare/shared/data/offline_care_cache.dart';
import 'package:bantaycare/shared/models/care_models.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'helpers/fake_authenticated_backend.dart';
import 'helpers/fake_offline_cache.dart';
import 'helpers/fake_reminder_repository.dart';

class _Cloud extends FakeCloudRepository {
  Object? failure;
  @override
  Future<CircleData> readCircle(String circleId) async {
    if (failure != null) throw failure!;
    return super.readCircle(circleId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late DateTime now;
  late FakeOfflineCache cache;
  late FakeReminderRepository repository;
  late ReminderController controller;
  late ReminderAwareCache observed;
  CareTask task(
    String id, {
    DateTime? due,
    String? assigned = 'caregiver',
    bool complete = false,
  }) => CareTask(
    id: id,
    title: 'Private task $id',
    details: 'Private instructions',
    scheduledAt: due ?? now.add(const Duration(hours: 1)),
    assignedCaregiverId: assigned,
    completion: complete
        ? CareRecord(caregiverId: 'caregiver', recordedAt: now)
        : null,
  );
  CachedCircle entry(
    List<CareTask> tasks, {
    String circle = 'circle',
    String user = 'caregiver',
    DateTime? verified,
    bool patient = false,
  }) => CachedCircle(
    userId: user,
    circleId: circle,
    verifiedAt: verified ?? now,
    data: CircleData(
      patient: const Patient(
        id: 'patient',
        name: 'Private patient',
        about: 'Private care note',
      ),
      members: [
        const Caregiver(
          id: 'patient',
          name: 'Private patient',
          role: 'patient',
        ),
        if (!patient)
          Caregiver(id: user, name: 'Test Caregiver', role: 'caregiver'),
      ],
      tasks: tasks,
      handovers: [],
    ),
  );
  ReminderTarget target({
    String user = 'caregiver',
    String circle = 'circle',
    String id = 'task',
  }) => ReminderTarget(
    userId: user,
    circleId: circle,
    taskId: id,
    dueAt: now.add(const Duration(hours: 1)),
    expiresAt: now.add(CachedCircle.lifetime),
    zone: 'Asia/Manila',
  );
  Future<void> start({bool enabled = true, bool patient = false}) async {
    await cache.bindUser(patient ? 'patient' : 'caregiver');
    await cache.save(
      entry(
        [task('task')],
        user: patient ? 'patient' : 'caregiver',
        patient: patient,
      ),
    );
    repository.preferenceUser = patient ? 'patient' : 'caregiver';
    repository.preferenceEnabled = enabled;
    await observed.bindUser(patient ? 'patient' : 'caregiver');
  }

  setUp(() {
    now = DateTime.utc(2030, 1, 2, 12);
    cache = FakeOfflineCache();
    repository = FakeReminderRepository();
    controller = ReminderController(
      cache: cache,
      repository: repository,
      clock: () => now,
    );
    observed = ReminderAwareCache(cache, controller);
    addTearDown(controller.dispose);
  });

  test(
    'plans only own unfinished strictly future tasks before verified expiry',
    () {
      final saved = entry([
        task('past', due: now.subtract(const Duration(seconds: 1))),
        task('now', due: now),
        task('future', due: now.add(const Duration(seconds: 1))),
        task('complete', complete: true),
        task('other', assigned: 'other'),
        task('unassigned', assigned: null),
        task('expiry', due: now.add(CachedCircle.lifetime)),
        task('later', due: now.add(const Duration(days: 2))),
      ]);
      final plan = planReminders(
        userId: 'caregiver',
        circles: [saved],
        now: now,
        zone: 'Asia/Manila',
      );
      expect(plan.map((r) => r.target.taskId), ['future']);
      expect(plan.single.target.dueAt.isUtc, isTrue);
      expect(plan.single.target.payload, isNot(contains('Private')));
      expect(ScheduledReminder.body, isNot(contains('Private')));
    },
  );
  test('patient, wrong user, removed membership, expired and future verification are excluded', () {
    for (final saved in [
      entry([task('task')], user: 'other'),
      entry([task('task')], verified: now.subtract(CachedCircle.lifetime)),
      entry([task('task')], verified: now.add(const Duration(seconds: 1))),
      entry([task('task')], user: 'patient', patient: true),
    ]) {
      expect(
        planReminders(
          userId: 'caregiver',
          circles: [saved],
          now: now,
          zone: 'UTC',
        ),
        isEmpty,
      );
    }
  });
  test(
    'same task IDs in different circles get distinct stable notification IDs',
    () {
      final circles = [
        entry([task('task')]),
        entry([task('task')], circle: 'other'),
      ];
      final plan = planReminders(
        userId: 'caregiver',
        circles: circles,
        now: now,
        zone: 'UTC',
      );
      expect(plan.map((r) => r.id).toSet(), hasLength(2));
      expect(
        plan.map((r) => r.id),
        planReminders(
          userId: 'caregiver',
          circles: circles.reversed.toList(),
          now: now,
          zone: 'UTC',
        ).map((r) => r.id),
      );
    },
  );
  test('platform limit selects the nearest 60 with deterministic ties', () {
    final saved = entry([
      for (var i = 65; i >= 1; i--)
        task('$i', due: now.add(Duration(minutes: i))),
    ]);
    final plan = planReminders(
      userId: 'caregiver',
      circles: [saved],
      now: now,
      zone: 'UTC',
    );
    expect(plan, hasLength(60));
    expect(plan.first.target.taskId, '1');
    expect(plan.last.target.taskId, '60');
  });
  test(
    'DST repeated hour preserves distinct UTC instants and timezone offsets',
    () {
      tz_data.initializeTimeZones();
      now = DateTime.utc(2030, 11, 3, 0);
      final plan = planReminders(
        userId: 'caregiver',
        circles: [
          entry([
            task('first', due: DateTime.utc(2030, 11, 3, 5, 30)),
            task('second', due: DateTime.utc(2030, 11, 3, 6, 30)),
          ]),
        ],
        now: now,
        zone: 'America/New_York',
      );
      final first = tz.TZDateTime.from(
        plan.first.target.dueAt,
        tz.getLocation(plan.first.target.zone),
      );
      final second = tz.TZDateTime.from(
        plan.last.target.dueAt,
        tz.getLocation(plan.last.target.zone),
      );
      expect(first.hour, 1);
      expect(second.hour, 1);
      expect(first.timeZoneOffset, const Duration(hours: -4));
      expect(second.timeZoneOffset, const Duration(hours: -5));
      expect(second.difference(first), const Duration(hours: 1));
    },
  );
  test(
    'successful sync schedules and repeated sync does not duplicate',
    () async {
      await start();
      expect(repository.scheduled, hasLength(1));
      final calls = repository.scheduleCalls;
      await observed.save(entry([task('task')]));
      await controller.reconcile();
      expect(repository.scheduleCalls, calls);
      expect(repository.requests, 0);
    },
  );
  for (final action in ['edit', 'complete', 'delete', 'reassign']) {
    test(
      '$action sync replaces or cancels the original task reminder',
      () async {
        await start();
        final originalId = repository.scheduled.keys.single;
        await observed.save(
          entry(switch (action) {
            'edit' => [task('task', due: now.add(const Duration(hours: 2)))],
            'complete' => [task('task', complete: true)],
            'reassign' => [task('task', assigned: 'other')],
            _ => [],
          }),
        );
        expect(repository.canceled, contains(originalId));
        if (action == 'edit') {
          expect(repository.scheduled.keys.single, originalId);
          expect(
            repository.scheduled.values.single.target.dueAt,
            now.add(const Duration(hours: 2)),
          );
        } else {
          expect(repository.scheduled, isEmpty);
        }
      },
    );
  }
  test(
    'confirmed removal cancels only that circle and preserves other circles',
    () async {
      await start();
      await observed.save(entry([task('task')], circle: 'other'));
      expect(repository.scheduled, hasLength(2));
      await observed.removeCircle('caregiver', 'circle');
      expect(repository.scheduled.values.single.target.circleId, 'other');
      expect(cache.entries.keys, ['other']);
    },
  );
  test(
    'logout and account changes cancel old reminders and discard old opt-in',
    () async {
      await start();
      await observed.bindUser(null);
      expect(repository.scheduled, isEmpty);
      expect(repository.preferenceEnabled, isFalse);
      expect(cache.entries, isEmpty);
      await observed.bindUser('second');
      expect(controller.enabled, isFalse);
      repository.onTap!(target().payload);
      expect(controller.takeTap(), isNull);
      expect(controller.navigationMessage, contains('current account'));
    },
  );
  test(
    'confirmed Auth denial clears every circle reminder through cache cleanup',
    () async {
      await start();
      await observed.save(entry([task('task')], circle: 'other'));
      final cloud = _Cloud()..joined = true;
      final session = CloudCareSession(
        repository: cloud,
        userId: 'caregiver',
        circleId: 'circle',
        cache: observed,
        clock: () => now,
      );
      addTearDown(session.dispose);
      await session.load();
      cloud.failure = const CloudAccessFailure(
        'Test unauthorized',
        authentication: true,
      );
      await session.load();
      expect(repository.scheduled, isEmpty);
      expect(cache.entries, isEmpty);
      expect(session.isLoaded, isFalse);
    },
  );
  testWidgets(
    'expiry cancels without a user tap and never schedules catch-up floods',
    (tester) async {
      await start();
      now = now.add(CachedCircle.lifetime);
      await tester.pump(CachedCircle.lifetime);
      await tester.pump();
      expect(repository.scheduled, isEmpty);
      expect(controller.canEnable, isFalse);
      expect(cache.entries, isNotEmpty);
      controller.dispose();
    },
  );
  test(
    'restart opt-in restores future schedule but drops past-due notifications',
    () async {
      await start();
      controller.dispose();
      now = now.add(const Duration(hours: 2));
      final restarted = ReminderController(
        cache: cache,
        repository: repository,
        clock: () => now,
      );
      addTearDown(restarted.dispose);
      final reopened = ReminderAwareCache(cache, restarted);
      await reopened.bindUser('caregiver');
      expect(restarted.enabled, isTrue);
      expect(repository.scheduled, isEmpty);
    },
  );
  test(
    'timezone changes reconcile payloads while preserving UTC due time',
    () async {
      await start();
      final original = repository.scheduled.values.single;
      repository.zone = 'America/New_York';
      await controller.reconcile();
      final updated = repository.scheduled.values.single;
      expect(updated.id, original.id);
      expect(updated.target.dueAt, original.target.dueAt);
      expect(updated.target.zone, 'America/New_York');
      expect(repository.canceled, contains(original.id));
    },
  );
  test(
    'schedule and preference failures remain visible and can be retried',
    () async {
      repository.failSchedule = true;
      await start();
      expect(controller.error, contains('could not be updated'));
      expect(repository.scheduled, isEmpty);
      repository.failSchedule = false;
      await controller.retry();
      expect(controller.error, isNull);
      expect(repository.scheduled, hasLength(1));
      repository.failPreference = true;
      expect(await controller.setEnabled(false), isFalse);
      expect(controller.error, isNotNull);
      repository.failPreference = false;
      expect(await controller.setEnabled(false), isTrue);
      expect(repository.scheduled, isEmpty);
    },
  );
  test(
    'cache read failure cancels conservatively without clearing care data',
    () async {
      await start();
      cache.failRead = true;
      await controller.reconcile();
      expect(repository.scheduled, isEmpty);
      expect(controller.error, isNotNull);
      expect(cache.entries, isNotEmpty);
    },
  );
  test('patient cannot enable notifications even via the controller', () async {
    await start(enabled: false, patient: true);
    expect(await controller.setEnabled(true), isFalse);
    expect(repository.requests, 0);
    expect(repository.scheduled, isEmpty);
  });
  test(
    'account change during native scheduling cancels its late result',
    () async {
      await start(enabled: false);
      repository.scheduleGate = Completer<void>();
      final enabling = controller.setEnabled(true);
      while (repository.scheduleCalls == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      final switching = observed.bindUser('second');
      repository.scheduleGate!.complete();
      await enabling;
      await switching;
      expect(repository.scheduled, isEmpty);
      expect(controller.userId, 'second');
      expect(controller.enabled, isFalse);
    },
  );
  testWidgets(
    'permission request is contextual; denial offers settings and no reminders',
    (tester) async {
      repository.granted = false;
      repository.requestResult = false;
      await start(enabled: false);
      expect(repository.requests, 0);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: RemindersPage(reminders: controller, isCaregiver: true),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('enable-reminders')));
      await tester.pumpAndSettle();
      expect(repository.requests, 1);
      expect(controller.enabled, isFalse);
      expect(repository.scheduled, isEmpty);
      final settings = find.byKey(const ValueKey('reminder-system-settings'));
      await tester.ensureVisible(settings);
      await tester.tap(settings);
      await tester.pumpAndSettle();
      expect(repository.settingsCalls, 1);
      await controller.retry();
      expect(repository.requests, 1);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  testWidgets(
    'Android settings and banner guidance remain available with permission granted',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await start();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: RemindersPage(reminders: controller, isCaregiver: true),
        ),
      );
      expect(controller.permissionGranted, isTrue);
      expect(find.textContaining('Sound but no banner?'), findsOneWidget);
      expect(find.textContaining('Do Not Disturb'), findsOneWidget);
      expect(
        find.textContaining('Notifications are not allowed.'),
        findsNothing,
      );
      final settings = find.byKey(const ValueKey('reminder-system-settings'));
      await tester.ensureVisible(settings);
      await tester.tap(settings);
      await tester.pumpAndSettle();
      expect(repository.settingsCalls, 1);
      expect(repository.requests, 0);
      expect(repository.scheduled, hasLength(1));
      debugDefaultTargetPlatformOverride = null;
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  Future<FakeAuthRepository> app(
    WidgetTester tester,
    _Cloud cloud, {
    String? launchPayload,
  }) async {
    final auth = FakeAuthRepository()
      ..user = const AuthIdentity('caregiver', 'test@example.test');
    addTearDown(auth.events.close);
    repository.launchPayload = launchPayload;
    await tester.pumpWidget(
      BantayCareApp(
        auth: auth,
        cloudFactory: (_) => cloud,
        offlineCache: cache,
        reminderRepository: repository,
        clock: () => now,
      ),
    );
    await tester.pumpAndSettle();
    return auth;
  }

  testWidgets(
    'tap waits for online access verification before showing task details',
    (tester) async {
      final cloud = _Cloud()..joined = true;
      await app(tester, cloud);
      final pending = Completer<CircleData>();
      cloud.pendingRead = pending;
      repository.onTap!(target().payload);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Checking your account'), findsOneWidget);
      expect(find.text('Task details'), findsNothing);
      pending.complete(cloud.data);
      cloud.pendingRead = null;
      await tester.pumpAndSettle();
      expect(find.text('Task details'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'cold notification launch restores identity before opening the task',
    (tester) async {
      final cloud = _Cloud()..joined = true;
      await app(tester, cloud, launchPayload: target().payload);
      expect(find.text('Task details'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('wrong account taps do not read or navigate into its task', (
    tester,
  ) async {
    final cloud = _Cloud()..joined = true;
    await app(tester, cloud);
    final reads = cloud.readCount;
    repository.onTap!(target(user: 'other').payload);
    await tester.pumpAndSettle();
    expect(find.text('Task details'), findsNothing);
    expect(cloud.readCount, reads);
    expect(
      find.textContaining('unavailable for the current account'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'missing task tap shows Task deleted after an authorized live read',
    (tester) async {
      final cloud = _Cloud()..joined = true;
      await app(tester, cloud);
      cloud.data = CircleData(
        patient: cloud.data.patient,
        members: cloud.data.members,
        tasks: [],
        handovers: cloud.data.handovers,
      );
      repository.onTap!(target().payload);
      await tester.pumpAndSettle();
      expect(find.text('Task deleted'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test('removal during native scheduling cancels a late result', () async {
    await start(enabled: false);
    repository.scheduleGate = Completer<void>();
    final enabling = controller.setEnabled(true);
    while (repository.scheduleCalls == 0) {
      await Future<void>.delayed(Duration.zero);
    }
    final removing = observed.removeCircle('caregiver', 'circle');
    repository.scheduleGate!.complete();
    await enabling;
    await removing;
    expect(repository.scheduled, isEmpty);
    expect(cache.entries, isEmpty);
  });
  test(
    'spring DST transition preserves elapsed time across the skipped hour',
    () {
      tz_data.initializeTimeZones();
      final before = DateTime.utc(2030, 3, 10, 6, 30);
      final after = DateTime.utc(2030, 3, 10, 7, 30);
      final zone = tz.getLocation('America/New_York');
      final first = tz.TZDateTime.from(before, zone);
      final second = tz.TZDateTime.from(after, zone);
      expect(first.hour, 1);
      expect(second.hour, 3);
      expect(second.difference(first), const Duration(hours: 1));
    },
  );
  testWidgets(
    'sign-out during access verification discards the route and late data',
    (tester) async {
      final cloud = _Cloud()..joined = true;
      final auth = await app(tester, cloud);
      final pending = Completer<CircleData>();
      cloud.pendingRead = pending;
      repository.onTap!(target().payload);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      auth.emit(null);
      await tester.pumpAndSettle();
      pending.complete(cloud.data);
      cloud.pendingRead = null;
      await tester.pumpAndSettle();
      expect(find.text('Task details'), findsNothing);
      expect(find.text('Get started'), findsOneWidget);
      expect(cache.entries, isEmpty);
      expect(repository.scheduled, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('another circle payload cannot open an unauthorized task', (
    tester,
  ) async {
    final cloud = _Cloud()..joined = true;
    await app(tester, cloud);
    repository.onTap!(target(circle: 'unauthorized').payload);
    await tester.pumpAndSettle();
    expect(find.text('Task details'), findsNothing);
    expect(find.text('Retry access check'), findsOneWidget);
    expect(cache.entries.keys, ['circle']);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('reminder settings fit a narrow screen and 200 percent text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(enabled: false);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: RemindersPage(reminders: controller, isCaregiver: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byKey(const ValueKey('enable-reminders'))).height,
      greaterThanOrEqualTo(48),
    );
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
  testWidgets(
    'failed logout cancellation stays visible on the signed-out screen and can be retried',
    (tester) async {
      final cloud = _Cloud()..joined = true;
      final auth = await app(tester, cloud);
      repository.failCancel = true;
      auth.emit(null);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('could not be updated or canceled'),
        findsOneWidget,
      );
      expect(find.text('Retry local reminder cleanup'), findsOneWidget);
      expect(cache.entries, isEmpty);
      repository.failCancel = false;
      await tester.tap(find.text('Retry local reminder cleanup'));
      await tester.pumpAndSettle();
      expect(find.text('Retry local reminder cleanup'), findsNothing);
      expect(repository.scheduled, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'offline care still fits with a reminder error, large text and keyboard',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await cache.bindUser('caregiver');
      await cache.save(entry([task('task')]));
      repository.failInitialize = true;
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'test@example.test')
        ..failure = const CloudConnectionFailure();
      addTearDown(auth.events.close);
      final cloud = _Cloud()
        ..joined = true
        ..failure = const CloudConnectionFailure();
      await tester.pumpWidget(
        BantayCareApp(
          auth: auth,
          cloudFactory: (_) => cloud,
          offlineCache: cache,
          reminderRepository: repository,
          clock: () => now,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Offline — read-only'), findsOneWidget);
      expect(
        find.textContaining('could not be updated or canceled'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test('already-scheduled inexact alarms get bounded delivery grace without a catch-up reschedule', () async {
    await start();
    final calls = repository.scheduleCalls;
    now = now.add(const Duration(hours: 1, minutes: 5));
    await controller.reconcile();
    expect(repository.scheduled, hasLength(1));
    expect(repository.scheduleCalls, calls);
    now = now.add(const Duration(hours: 1));
    await controller.reconcile();
    expect(repository.scheduled, isEmpty);
    expect(repository.scheduleCalls, calls);
  });
  test('delivered reminder remains cancellable after completion and is never scheduled again', () async {
    await start();
    final id = repository.scheduled.keys.single;
    repository.scheduled.remove(id); // OS delivered it; no longer pending.
    now = now.add(const Duration(hours: 1, minutes: 1));
    final calls = repository.scheduleCalls;
    await controller.reconcile();
    expect(repository.scheduleCalls, calls);
    expect(repository.canceled, isNot(contains(id)));
    await observed.save(
      entry([
        task(
          'task',
          due: now.subtract(const Duration(minutes: 1)),
          complete: true,
        ),
      ]),
    );
    expect(repository.canceled, contains(id));
    expect(repository.scheduleCalls, calls);
  });
  testWidgets(
    'Auth denial on a reminder also clears the underlying active view',
    (tester) async {
      final cloud = _Cloud()..joined = true;
      await app(tester, cloud);
      cloud.failure = const CloudAccessFailure(
        'Test expired Auth',
        authentication: true,
      );
      repository.onTap!(target().payload);
      await tester.pumpAndSettle();
      expect(find.text('Task details'), findsNothing);
      await tester.tap(find.text('Back to care circles'));
      await tester.pumpAndSettle();
      expect(find.text('Care data could not be loaded'), findsOneWidget);
      expect(
        find.textContaining('Sign out and sign in online again'),
        findsOneWidget,
      );
      expect(cache.entries, isEmpty);
      expect(repository.scheduled, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final denial in [false, true]) {
    testWidgets(
      '${denial ? 'denied' : 'offline'} tap never exposes cached task details',
      (tester) async {
        final cloud = _Cloud()..joined = true;
        await app(tester, cloud);
        cloud.failure = denial
            ? const CloudAccessFailure('Removed')
            : const CloudConnectionFailure();
        repository.onTap!(target().payload);
        await tester.pumpAndSettle();
        expect(find.text('Task details'), findsNothing);
        expect(find.text('Retry access check'), findsOneWidget);
        if (denial) {
          expect(cache.entries, isEmpty);
          await tester.tap(find.text('Back to care circles'));
          await tester.pumpAndSettle();
          expect(find.text('Care data could not be loaded'), findsOneWidget);
          expect(find.text('Task details'), findsNothing);
        } else {
          expect(
            find.textContaining('Internet is required to check'),
            findsOneWidget,
          );
        }
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
