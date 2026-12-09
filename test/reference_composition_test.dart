import 'dart:ui' as ui;

import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/features/care_circle/care_circle_page.dart';
import 'package:bantaycare/features/auth/auth_welcome_page.dart';
import 'package:bantaycare/features/today/today_page.dart';
import 'package:bantaycare/features/today/widgets/week_strip.dart';
import 'package:bantaycare/shared/state/care_session.dart';
import 'package:bantaycare/shared/widgets/care_composition.dart';
import 'package:bantaycare/shared/widgets/care_hero_image.dart';
import 'package:bantaycare/shared/widgets/care_transparency.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_care_repository.dart';

void main() {
  setUpAll(() async {
    await (FontLoader(
      'Roboto',
    )..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'))).load();
  });
  for (final (width, scale) in [
    (390.0, 1.0),
    (390.0, 2.0),
    (320.0, 1.0),
    (320.0, 2.0),
  ]) {
    testWidgets(
      'integrated schedule and readable directory hierarchy at $width / $scale',
      (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final session = CareSession(
          repository: FakeCareRepository(),
          clock: () => DateTime(2026, 10, 11, 10, 15),
        );
        await session.load();
        addTearDown(session.dispose);
        Future<void> show(Widget child) => tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: CareTransparency(
              reduceTransparency: true,
              child: Scaffold(body: child),
            ),
          ),
        );
        await show(TodayPage(session: session, onOpenHandover: () {}));
        await tester.pumpAndSettle();
        final masthead = find.byType(CareMasthead);
        expect(
          find.descendant(of: masthead, matching: find.byType(WeekStrip)),
          findsOneWidget,
        );
        expect(
          tester.getRect(find.byType(WeekStrip)).top,
          greaterThanOrEqualTo(
            tester.getRect(find.byType(CareHeroImage)).bottom,
          ),
        );
        final next = tester.getRect(
          find.byKey(const ValueKey('next-pending-task')),
        );
        final progress = tester.getRect(
          find.byKey(const ValueKey('task-progress-summary')),
        );
        if (width == 390 && scale == 1) {
          expect(progress.top, closeTo(next.top, .01));
          expect(progress.left, greaterThan(next.right));
        } else {
          expect(progress.top, greaterThan(next.bottom));
          expect(progress.left, closeTo(next.left, .01));
        }
        expect(tester.takeException(), isNull);
        await show(CareCirclePage(session: session));
        await tester.pumpAndSettle();
        final first = tester.getRect(
          find.byKey(ValueKey('caregiver-card-${session.caregivers[0].id}')),
        );
        final second = tester.getRect(
          find.byKey(ValueKey('caregiver-card-${session.caregivers[1].id}')),
        );
        expect(second.top, greaterThan(first.bottom));
        expect(second.left, closeTo(first.left, .01));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: AuthWelcomePage(onGetStarted: () {}, onLogIn: () {}),
          ),
        );
        await tester.pumpAndSettle();
        ScaffoldMessenger.of(tester.element(find.byType(AuthWelcomePage)))
            .showSnackBar(
              const SnackBar(
                behavior: SnackBarBehavior.floating,
                content: Text(
                  'The handover was canceled. Your care history has been kept.',
                ),
              ),
            );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('welcome-get-started')).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        final semantics = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light(),
              home: Scaffold(
                bottomNavigationBar: CareFloatingNavigation(
                  selectedIndex: 0,
                  onDestinationSelected: (_) {},
                  animationDuration: Duration.zero,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          for (final label in ['Today', 'Handover', 'Care Circle']) {
            expect(
              tester
                  .getSemantics(find.bySemanticsLabel(label))
                  .getSemanticsData()
                  .hasAction(ui.SemanticsAction.tap),
              isTrue,
              reason: '$label must be actionable with a screen reader.',
            );
          }
        } finally {
          semantics.dispose();
        }
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
