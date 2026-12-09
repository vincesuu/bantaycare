import 'package:bantaycare/shared/widgets/care_composition.dart';
import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_care_repository.dart';
import 'helpers/demo_app_tester.dart';

final demoTime = DateTime(2026, 10, 11, 10, 15);

Future<void> openTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byType(CareFloatingNavigation),
      matching: find.text(label),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> openHandover(WidgetTester tester) async {
  final open = find.byKey(const ValueKey('open-handover-handover-demo'));
  await reveal(tester, open);
  await tester.tap(open);
  await tester.pumpAndSettle();
}

Future<void> backToTab(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Back'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the labeled demo and all three destinations', (
    tester,
  ) async {
    await tester.pumpWidget(
      BantayCareApp(clock: () => demoTime, repository: FakeCareRepository()),
    );
    await tester.pumpAndSettle();
    await finishWelcome(tester);

    expect(find.text('BantayCare'), findsOneWidget);
    expect(find.text('Fictional demo data'), findsOneWidget);
    expect(find.text('1 of 4 tasks complete'), findsOneWidget);
    for (var index = 0; index < 3; index++) {
      expect(find.byKey(ValueKey('nav-$index')).hitTestable(), findsOneWidget);
    }

    await openTab(tester, 'Handover');
    expect(find.text('Outgoing caregiver’s note'), findsNothing);
    await openHandover(tester);
    expect(find.text('Outgoing caregiver’s note'), findsOneWidget);
    expect(find.text('From Ana Santos to Marco Reyes'), findsOneWidget);
    await backToTab(tester);
    expect(find.text('Pending tasks (3)'), findsOneWidget);

    await openTab(tester, 'Care Circle');
    expect(find.text('Elena Cruz'), findsOneWidget);
    expect(find.text('Fictional demo patient'), findsOneWidget);
    expect(find.text('Ana Santos'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('caregiver-card-marco')),
        matching: find.text('Marco Reyes'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('caregiver-marco')),
        matching: find.text('Marco Reyes'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('completes a task with an enduring caregiver and timestamp', (
    tester,
  ) async {
    await tester.pumpWidget(
      BantayCareApp(clock: () => demoTime, repository: FakeCareRepository()),
    );
    await tester.pumpAndSettle();
    await finishWelcome(tester);
    final completeDrink = find.byKey(const ValueKey('complete-drink'));
    await reveal(tester, completeDrink);
    await tester.tap(completeDrink);
    await tester.pumpAndSettle();

    expect(find.text('2 of 4 tasks complete'), findsOneWidget);
    expect(
      find.text('Completed by Marco Reyes\n11 Oct 2026, 10:15 AM'),
      findsOneWidget,
    );
    expect(completeDrink, findsNothing);

    await openTab(tester, 'Handover');
    expect(find.text('Pending tasks (2)'), findsOneWidget);
    expect(find.text('Offer a drink'), findsNothing);
    expect(find.text('Awaiting acknowledgment'), findsWidgets);

    await openTab(tester, 'Care Circle');
    await openTab(tester, 'Today');
    expect(find.text('2 of 4 tasks complete'), findsOneWidget);
    expect(
      find.text('Completed by Marco Reyes\n11 Oct 2026, 10:15 AM'),
      findsOneWidget,
    );
  });

  testWidgets('acknowledging a handover leaves tasks pending across tabs', (
    tester,
  ) async {
    await tester.pumpWidget(
      BantayCareApp(clock: () => demoTime, repository: FakeCareRepository()),
    );
    await tester.pumpAndSettle();
    await finishWelcome(tester);
    await openTab(tester, 'Handover');
    expect(find.byKey(const ValueKey('acknowledge-handover')), findsNothing);
    await openHandover(tester);
    final acknowledge = find.byKey(const ValueKey('acknowledge-handover'));
    await reveal(tester, acknowledge);
    await tester.tap(acknowledge);
    await tester.pumpAndSettle();

    expect(find.text('Handover acknowledged'), findsOneWidget);
    expect(
      find.text('Acknowledged by Marco Reyes\n11 Oct 2026, 10:15 AM'),
      findsOneWidget,
    );
    expect(acknowledge, findsNothing);
    await backToTab(tester);
    expect(find.text('Pending tasks (3)'), findsOneWidget);

    await openTab(tester, 'Today');
    expect(find.text('1 of 4 tasks complete'), findsOneWidget);
    expect(find.byKey(const ValueKey('complete-drink')), findsOneWidget);
    await openTab(tester, 'Handover');
    expect(find.text('All handovers acknowledged'), findsOneWidget);
  });

  testWidgets('only the incoming caregiver can acknowledge the handover', (
    tester,
  ) async {
    await tester.pumpWidget(
      BantayCareApp(clock: () => demoTime, repository: FakeCareRepository()),
    );
    await tester.pumpAndSettle();
    await finishWelcome(tester);
    await openTab(tester, 'Care Circle');
    final caregiverPicker = find.byType(DropdownButtonFormField<String>);
    await reveal(tester, caregiverPicker);
    await tester.tap(caregiverPicker);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Santos').last);
    await tester.pumpAndSettle();

    await openTab(tester, 'Handover');
    expect(find.byKey(const ValueKey('acknowledge-handover')), findsNothing);
    await openHandover(tester);
    final acknowledge = find.byKey(const ValueKey('acknowledge-handover'));
    expect(tester.widget<FilledButton>(acknowledge).onPressed, isNull);
    expect(
      find.text('Switch to Marco Reyes in Care Circle to acknowledge.'),
      findsOneWidget,
    );

    await backToTab(tester);
    await openTab(tester, 'Today');
    expect(find.text('Recording as Ana Santos'), findsOneWidget);
    final completeDrink = find.byKey(const ValueKey('complete-drink'));
    await reveal(tester, completeDrink);
    await tester.tap(completeDrink);
    await tester.pumpAndSettle();
    expect(
      find.text('Completed by Ana Santos\n11 Oct 2026, 10:15 AM'),
      findsOneWidget,
    );
  });

  testWidgets('pages remain usable on a narrow screen with larger text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      BantayCareApp(clock: () => demoTime, repository: FakeCareRepository()),
    );
    await tester.pumpAndSettle();
    await finishWelcome(tester);
    for (final tab in ['Today', 'Handover', 'Care Circle']) {
      await openTab(tester, tab);
      final scrollable = find.byType(Scrollable).first;
      await tester.drag(scrollable, const Offset(0, -1800));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
