import 'package:bantaycare/shared/widgets/care_composition.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/app/app_images.dart';
import 'package:bantaycare/app/design_tokens.dart';
import 'package:bantaycare/features/account_deletion/deletion_controller.dart';
import 'package:bantaycare/features/account_deletion/deletion_local_store.dart';
import 'package:bantaycare/features/account_deletion/deletion_pages.dart';
import 'package:bantaycare/features/account_deletion/deletion_repository.dart';
import 'package:bantaycare/features/auth/auth_controller.dart';
import 'package:bantaycare/features/auth/auth_page.dart';
import 'package:bantaycare/features/care_circle/account_circles_page.dart';
import 'package:bantaycare/features/care_circle/care_circle_page.dart';
import 'package:bantaycare/features/circle_tools/activity_page.dart';
import 'package:bantaycare/features/circle_tools/care_report_page.dart';
import 'package:bantaycare/features/circle_tools/circle_tools_access.dart';
import 'package:bantaycare/features/circle_tools/emergency_contacts_page.dart';
import 'package:bantaycare/features/circle_tools/profile_editor_page.dart';
import 'package:bantaycare/features/handover/handover_detail_page.dart';
import 'package:bantaycare/features/handover/handover_editor_page.dart';
import 'package:bantaycare/features/handover/handover_page.dart';
import 'package:bantaycare/features/handover/handover_review_page.dart';
import 'package:bantaycare/features/handover/widgets/cancel_handover_dialog.dart';
import 'package:bantaycare/features/reminders/reminder_controller.dart';
import 'package:bantaycare/features/reminders/reminders_page.dart';
import 'package:bantaycare/features/today/recurring_tasks_page.dart';
import 'package:bantaycare/features/today/task_detail_page.dart';
import 'package:bantaycare/features/today/task_editor_page.dart';
import 'package:bantaycare/features/today/today_page.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/models/circle_tools.dart';
import 'package:bantaycare/shared/models/handover_review.dart';
import 'package:bantaycare/shared/models/task_recurrence.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';
import 'package:bantaycare/shared/widgets/care_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_authenticated_backend.dart';
import 'helpers/fake_circle_tools_repository.dart';
import 'helpers/fake_offline_cache.dart';
import 'helpers/fake_reminder_repository.dart';

final _captureKey = GlobalKey();
final _now = DateTime(2030, 1, 2, 8);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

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
  await tester.runAsync(() async {
    final context = tester.element(find.byType(MaterialApp));
    await precacheImage(const AssetImage(AppImages.authHero), context);
    await precacheImage(const AssetImage(AppImages.caregivingPhoto), context);
  });
  await tester.pumpAndSettle();
}

void _checkFields(WidgetTester tester) {
  for (final field in tester.widgetList<TextField>(find.byType(TextField))) {
    expect(
      field.decoration?.labelText,
      isNotEmpty,
      reason: 'Inputs keep a visible persistent label.',
    );
    expect(
      field.decoration?.hintText,
      isNotEmpty,
      reason: 'Empty inputs explain what to enter.',
    );
    expect(
      field.controller?.text,
      isNot(field.decoration!.hintText),
      reason: 'Placeholder examples must not become real field values.',
    );
  }
}

