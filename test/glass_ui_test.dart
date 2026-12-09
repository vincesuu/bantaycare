import 'package:bantaycare/shared/widgets/care_composition.dart';

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:bantaycare/app/app_images.dart';
import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/app/design_tokens.dart';
import 'package:bantaycare/features/auth/auth_controller.dart';
import 'package:bantaycare/features/care_circle/account_circles_page.dart';
import 'package:bantaycare/shared/widgets/care_glass.dart';
import 'package:bantaycare/shared/widgets/care_transparency.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'authenticated_redesign_test.dart' as fixtures;
import 'helpers/fake_authenticated_backend.dart';

final _frame = GlobalKey();

Future<void> _capture(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('CAPTURE_UI')) return;
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_frame),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final directory = Directory('.dart_tool/glass');
    await directory.create(recursive: true);
    await File('${directory.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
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

  test(
    'headings inherit the Material family with calm glass typography metrics',
    () {
      final original = ThemeData(useMaterial3: true).textTheme;
      final current = AppTheme.light().textTheme;
      for (final (style, baseline, size, weight, height) in [
        (
          current.headlineMedium!,
          original.headlineMedium!,
          32.0,
          FontWeight.w600,
          1.15,
        ),
        (
          current.headlineSmall!,
          original.headlineSmall!,
          20.0,
          FontWeight.w700,
          1.25,
        ),
        (current.titleLarge!, original.titleLarge!, 20.0, FontWeight.w600, 1.3),
      ]) {
        expect(style.fontFamily, baseline.fontFamily);
        expect(style.fontFamilyFallback, baseline.fontFamilyFallback);
        expect(style.fontSize, size);
        expect(style.fontWeight, weight);
        expect(style.height, height);
      }
      expect(current.bodyMedium!.fontFamily, original.bodyMedium!.fontFamily);
    },
  );

  test('glass text retains AA contrast over the darkest color wash', () {
    for (final wash in [
      CareTokens.background,
      CareTokens.emeraldWash,
      CareTokens.mintWash,
      const Color(0xFF8CCABB),
    ]) {
      for (final tint in [
        CareTokens.glassTop,
        CareTokens.glassBottom,
        CareTokens.mint.withValues(alpha: CareTokens.glassTintOpacity),
      ]) {
        final background = Color.alphaBlend(tint, wash);
        for (final foreground in [
          CareTokens.ink,
          CareTokens.muted,
          CareTokens.teal,
          CareTokens.deepTeal,
        ]) {
          final a = foreground.computeLuminance(),
              b = background.computeLuminance();
          expect(
            (math.max(a, b) + .05) / (math.min(a, b) + .05),
            greaterThanOrEqualTo(4.5),
            reason: '$foreground on $background',
          );
        }
      }
    }
    expect(AppTheme.light().inputDecorationTheme.fillColor, Colors.white);
  });

  testWidgets(
    'glass has a clipped, bounded filter and nested panels do not blur twice',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CareGlassPanel(
              child: const CareGlassPanel(child: SizedBox(height: 600)),
            ),
          ),
        ),
      );
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(
        tester.getSize(find.byType(BackdropFilter)).height,
        lessThanOrEqualTo(CareTokens.maxGlassBlurHeight),
      );
      expect(
        find.ancestor(
          of: find.byType(BackdropFilter),
          matching: find.byType(ClipRRect),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'explicit, high-contrast and accessible-navigation requests remove blur',
    (tester) async {
      for (final (reduced, high, navigation) in [
        (true, false, false),
        (false, true, false),
        (false, false, true),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                highContrast: high,
                accessibleNavigation: navigation,
              ),
              child: CareTransparency(
                reduceTransparency: reduced,
                child: const Scaffold(
                  body: CareGlassPanel(child: Text('Readable opaque surface')),
                ),
              ),
            ),
          ),
        );
        expect(find.byType(BackdropFilter), findsNothing);
        final decorations = tester.widgetList<DecoratedBox>(
          find.byType(DecoratedBox),
        );
        expect(
          decorations.any(
            (d) =>
                d.decoration is BoxDecoration &&
                (d.decoration as BoxDecoration).color == Colors.white,
          ),
          isTrue,
        );
      }
    },
  );

  testWidgets('native transparency setting restores and reacts to changes', (
    tester,
  ) async {
    const channel = MethodChannel('bantaycare/appearance');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => true);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      const MaterialApp(
        home: CareTransparencyObserver(
          child: Scaffold(body: CareGlassPanel(child: Text('Care'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('reduceTransparencyChanged', false),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsOneWidget);
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('reduceTransparencyChanged', true),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
    // Resume must fail opaque if a previously working native read now fails.
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('reduceTransparencyChanged', false),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsOneWidget);
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'unavailable'),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('frost visibly blurs background pixels only inside its clip', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(200, 160);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Future<List<int>> pixels(bool reduced) async {
      await tester.pumpWidget(
        RepaintBoundary(
          key: _frame,
          child: MaterialApp(
            home: CareTransparency(
              reduceTransparency: reduced,
              child: Scaffold(
                body: Stack(
                  children: [
                    const Positioned.fill(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: ColoredBox(color: Colors.black)),
                          Expanded(child: ColoredBox(color: Colors.white)),
                        ],
                      ),
                    ),
                    const Positioned(
                      left: 40,
                      top: 30,
                      width: 120,
                      height: 100,
                      child: CareGlassPanel(child: SizedBox()),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(_frame),
      );
      return (await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        final result = bytes!.buffer.asUint8List().toList();
        image.dispose();
        return result;
      }))!;
    }

    final glass = await pixels(false), opaque = await pixels(true);
    int red(List<int> p, int x, int y) => p[(y * 200 + x) * 4];
    expect(red(glass, 99, 80) - red(glass, 76, 80), greaterThan(10));
    expect(red(opaque, 99, 80), red(opaque, 76, 80));
    expect(red(glass, 10, 10), 0);
    expect(red(glass, 190, 10), 255);
  });

  for (final (width, scale) in [
    (390.0, 1.0),
    (320.0, 1.0),
    (390.0, 2.0),
    (320.0, 2.0),
  ]) {
    testWidgets(
      'glass navigation and forms fit $width dp at $scale text with safe areas',
      (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.view.resetViewInsets);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final repository = fixtures.fixture('patient');
        final authRepository = FakeAuthRepository();
        final auth = AuthController(authRepository);
        await auth.start();
        addTearDown(auth.dispose);
        addTearDown(authRepository.events.close);
        final reduced = ValueNotifier(false);
        addTearDown(reduced.dispose);
        await tester.pumpWidget(
          RepaintBoundary(
            key: _frame,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light(),
              builder: (context, child) => ValueListenableBuilder<bool>(
                valueListenable: reduced,
                builder: (context, value, _) =>
                    CareTransparency(reduceTransparency: value, child: child!),
              ),
              home: AccountCirclesPage(
                profileEmail: 'patient@example.test',
                controller: auth,
                repository: repository,
                clock: () => DateTime(2030, 1, 2, 8),
              ),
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
        final suffix = '${width.toInt()}-${(scale * 100).toInt()}';
        expect(find.byType(BackdropFilter), findsWidgets);
        final nav = find.byType(CareFloatingNavigation);
        expect(tester.getRect(nav).bottom, lessThanOrEqualTo(820));
        expect(tester.getRect(nav).left, greaterThanOrEqualTo(16));
        for (final destination in ['Today', 'Handover', 'Care Circle']) {
          final label = find.descendant(
            of: nav,
            matching: find.text(destination),
          );
          expect(label.hitTestable(), findsOneWidget);
        }
        await _capture(tester, 'today-$suffix');
        reduced.value = true;
        await tester.pumpAndSettle();
        expect(find.byType(BackdropFilter), findsNothing);
        await _capture(tester, 'today-opaque-$suffix');
        reduced.value = false;
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const ValueKey('task-progress-summary')),
        );
        await _capture(tester, 'progress-$suffix');
        await fixtures.tap(
          tester,
          find.descendant(of: nav, matching: find.text('Handover')),
        );
        await _capture(tester, 'handover-$suffix');
        await fixtures.tap(
          tester,
          find.byKey(const ValueKey('open-handover-handover-0')),
        );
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
          reason: 'The status word must not split across lines.',
        );
        await _capture(tester, 'handover-details-$suffix');
        await fixtures.tap(tester, find.byTooltip('Back'));
        await fixtures.tap(
          tester,
          find.descendant(of: nav, matching: find.text('Care Circle')),
        );
        await _capture(tester, 'care-circle-$suffix');
        await tester.ensureVisible(find.text('Care tools'));
        await _capture(tester, 'care-tools-$suffix');
        await fixtures.tap(
          tester,
          find.descendant(of: nav, matching: find.text('Today')),
        );
        await fixtures.tap(tester, find.byKey(const ValueKey('add-task')));
        tester.view.viewInsets = const FakeViewPadding(bottom: 240);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byKey(const ValueKey('save-task')));
        await tester.pumpAndSettle();
        await _capture(tester, 'task-form-keyboard-$suffix');
        expect(
          tester.getRect(find.byKey(const ValueKey('save-task'))).bottom,
          lessThanOrEqualTo(604),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
