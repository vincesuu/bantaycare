import 'dart:async';

import 'package:bantaycare/app/bantaycare_app.dart';
import 'package:bantaycare/features/auth/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'helpers/fake_authenticated_backend.dart';

void main() {
  Future<void> open(WidgetTester tester, FakeAuthRepository auth) async {
    addTearDown(auth.events.close);
    await tester.pumpWidget(
      BantayCareApp(auth: auth, cloudFactory: (_) => FakeCloudRepository()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder field(String name) => find.byKey(ValueKey('auth-$name'));
  TextField input(WidgetTester tester, String name) => tester.widget<TextField>(
    find.descendant(of: field(name), matching: find.byType(TextField)),
  );

  testWidgets('welcome opens signup and login, with working back navigation', (
    tester,
  ) async {
    await open(tester, FakeAuthRepository());
    expect(find.text('Care together.\nEvery day.'), findsOneWidget);
    for (final key in ['welcome-get-started', 'welcome-log-in']) {
      expect(
        tester.getSize(find.byKey(ValueKey(key))).height,
        greaterThanOrEqualTo(48),
      );
    }
    await tap(tester, find.text('Get started'));
    expect(find.text('Create your account'), findsOneWidget);
    expect(field('role'), findsOneWidget);
    await tap(tester, find.byTooltip('Back to welcome'));
    await tap(tester, find.text('Log in'));
    expect(find.text('Welcome back'), findsOneWidget);
    await tap(tester, find.text('Create an account'));
    expect(find.byTooltip('Back to welcome').hitTestable(), findsOneWidget);
    await tap(tester, find.byTooltip('Back to welcome'));
    await tap(tester, find.text('Log in'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Get started'), findsOneWidget);
    expect(field('password'), findsNothing);
  });

  testWidgets(
    'signup preserves Patient selection and independent password toggles',
    (tester) async {
      final auth = FakeAuthRepository();
      await open(tester, auth);
      await tap(tester, find.text('Get started'));
      await tester.enterText(field('name'), 'Test Patient');
      await tap(tester, field('role'));
      await tap(tester, find.text('Patient').last);
      await tester.enterText(field('email'), 'patient@example.test');
      await tester.enterText(field('password'), 'short');
      await tester.enterText(field('confirm-password'), 'short');
      await tap(tester, field('submit'));
      expect(find.text('Use at least 8 characters.'), findsOneWidget);
      expect(auth.signupCalls, 0);
      await tester.enterText(field('password'), 'password123');
      await tester.enterText(field('confirm-password'), 'password123');
      await tap(tester, find.byTooltip('Show password'));
      expect(input(tester, 'password').obscureText, isFalse);
      expect(input(tester, 'confirm-password').obscureText, isTrue);
      await tap(tester, find.byTooltip('Show password confirmation'));
      expect(input(tester, 'confirm-password').obscureText, isFalse);
      await tap(tester, find.byTooltip('Hide password'));
      expect(input(tester, 'password').controller!.text, 'password123');
      expect(input(tester, 'password').obscureText, isTrue);
      expect(input(tester, 'confirm-password').controller!.text, 'password123');
      await tap(tester, field('submit'));
      expect(auth.registeredRole, 'patient');
      expect(auth.registeredName, 'Test Patient');
      expect(find.text('Check your email'), findsOneWidget);
    },
  );

  testWidgets(
    'login validates, prevents repeat submissions, and exposes failure',
    (tester) async {
      final auth = _DeferredLoginAuthRepository();
      await open(tester, auth);
      await tap(tester, find.text('Log in'));
      await tap(tester, field('submit'));
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.text('Enter your password.'), findsOneWidget);
      expect(auth.loginCalls, 0);
      await tester.enterText(field('email'), 'patient@example.test');
      await tester.enterText(field('password'), 'password123');
      await tester.ensureVisible(field('submit'));
      await tester.tap(field('submit'));
      await tester.pump();
      expect(auth.loginCalls, 1);
      expect(tester.widget<FilledButton>(field('submit')).onPressed, isNull);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (widget) =>
                    widget is IconButton && widget.tooltip == 'Back to welcome',
              ),
            )
            .onPressed,
        isNull,
      );
      expect(input(tester, 'email').enabled, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Please wait…'), findsOneWidget);
      auth.result.completeError(
        const AuthException('Invalid credentials', code: 'invalid_credentials'),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Email or password is incorrect'),
        findsOneWidget,
      );
      expect(tester.widget<FilledButton>(field('submit')).onPressed, isNotNull);
      expect(input(tester, 'email').controller!.text, 'patient@example.test');
    },
  );

  testWidgets(
    'login confirmation resend remains reachable and validates email',
    (tester) async {
      final auth = FakeAuthRepository();
      await open(tester, auth);
      await tap(tester, find.text('Log in'));
      await tap(tester, find.text('Resend email confirmation'));
      await tap(tester, field('submit'));
      expect(auth.resendCalls, 0);
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      await tester.enterText(field('email'), 'patient@example.test');
      await tap(tester, field('submit'));
      expect(auth.resendCalls, 1);
      expect(find.textContaining('Confirmation requested.'), findsOneWidget);
      await tap(tester, find.text('Back to sign in'));
      expect(find.text('Welcome back'), findsOneWidget);
      expect(input(tester, 'email').controller!.text, 'patient@example.test');
    },
  );

  testWidgets(
    'welcome and forms scroll with large text and a visible keyboard',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 16);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, FakeAuthRepository());
      await tap(tester, find.text('Get started'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      await tester.ensureVisible(field('confirm-password'));
      await tester.showKeyboard(field('confirm-password'));
      await tester.enterText(field('confirm-password'), 'password123');
      await tap(tester, find.byTooltip('Show password confirmation'));
      expect(input(tester, 'confirm-password').controller!.text, 'password123');
      await tap(tester, field('submit'));
      expect(find.text('Enter your display name.'), findsOneWidget);
      expect(find.text('Choose patient or caregiver.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _DeferredLoginAuthRepository extends FakeAuthRepository {
  final result = Completer<AuthIdentity>();
  int loginCalls = 0;

  @override
  Future<AuthIdentity> login(String email, String password) {
    loginCalls++;
    return result.future;
  }
}
