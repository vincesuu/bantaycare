import 'dart:io';
import 'dart:ui' as ui;

import 'package:bantaycare/app/app_images.dart';
import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:bantaycare/shared/widgets/care_hero_image.dart';
import 'package:bantaycare/shared/widgets/care_notebook.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'authenticated_redesign_test.dart' as fixtures;
import 'helpers/fake_authenticated_backend.dart';

final _frame = GlobalKey();

Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void _checkPhoto(WidgetTester tester, CareHeroAsset source) {
  final finder = find.byType(CareHeroImage);
  final hero = tester.widget<CareHeroImage>(finder);
  expect(hero.image, same(source));
  final size = tester.getSize(finder);
  final layout = CareHeroPlacement(size, hero.alignment, image: source);
  final visibleFaces = Rect.fromLTRB(
    layout.destination.left + source.faces.left * layout.scale,
    layout.destination.top + source.faces.top * layout.scale,
    layout.destination.left + source.faces.right * layout.scale,
    layout.destination.top + source.faces.bottom * layout.scale,
  );
  expect(visibleFaces.left, greaterThanOrEqualTo(-.001));
  expect(visibleFaces.top, greaterThanOrEqualTo(-.001));
  expect(visibleFaces.right, lessThanOrEqualTo(size.width + .001));
  expect(visibleFaces.bottom, lessThanOrEqualTo(size.height + .001));
  expect(
    layout.destination.width / source.photo.width,
    closeTo(layout.destination.height / source.photo.height, .00001),
  );
  final image = tester.widget<Image>(
    find.descendant(of: finder, matching: find.byType(Image)),
  );
  expect((image.image as AssetImage).assetName, source.path);
  // The care scene remains decorative, separate from the real patient's identity.
  expect(image.excludeFromSemantics, isTrue);
  expect(image.errorBuilder, isNotNull);
  expect(
    find.ancestor(of: finder, matching: find.byType(ClipRRect)),
    findsWidgets,
  );
  expect(tester.takeException(), isNull);
}

Future<void> _capture(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('CAPTURE_UI')) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_frame),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('.dart_tool/today_patient_photo/renders');
    await dir.create(recursive: true);
    await File('${dir.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

class _MissingPhotoBundle extends CachingAssetBundle {
  _MissingPhotoBundle(this.path);
  final String path;
  @override
  Future<ByteData> load(String key) {
    if (key == path) {
      return Future.error(FlutterError('Photo unavailable in this test.'));
    }
    return rootBundle.load(key);
  }
}

void main() {
  setUpAll(() async {
    final bytes = await rootBundle.load(AppImages.todayPatientHero.path);
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    expect(
      Size(frame.image.width.toDouble(), frame.image.height.toDouble()),
      AppImages.todayPatientHero.size,
    );
    frame.image.dispose();
    codec.dispose();
    await (FontLoader(
      'Roboto',
    )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  for (final user in ['caregiver', 'patient']) {
    for (final width in [390.0, 320.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          'authenticated photo stays scoped and face-safe: $user / $width / $scale',
          (tester) async {
            tester.view.physicalSize = Size(width, 844);
            tester.view.devicePixelRatio = 1;
            tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            addTearDown(tester.view.resetPadding);
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            final repository = fixtures.fixture(user);
            final auth = FakeAuthRepository()
              ..user = AuthIdentity(user, '$user@example.test');
            addTearDown(auth.events.close);
            await tester.pumpWidget(
              RepaintBoundary(
                key: _frame,
                child: BantayCareApp(
                  auth: auth,
                  cloudFactory: (_) => repository,
                  clock: () => DateTime(2030, 1, 2, 8),
                ),
              ),
            );
            await tester.pumpAndSettle();
            await tester.runAsync(() async {
              final context = tester.element(find.byType(MaterialApp));
              for (final source in [
                AppImages.careHeroAsset,
                AppImages.authenticatedCareHero,
                AppImages.todayPatientHero,
              ]) {
                await precacheImage(AssetImage(source.path), context);
              }
            });
            await tester.pumpAndSettle();
            _checkPhoto(tester, AppImages.todayPatientHero);
            final suffix = '$user-${width.toInt()}-${(scale * 100).toInt()}';
            expect(find.byKey(const PageStorageKey('today')), findsOneWidget);
            expect(find.text('Home'), findsNothing);
            await _capture(tester, 'today-$suffix');
            if (scale > 1) {
              await tester.ensureVisible(find.byType(CareHeroImage));
              await tester.pumpAndSettle();
              _checkPhoto(tester, AppImages.todayPatientHero);
              await _capture(tester, 'today-photo-$suffix');
            }
            await _tap(tester, 'nav-1');
            _checkPhoto(tester, AppImages.authenticatedCareHero);
            expect(tester.getSize(find.byType(CareHeroImage)).height, 146);
            await _capture(tester, 'handover-$suffix');
            if (scale > 1) {
              // The existing tall-text composition puts the photo below the fold.
              // Inspect the full photo after scrolling, as well as the page top.
              await tester.ensureVisible(find.byType(CareHeroImage));
              await tester.pumpAndSettle();
              _checkPhoto(tester, AppImages.authenticatedCareHero);
              await _capture(tester, 'handover-photo-$suffix');
            }
            await _tap(tester, 'nav-2');
            _checkPhoto(tester, AppImages.authenticatedCareHero);
            expect(tester.getSize(find.byType(CareHeroImage)).height, 140);
            expect(find.byType(CareNotebookIdentity), findsOneWidget);
            await _capture(tester, 'care-circle-$suffix');
            await _tap(tester, 'nav-0');
            _checkPhoto(tester, AppImages.todayPatientHero);
            expect(repository.handoverCalls, 0);
            expect(repository.removalCalls, 0);
            await tester.pumpWidget(const SizedBox());
          },
        );
      }
    }
  }

  for (final source in [
    AppImages.authenticatedCareHero,
    AppImages.todayPatientHero,
  ]) {
    testWidgets(
      'scoped photo keeps the existing error fallback: ${source.path}',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DefaultAssetBundle(
                bundle: _MissingPhotoBundle(source.path),
                child: SizedBox(
                  width: 300,
                  height: 140,
                  child: CareHeroImage(image: source),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.volunteer_activism_outlined), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
