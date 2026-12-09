import 'package:bantaycare/shared/widgets/care_composition.dart';

import 'dart:convert';

import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/shared/state/care_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_care_repository.dart';
import 'helpers/demo_app_tester.dart';
import 'helpers/legacy_care_document.dart';

final _now = DateTime(2026, 10, 11, 10, 15);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.pumpAndSettle();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tab(WidgetTester tester, String name) => _tap(
  tester,
  find.descendant(
    of: find.byType(CareFloatingNavigation),
    matching: find.text(name),
  ),
);

Future<void> _start(WidgetTester tester, FakeCareRepository repository) async {
  await tester.pumpWidget(
    BantayCareApp(clock: () => _now, repository: repository),
  );
  await tester.pumpAndSettle();
  await finishWelcome(tester);
  await _tab(tester, 'Handover');
}

Future<void> _chooseAna(WidgetTester tester) async {
  await _tap(tester, find.byKey(const ValueKey('handover-recipient')));
  await _tap(tester, find.text('Ana Santos').last);
}

void main() {
  testWidgets(
    'creation validates both fields, offers only other caregivers, and cancels safely',
    (tester) async {
      final repository = FakeCareRepository();
      await _start(tester, repository);
      await _tap(tester, find.byKey(const ValueKey('create-handover')));
      expect(
        find.text('Sending as Marco Reyes (demo profile)'),
        findsOneWidget,
      );
      await _tap(tester, find.byKey(const ValueKey('submit-handover')));
      expect(find.text('Enter a handover note.'), findsOneWidget);
      expect(
        find.text('Choose a different receiving caregiver.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('handover-note')),
        '   ',
      );
      await _chooseAna(tester);
      await _tap(tester, find.byKey(const ValueKey('submit-handover')));
      expect(find.text('Enter a handover note.'), findsOneWidget);
      expect(
        find.text('Choose a different receiving caregiver.'),
        findsNothing,
      );
      final picker = tester.widget<DropdownButton<String>>(
        find.descendant(
          of: find.byKey(const ValueKey('handover-recipient')),
          matching: find.byType(DropdownButton<String>),
        ),
      );
      expect(picker.items!.map((item) => item.value), ['ana']);
      await _tap(tester, find.text('Cancel'));
      expect((await repository.load())!.handovers, hasLength(1));
    },
  );

  testWidgets(
    'submitting once captures pending tasks and shows history newest first with details',
    (tester) async {
      final repository = FakeCareRepository();
      await _start(tester, repository);
      await _tap(tester, find.byKey(const ValueKey('create-handover')));
      await tester.enterText(
        find.byKey(const ValueKey('handover-note')),
        '  Ready for Ana.  ',
      );
      await _chooseAna(tester);
      final submit = find.byKey(const ValueKey('submit-handover'));
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.tap(submit, warnIfMissed: false);
      await tester.pumpAndSettle();
      final saved = (await repository.load())!;
      expect(saved.handovers, hasLength(2));
      final record = saved.handovers.first;
      expect(record.note, 'Ready for Ana.');
      expect(record.pendingTaskSnapshot, hasLength(3));
      expect(find.text('Handover details'), findsOneWidget);
      expect(find.text('Handover sent to Ana Santos.'), findsOneWidget);
      expect(find.text('From Marco Reyes to Ana Santos'), findsOneWidget);
      await _tap(tester, find.byTooltip('Back'));
      final keys = tester
          .widgetList<ListTile>(find.byType(ListTile))
          .map((tile) => tile.key)
          .whereType<ValueKey<String>>()
          .where((key) => key.value.startsWith('handover-history-'))
          .map((key) => key.value);
      expect(keys, [
        'handover-history-${record.id}',
        'handover-history-handover-demo',
      ]);
      await _tap(tester, find.byKey(ValueKey('handover-history-${record.id}')));
      expect(find.text('Handover details'), findsOneWidget);
      expect(find.text('Pending tasks when sent'), findsOneWidget);
      expect(find.text('Current task status'), findsOneWidget);
      expect(find.byKey(const ValueKey('snapshot-drink')), findsOneWidget);
      expect(find.byKey(const ValueKey('current-drink')), findsOneWidget);
    },
  );

  testWidgets(
    'detail separates frozen fields from current completion and recipient acknowledgment',
    (tester) async {
      final repository = FakeCareRepository();
      final session = CareSession(repository: repository, clock: () => _now);
      await session.load();
      final record = session.createHandover(
        note: 'Original note',
        receivingCaregiverId: 'ana',
      );
      session.updateTask(
        id: 'drink',
        title: 'Updated drink task',
        details: 'New instructions',
        scheduledAt: _now,
        assignedCaregiverId: 'ana',
      );
      session.completeTask('drink');
      await session.savePendingChanges();
      session.dispose();
      await _start(tester, repository);
      await _tap(tester, find.byKey(ValueKey('handover-history-${record.id}')));
      final acknowledge = find.byKey(const ValueKey('acknowledge-handover'));
      expect(tester.widget<FilledButton>(acknowledge).onPressed, isNull);
      final frozen = find.byKey(const ValueKey('snapshot-drink'));
      final current = find.byKey(const ValueKey('current-drink'));
      expect(
        find.descendant(of: frozen, matching: find.text('Offer a drink')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: frozen, matching: find.text('Pending when sent')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: frozen,
          matching: find.text('Assigned to Marco Reyes'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: current, matching: find.text('Updated drink task')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: current, matching: find.text('Completed')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: current,
          matching: find.text(
            'Completed by Marco Reyes\n11 Oct 2026, 10:15 AM',
          ),
        ),
        findsOneWidget,
      );
      await _tap(tester, find.byTooltip('Back'));
      await _tab(tester, 'Care Circle');
      await _tap(tester, find.byType(DropdownButtonFormField<String>));
      await _tap(tester, find.text('Ana Santos').last);
      await _tab(tester, 'Handover');
      await _tap(tester, find.byKey(ValueKey('handover-history-${record.id}')));
      await tester.ensureVisible(acknowledge);
      await tester.pumpAndSettle();
      await tester.tap(acknowledge);
      await tester.tap(acknowledge);
      await tester.pumpAndSettle();
      expect(acknowledge, findsNothing);
      expect(
        find.text('Acknowledged by Ana Santos\n11 Oct 2026, 10:15 AM'),
        findsOneWidget,
      );
      final saved = (await repository.load())!;
      expect(saved.tasks.where((task) => !task.isComplete), hasLength(2));
      expect(saved.handovers.first.acknowledgment!.caregiverId, 'ana');
      expect(saved.handovers.last.acknowledgment, isNull);
    },
  );

  testWidgets(
    'legacy detail visibly explains the missing historical snapshot and retains acknowledgment',
    (tester) async {
      final repository = FakeCareRepository()
        ..storedJson = jsonEncode(legacyCareDocument());
      await _start(tester, repository);
      await _tap(
        tester,
        find.byKey(const ValueKey('handover-history-handover-legacy-1')),
      );
      expect(
        find.text(
          'Snapshot unavailable: this handover was saved before task snapshots were recorded.',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('Acknowledged by Marco Reyes'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('acknowledge-handover')), findsNothing);
      expect(find.text('A saved note from the first version.'), findsOneWidget);
    },
  );

  testWidgets(
    'creation and detail remain usable on a narrow screen with larger text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repository = FakeCareRepository();
      await _start(tester, repository);
      await _tap(tester, find.byKey(const ValueKey('create-handover')));
      await tester.enterText(
        find.byKey(const ValueKey('handover-note')),
        'Readable on a small screen.',
      );
      await _chooseAna(tester);
      await _tap(tester, find.byKey(const ValueKey('submit-handover')));
      expect(find.text('Handover details'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('current-call')));
      expect(tester.takeException(), isNull);
    },
  );
}
