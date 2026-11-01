import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bantaycare/app/app_theme.dart';
import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:bantaycare/features/circle_tools/circle_tools_access.dart';
import 'package:bantaycare/features/circle_tools/circle_tools_repository.dart';
import 'package:bantaycare/features/circle_tools/emergency_contacts_page.dart';
import 'package:bantaycare/features/circle_tools/profile_editor_page.dart';
import 'package:bantaycare/features/circle_tools/activity_page.dart';
import 'package:bantaycare/features/circle_tools/care_report_page.dart';
import 'package:bantaycare/features/circle_tools/care_report_pdf.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/shared/data/offline_care_cache.dart';
import 'package:bantaycare/shared/data/encrypted_care_cache.dart';
import 'package:bantaycare/shared/data/connection_failure.dart';
import 'package:bantaycare/shared/models/circle_tools.dart';
import 'package:bantaycare/shared/models/care_models.dart';
import 'package:bantaycare/shared/state/cloud_care_session.dart';

import 'helpers/fake_authenticated_backend.dart';
import 'helpers/fake_circle_tools_repository.dart';
import 'helpers/fake_offline_cache.dart';

class _Export implements CareReportExporter {
  int generated = 0, shared = 0;
  Completer<Uint8List>? held;
  @override
  Future<Uint8List> generate(CareReport report) async {
    generated++;
    return held == null ? Uint8List.fromList([37, 80, 68, 70]) : held!.future;
  }

  @override
  Future<bool> share(Uint8List bytes) async {
    shared++;
    return true;
  }
}

class _Keys implements CacheKeyStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String text) async {
    value = text;
  }

  @override
  Future<void> delete() async {
    value = null;
  }
}

