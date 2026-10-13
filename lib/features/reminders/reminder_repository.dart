import 'reminder_models.dart';

abstract class ReminderRepository {
  bool get supported;
  Future<void> initialize(void Function(String?) onTap);
  Future<bool> readEnabled(String userId);
  Future<void> saveEnabled(String? userId, bool enabled);
  Future<bool> permissionGranted();
  Future<bool> requestPermission();
  Future<String> timezone();
  Future<List<PendingReminder>> pending();
  Future<void> schedule(ScheduledReminder reminder);
  Future<void> cancel(int id);
  Future<void> cancelAll();
  Future<void> openSettings();
}

class NoReminderRepository implements ReminderRepository {
  const NoReminderRepository();
  @override
  bool get supported => false;
  @override
  Future<void> initialize(void Function(String?) onTap) async {}
  @override
  Future<bool> readEnabled(String userId) async => false;
  @override
  Future<void> saveEnabled(String? userId, bool enabled) async {}
  @override
  Future<bool> permissionGranted() async => false;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<String> timezone() async => 'UTC';
  @override
  Future<List<PendingReminder>> pending() async => [];
  @override
  Future<void> schedule(ScheduledReminder reminder) async {}
  @override
  Future<void> cancel(int id) async {}
  @override
  Future<void> cancelAll() async {}
  @override
  Future<void> openSettings() async {}
}
