import 'package:bantaycare/shared/widgets/care_composition.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/app/supabase_config.dart';
import 'package:bantaycare/shared/data/cloud_repository.dart';
import 'package:bantaycare/features/auth/auth_controller.dart';
import 'package:bantaycare/features/auth/auth_repository.dart';

import 'helpers/fake_authenticated_backend.dart';

void main() {
  Future<void> tap(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder);
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  Future<void> app(
    WidgetTester t,
    FakeAuthRepository auth,
    FakeCloudRepository cloud,
  ) async {
    await t.pumpWidget(BantayCareApp(auth: auth, cloudFactory: (_) => cloud));
    await t.pumpAndSettle();
  }

  test('public configuration rejects secret and service-role credentials', () {
    final token =
        'e30.${base64Url.encode(utf8.encode('{"role":"service_role"}'))}.signature';
    for (final key in ['sb_secret_example', token]) {
      expect(
        SupabaseConfig(
          url: 'https://example.supabase.co',
          publishableKey: key,
        ).issue,
        contains('forbidden'),
      );
    }
    expect(
      const SupabaseConfig(
        url: 'https://example.supabase.co',
        publishableKey: 'sb_publishable_example',
      ).issue,
      isNull,
    );
  });
  testWidgets('missing configuration shows setup and never seeds demo', (
    t,
  ) async {
    await t.pumpWidget(
      const BantayCareApp(
        config: SupabaseConfig(url: '', publishableKey: ''),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Connect BantayCare'), findsOneWidget);
    expect(find.text('Today'), findsNothing);
    expect(find.text('Fictional demo data'), findsNothing);
  });
  testWidgets(
    'signup validates fields and routes to confirmation without a session',
    (t) async {
      final auth = FakeAuthRepository();
      addTearDown(auth.events.close);
      await app(t, auth, FakeCloudRepository());
      await tap(t, find.text('Get started'));
      await tap(t, find.byKey(const ValueKey('auth-submit')));
      expect(find.text('Enter your display name.'), findsOneWidget);
      expect(find.text('Choose patient or caregiver.'), findsOneWidget);
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.text('Enter your password.'), findsOneWidget);
      expect(auth.signupCalls, 0);
      await t.enterText(
        find.byKey(const ValueKey('auth-name')),
        'New Caregiver',
      );
      await t.enterText(
        find.byKey(const ValueKey('auth-email')),
        'new@example.test',
      );
      await t.enterText(
        find.byKey(const ValueKey('auth-password')),
        'password123',
      );
      await t.enterText(
        find.byKey(const ValueKey('auth-confirm-password')),
        'different',
      );
      await tap(t, find.byKey(const ValueKey('auth-role')));
      await tap(t, find.text('Caregiver').last);
      await tap(t, find.byKey(const ValueKey('auth-submit')));
      expect(find.text('Passwords must match.'), findsOneWidget);
      await t.enterText(
        find.byKey(const ValueKey('auth-confirm-password')),
        'password123',
      );
      await tap(t, find.byKey(const ValueKey('auth-submit')));
      expect(auth.registeredRole, 'caregiver');
      expect(auth.registeredName, 'New Caregiver');
      expect(find.text('Check your email'), findsOneWidget);
      expect(find.text('Today'), findsNothing);
      await tap(t, find.byKey(const ValueKey('auth-submit')));
      expect(auth.resendCalls, 1);
    },
  );
  testWidgets('login errors and reset requests are actionable', (t) async {
    final auth = FakeAuthRepository();
    addTearDown(auth.events.close);
    await app(t, auth, FakeCloudRepository());
    await tap(t, find.text('Log in'));
    await t.enterText(
      find.byKey(const ValueKey('auth-email')),
      'someone@example.test',
    );
    await t.enterText(
      find.byKey(const ValueKey('auth-password')),
      'password123',
    );
    auth.failure = const AuthException(
      'Invalid credentials',
      code: 'invalid_credentials',
    );
    await tap(t, find.byKey(const ValueKey('auth-submit')));
    expect(
      find.textContaining('Email or password is incorrect'),
      findsOneWidget,
    );
    auth.failure = null;
    await tap(t, find.text('Forgot password?'));
    await tap(t, find.byKey(const ValueKey('auth-submit')));
    expect(auth.resetCalls, 1);
    expect(find.textContaining('If this email has an account'), findsOneWidget);
  });
  testWidgets(
    'session restoration enters real care; logout removes routes and data',
    (t) async {
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'care@example.test');
      addTearDown(auth.events.close);
      final cloud = FakeCloudRepository()..joined = true;
      await app(t, auth, cloud);
      expect(find.byType(CareFloatingNavigation), findsOneWidget);
      expect(find.text('Fictional demo data'), findsNothing);
      await tap(t, find.text('Care Circle'));
      expect(find.text('Your account'), findsOneWidget);
      expect(find.text('Acting as (demo)'), findsNothing);
      expect(find.text('Reset demo data'), findsNothing);
      await tap(t, find.text('Sign out'));
      expect(find.text('Get started'), findsOneWidget);
      expect(find.text('Test Patient'), findsNothing);
    },
  );
  testWidgets(
    'membership requires a valid invite; empty care is not demo-seeded',
    (t) async {
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'care@example.test');
      addTearDown(auth.events.close);
      final cloud = FakeCloudRepository();
      cloud.data = CircleData(
        patient: cloud.data.patient,
        members: cloud.data.members,
        tasks: [],
        handovers: [],
      );
      await app(t, auth, cloud);
      expect(find.text('Today'), findsNothing);
      await tap(t, find.byKey(const ValueKey('circle-submit')));
      expect(cloud.redemptionCalls, 0);
      await t.enterText(
        find.byKey(const ValueKey('invite-code')),
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      );
      await tap(t, find.byKey(const ValueKey('circle-submit')));
      expect(find.textContaining('Could not join.'), findsOneWidget);
      await t.enterText(
        find.byKey(const ValueKey('invite-code')),
        '0123456789abcdef0123456789abcdef',
      );
      await tap(t, find.byKey(const ValueKey('circle-submit')));
      expect(find.byType(CareFloatingNavigation), findsOneWidget);
      expect(find.text('No tasks yet'), findsOneWidget);
      await tap(t, find.text('Handover'));
      expect(find.text('No handovers yet'), findsOneWidget);
      expect(
        await cloud
            .redeemInvite('0123456789abcdef0123456789abcdef')
            .then((_) => false, onError: (_) => true),
        isTrue,
      );
    },
  );
  testWidgets('recovery routes away from care and updates password', (t) async {
    final auth = FakeAuthRepository()
      ..user = const AuthIdentity('caregiver', 'care@example.test');
    addTearDown(auth.events.close);
    final cloud = FakeCloudRepository()..joined = true;
    await app(t, auth, cloud);
    auth.emit(auth.user, recovery: true);
    await t.pumpAndSettle();
    expect(find.text('Choose a new password'), findsOneWidget);
    expect(find.text('Today'), findsNothing);
    await t.enterText(
      find.byKey(const ValueKey('auth-password')),
      'newpassword123',
    );
    await t.enterText(
      find.byKey(const ValueKey('auth-confirm-password')),
      'newpassword123',
    );
    await tap(t, find.byKey(const ValueKey('auth-submit')));
    expect(auth.updatedPassword, 'newpassword123');
    expect(find.byType(CareFloatingNavigation), findsOneWidget);
  });
  testWidgets('restoration failure offers retry and never opens care', (
    t,
  ) async {
    final auth = FakeAuthRepository()..failure = StateError('offline');
    addTearDown(auth.events.close);
    await app(t, auth, FakeCloudRepository());
    expect(find.text('Session could not be restored'), findsOneWidget);
    expect(find.text('Today'), findsNothing);
    auth.failure = null;
    await tap(t, find.text('Retry session restoration'));
    expect(find.text('Get started'), findsOneWidget);
  });
  testWidgets('auth expiry discards an open patient detail route', (t) async {
    final auth = FakeAuthRepository()
      ..user = const AuthIdentity('caregiver', 'care@example.test');
    addTearDown(auth.events.close);
    await app(t, auth, FakeCloudRepository()..joined = true);
    await tap(t, find.byKey(const ValueKey('view-next-task')));
    expect(find.text('Task details'), findsOneWidget);
    auth.emit(null);
    await t.pumpAndSettle();
    expect(find.text('Get started'), findsOneWidget);
    expect(find.text('Task details'), findsNothing);
    expect(find.text('Test Patient'), findsNothing);
  });
  testWidgets(
    'patient creates their own empty circle and sees no demo controls',
    (t) async {
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('patient', 'patient@example.test');
      addTearDown(auth.events.close);
      final cloud = FakeCloudRepository(userId: 'patient', role: 'patient');
      cloud.data = CircleData(
        patient: cloud.data.patient,
        members: [cloud.data.members.first],
        tasks: [],
        handovers: [],
      );
      await app(t, auth, cloud);
      expect(find.text('Create your care circle'), findsOneWidget);
      await tap(t, find.byKey(const ValueKey('circle-submit')));
      expect(find.text('No tasks yet'), findsOneWidget);
      await tap(t, find.text('Care Circle'));
      expect(find.text('Create single-use invite'), findsOneWidget);
      expect(find.text('No caregivers yet'), findsOneWidget);
      await tap(t, find.text('Create single-use invite'));
      expect(find.text('0123456789abcdef0123456789abcdef'), findsOneWidget);
      expect(find.text('Reset demo data'), findsNothing);
    },
  );
  testWidgets(
    'auth and membership forms support small screens and large text',
    (t) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final auth = FakeAuthRepository();
      addTearDown(auth.events.close);
      await app(t, auth, FakeCloudRepository());
      await tap(t, find.text('Get started'));
      await tap(t, find.byKey(const ValueKey('auth-submit')));
      expect(t.takeException(), isNull);
      auth.emit(const AuthIdentity('caregiver', 'care@example.test'));
      await t.pumpAndSettle();
      await tap(t, find.byKey(const ValueKey('circle-submit')));
      expect(find.text('Enter the 32-character invite code.'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('system back returns from a nested task detail', (t) async {
    final auth = FakeAuthRepository()
      ..user = const AuthIdentity('caregiver', 'care@example.test');
    addTearDown(auth.events.close);
    await app(t, auth, FakeCloudRepository()..joined = true);
    await tap(t, find.byKey(const ValueKey('view-next-task')));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Task details'), findsNothing);
    expect(find.byType(CareFloatingNavigation), findsOneWidget);
  });
  testWidgets(
    'failed cloud completion stays pending and offers refresh before retry',
    (t) async {
      final auth = FakeAuthRepository()
        ..user = const AuthIdentity('caregiver', 'care@example.test');
      addTearDown(auth.events.close);
      final cloud = FakeCloudRepository()
        ..joined = true
        ..failWrite = true;
      await app(t, auth, cloud);
      await tap(t, find.byKey(const ValueKey('view-next-task')));
      await tap(t, find.text('Mark complete'));
      expect(
        find.textContaining('Cloud update could not be confirmed'),
        findsOneWidget,
      );
      expect(cloud.data.tasks.single.isComplete, isFalse);
      cloud.failWrite = false;
      await tap(t, find.text('Refresh care data'));
      await tap(t, find.text('Mark complete'));
      expect(cloud.data.tasks.single.isComplete, isTrue);
      expect(find.text('Mark complete'), findsNothing);
      expect(
        find.textContaining('Completed by Test Caregiver'),
        findsOneWidget,
      );
    },
  );
  testWidgets('membership refresh failure clears an open detail safely', (
    t,
  ) async {
    final auth = FakeAuthRepository()
      ..user = const AuthIdentity('caregiver', 'care@example.test');
    addTearDown(auth.events.close);
    final cloud = FakeCloudRepository()..joined = true;
    await app(t, auth, cloud);
    await tap(t, find.byKey(const ValueKey('view-next-task')));
    cloud.joined = false;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('Care data unavailable'), findsOneWidget);
    expect(find.text('A care task'), findsNothing);
    expect(t.takeException(), isNull);
  });
  test('late restoration cannot overwrite a newer auth event', () async {
    final auth = FakeAuthRepository()..restoration = Completer<AuthIdentity?>();
    final state = AuthController(auth);
    final start = state.start();
    auth.emit(const AuthIdentity('new-user', 'new@example.test'));
    auth.restoration!.complete(
      const AuthIdentity('old-user', 'old@example.test'),
    );
    await start;
    expect(state.identity!.id, 'new-user');
    state.dispose();
    await auth.events.close();
  });
}