const contact = EmergencyContact(
  id: 'trusted',
  name: 'Trusted Person',
  relationship: 'Sibling',
  phone: '+63 (917) 123-4567',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeCircleToolsRepository repository;
  late CloudCareSession session;
  late CircleToolsAccess access;
  late FakeOfflineCache cache;
  setUp(() async {
    repository = FakeCircleToolsRepository();
    cache = FakeOfflineCache();
    await cache.bindUser('patient');
    session = CloudCareSession(
      repository: repository,
      userId: 'patient',
      circleId: 'circle',
      cache: cache,
      clock: () => DateTime.utc(2030, 1, 2),
    );
    access = CircleToolsAccess(session: session, repository: repository);
    await session.load();
  });
  tearDown(() => session.dispose());
  Future<void> show(WidgetTester t, Widget page) async {
    await t.pumpWidget(MaterialApp(theme: AppTheme.light(), home: page));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder);
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  test(
    'phone validation permits ordinary numbers and rejects dial sequences',
    () {
      for (final value in ['911', '+63 (917) 123-4567', '0917-123-4567']) {
        expect(EmergencyContact.validPhone(value), isTrue);
      }
      for (final value in [
        '',
        '12',
        '*123#',
        '+123;456',
        'javascript:123',
        '1' * 16,
      ]) {
        expect(EmergencyContact.validPhone(value), isFalse);
      }
      expect(contact.dialNumber, '+639171234567');
    },
  );
  test('each export uses a unique generic filename instead of reusing a native share URI', () {
    final names = List.generate(20, (_) => reportExportFilename());
    expect(names.toSet(), hasLength(20));
    expect(
      names.every(
        (name) =>
            RegExp(r'^bantaycare-report-[0-9a-f]{32}\.pdf$').hasMatch(name),
      ),
      isTrue,
    );
  });
  test('activity lookahead keeps opaque IDs and exact timestamp cursors', () {
    final result = ActivityPageData.fromJson({
      'page_size': 1,
      'events': [
        for (final i in [1, 2])
          {
            'id': '900719925474099$i',
            'recorded_at': '2030-01-01T01:02:03.123456+00:00',
            'kind': 'task_deleted',
            'actor_name': 'Deleted caregiver',
            'entity_id': 'task',
            'details': {'title': 'Retained title'},
          },
      ],
    });
    expect(result.events, hasLength(1));
    expect(result.hasMore, isTrue);
    expect(result.events.single.id, '9007199254740991');
    expect(result.events.single.timestamp, '2030-01-01T01:02:03.123456+00:00');
  });
  test(
    'contacts roundtrip in existing encrypted cache and disappear on logout',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'bantaycare-tools-test-',
      );
      final keys = _Keys();
      final store = EncryptedCareCache(
        keys: keys,
        project: 'test-project',
        directory: directory.path,
      );
      try {
        await store.bindUser('patient');
        final cached = CachedCircle(
          userId: 'patient',
          circleId: 'circle',
          verifiedAt: DateTime.utc(2030, 1, 2),
          data: repository.copy(contacts: [contact]),
        );
        await store.save(cached);
        expect(
          (await store.read('patient', 'circle'))!.data.contacts.single.phone,
          contact.phone,
        );
        final file = File(
          '${directory.path}/${EncryptedCareCache.boxName}.hive',
        );
        expect(
          utf8.decode(await file.readAsBytes(), allowMalformed: true),
          isNot(contains(contact.name)),
        );
        final old = cached.toJson()..remove('contacts');
        expect(CachedCircle.fromJson(old).data.contacts, isEmpty);
        await store.bindUser(null);
        expect(await store.read('patient', 'circle'), isNull);
      } finally {
        await store.bindUser(null);
        await directory.delete(recursive: true);
      }
    },
  );
  testWidgets(
    'profile form validates name, keeps role immutable and preserves historical identities',
    (t) async {
      final original = repository.data.identities.first.name;
      await show(
        t,
        ProfileEditorPage(
          repository: repository,
          initialValue: '',
          role: 'patient',
          session: session,
          onSaved: session.load,
        ),
      );
      await tap(t, find.byKey(const ValueKey('save-profile')));
      expect(find.text('Enter your display name.'), findsOneWidget);
      expect(repository.nameWrites, 0);
      expect(find.textContaining('cannot be changed'), findsOneWidget);
      await t.enterText(
        find.byKey(const ValueKey('profile-edit-value')),
        'Renamed Patient',
      );
      await tap(t, find.byKey(const ValueKey('save-profile')));
      expect(repository.data.patient.name, 'Renamed Patient');
      expect(repository.data.identities.first.name, original);
      expect(repository.role, 'patient');
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('patient summary can be cleared and failed saves show an error', (
    t,
  ) async {
    repository.toolsFailure = const CloudRuleFailure('Fixture save failed');
    await show(
      t,
      ProfileEditorPage(
        repository: repository,
        initialValue: '',
        session: session,
        summary: true,
        onSaved: session.load,
      ),
    );
    await tap(t, find.byKey(const ValueKey('save-profile')));
    expect(find.text('Fixture save failed'), findsOneWidget);
    repository.toolsFailure = null;
    await tap(t, find.byKey(const ValueKey('save-profile')));
    expect(repository.summaryWrites, 1);
    expect(repository.data.patient.about, '');
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
    'real account navigation exposes all circle tools and profile editor',
    (t) async {
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('patient', 'patient@example.test');
      addTearDown(auth.events.close);
      await t.pumpWidget(
        BantayCareApp(auth: auth, cloudFactory: (_) => repository),
      );
      await t.pumpAndSettle();
      await tap(t, find.text('Care Circle').last);
      for (final key in [
        'edit-profile',
        'edit-summary',
        'emergency-contacts',
        'care-activity',
        'care-report',
      ]) {
        expect(find.byKey(ValueKey(key)), findsOneWidget);
      }
      await tap(t, find.byKey(const ValueKey('edit-profile')));
      expect(find.byKey(const ValueKey('profile-edit-value')), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('owner adds edits and removes contacts with confirmation', (
    t,
  ) async {
    await show(t, EmergencyContactsPage(access: access));
    await tap(t, find.byKey(const ValueKey('add-contact')));
    await tap(t, find.byKey(const ValueKey('save-contact')));
    expect(find.text('Enter a contact name.'), findsOneWidget);
    expect(repository.contactWrites, 0);
    await t.enterText(
      find.byKey(const ValueKey('contact-name')),
      'Trusted Person',
    );
    await t.enterText(
      find.byKey(const ValueKey('contact-relationship')),
      'Sibling',
    );
    await t.enterText(
      find.byKey(const ValueKey('contact-phone')),
      '+63 917 1234567',
    );
    await tap(t, find.byKey(const ValueKey('save-contact')));
    expect(session.emergencyContacts, hasLength(1));
    await tap(t, find.text('Edit contact'));
    await t.enterText(
      find.byKey(const ValueKey('contact-relationship')),
      'Neighbor',
    );
    await tap(t, find.byKey(const ValueKey('save-contact')));
    expect(session.emergencyContacts.single.relationship, 'Neighbor');
    await tap(t, find.text('Remove contact'));
    expect(find.textContaining('Remove Trusted Person'), findsOneWidget);
    await tap(t, find.text('Keep contact'));
    expect(session.emergencyContacts, hasLength(1));
    await tap(t, find.text('Remove contact'));
    await tap(t, find.text('Remove contact').last);
    expect(session.emergencyContacts, isEmpty);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('caregiver can view and open dialer but cannot manage contacts', (
    t,
  ) async {
    final cloud = FakeCircleToolsRepository(
      userId: 'caregiver',
      role: 'caregiver',
    );
    cloud.data = cloud.copy(contacts: [contact]);
    final state = CloudCareSession(
      repository: cloud,
      userId: 'caregiver',
      circleId: 'circle',
    );
    addTearDown(state.dispose);
    await state.load();
    Uri? called;
    await show(
      t,
      EmergencyContactsPage(
        access: CircleToolsAccess(session: state, repository: cloud),
        dialer: (uri) async {
          called = uri;
          return true;
        },
      ),
    );
    expect(find.byKey(const ValueKey('add-contact')), findsNothing);
    expect(find.text('Edit contact'), findsNothing);
    expect(
      find.textContaining('does not send an emergency alert'),
      findsOneWidget,
    );
    await tap(t, find.byKey(const ValueKey('dial-contact-trusted')));
    expect(called.toString(), 'tel:+639171234567');
    expect(cloud.contactWrites, 0);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
    'dialer failure gives a manual number fallback without claiming an alert',
    (t) async {
      repository.data = repository.copy(contacts: [contact]);
      await session.load();
      await show(
        t,
        EmergencyContactsPage(access: access, dialer: (_) async => false),
      );
      await tap(t, find.byKey(const ValueKey('dial-contact-trusted')));
      expect(find.textContaining('No alert was sent'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('activity pages older events and refreshes after Realtime sync', (
    t,
  ) async {
    await show(t, CareActivityPage(access: access));
    expect(find.text('Task deleted'), findsOneWidget);
    expect(find.byKey(const ValueKey('activity-1')), findsNothing);
    await tap(t, find.byKey(const ValueKey('more-activity')));
    expect(find.byKey(const ValueKey('activity-1')), findsOneWidget);
    expect(repository.cursor!.id, '2');
    repository.events.insert(
      0,
      const CareActivity(
        id: '4',
        timestamp: '2030-01-03T00:00:00Z',
        kind: 'recurrence_stopped',
        actorName: 'Owner',
        entityId: 'recurrence',
      ),
    );
    repository.subscriptions.single.onUpdate(const CircleUpdate('circle'));
    await t.pump(const Duration(milliseconds: 251));
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 251));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('activity-4')), findsOneWidget);
    expect(find.byKey(const ValueKey('activity-1')), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('late activity response cannot restore revoked history', (
    t,
  ) async {
    repository.delayedActivity = Completer<ActivityPageData>();
    await t.pumpWidget(MaterialApp(home: CareActivityPage(access: access)));
    await t.pump();
    repository.subscriptions.single.onUpdate(
      const CircleUpdate('circle', membershipRevoked: true),
    );
    repository.delayedActivity!.complete(
      ActivityPageData(repository.events, false),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('activity-3')), findsNothing);
    expect(session.isLoaded, isFalse);
    expect(cache.entries, isEmpty);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets(
    'report preview and export each fetch online and verify after generation',
    (t) async {
      final exporter = _Export();
      await show(
        t,
        CareReportPage(
          access: access,
          exporter: exporter,
          showPdfPreview: false,
        ),
      );
      await tap(t, find.byKey(const ValueKey('preview-report')));
      expect(find.text('PDF generated.'), findsOneWidget);
      expect(repository.reportReads, 1);
      expect(repository.verifications, 1);
      expect(exporter.shared, 0);
      await tap(t, find.byKey(const ValueKey('export-report')));
      expect(repository.reportReads, 2);
      expect(repository.verifications, 2);
      expect(exporter.shared, 1);
      expect(find.textContaining('outside the app'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'report permission loss during PDF generation prevents sharing and purges cache',
    (t) async {
      final exporter = _Export()..held = Completer<Uint8List>();
      await show(
        t,
        CareReportPage(
          access: access,
          exporter: exporter,
          showPdfPreview: false,
        ),
      );
      await t.ensureVisible(find.byKey(const ValueKey('export-report')));
      await t.tap(find.byKey(const ValueKey('export-report')));
      await t.pump();
      repository.denyVerification = true;
      exporter.held!.complete(Uint8List.fromList([37, 80, 68, 70]));
      await t.pumpAndSettle();
      expect(exporter.shared, 0);
      expect(cache.entries, isEmpty);
      expect(session.isLoaded, isFalse);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('invalid report zone and failed reads never export', (t) async {
    final exporter = _Export();
    await show(
      t,
      CareReportPage(access: access, exporter: exporter, showPdfPreview: false),
    );
    await t.enterText(
      find.byKey(const ValueKey('report-zone')),
      'Invalid/Zone',
    );
    await tap(t, find.byKey(const ValueKey('export-report')));
    expect(find.text('Enter a valid time zone.'), findsOneWidget);
    expect(repository.reportReads, 0);
    await t.enterText(find.byKey(const ValueKey('report-zone')), 'UTC');
    repository.toolsFailure = const CloudRuleFailure('Choose shorter report');
    await tap(t, find.byKey(const ValueKey('export-report')));
    expect(find.text('Choose shorter report'), findsOneWidget);
    expect(exporter.shared, 0);
    await t.pumpWidget(const SizedBox());
  });
  test('PDF content includes timezone patient statuses attribution and separate snapshots', () {
    final lines = careReportLines(repository.report()).join('\n');
    expect(lines, contains('Patient: Test Patient'));
    expect(lines, contains('Asia/Manila'));
    expect(lines, contains('+0800'));
    expect(lines, contains('Original note:'));
    expect(lines, contains('Original pending-task snapshot'));
    expect(lines, contains('Task deleted'));
    expect(lines, contains('Test Caregiver'));
    expect(lines, contains('outside BantayCare'));
  });
  test('bundled-font PDF is generated locally with valid PDF bytes', () async {
    final report = repository.report();
    final bytes = await PdfCareReportExporter().generate(report);
    expect(ascii.decode(bytes.take(4).toList()), '%PDF');
    expect(bytes.length, greaterThan(1000));
  });
  testWidgets(
    'valid offline contacts remain viewable but management and report export are disabled',
    (t) async {
      repository.data = repository.copy(contacts: [contact]);
      await session.load();
      repository.readFailure = const CloudConnectionFailure();
      await session.load();
      expect(session.isOffline, isTrue);
      var called = false;
      await show(
        t,
        EmergencyContactsPage(
          access: access,
          dialer: (_) async {
            called = true;
            return true;
          },
        ),
      );
      expect(find.text('Trusted Person'), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(find.byKey(const ValueKey('add-contact')))
            .onPressed,
        isNull,
      );
      await tap(t, find.byKey(const ValueKey('dial-contact-trusted')));
      expect(called, isTrue);
      await show(
        t,
        CareReportPage(
          access: access,
          exporter: _Export(),
          showPdfPreview: false,
        ),
      );
      expect(
        t
            .widget<OutlinedButton>(find.byKey(const ValueKey('export-report')))
            .onPressed,
        isNull,
      );
      expect(repository.reportReads, 0);
      await t.pumpWidget(const SizedBox());
      session.dispose();
    },
  );
  testWidgets('expired offline access hides contact phone numbers', (t) async {
    repository.data = repository.copy(contacts: [contact]);
    await session.load();
    repository.readFailure = const CloudConnectionFailure();
    var now = DateTime.utc(2030, 1, 2);
    final state = CloudCareSession(
      repository: repository,
      userId: 'patient',
      circleId: 'circle',
      cache: cache,
      clock: () => now,
    );
    await state.load();
    await show(
      t,
      EmergencyContactsPage(
        access: CircleToolsAccess(session: state, repository: repository),
      ),
    );
    expect(find.text('Trusted Person'), findsOneWidget);
    now = now.add(const Duration(hours: 24));
    state.reverify();
    await t.pump(const Duration(milliseconds: 251));
    await t.pumpAndSettle();
    expect(find.text('Trusted Person'), findsNothing);
    expect(state.isLoaded, isFalse);
    await t.pumpWidget(const SizedBox());
    state.dispose();
  });
  testWidgets(
    'foreign-circle report response is never passed to PDF generation or sharing',
    (t) async {
      repository.reportCircleOverride = 'another-circle';
      final exporter = _Export();
      await show(
        t,
        CareReportPage(
          access: access,
          exporter: exporter,
          showPdfPreview: false,
        ),
      );
      await tap(t, find.byKey(const ValueKey('export-report')));
      expect(exporter.generated, 0);
      expect(exporter.shared, 0);
      expect(find.textContaining('could not be confirmed'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'failed contact writes preserve the form and never claim saved data',
    (t) async {
      await show(t, EmergencyContactsPage(access: access));
      await tap(t, find.byKey(const ValueKey('add-contact')));
      await t.enterText(
        find.byKey(const ValueKey('contact-name')),
        'Unsaved Contact',
      );
      await t.enterText(
        find.byKey(const ValueKey('contact-relationship')),
        'Sibling',
      );
      await t.enterText(
        find.byKey(const ValueKey('contact-phone')),
        '09171234567',
      );
      repository.toolsFailure = const CloudRuleFailure('Contact save failed');
      await tap(t, find.byKey(const ValueKey('save-contact')));
      expect(find.text('Contact save failed'), findsOneWidget);
      expect(session.emergencyContacts, isEmpty);
      expect(
        t
            .widget<TextFormField>(find.byKey(const ValueKey('contact-name')))
            .controller!
            .text,
        'Unsaved Contact',
      );
      await t.pumpWidget(const SizedBox());
    },
  );
  test('long multilingual notes create a multipage PDF without truncating source history', () async {
    final original = repository.report();
    final note = 'José Niño\n${'Long retained care note. ' * 300}';
    final report = CareReport(
      circleId: original.circleId,
      start: original.start,
      end: original.end,
      timeZone: original.timeZone,
      verifiedAt: original.verifiedAt,
      snapshotCurrentTasks: const {},
      data: CircleData(
        patient: original.data.patient,
        members: original.data.members,
        tasks: original.data.tasks,
        handovers: [
          Handover(
            id: 'long',
            outgoingCaregiverId: 'caregiver',
            incomingCaregiverId: 'recipient',
            note: note,
            writtenAt: DateTime.utc(2030, 1, 2),
            pendingTaskSnapshot: [],
          ),
        ],
      ),
    );
    expect(careReportLines(report).join('\n'), contains(note));
    final bytes = await PdfCareReportExporter().generate(report);
    expect(ascii.decode(bytes.take(4).toList()), '%PDF');
    expect(report.data.handovers.single.note, note);
  });
  testWidgets(
    'uncertain contact creation requires review before another create attempt',
    (t) async {
      await show(t, EmergencyContactsPage(access: access));
      await tap(t, find.byKey(const ValueKey('add-contact')));
      await t.enterText(
        find.byKey(const ValueKey('contact-name')),
        'Possibly saved',
      );
      await t.enterText(
        find.byKey(const ValueKey('contact-relationship')),
        'Sibling',
      );
      await t.enterText(
        find.byKey(const ValueKey('contact-phone')),
        '09171234567',
      );
      repository.toolsFailure = TimeoutException('Fixture response lost');
      await tap(t, find.byKey(const ValueKey('save-contact')));
      expect(
        find.textContaining('may already have been added'),
        findsOneWidget,
      );
      expect(
        t
            .widget<FilledButton>(find.byKey(const ValueKey('save-contact')))
            .onPressed,
        isNull,
      );
      await tap(t, find.text('Return to contacts and review'));
      expect(find.text('Refresh contacts'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets('contacts page supports narrow screens and large text', (
    t,
  ) async {
    repository.data = repository.copy(contacts: [contact]);
    await session.load();
    t.view.physicalSize = const Size(320, 800);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await show(t, EmergencyContactsPage(access: access));
    await t.ensureVisible(find.byKey(const ValueKey('dial-contact-trusted')));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
