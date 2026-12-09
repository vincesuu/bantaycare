import 'package:bantaycare/shared/widgets/care_composition.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:bantaycare/app/app_images.dart';
import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/features/auth/auth_controller.dart';
import 'package:bantaycare/features/care_circle/account_circles_page.dart';
import 'package:bantaycare/features/handover/handover_detail_page.dart';
import 'package:bantaycare/features/handover/handover_page.dart';
import 'package:bantaycare/features/today/today_page.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/models/care_models.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_authenticated_backend.dart';
import 'helpers/fake_circle_tools_repository.dart';
import 'helpers/fake_offline_cache.dart';

const _baseline = bool.fromEnvironment('BASELINE_UI');
const _capture = bool.fromEnvironment('CAPTURE_UI');
final _boundary = GlobalKey();
final _now = DateTime(2030, 1, 2, 8);

FakeCircleToolsRepository fixture(String user) {
  final repository = FakeCircleToolsRepository(
    userId: user,
    role: user == 'patient' ? 'patient' : 'caregiver',
  );
  final original = repository.data;
  final tasks = <CareTask>[
    for (var i = 0; i < 14; i++)
      CareTask(
        id: 'task-$i',
        title: const [
          'Prepare lunch',
          'Read together',
          'Set up a call',
          'Tidy bedside table',
          'Plan tomorrow',
          'Bring a fresh towel',
          'Open curtains',
        ][i % 7],
        details: 'Fictional UI test instructions.',
        scheduledAt: DateTime(
          2030,
          1,
          i < 6 ? 1 : 2,
          i < 6 ? 8 + i : 10 + i - 6,
        ),
        assignedCaregiverId: i.isEven ? 'caregiver' : 'recipient',
      ),
  ];
  repository.data = CircleData(
    patient: const Patient(
      id: 'patient',
      name: 'Fictional patient',
      about: 'Prefers a quiet room and afternoon visits.',
    ),
    members: original.members,
    identities: original.members,
    tasks: tasks,
    handovers: [
      for (var i = 0; i < 4; i++)
        Handover(
          id: 'handover-$i',
          outgoingCaregiverId: 'caregiver',
          incomingCaregiverId: 'recipient',
          note: 'Lunch is ready. Please help set the table and review the shared care plan. This longer fictional note remains available in full in handover details. Nothing in this fixture is real care data.',
          writtenAt: DateTime(2030, 1, 2, 7, 40 - i),
          pendingTaskSnapshot: tasks.take(2).toList(),
          acknowledgment: i == 2
              ? CareRecord(caregiverId: 'recipient', recordedAt: _now)
              : null,
          cancellation: i == 3
              ? HandoverCancellation(
                  caregiverId: 'caregiver',
                  recordedAt: _now,
                  reason: 'Plans changed.',
                )
              : null,
        ),
    ],
  );
  return repository;
}

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> show(WidgetTester tester, Widget page) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    RepaintBoundary(
      key: _boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(
    () => precacheImage(
      const AssetImage(AppImages.caregivingPhoto),
      tester.element(find.byType(MaterialApp)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> capture(WidgetTester tester, String name) async {
  if (!_capture) return;
  await tester.pump();
  final render = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_boundary),
  );
  await tester.runAsync(() async {
    final pixels = await render.toImage(pixelRatio: 1);
    final bytes = await pixels.toByteData(format: ui.ImageByteFormat.png);
    final directory = Directory(
      '.dart_tool/authenticated_redesign/${_baseline ? 'before' : 'after'}',
    );
    await directory.create(recursive: true);
    final target = File('${directory.path}/$name.png');
    if (_baseline && await target.exists()) {
      throw StateError('Before capture already exists; it is frozen.');
    }
    await target.writeAsBytes(bytes!.buffer.asUint8List());
    pixels.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'Roboto',
    )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final (width, scale) in [(390.0, 1.0), (320.0, 2.0)]) {
    final label = '${width.toInt()}-${(scale * 100).toInt()}';
    testWidgets('authenticated overview and navigation $label', (tester) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repository = fixture('patient');
      final cache = FakeOfflineCache();
      await cache.bindUser('patient');
      final session = CloudCareSession(
        repository: repository,
        userId: 'patient',
        circleId: 'circle',
        cache: cache,
        clock: () => _now,
      );
      await session.load();
      addTearDown(session.dispose);
      await show(
        tester,
        Scaffold(
          body: SafeArea(
            child: TodayPage(session: session, onOpenHandover: () {}),
          ),
        ),
      );
      await capture(tester, 'today-$label');
      await tester.ensureVisible(find.byKey(const ValueKey('overdue-section')));
      await capture(tester, 'overdue-$label');
      if (!_baseline) {
        expect(find.byKey(const ValueKey('overdue-task-5')), findsNothing);
        await tap(tester, find.byKey(const ValueKey('show-all-overdue')));
        expect(find.byKey(const ValueKey('overdue-task-5')), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(const ValueKey('show-all-tasks')),
        );
        await tap(tester, find.byKey(const ValueKey('show-all-tasks')));
        expect(find.byKey(const ValueKey('details-task-13')), findsOneWidget);
      }
      await show(
        tester,
        Scaffold(
          body: SafeArea(child: HandoverPage(session: session)),
        ),
      );
      await capture(tester, 'handover-patient-$label');
      if (!_baseline) {
        expect(
          find.byKey(const ValueKey('acknowledge-handover')),
          findsNothing,
        );
        expect(find.textContaining('Needs your review'), findsNothing);
        expect(find.byKey(const ValueKey('create-handover')), findsNothing);
        await tap(
          tester,
          find.byKey(const ValueKey('open-handover-handover-0')),
        );
        expect(find.byType(HandoverDetailPage), findsOneWidget);
        expect(find.text(repository.data.handovers.first.note), findsOneWidget);
        await capture(tester, 'handover-details-$label');
      }
      final authRepo = FakeAuthRepository();
      final auth = AuthController(authRepo);
      await auth.start();
      addTearDown(auth.dispose);
      addTearDown(authRepo.events.close);
      await show(
        tester,
        AccountCirclesPage(
          profileEmail: 'patient@example.test',
          controller: auth,
          repository: repository,
          clock: () => _now,
        ),
      );
      await tap(
        tester,
        find.descendant(
          of: find.byType(CareFloatingNavigation),
          matching: find.text('Care Circle'),
        ),
      );
      await capture(tester, 'care-circle-$label');
      await tester.ensureVisible(
        _baseline
            ? find.byKey(const ValueKey('emergency-contacts'))
            : find.text('Care tools'),
      );
      await capture(tester, 'care-tools-$label');
      await tester.ensureVisible(
        _baseline
            ? find.byKey(const ValueKey('edit-profile'))
            : find.text('Your account'),
      );
      await capture(tester, 'account-$label');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
  for (final user in ['patient', 'caregiver', 'recipient']) {
    testWidgets(
      '$user sees scoped review counts and opens full handover details',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repository = fixture(user);
        final cache = FakeOfflineCache();
        await cache.bindUser(user);
        final session = CloudCareSession(
          repository: repository,
          userId: user,
          circleId: 'circle',
          cache: cache,
          clock: () => _now,
        );
        await session.load();
        addTearDown(session.dispose);
        await show(tester, Scaffold(body: HandoverPage(session: session)));
        expect(
          find.byKey(const ValueKey('acknowledge-handover')),
          findsNothing,
        );
        expect(
          find.text('Needs your review (2)'),
          user == 'recipient' ? findsOneWidget : findsNothing,
        );
        if (user == 'patient') {
          expect(find.byKey(const ValueKey('create-handover')), findsNothing);
        }
        await capture(tester, 'handover-$user-390-100');
        final open = find.byKey(const ValueKey('open-handover-handover-0'));
        final tile = find.ancestor(of: open, matching: find.byType(ListTile));
        final note = find.descendant(
          of: tile,
          matching: find.text(repository.data.handovers.first.note),
        );
        expect(tester.widget<Text>(note).maxLines, 2);
        final historyKeys = tester
            .widgetList<ListTile>(find.byType(ListTile))
            .map((t) => t.key)
            .whereType<ValueKey<String>>()
            .where((k) => k.value.startsWith('handover-history-'))
            .map((k) => k.value)
            .toList();
        expect(historyKeys, [
          'handover-history-handover-0',
          'handover-history-handover-1',
          'handover-history-handover-2',
          'handover-history-handover-3',
        ]);
        await tap(tester, open);
        expect(
          tester
              .widget<Text>(find.text(repository.data.handovers.first.note))
              .maxLines,
          isNull,
        );
        final acknowledge = find.byKey(const ValueKey('acknowledge-handover'));
        expect(
          acknowledge,
          user == 'recipient' ? findsOneWidget : findsNothing,
        );
        expect(
          find.byKey(const ValueKey('cancel-handover-handover-0')),
          user == 'caregiver' ? findsOneWidget : findsNothing,
        );
        if (user == 'recipient') {
          await tap(tester, acknowledge);
          expect(repository.acknowledgmentCalls, 1);
          expect(session.pendingTasks, hasLength(14));
          expect(find.text('Handover acknowledged'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
      skip: _baseline,
    );
  }
}
