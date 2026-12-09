import 'dart:io';
import 'dart:ui' as ui;

import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/features/circle_tools/profile_editor_page.dart';
import 'package:bantaycare/features/handover/handover_editor_page.dart';
import 'package:bantaycare/features/handover/handover_page.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:bantaycare/shared/widgets/care_field_hints.dart';
import 'package:bantaycare/shared/widgets/care_notebook_backdrop.dart';
import 'package:bantaycare/shared/widgets/care_transparency.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'authenticated_redesign_test.dart' as fixtures;

final _frame = GlobalKey();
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
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: CareTransparency(reduceTransparency: opaque, child: child),
      ),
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
    final pixels = await boundary.toImage(pixelRatio: 1);
    final bytes = await pixels.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('.dart_tool/sage_system/field-renders');
    await dir.create(recursive: true);
    await File('${dir.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    pixels.dispose();
  });
}

BoxDecoration _background(WidgetTester tester) =>
    tester
            .widget<DecoratedBox>(
              find
                  .descendant(
                    of: find.byType(CareNotebookBackdrop),
                    matching: find.byType(DecoratedBox),
                  )
                  .first,
            )
            .decoration
        as BoxDecoration;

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
        'notebook wash, existing fields and keyboard $width / $scale',
        (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPadding);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final repository = fixtures.fixture('recipient');
          final session = CloudCareSession(
            repository: repository,
            userId: 'recipient',
            circleId: 'circle',
            clock: () => DateTime(2030, 1, 2, 8),
          );
          await session.load();
          addTearDown(session.dispose);
          Widget inbox() => Scaffold(
            body: SafeArea(child: HandoverPage(session: session)),
          );
          final suffix = '${width.toInt()}-${(scale * 100).toInt()}';
          await _show(tester, inbox());
          expect(_background(tester).gradient, isA<LinearGradient>());
          final historyFirst = tester.widget<ListTile>(
            find.byKey(const ValueKey('handover-history-handover-0')),
          );
          final historySecond = tester.widget<ListTile>(
            find.byKey(const ValueKey('handover-history-handover-1')),
          );
          expect(
            find.byKey(const ValueKey('handover-history-track')),
            findsOneWidget,
          );
          expect(historyFirst.tileColor, Colors.transparent);
          expect(historySecond.tileColor, Colors.transparent);
          expect(historyFirst.onTap, isNotNull);
          expect(historySecond.onTap, isNotNull);
          await _capture(tester, 'wash-inbox-$suffix');
          await _show(tester, inbox(), opaque: true);
          expect(_background(tester).gradient, isNull);
          await _capture(tester, 'opaque-inbox-$suffix');
          await _show(tester, HandoverEditorPage(session: session));
          final note = find.byKey(const ValueKey('handover-note'));
          final input = tester.widget<TextFormField>(note);
          expect(input.controller!.text, isEmpty);
          expect(
            tester
                .widget<TextField>(
                  find.descendant(of: note, matching: find.byType(TextField)),
                )
                .decoration!
                .hintText,
            CareFieldHints.handoverNote,
          );
          final theme = Theme.of(tester.element(note)).inputDecorationTheme;
          expect(theme.floatingLabelBehavior, FloatingLabelBehavior.always);
          expect(theme.fillColor, isNot(Colors.white));
          await tester.ensureVisible(note);
          await _capture(tester, 'handover-empty-field-$suffix');
          await _tap(tester, find.byKey(const ValueKey('submit-handover')));
          expect(find.text('Enter a handover note.'), findsOneWidget);
          expect(repository.handoverCalls, 0);
          await _capture(tester, 'handover-validation-$suffix');
          await tester.enterText(note, 'Glasses are on the bedside table.');
          expect(
            tester.widget<TextFormField>(note).controller!.text,
            isNot(CareFieldHints.handoverNote),
          );
          tester.view.viewInsets = const FakeViewPadding(bottom: 280);
          addTearDown(tester.view.resetViewInsets);
          await tester.pumpAndSettle();
          await Scrollable.ensureVisible(tester.element(note), alignment: .2);
          await _capture(tester, 'handover-keyboard-$suffix');
          expect(
            tester.getRect(find.text('Handover note')).top,
            greaterThanOrEqualTo(tester.getRect(find.byType(AppBar)).bottom),
          );
          tester.view.resetViewInsets();
          await _show(
            tester,
            ProfileEditorPage(
              repository: repository,
              initialValue: '',
              role: 'caregiver',
              onSaved: () async {},
            ),
          );
          final profile = find.byKey(const ValueKey('profile-edit-value'));
          expect(
            tester.widget<TextFormField>(profile).controller!.text,
            isEmpty,
          );
          await _tap(tester, find.byKey(const ValueKey('save-profile')));
          expect(find.text('Enter your display name.'), findsOneWidget);
          expect(repository.nameWrites, 0);
          await _capture(tester, 'profile-validation-$suffix');
          expect(
            tester.getRect(find.byType(CareNotebookBackdrop)).bottom,
            closeTo(820, .01),
            reason: 'Short forms must paint the wash to the bottom safe area.',
          );
          final ownerRepository = fixtures.fixture('patient');
          final owner = CloudCareSession(
            repository: ownerRepository,
            userId: 'patient',
            circleId: 'circle',
            clock: () => DateTime(2030, 1, 2, 8),
          );
          await owner.load();
          addTearDown(owner.dispose);
          await _show(
            tester,
            ProfileEditorPage(
              repository: ownerRepository,
              session: owner,
              initialValue: '',
              summary: true,
              role: 'patient',
              onSaved: () async {},
            ),
          );
          expect(
            tester.widget<TextFormField>(profile).controller!.text,
            isEmpty,
          );
          expect(
            tester
                .widget<TextField>(
                  find.descendant(
                    of: profile,
                    matching: find.byType(TextField),
                  ),
                )
                .decoration!
                .hintText,
            'Patient summary',
          );
          await tester.ensureVisible(profile);
          await _capture(tester, 'patient-summary-field-$suffix');
          expect(ownerRepository.summaryWrites, 0);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
}
