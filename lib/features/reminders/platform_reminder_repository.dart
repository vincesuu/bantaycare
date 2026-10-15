import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'reminder_models.dart';
import 'reminder_repository.dart';

ReminderRepository platformReminderRepository(String project) =>
    !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)
    ? PlatformReminderRepository(project: project)
    : const NoReminderRepository();

class PlatformReminderRepository implements ReminderRepository {
  PlatformReminderRepository({required this.project});
  final String project;
  final _plugin = FlutterLocalNotificationsPlugin();
  final _storage = const FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  static const _settingKey = 'bantaycare.reminders.v1';
  bool _initialized = false;
  bool _launchHandled = false;
  @override
  bool get supported => true;
  @override
  Future<void> initialize(void Function(String?) onTap) async {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    final initialized = await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_care_reminder'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestSoundPermission: false,
          requestBadgePermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) => onTap(response.payload),
    );
    if (initialized != true) {
      throw StateError('Notification initialization failed.');
    }
    _initialized = true;
    if (!_launchHandled) {
      _launchHandled = true;
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) {
        onTap(launch?.notificationResponse?.payload);
      }
    }
  }

  @override
  Future<bool> readEnabled(String userId) async {
    final encoded = await _storage.read(key: _settingKey);
    if (encoded == null) return false;
    final value = jsonDecode(encoded) as Map<String, dynamic>;
    return value['project'] == project &&
        value['user'] == userId &&
        value['enabled'] == true;
  }

  @override
  Future<void> saveEnabled(String? userId, bool enabled) async {
    if (userId == null) {
      await _storage.delete(key: _settingKey);
      return;
    }
    await _storage.write(
      key: _settingKey,
      value: jsonEncode({
        'project': project,
        'user': userId,
        'enabled': enabled,
      }),
    );
  }

  @override
  Future<bool> permissionGranted() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()!;
      if (await android.areNotificationsEnabled() != true) return false;
      final channels = await android.getNotificationChannels();
      return channels
              ?.where((c) => c.id == 'care_tasks_v1')
              .firstOrNull
              ?.importance !=
          Importance.none;
    }
    final options = await _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()!
        .checkPermissions();
    return options?.isEnabled == true && options?.isAlertEnabled == true;
  }

  @override
  Future<bool> requestPermission() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()!
              .requestNotificationsPermission() ??
          false;
    }
    return await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()!
            .requestPermissions(alert: true, sound: true, badge: false) ??
        false;
  }

  @override
  Future<String> timezone() async =>
      (await FlutterTimezone.getLocalTimezone()).identifier;
  @override
  Future<List<PendingReminder>> pending() async => [
    for (final item in await _plugin.pendingNotificationRequests())
      PendingReminder(item.id, item.payload),
  ];
  @override
  Future<void> schedule(ScheduledReminder reminder) async {
    if (!reminder.target.dueAt.isAfter(DateTime.now().toUtc()) ||
        !reminder.target.expiresAt.isAfter(DateTime.now().toUtc())) {
      return;
    }
    final zoned = tz.TZDateTime.from(
      reminder.target.dueAt,
      tz.getLocation(reminder.target.zone),
    );
    await _plugin.zonedSchedule(
      id: reminder.id,
      title: ScheduledReminder.title,
      body: ScheduledReminder.body,
      scheduledDate: zoned,
      payload: reminder.target.payload,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'care_tasks_v1',
          'Care task reminders',
          channelDescription: 'Reminders for your assigned care tasks',
          // Existing Android channels retain their installed importance. Keep
          // this ID and let users enable banners in settings; never reset it.
          importance: Importance.high,
          priority: Priority.high,
          visibility: NotificationVisibility.private,
          icon: 'ic_care_reminder',
          onlyAlertOnce: true,
        ),
        iOS: DarwinNotificationDetails(presentBadge: false),
      ),
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);
  @override
  Future<void> cancelAll() => _plugin.cancelAll();
  @override
  Future<void> openSettings() async {
    final opened = defaultTargetPlatform == TargetPlatform.android
        ? await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()!
              .openAppNotificationSettings()
        : await _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >()!
              .openAppNotificationSettings();
    if (opened != true) {
      throw StateError('Could not open notification settings.');
    }
  }
}