Future<void> _capture(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('CAPTURE_UI')) return;
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final directory = Directory('.dart_tool/ui_polish');
    await directory.create(recursive: true);
    await File('${directory.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

class _Deletion extends NoDeletionRepository {
  const _Deletion();
  @override
  bool get supported => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Readable local font for optional rendered fixtures, not an app font change.
    final loader = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'));
    await loader.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });

  test('field boundaries remain visible on white surfaces', () {
    final ratio =
        (Colors.white.computeLuminance() + .05) /
        (CareTokens.inputBorder.computeLuminance() + .05);
    expect(ratio, greaterThanOrEqualTo(3));
  });

  for (final layout in [
    (390.0, 844.0, 1.0),
    (390.0, 844.0, 2.0),
    (320.0, 640.0, 1.0),
    (320.0, 640.0, 2.0),
  ]) {
    final (width, height, scale) = layout;
    final suffix = '${width.toInt()}-${(scale * 100).toInt()}';
    void size(WidgetTester tester) {
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    testWidgets('authentication and recovery forms remain usable at $suffix', (
      tester,
    ) async {
      size(tester);
      final repository = FakeAuthRepository();
      final auth = AuthController(repository);
      await auth.start();
      addTearDown(auth.dispose);
      addTearDown(repository.events.close);
      await _show(tester, AuthPage(controller: auth));
      await _capture(tester, 'welcome-$suffix');
      await _tap(tester, find.byKey(const ValueKey('welcome-log-in')));
      _checkFields(tester);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('auth-password')))
            .controller!
            .text,
        isEmpty,
      );
      await _capture(tester, 'login-$suffix');
      await _tap(tester, find.text('Forgot password?'));
      _checkFields(tester);
      await _capture(tester, 'reset-$suffix');
      await _tap(tester, find.text('Back to sign in'));
      await _tap(tester, find.text('Resend email confirmation'));
      _checkFields(tester);
      await _capture(tester, 'confirmation-$suffix');
      await _tap(tester, find.text('Back to sign in'));
      await _tap(tester, find.text('Create an account'));
      _checkFields(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('auth-submit')));
      expect(
        find.text('Enter your display name.').hitTestable(),
        findsOneWidget,
      );
      expect(repository.signupCalls, 0);
      await _capture(tester, 'signup-keyboard-$suffix');
      tester.view.resetViewInsets();
      await _show(tester, AuthPage(controller: auth, recovery: true));
      _checkFields(tester);
      await _tap(tester, find.byTooltip('Show password'));
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('auth-password')))
            .controller!
            .text,
        isEmpty,
      );
      await _capture(tester, 'recovery-$suffix');
      expect(tester.takeException(), isNull);
    });

    testWidgets('care screens, forms and confirmations fit $suffix', (
      tester,
    ) async {
      size(tester);
      final repository = FakeCircleToolsRepository(
        userId: 'caregiver',
        role: 'caregiver',
      );
      final cache = FakeOfflineCache();
      await cache.bindUser('caregiver');
      final session = CloudCareSession(
        repository: repository,
        userId: 'caregiver',
        circleId: 'circle',
        cache: cache,
        clock: () => _now,
      );
      await session.load();
      addTearDown(session.dispose);
      final rule = TaskRecurrence(
        id: 'rule',
        title: 'Read together',
        repeatKind: 'daily',
        weekdays: [],
        startDate: '2030-01-02',
        localTime: '09:00:00',
        timeZone: 'Asia/Manila',
        endDate: null,
        assignedCaregiverId: 'caregiver',
      );
      repository.data = CircleData(
        patient: repository.data.patient,
        members: repository.data.members,
        identities: repository.data.identities,
        tasks: repository.data.tasks,
        handovers: repository.data.handovers,
        recurrences: [rule],
      );
      await session.load();
      final pages = <String, Widget>{
        'today': Scaffold(
          body: SafeArea(
            child: TodayPage(session: session, onOpenHandover: () {}),
          ),
        ),
        'task-details': TaskDetailPage(session: session, taskId: 'task'),
        'task-editor': TaskEditorPage(session: session),
        'repeating': RecurringTasksPage(session: session),
        'handover': Scaffold(
          body: SafeArea(child: HandoverPage(session: session)),
        ),
        'handover-details': HandoverDetailPage(
          session: session,
          handoverId: 'handover',
        ),
        'handover-editor': HandoverEditorPage(session: session),
        'handover-review': HandoverReviewPage(
          session: session,
          review: HandoverReview(
            userId: 'caregiver',
            circleId: 'circle',
            note: 'Fictional layout review note.',
            recipientId: 'recipient',
            tasks: session.pendingTasks,
          ),
        ),
        'care-circle': Scaffold(
          body: SafeArea(child: CareCirclePage(session: session)),
        ),
      };
      for (final entry in pages.entries) {
        await _show(tester, entry.value);
        _checkFields(tester);
        await _capture(tester, '${entry.key}-$suffix');
        for (final scrollable in find.byType(Scrollable).evaluate().toList()) {
          final state = (scrollable as StatefulElement).state;
          if (state is ScrollableState &&
              state.position.axis == Axis.vertical &&
              state.position.maxScrollExtent > 0) {
            state.position.jumpTo(state.position.maxScrollExtent);
          }
        }
        await tester.pumpAndSettle();
        await _capture(tester, '${entry.key}-bottom-$suffix');
        expect(tester.takeException(), isNull, reason: entry.key);
      }
      await _show(tester, TaskEditorPage(session: session));
      await _tap(tester, find.byKey(const ValueKey('task-repeat')));
      await _tap(tester, find.text('Selected weekdays').last);
      _checkFields(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('task-time-zone')));
      await _capture(tester, 'recurrence-form-$suffix');
      await _show(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => CancelHandoverDialog(
                  handover: session.handover,
                  recipientName: 'Test Recipient',
                ),
              ),
              child: const Text('Open cancellation'),
            ),
          ),
        ),
      );
      await _tap(tester, find.text('Open cancellation'));
      _checkFields(tester);
      await _tap(tester, find.byKey(const ValueKey('confirm-cancel-handover')));
      expect(find.text('Enter a cancellation reason.'), findsOneWidget);
      await _capture(tester, 'cancel-dialog-$suffix');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('circle tools, invitations and deletion fit $suffix', (
      tester,
    ) async {
      size(tester);
      final repository = FakeCircleToolsRepository();
      repository.data = repository.copy(
        contacts: [
          const EmergencyContact(
            id: 'contact',
            name: 'Fictional trusted contact',
            relationship: 'Daughter',
            phone: '+63 000 000 0000',
          ),
        ],
      );
      final cache = FakeOfflineCache();
      await cache.bindUser('patient');
      final session = CloudCareSession(
        repository: repository,
        userId: 'patient',
        circleId: 'circle',
        cache: cache,
        clock: () => _now,
      );
      await session.load();
      addTearDown(session.dispose);
      final access = CircleToolsAccess(
        session: session,
        repository: repository,
      );
      final authRepository = FakeAuthRepository();
      final auth = AuthController(authRepository);
      await auth.start();
      addTearDown(auth.dispose);
      addTearDown(authRepository.events.close);
      final reminder = ReminderController(
        repository: FakeReminderRepository(),
        cache: cache,
        clock: () => _now,
      );
      addTearDown(reminder.dispose);
      final deletion = DeletionController(
        repository: const _Deletion(),
        local: MemoryDeletionLocalStore(),
        cache: cache,
        cleanup: (_) async {},
      );
      deletion.status = const DeletionStatus(state: 'active', role: 'patient');
      addTearDown(deletion.dispose);
      final pages = <String, Widget>{
        'profile': ProfileEditorPage(
          repository: repository,
          initialValue: '',
          onSaved: () async {},
          role: 'patient',
          session: session,
        ),
        'summary': ProfileEditorPage(
          repository: repository,
          initialValue: '',
          onSaved: () async {},
          summary: true,
          session: session,
        ),
        'contacts': EmergencyContactsPage(
          access: access,
          dialer: (_) async => true,
        ),
        'activity': CareActivityPage(access: access),
        'report': CareReportPage(access: access, showPdfPreview: false),
        'reminders': RemindersPage(reminders: reminder, isCaregiver: true),
        'deletion': DeleteAccountPage(deletion: deletion),
        'circles': AccountCirclesPage(
          profileEmail: 'patient@example.test',
          controller: auth,
          repository: repository,
        ),
      };
      for (final entry in pages.entries) {
        await _show(tester, entry.value);
        _checkFields(tester);
        await _capture(tester, '${entry.key}-$suffix');
        for (final scrollable in find.byType(Scrollable).evaluate().toList()) {
          final state = (scrollable as StatefulElement).state;
          if (state is ScrollableState &&
              state.position.axis == Axis.vertical &&
              state.position.maxScrollExtent > 0) {
            state.position.jumpTo(state.position.maxScrollExtent);
          }
        }
        await tester.pumpAndSettle();
        await _capture(tester, '${entry.key}-bottom-$suffix');
        expect(tester.takeException(), isNull, reason: entry.key);
      }
      await _show(
        tester,
        AccountCirclesPage(
          profileEmail: 'patient@example.test',
          controller: auth,
          repository: repository,
        ),
      );
      await _tap(
        tester,
        find.descendant(
          of: find.byType(CareFloatingNavigation),
          matching: find.text('Care Circle'),
        ),
      );
      await _tap(tester, find.text('Create single-use invite'));
      await _capture(tester, 'invitation-$suffix');
      final joining = FakeCloudRepository();
      await _show(
        tester,
        AccountCirclesPage(
          profileEmail: 'caregiver@example.test',
          controller: auth,
          repository: joining,
        ),
      );
      _checkFields(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('invite-code')));
      await _capture(tester, 'join-circle-$suffix');
      await _tap(tester, find.byKey(const ValueKey('circle-submit')));
      expect(joining.redemptionCalls, 0);
      final creating = FakeCircleToolsRepository()..joined = false;
      await _show(
        tester,
        AccountCirclesPage(
          profileEmail: 'patient@example.test',
          controller: auth,
          repository: creating,
        ),
      );
      _checkFields(tester);
      await tester.ensureVisible(find.text('Patient summary (optional)'));
      await _capture(tester, 'create-circle-$suffix');
      await _show(tester, EmergencyContactsPage(access: access));
      await _tap(tester, find.byKey(const ValueKey('add-contact')));
      _checkFields(tester);
      await _tap(tester, find.byKey(const ValueKey('save-contact')));
      expect(repository.contactWrites, 0);
      final errorBottom = tester
          .getBottomLeft(find.text('Enter a contact name.'))
          .dy;
      final relationshipTop = tester.getTopLeft(find.text('Relationship')).dy;
      expect(relationshipTop - errorBottom, greaterThanOrEqualTo(8));
      expect(find.text('Enter a contact name.').hitTestable(), findsOneWidget);
      await _capture(tester, 'contact-editor-$suffix');
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('contact-name')),
        'Fictional contact',
      );
      await tester.pumpAndSettle();
      expect(find.text('Enter a contact name.'), findsNothing);
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pump();
      final relationship = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const ValueKey('contact-relationship')),
          matching: find.byType(EditableText),
        ),
      );
      expect(relationship.focusNode.hasFocus, isTrue);
      final phone = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const ValueKey('contact-phone')),
          matching: find.byType(TextField),
        ),
      );
      expect(phone.keyboardType, TextInputType.phone);
      await _capture(tester, 'contact-keyboard-$suffix');
      tester.view.resetViewInsets();
      deletion.status = DeletionStatus(
        state: 'pending',
        role: 'patient',
        requestedAt: _now,
        deadline: _now.add(const Duration(days: 7)),
        canCancel: true,
      );
      await _show(tester, DeletionStatusPage(deletion: deletion, auth: auth));
      await _tap(tester, find.byKey(const ValueKey('cancel-account-deletion')));
      await _capture(tester, 'deletion-cancel-$suffix');
      await _tap(tester, find.text('Keep deletion request'));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('shared feedback and empty states have labeled 48dp actions', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      await _show(
        tester,
        Scaffold(
          body: CareEmptyState(
            title: 'Nothing scheduled',
            message: 'Add a task to begin.',
            action: FilledButton(
              onPressed: () {},
              child: const Text('Add task'),
            ),
          ),
        ),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await _show(
        tester,
        const Scaffold(
          body: CareFeedback('Changes were not saved. Please retry.'),
        ),
      );
      expect(
        find.bySemanticsLabel('Changes were not saved. Please retry.'),
        findsOneWidget,
      );
    } finally {
      handle.dispose();
    }
  });
}
