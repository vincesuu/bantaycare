import 'dart:io';
import 'dart:ui' as ui;

import 'package:bantaycare/app/app_images.dart';
import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/features/auth/auth_controller.dart';
import 'package:bantaycare/features/auth/auth_page.dart';
import 'package:bantaycare/features/care_circle/care_circle_page.dart';
import 'package:bantaycare/features/today/today_page.dart';
import 'package:bantaycare/features/welcome/welcome_page.dart';
import 'package:bantaycare/shared/state/care_session.dart';
import 'package:bantaycare/shared/widgets/care_hero_image.dart';
import 'package:bantaycare/shared/widgets/care_photo.dart';
import 'package:bantaycare/shared/widgets/care_notebook.dart';
import 'package:flutter/material.dart';
import 'package:bantaycare/shared/widgets/care_composition.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_authenticated_backend.dart';
import 'helpers/fake_care_repository.dart';

final _captureKey = GlobalKey();

Future<void> _show(WidgetTester tester, Widget page) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    RepaintBoundary(
      key: _captureKey,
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
      const AssetImage(AppImages.careHero),
      tester.element(find.byType(MaterialApp)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<ui.Image> _pixels(WidgetTester tester) async {
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  return (await tester.runAsync(() => boundary.toImage(pixelRatio: 1)))!;
}

Rect _checkFaces(WidgetTester tester) {
  final finder = find.byType(CareHeroImage);
  expect(finder, findsOneWidget);
  final widget = tester.widget<CareHeroImage>(finder);
  final size = tester.getSize(finder);
  final placement = CareHeroPlacement(size, widget.alignment);
  final face = AppImages.careHeroFaces;
  final rect = Rect.fromLTRB(
    placement.destination.left + face.left * placement.scale,
    placement.destination.top + face.top * placement.scale,
    placement.destination.left + face.right * placement.scale,
    placement.destination.top + face.bottom * placement.scale,
  );
  expect(rect.left, greaterThanOrEqualTo(-.001));
  expect(rect.top, greaterThanOrEqualTo(-.001));
  expect(rect.right, lessThanOrEqualTo(size.width + .001));
  expect(rect.bottom, lessThanOrEqualTo(size.height + .001));
  expect(
    placement.destination.width / AppImages.careHeroPhoto.width,
    closeTo(
      placement.destination.height / AppImages.careHeroPhoto.height,
      .00001,
    ),
  );
  expect(find.textContaining('Illustrative stock photo'), findsNothing);
  expect(find.textContaining('Stock photo:'), findsNothing);
  return rect.shift(tester.getTopLeft(finder));
}

Future<void> _capture(WidgetTester tester, String name) async {
  final isCircle = find.byType(CareCirclePage).evaluate().isNotEmpty;
  if (isCircle) {
    expect(find.byType(CareHeroImage), findsNothing);
    expect(find.byType(CareNotebookIdentity), findsOneWidget);
  }
  final faces = isCircle ? Rect.zero : _checkFaces(tester).deflate(.1);
  final banner = find.byWidgetPredicate(
    (widget) => widget is CarePhotoBanner || widget is CareMasthead,
  );
  if (banner.evaluate().isNotEmpty) {
    for (final element
        in find
            .descendant(of: banner, matching: find.byType(Text))
            .evaluate()) {
      final text = element.widget as Text;
      final paragraph = element.renderObject! as RenderParagraph;
      for (final box in paragraph.getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: text.data!.length),
      )) {
        final global = MatrixUtils.transformRect(
          paragraph.getTransformTo(null),
          box.toRect(),
        );
        expect(
          faces.overlaps(global),
          isFalse,
          reason:
              'Banner text must not cover either face: ${text.data}; faces=$faces, text=$global',
        );
      }
    }
  }
  if (find.byType(WelcomePage).evaluate().isNotEmpty) {
    final logo = find
        .ancestor(of: find.text('BantayCare'), matching: find.byType(Container))
        .first;
    expect(
      faces.overlaps(tester.getRect(logo)),
      isFalse,
      reason: 'The demo logo must not cover either face.',
    );
  }
  if (find.byTooltip('Back to welcome').evaluate().isNotEmpty) {
    expect(
      faces.overlaps(tester.getRect(find.byTooltip('Back to welcome'))),
      isFalse,
    );
  }
  if (!const bool.fromEnvironment('CAPTURE_UI')) return;
  final picture = await _pixels(tester);
  final data = await tester.runAsync(
    () => picture.toByteData(format: ui.ImageByteFormat.png),
  );
  final folder = Directory('.dart_tool/care_hero');
  await tester.runAsync(() async {
    await folder.create(recursive: true);
    await File('${folder.path}/$name.png')
        .writeAsBytes(data!.buffer.asUint8List());
  });
  picture.dispose();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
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
  test(
    'face-safe crop uses a single uniform scale across narrow/tall/wide slots',
    () {
      expect(AppImages.authHero, AppImages.careHero);
      expect(AppImages.caregivingPhoto, AppImages.careHero);
      for (final width in [
        48.0,
        64.0,
        100.0,
        207.0,
        240.0,
        288.0,
        320.0,
        350.0,
        390.0,
        640.0,
        680.0,
        844.0,
      ]) {
        for (final height in [
          50.0,
          64.0,
          100.0,
          140.0,
          200.0,
          234.0,
          340.0,
          640.0,
          844.0,
          1024.0,
        ]) {
          for (final alignment in [
            Alignment.topCenter,
            const Alignment(0, -.6),
            const Alignment(-.25, -.8),
            const Alignment(-.25, 1),
          ]) {
            final layout = CareHeroPlacement(Size(width, height), alignment);
            final faces = AppImages.careHeroFaces;
            expect(
              layout.destination.left + faces.left * layout.scale,
              greaterThanOrEqualTo(-.001),
            );
            expect(
              layout.destination.top + faces.top * layout.scale,
              greaterThanOrEqualTo(-.001),
            );
            expect(
              layout.destination.left + faces.right * layout.scale,
              lessThanOrEqualTo(width + .001),
            );
            expect(
              layout.destination.top + faces.bottom * layout.scale,
              lessThanOrEqualTo(height + .001),
            );
            expect(
              layout.destination.width / AppImages.careHeroPhoto.width,
              closeTo(
                layout.destination.height / AppImages.careHeroPhoto.height,
                .00001,
              ),
            );
          }
        }
      }
    },
  );
  testWidgets(
    'display pixels exclude the attribution strip without rewriting the source',
    (tester) async {
      tester.view.physicalSize = AppImages.careHeroPhoto.size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final bytes = await rootBundle.load(AppImages.careHero);
      final source = (await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(),
        );
        final frame = await codec.getNextFrame();
        final size = Size(
          frame.image.width.toDouble(),
          frame.image.height.toDouble(),
        );
        final rgba = (await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!.buffer.asUint8List();
        frame.image.dispose();
        codec.dispose();
        return (size, rgba);
      }))!;
      expect(source.$1, AppImages.careHeroSize);
      final original = source.$2;
      int nearWhite(int row) => List.generate(477, (x) => (row * 477 + x) * 4)
          .where(
            (p) =>
                original[p] > 240 &&
                original[p + 1] > 240 &&
                original[p + 2] > 240,
          )
          .length;
      expect(nearWhite(260), greaterThan(450));
      expect(nearWhite(259), lessThan(150));
      await _show(tester, const Scaffold(body: CareHeroImage()));
      final rendered = await _pixels(tester);
      final actual = (await tester.runAsync(
        () => rendered.toByteData(format: ui.ImageByteFormat.rawRgba),
      ))!.buffer.asUint8List();
      var differences = 0;
      for (var i = 0; i < actual.length; i++) {
        if ((actual[i] - original[i]).abs() > 1) differences++;
      }
      expect(
        differences,
        0,
        reason: 'Only the original first 260 rows may be displayed.',
      );
      rendered.dispose();
    },
  );
  for (final (width, height, scale) in [
    (390.0, 844.0, 1.0),
    (320.0, 640.0, 2.0),
    (844.0, 390.0, 1.0),
    (720.0, 1024.0, 1.0),
  ]) {
    testWidgets(
      'hero screens preserve faces and circle uses patient initials at $width x $height / $scale',
      (tester) async {
        tester.view.physicalSize = Size(width, height);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final suffix =
            '${width.toInt()}-${height.toInt()}-${(scale * 100).toInt()}';
        final repository = FakeAuthRepository();
        final auth = AuthController(repository);
        await auth.start();
        addTearDown(auth.dispose);
        addTearDown(repository.events.close);
        await _show(tester, AuthPage(controller: auth));
        await _capture(tester, 'welcome-$suffix');
        await _tap(tester, find.byKey(const ValueKey('welcome-get-started')));
        await _capture(tester, 'signup-$suffix');
        await _tap(tester, find.byTooltip('Back to welcome'));
        await _tap(tester, find.byKey(const ValueKey('welcome-log-in')));
        await _capture(tester, 'login-$suffix');
        final session = CareSession(
          repository: FakeCareRepository(),
          clock: () => DateTime(2026, 10, 11, 10, 15),
        );
        await session.load();
        addTearDown(session.dispose);
        await _show(tester, WelcomePage(session: session));
        await _capture(tester, 'legacy-welcome-$suffix');
        await _show(
          tester,
          Scaffold(
            body: SafeArea(
              child: TodayPage(session: session, onOpenHandover: () {}),
            ),
          ),
        );
        await tester.ensureVisible(find.byType(CareMasthead));
        await _capture(tester, 'today-$suffix');
        await _show(
          tester,
          Scaffold(
            body: SafeArea(child: CareCirclePage(session: session)),
          ),
        );
        await _capture(tester, 'care-circle-$suffix');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
