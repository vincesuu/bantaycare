import 'dart:io';
import 'dart:ui' as ui;

import 'package:bantaycare/app/app_images.dart';
import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/features/handover/handover_detail_page.dart';
import 'package:bantaycare/features/handover/handover_page.dart';
import 'package:bantaycare/features/handover/widgets/handover_composition.dart';
import 'package:bantaycare/features/handover/widgets/handover_review_preview.dart';
import 'package:bantaycare/features/handover/widgets/handover_summary_card.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:bantaycare/shared/widgets/care_hero_image.dart';
import 'package:bantaycare/shared/widgets/care_notebook.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'authenticated_redesign_test.dart' as fixtures;

final _frame = GlobalKey();
Future<void> _show(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    RepaintBoundary(
      key: _frame,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: Scaffold(body: SafeArea(child: child)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.runAsync(
    () => precacheImage(
      const AssetImage(AppImages.careHero),
      tester.element(find.byType(MaterialApp)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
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
    final dir = Directory('.dart_tool/transfer_composition/state-renders');
    await dir.create(recursive: true);
    await File('${dir.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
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
        'new Handover composition, records and timeline $width / $scale',
        (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPadding);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final repository = fixtures.fixture('recipient'),
              original = repository.data;
          final session = CloudCareSession(
            repository: repository,
            userId: 'recipient',
            circleId: 'circle',
            clock: () => DateTime(2030, 1, 2, 8),
          );
          await session.load();
          addTearDown(session.dispose);
          await _show(tester, HandoverPage(session: session));
          expect(find.byType(HandoverCanvas), findsOneWidget);
          expect(find.byType(CareNotebookPage), findsNothing);
          expect(find.byType(HandoverReviewPreview), findsNothing);
          expect(find.byType(HandoverSummaryCard), findsNothing);
          expect(
            find.byType(Card),
            findsNothing,
            reason: 'The new page must not regress to the former card stack.',
          );
          final hero = tester.getRect(
            find.byKey(const ValueKey('handover-shift-hero')),
          );
          final photo = tester.getRect(find.byType(CareHeroImage));
          expect(hero.contains(photo.center), isTrue);
          final actions = tester.getRect(
            find.byKey(const ValueKey('handover-primary-actions')),
          );
          final record = find.byKey(
            const ValueKey('featured-transfer-handover-0'),
          );
          expect(actions.top, greaterThanOrEqualTo(hero.bottom));
          expect(tester.getRect(record).top, greaterThan(actions.bottom));
          expect(find.text('Needs your review (2)'), findsOneWidget);
          final suffix = '${width.toInt()}-${(scale * 100).toInt()}';
          await _capture(tester, 'page-$suffix');
          await tester.ensureVisible(record);
          await _capture(tester, 'record-$suffix');
          expect(
            tester
                .widget<Text>(
                  find.descendant(
                    of: record,
                    matching: find.text(original.handovers.first.note),
                  ),
                )
                .maxLines,
            2,
          );
          final open = find.byKey(const ValueKey('open-handover-handover-0'));
          expect(tester.getSize(open).height, greaterThanOrEqualTo(48));
          expect(
            find.byKey(const ValueKey('acknowledge-handover')),
            findsNothing,
          );
          await _tap(tester, open);
          expect(find.byType(HandoverDetailPage), findsOneWidget);
          expect(find.text(original.handovers.first.note), findsOneWidget);
          expect(repository.acknowledgmentCalls, 0);
          await _tap(tester, find.byTooltip('Back'));
          await _tap(
            tester,
            find.byKey(const ValueKey('view-handover-history')),
          );
          await _capture(tester, 'timeline-$suffix');
          await _tap(
            tester,
            find.byKey(const ValueKey('handover-history-filter-sent')),
          );
          expect(find.text('No sent handovers'), findsOneWidget);
          expect(
            find.byKey(const ValueKey('handover-history-handover-0')),
            findsNothing,
          );
          await _tap(
            tester,
            find.byKey(const ValueKey('handover-history-filter-received')),
          );
          for (var i = 0; i < 4; i++) {
            final entry = find.byKey(ValueKey('handover-history-handover-$i'));
            expect(entry, findsOneWidget);
            expect(tester.widget<ListTile>(entry).onTap, isNotNull);
          }
          for (final (index, state) in [(2, 'acknowledged'), (3, 'canceled')]) {
            var opens = 0;
            await _show(
              tester,
              HandoverCanvas(
                children: [
                  HandoverRecordPresentation(
                    session: session,
                    handover: original.handovers[index],
                    featured: true,
                    onOpen: () => opens++,
                  ),
                ],
              ),
            );
            await _capture(tester, '$state-$suffix');
            expect(
              find.text(state == 'canceled' ? 'Canceled' : 'Acknowledged'),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('acknowledge-handover')),
              findsNothing,
            );
            await _tap(tester, find.text('View handover'));
            expect(opens, 1);
          }
          repository.data = CircleData(
            patient: original.patient,
            members: original.members,
            identities: original.identities,
            tasks: original.tasks,
            handovers: [],
          );
          await session.load();
          await _show(tester, HandoverPage(session: session));
          expect(find.text('No handovers yet'), findsOneWidget);
          expect(find.byType(HandoverShiftHero), findsOneWidget);
          expect(find.byKey(const ValueKey('create-handover')), findsOneWidget);
          await _capture(tester, 'empty-$suffix');
          expect(repository.handoverCalls, 0);
          expect(repository.cancellationCalls, 0);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
}
