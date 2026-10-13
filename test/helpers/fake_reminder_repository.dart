import 'dart:async';

import 'package:bantaycare/features/reminders/reminder_models.dart';
import 'package:bantaycare/features/reminders/reminder_repository.dart';

class FakeReminderRepository implements ReminderRepository {
  @override
  bool supported = true;
  bool granted = true;
  bool requestResult = true;
  bool failSchedule = false;
  bool failCancel = false;
  bool failPreference = false;
  bool failInitialize = false;
  String zone = 'Asia/Manila';
  String? preferenceUser;
  bool preferenceEnabled = false;
  int requests = 0;
  int scheduleCalls = 0;
  int cancelAllCalls = 0;
  int settingsCalls = 0;
  Completer<void>? scheduleGate;
  Completer<void>? permissionGate;
  void Function(String?)? onTap;
  String? launchPayload;
  final scheduled = <int, ScheduledReminder>{};
  final canceled = <int>[];
  @override
  Future<void> initialize(void Function(String?) onTap) async {
    if (failInitialize) throw StateError('Test initialization failure');
    this.onTap = onTap;
    if (launchPayload != null) {
      final payload = launchPayload;
      launchPayload = null;
      onTap(payload);
    }
  }

  @override
  Future<bool> readEnabled(String userId) async =>
      preferenceUser == userId && preferenceEnabled;
  @override
  Future<void> saveEnabled(String? userId, bool enabled) async {
    if (failPreference) throw StateError('Test preference failure');
    preferenceUser = userId;
    preferenceEnabled = enabled;
  }

  @override
  Future<bool> permissionGranted() async => granted;
  @override
  Future<bool> requestPermission() async {
    requests++;
    await permissionGate?.future;
    granted = requestResult;
    return granted;
  }

  @override
  Future<String> timezone() async => zone;
  @override
  Future<List<PendingReminder>> pending() async => [
    for (final r in scheduled.values) PendingReminder(r.id, r.target.payload),
  ];
  @override
  Future<void> schedule(ScheduledReminder reminder) async {
    scheduleCalls++;
    if (failSchedule) throw StateError('Test schedule failure');
    await scheduleGate?.future;
    scheduled[reminder.id] = reminder;
  }

  @override
  Future<void> cancel(int id) async {
    if (failCancel) throw StateError('Test cancel failure');
    canceled.add(id);
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    if (failCancel) throw StateError('Test cancel failure');
    cancelAllCalls++;
    canceled.addAll(scheduled.keys);
    scheduled.clear();
  }

  @override
  Future<void> openSettings() async {
    settingsCalls++;
  }
}
