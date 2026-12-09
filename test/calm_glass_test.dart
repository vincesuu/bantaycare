import 'package:bantaycare/shared/widgets/care_composition.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/app/design_tokens.dart';
import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:bantaycare/features/auth/auth_controller.dart';
import 'package:bantaycare/features/account_deletion/deletion_controller.dart';
import 'package:bantaycare/features/account_deletion/deletion_local_store.dart';
import 'package:bantaycare/features/account_deletion/deletion_pages.dart';
import 'package:bantaycare/features/account_deletion/deletion_repository.dart';
import 'package:bantaycare/features/today/task_editor_page.dart';
import 'package:bantaycare/features/circle_tools/circle_tools_access.dart';
import 'package:bantaycare/features/circle_tools/emergency_contacts_page.dart';
import 'package:bantaycare/shared/data/connection_failure.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';

import 'package:bantaycare/shared/widgets/care_transparency.dart';
import 'package:bantaycare/shared/widgets/care_components.dart';
import 'package:bantaycare/shared/widgets/care_glass.dart';
import 'package:bantaycare/shared/widgets/care_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'authenticated_redesign_test.dart' as fixtures;
import 'helpers/fake_authenticated_backend.dart';
import 'helpers/fake_offline_cache.dart';
import 'helpers/fake_reminder_repository.dart';

final _frame = GlobalKey();
final _now = DateTime(2030, 1, 2, 8);

void _size(WidgetTester tester, double width, {double scale = 2}) {
  tester.view.physicalSize = Size(width, 640);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.view.resetViewInsets);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  // A focused editor may finish its own reveal after the first layout.
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('CAPTURE_UI')) return;
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_frame),
  );
  await tester.runAsync(() async {
    final pixels = await boundary.toImage(pixelRatio: 1);
    final bytes = await pixels.toByteData(format: ui.ImageByteFormat.png);
    final directory = Directory('.dart_tool/calm_glass/regression-renders');
    await directory.create(recursive: true);
    await File('${directory.path}/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
    pixels.dispose();
  });
}

