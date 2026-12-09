import 'dart:io';
import 'dart:ui' as ui;

import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/features/handover/widgets/handover_review_preview.dart';
import 'package:bantaycare/features/handover/widgets/handover_summary_card.dart';
import 'package:bantaycare/shared/models/care_models.dart';
import 'package:bantaycare/shared/state/care_session.dart';
import 'package:bantaycare/shared/widgets/care_notebook.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_care_repository.dart';

final _frame = GlobalKey();
const _open = ValueKey('review-card-open');
const _note =
    'Elena enjoyed reading this afternoon. Her glasses are on the bedside table. Please review the shared task list before the next shift. The blue cardigan is on her chair.';

Future<void> _show(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: RepaintBoundary(
              key: _frame,
              child: CareNotebookSurface(padding: 0, child: child),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  if (!const bool.fromEnvironment('CAPTURE_UI')) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_frame),
  );
  await tester.runAsync(() async {
    final pixels = await boundary.toImage(pixelRatio: 1);
    final bytes = await pixels.toByteData(format: ui.ImageByteFormat.png);
    final folder = Directory('.dart_tool/review_card/renders');
    await folder.create(recursive: true);
    await File('${folder.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    pixels.dispose();
  });
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  await tester.tap(target);
  await tester.pumpAndSettle();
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
      testWidgets('labeled review card fits $width / $scale text', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        var opens = 0;
        Widget preview({
          String sender = 'Ana Santos',
          String recipient = 'Marco Reyes',
          String note = _note,
          int? count = 3,
          String? summary = 'Prepare lunch · Read together',
        }) => HandoverReviewPreview(
          sender: sender,
          recipient: recipient,
          sentAt: '2 Jan 2030, 2:00 PM',
          note: note,
          taskCount: count,
          taskSummary: summary,
          onOpen: () => opens++,
          actionKey: _open,
        );
        await _show(tester, preview());
        final suffix = '${width.toInt()}-${(scale * 100).toInt()}';
        for (final label in [
          'Awaiting acknowledgment',
          'From',
          'To',
          'Sent',
          'Care note',
          'Tasks included',
          'View handover',
        ]) {
          expect(find.text(label), findsOneWidget);
        }
        expect(find.text('2 Jan 2030, 2:00 PM'), findsOneWidget);
        final status = tester.renderObject<RenderParagraph>(
          find.text('Awaiting acknowledgment'),
        );
        expect(
          status.getBoxesForSelection(
            const TextSelection(
              baseOffset: 9,
              extentOffset: 'Awaiting acknowledgment'.length,
            ),
          ),
          hasLength(1),
          reason: 'The status word must stay intact at enlarged text sizes.',
        );
        expect(find.text('3 tasks pending when sent'), findsOneWidget);
        expect(tester.widget<Text>(find.text(_note)).maxLines, 2);
        expect(find.text('View full handover'), findsOneWidget);
        final from = tester.getRect(
          find.byKey(const ValueKey('handover-transfer-from')),
        );
        final to = tester.getRect(
          find.byKey(const ValueKey('handover-transfer-to')),
        );
        if (width == 390 && scale == 1) {
          expect(to.left, greaterThan(from.right));
          expect(to.top, closeTo(from.top, .01));
        } else {
          expect(to.top, greaterThan(from.bottom));
          expect(to.left, from.left);
        }
        await _capture(tester, 'review-card-$suffix');
        await _tap(tester, find.text('View full handover'));
        expect(opens, 1);
        await _tap(tester, find.byKey(_open));
        expect(opens, 2);
        expect(
          tester.getSize(find.byKey(_open)).height,
          greaterThanOrEqualTo(48),
        );
        expect(
          find.byKey(const ValueKey('acknowledge-handover')),
          findsNothing,
        );
        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpAndSettle();
        await _tap(tester, find.byKey(_open));
        expect(
          tester.getRect(find.byKey(_open)).bottom,
          lessThanOrEqualTo(564),
        );
        tester.view.resetViewInsets();
        await _show(
          tester,
          preview(note: 'Glasses are on the table.', count: 0, summary: null),
        );
        expect(find.text('View full handover'), findsNothing);
        expect(find.text('0 tasks pending when sent'), findsOneWidget);
        await _capture(tester, 'short-note-empty-snapshot-$suffix');
        await _show(
          tester,
          preview(
            sender: 'Ana Margarita Santos-de la Cruz',
            recipient: 'Marco Antonio Reyes Villanueva',
            count: null,
            summary: null,
          ),
        );
        expect(find.text('Task snapshot unavailable'), findsOneWidget);
        expect(find.text('0 tasks pending when sent'), findsNothing);
        await _capture(tester, 'long-names-unavailable-snapshot-$suffix');
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
  testWidgets(
    'history and terminal previews keep their existing compact content',
    (tester) async {
      final session = CareSession(
        repository: FakeCareRepository(),
        clock: () => DateTime(2026, 10, 11, 10, 15),
      );
      await session.load();
      addTearDown(session.dispose);
      final original = session.handovers.first;
      final acknowledged = original.acknowledge(
        CareRecord(
          caregiverId: original.incomingCaregiverId,
          recordedAt: DateTime(2026, 10, 11, 11),
        ),
      );
      final canceled = original.cancel(
        HandoverCancellation(
          caregiverId: original.outgoingCaregiverId,
          recordedAt: DateTime(2026, 10, 11, 11),
          reason: 'Shift changed.',
        ),
      );
      for (final (record, history) in [
        (original, true),
        (acknowledged, false),
        (canceled, false),
      ]) {
        await _show(
          tester,
          HandoverSummaryCard(
            session: session,
            handover: record,
            history: history,
            onOpen: () {},
          ),
        );
        expect(find.byType(HandoverReviewPreview), findsNothing);
        expect(find.text('View handover'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('acknowledge-handover')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );
}
