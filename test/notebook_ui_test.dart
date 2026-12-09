import 'dart:io';
import 'dart:ui' as ui;

import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/app/care_shell.dart';
import 'package:bantaycare/features/care_circle/care_circle_page.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/data/connection_failure.dart';
import 'package:bantaycare/shared/models/care_models.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:bantaycare/shared/widgets/care_components.dart';
import 'package:bantaycare/shared/widgets/care_notebook.dart';
import 'package:bantaycare/shared/widgets/care_transparency.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_authenticated_backend.dart';
import 'helpers/fake_offline_cache.dart';

final _frame = GlobalKey();
final _now = DateTime(2030, 1, 2, 15);
final _note = List.filled(
  6,
  'Elena had a quiet afternoon. Her blue cardigan is on the chair. Please read the shared task instructions before the next shift.',
).join('\n\n');

class _Repository extends FakeCloudRepository {
  _Repository({super.userId = 'recipient', super.role}) {
    joined = true;
  }
  bool offline = false;
  @override
  Future<CircleData> readCircle(String circleId) {
    if (offline) throw const CloudConnectionFailure();
    return super.readCircle(circleId);
  }
}

_Repository _fixture(String user) {
  final repository = _Repository(
    userId: user,
    role: user == 'patient' ? 'patient' : 'caregiver',
  );
  final tasks = repository.data.tasks;
  Handover entry(
    String id,
    int hour, {
    bool acknowledged = false,
    bool canceled = false,
  }) => Handover(
    id: id,
    outgoingCaregiverId: 'caregiver',
    incomingCaregiverId: 'recipient',
    note: _note,
    writtenAt: DateTime(2030, 1, 2, hour),
    pendingTaskSnapshot: tasks,
    acknowledgment: acknowledged
        ? CareRecord(
            caregiverId: 'recipient',
            recordedAt: DateTime(2030, 1, 2, hour, 20),
          )
        : null,
    cancellation: canceled
        ? HandoverCancellation(
            caregiverId: 'caregiver',
            recordedAt: DateTime(2030, 1, 2, hour, 10),
            reason: 'Sent to the wrong shift. The original note has been kept.',
          )
        : null,
  );
  repository.data = CircleData(
    patient: const Patient(
      id: 'patient',
      name: 'Elena Cruz',
      about: 'Enjoys quiet mornings, music, and calls with family. Keep her reading glasses within reach.',
    ),
    members: const [
      Caregiver(id: 'patient', name: 'Elena Cruz', role: 'patient'),
      Caregiver(id: 'caregiver', name: 'Ana Santos', role: 'caregiver'),
      Caregiver(id: 'recipient', name: 'Marco Reyes', role: 'caregiver'),
    ],
    tasks: tasks,
    handovers: [
      entry('awaiting', 14),
      entry('acknowledged', 12, acknowledged: true),
      entry('canceled', 10, canceled: true),
    ],
  );
  return repository;
}