Future<void> _checkSafeAreaCanvas(WidgetTester tester, double width) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_frame),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!
        .buffer
        .asUint8List();
    final offset = (12 * width.toInt() + 10) * 4;
    expect(
      bytes.sublist(offset, offset + 4),
      [
        CareTokens.background.r * 255,
        CareTokens.background.g * 255,
        CareTokens.background.b * 255,
        255,
      ],
      reason: 'The safe area needs an opaque ivory canvas behind dark system icons.',
    );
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

  testWidgets('opaque material removes the wash, blur and surface shadows', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const CareTransparency(
          reduceTransparency: true,
          child: Scaffold(
            body: CareBackdrop(
              child: CareGlassPanel(child: Text('Opaque care surface')),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsNothing);
    final glass = tester.widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(CareGlassPanel),
        matching: find.byType(DecoratedBox),
      ),
    );
    expect(
      glass
          .map((box) => box.decoration)
          .whereType<BoxDecoration>()
          .every((box) => box.boxShadow == null),
      isTrue,
    );
    expect(
      find.descendant(
        of: find.byType(CareBackdrop),
        matching: find.byWidgetPredicate(
          (widget) => widget is CustomPaint && widget.painter != null,
        ),
      ),
      findsNothing,
    );
  });

  testWidgets(
    'long care identities and feature text remain actionable at 320 and 200%',
    (tester) async {
      _size(tester, 320);
      var opened = 0;
      const title = 'Prepare lunch and leave the tray within easy reach';
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: CareTransparency(
            reduceTransparency: true,
            child: Scaffold(
              body: CarePage(
                children: [
                  CareFeature(
                    eyebrow: 'Upcoming activity',
                    title: title,
                    subtitle: 'Care for Maria Elena de los Santos-Reyes',
                    onTap: () => opened++,
                  ),
                  const CareDetailRow(
                    label: 'Assignment',
                    value: 'Rafael Miguel de la Cruz-Santos',
                    icon: Icons.person_outline,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.ensureVisible(find.text(title));
      await tester.tap(find.text(title));
      expect(opened, 1);
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [390.0, 320.0]) {
    testWidgets(
      'restricted deletion states and cancellation dialog fit $width at 200%',
      (tester) async {
        _size(tester, width);
        final repository = FakeAuthRepository();
        final auth = AuthController(repository);
        await auth.start();
        addTearDown(auth.dispose);
        addTearDown(repository.events.close);
        final deletion = DeletionController(
          repository: const NoDeletionRepository(),
          local: MemoryDeletionLocalStore(),
          cache: FakeOfflineCache(),
          cleanup: (_) async {},
        );
        addTearDown(deletion.dispose);
        for (final role in ['patient', 'caregiver']) {
          for (final state in [
            'pending',
            'finalizing',
            'completed',
            'unverified',
          ]) {
            deletion.status = state == 'unverified'
                ? null
                : DeletionStatus(
                    state: state,
                    role: role,
                    requestedAt: _now,
                    deadline: _now.add(const Duration(days: 7)),
                    canCancel: state == 'pending',
                  );
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(
              RepaintBoundary(
                key: _frame,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: AppTheme.light(),
                  home: CareTransparency(
                    reduceTransparency: true,
                    child: DeletionStatusPage(deletion: deletion, auth: auth),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            await _capture(
              tester,
              'deletion-$role-$state-${width.toInt()}-200-opaque',
            );
            expect(find.byType(CareFloatingNavigation), findsNothing);
            expect(find.byType(BackdropFilter), findsNothing);
            expect(
              find.byKey(const ValueKey('cancel-account-deletion')),
              state == 'pending' ? findsOneWidget : findsNothing,
            );
            if (state == 'pending') {
              await _tap(
                tester,
                find.byKey(const ValueKey('cancel-account-deletion')),
              );
              await _capture(
                tester,
                'deletion-$role-dialog-${width.toInt()}-200-opaque',
              );
              await _tap(tester, find.text('Keep deletion request'));
              expect(deletion.status!.state, 'pending');
            }
            await _tap(tester, find.text('Sign out'));
            expect(tester.takeException(), isNull);
          }
        }
        await tester.pumpWidget(const SizedBox());
      },
    );
    testWidgets(
      'open contact editor reflects offline read-only access at $width',
      (tester) async {
        _size(tester, width);
        final repository = fixtures.fixture('patient');
        final cache = FakeOfflineCache();
        await cache.bindUser('patient');
        final session = CloudCareSession(
          repository: repository,
          userId: 'patient',
          circleId: 'circle',
          cache: cache,
          clock: () => _now,
        );
        addTearDown(session.dispose);
        await session.load();
        await tester.pumpWidget(
          RepaintBoundary(
            key: _frame,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light(),
              home: EmergencyContactsPage(
                access: CircleToolsAccess(
                  session: session,
                  repository: repository,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _tap(tester, find.byKey(const ValueKey('add-contact')));
        await tester.enterText(
          find.byKey(const ValueKey('contact-name')),
          'Maria Santos',
        );
        repository.readFailure = const CloudConnectionFailure();
        await session.load();
        await tester.pumpAndSettle();
        await _capture(tester, 'contact-editor-offline-${width.toInt()}-200');
        expect(session.isOffline, isTrue);
        for (final field in tester.widgetList<TextFormField>(
          find.byType(TextFormField),
        )) {
          expect(
            field.enabled,
            isFalse,
            reason: 'Only the private handover draft stays editable offline.',
          );
        }
        expect(find.text('Offline — read-only'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(find.byKey(const ValueKey('save-contact')))
              .onPressed,
          isNull,
        );
        repository.readFailure = null;
        await session.load();
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<TextFormField>(find.byKey(const ValueKey('contact-name')))
              .controller!
              .text,
          'Maria Santos',
        );
        expect(
          tester
              .widget<TextFormField>(find.byKey(const ValueKey('contact-name')))
              .enabled,
          isTrue,
        );
        expect(repository.contactWrites, 0);
        await tester.pumpWidget(const SizedBox());
      },
    );
    testWidgets(
      'task pickers fit $width at 200% with a keyboard and safe areas',
      (tester) async {
        _size(tester, width);
        final repository = fixtures.fixture('caregiver');
        final session = CloudCareSession(
          repository: repository,
          userId: 'caregiver',
          circleId: 'circle',
          clock: () => _now,
        );
        addTearDown(session.dispose);
        await session.load();
        await tester.pumpWidget(
          RepaintBoundary(
            key: _frame,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light(),
              home: TaskEditorPage(session: session),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _tap(tester, find.byKey(const ValueKey('task-date')));
        await _capture(tester, 'date-picker-${width.toInt()}-200');
        expect(tester.takeException(), isNull);
        await _tap(tester, find.text('Cancel').last);
        await _tap(tester, find.byKey(const ValueKey('task-time')));
        await _capture(tester, 'time-dial-${width.toInt()}-200');
        expect(tester.takeException(), isNull);
        await _tap(tester, find.byTooltip('Switch to text input mode'));
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pumpAndSettle();
        await _capture(tester, 'time-keyboard-${width.toInt()}-200');
        expect(tester.takeException(), isNull);
        expect(
          tester.getRect(find.text('PM')).right,
          lessThanOrEqualTo(width - 16),
        );
        expect(
          tester.getRect(find.text('OK')).right,
          lessThanOrEqualTo(width - 16),
        );
        for (final period in ['AM', 'PM']) {
          final paragraph = tester.renderObject<RenderParagraph>(
            find.text(period),
          );
          expect(
            paragraph.getBoxesForSelection(
              const TextSelection(baseOffset: 0, extentOffset: 2),
            ),
            hasLength(1),
            reason: '$period must remain on one visible line.',
          );
        }
        final timeFields = find.descendant(
          of: find.byType(TimePickerDialog),
          matching: find.byType(TextFormField),
        );
        await tester.enterText(timeFields.first, '11');
        await tester.enterText(timeFields.last, '30');
        await _tap(tester, find.text('PM'));
        await _tap(tester, find.text('OK'));
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        expect(find.byType(TimePickerDialog), findsNothing);
        expect(
          tester
              .widget<TextFormField>(find.byKey(const ValueKey('task-time')))
              .controller!
              .text,
          '11:30 PM',
        );
        await _tap(tester, find.byKey(const ValueKey('task-caregiver')));
        await _capture(tester, 'assignment-menu-${width.toInt()}-200');
        await _tap(tester, find.text('Test Recipient').last);
        await _tap(tester, find.byKey(const ValueKey('task-repeat')));
        await _tap(tester, find.text('Selected weekdays').last);
        await _tap(tester, find.byKey(const ValueKey('task-end-date')));
        await _capture(tester, 'repeat-end-date-${width.toInt()}-200');
        expect(tester.takeException(), isNull);
        await _tap(tester, find.text('Cancel').last);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'signed-out cleanup error leaves login usable at $width and 200%',
      (tester) async {
        _size(tester, width);
        final auth = FakeAuthRepository()
          ..user = const AuthIdentity('caregiver', 'ana@example.test');
        final repository = fixtures.fixture('caregiver');
        final reminders = FakeReminderRepository()
          ..preferenceUser = 'caregiver'
          ..preferenceEnabled = true;
        addTearDown(auth.events.close);
        await tester.pumpWidget(
          RepaintBoundary(
            key: _frame,
            child: BantayCareApp(
              auth: auth,
              cloudFactory: (_) => repository,
              offlineCache: FakeOfflineCache(),
              reminderRepository: reminders,
              clock: () => _now,
            ),
          ),
        );
        await tester.pumpAndSettle();
        reminders.failCancel = true;
        auth.emit(null);
        await tester.pumpAndSettle();
        await _capture(tester, 'logout-cleanup-${width.toInt()}-200');
        expect(tester.takeException(), isNull);
        await _tap(tester, find.byKey(const ValueKey('welcome-log-in')));
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pumpAndSettle();
        final email = find.byKey(const ValueKey('auth-email'));
        await tester.ensureVisible(email);
        await tester.pumpAndSettle();
        await _capture(tester, 'cleanup-login-keyboard-${width.toInt()}-200');
        await _checkSafeAreaCanvas(tester, width);
        expect(email.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        reminders.failCancel = false;
        await _tap(tester, find.text('Retry local reminder cleanup'));
        expect(find.text('Retry local reminder cleanup'), findsNothing);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
