import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Existing workflow tests enter the app through the real first-launch action.
Future<void> finishWelcome(WidgetTester tester) async {
  final start = find.byKey(const ValueKey('get-started'));
  if (start.evaluate().isEmpty) return;
  await tester.ensureVisible(start);
  await tester.pumpAndSettle();
  await tester.tap(start);
  await tester.pumpAndSettle();
}