Future<void> _show(
  WidgetTester tester,
  Widget child, {
  bool opaque = false,
}) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        theme: AppTheme.light(),
        debugShowCheckedModeBanner: false,
        home: CareTransparency(reduceTransparency: opaque, child: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  if (!const bool.fromEnvironment('CAPTURE_UI')) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_frame),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final folder = Directory('.dart_tool/notebook_polish/renders');
    await folder.create(recursive: true);
    await File('${folder.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void _viewport(WidgetTester tester, double width, double scale) {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  setUpAll(() async {
    await (FontLoader(
      'Roboto',
    )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final width in [390.0, 320.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'notebook hierarchy, long notes, timeline and directory $width / $scale',
        (tester) async {
          _viewport(tester, width, scale);
          final repository = _fixture('recipient');
          final session = CloudCareSession(
            repository: repository,
            userId: 'recipient',
            circleId: 'circle',
            clock: () => _now,
          );
          await session.load();
          addTearDown(session.dispose);
          final suffix = '${width.toInt()}-${(scale * 100).toInt()}';
          await _show(tester, CareShell(session: session));
          await _tap(tester, find.byKey(const ValueKey('nav-1')));
          expect(find.text('Needs your review (1)'), findsOneWidget);
          final preview = find.byKey(const ValueKey('open-handover-awaiting'));
          final row = find.ancestor(
            of: preview,
            matching: find.byType(ListTile),
          );
          expect(
            find.descendant(of: row, matching: find.byType(InitialsAvatar)),
            findsNWidgets(2),
          );
          expect(
            tester
                .widget<Text>(
                  find.descendant(of: row, matching: find.text(_note)),
                )
                .maxLines,
            2,
          );
          expect(tester.getSize(preview).height, greaterThanOrEqualTo(48));
          await _capture(tester, 'handover-$suffix');
          await _tap(
            tester,
            find.byKey(const ValueKey('view-handover-history')),
          );
          await _capture(tester, 'history-$suffix');
          await _tap(tester, preview);
          expect(tester.widget<Text>(find.text(_note)).maxLines, isNull);
          await _capture(tester, 'note-$suffix');
          await tester.ensureVisible(find.text('Handover timeline'));
          await _capture(tester, 'awaiting-timeline-$suffix');
          expect(find.text('Awaiting review'), findsOneWidget);
          expect(find.text('Read and acknowledged'), findsNothing);
          await _tap(tester, find.byTooltip('Back'));
          await _tap(
            tester,
            find.byKey(const ValueKey('handover-history-canceled')),
          );
          await tester.ensureVisible(find.text('Handover timeline'));
          await _capture(tester, 'canceled-timeline-$suffix');
          expect(find.text('Read and acknowledged'), findsNothing);
          expect(find.textContaining('Canceled by Ana Santos'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('acknowledge-handover')),
            findsNothing,
          );
          await _tap(tester, find.byTooltip('Back'));
          await _tap(tester, find.byKey(const ValueKey('nav-2')));
          await _capture(tester, 'care-circle-$suffix');
          final first = tester.getRect(
            find.byKey(const ValueKey('caregiver-card-caregiver')),
          );
          final second = tester.getRect(
            find.byKey(const ValueKey('caregiver-card-recipient')),
          );
          expect(second.top, greaterThan(first.bottom));
          expect(second.left, first.left);
          expect(
            find.byKey(const ValueKey('remove-caregiver-caregiver')),
            findsNothing,
          );
          final ownerRepository = _fixture('patient');
          final owner = CloudCareSession(
            repository: ownerRepository,
            userId: 'patient',
            circleId: 'circle',
            clock: () => _now,
          );
          await owner.load();
          addTearDown(owner.dispose);
          await _show(
            tester,
            Scaffold(
              body: SafeArea(child: CareCirclePage(session: owner)),
            ),
            opaque: true,
          );
          final remove = find.byKey(
            const ValueKey('remove-caregiver-caregiver'),
          );
          expect(tester.widget<CareNotebookAction>(remove).onTap, isNotNull);
          await tester.ensureVisible(remove);
          await _capture(tester, 'owner-directory-opaque-$suffix');
          expect(ownerRepository.removalCalls, 0);
          expect(repository.acknowledgmentCalls, 0);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
    testWidgets('offline draft and keyboard remain usable at $width / 200%', (
      tester,
    ) async {
      _viewport(tester, width, 2);
      final repository = _fixture('recipient');
      final cache = FakeOfflineCache();
      await cache.bindUser('recipient');
      final session = CloudCareSession(
        repository: repository,
        userId: 'recipient',
        circleId: 'circle',
        cache: cache,
        clock: () => _now,
      );
      await session.load();
      await session.loadHandoverDraft();
      session.updateHandoverDraft(
        'Elena’s glasses are on the bedside table.',
        'caregiver',
      );
      await session.flushHandoverDraft();
      repository.offline = true;
      await session.load();
      var disposed = false;
      addTearDown(() {
        if (!disposed) session.dispose();
      });
      expect(session.isReadOnly, isTrue);
      await _show(tester, CareShell(session: session), opaque: true);
      await _tap(tester, find.byKey(const ValueKey('nav-1')));
      expect(find.text('Draft — not sent'), findsOneWidget);
      expect(find.text('Continue draft'), findsOneWidget);
      await tester.ensureVisible(find.text('Draft — not sent'));
      await _capture(tester, 'offline-draft-${width.toInt()}-200');
      await _tap(tester, find.byKey(const ValueKey('create-handover')));
      await _tap(tester, find.byKey(const ValueKey('handover-note')));
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(find.byKey(const ValueKey('handover-note'))),
        alignment: .2,
      );
      await _capture(tester, 'offline-keyboard-opaque-${width.toInt()}-200');
      expect(
        tester.getRect(find.text('Handover note')).top,
        greaterThanOrEqualTo(tester.getRect(find.byType(AppBar)).bottom),
      );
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
      expect(repository.handoverCalls, 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      session.dispose();
      disposed = true;
    });
  }
}
