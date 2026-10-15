import 'package:bantaycare/features/reminders/platform_reminder_repository.dart';
import 'package:bantaycare/features/reminders/reminder_models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  late PlatformReminderRepository repository;
  late List<MethodCall> calls;
  late bool allowed;
  late bool settingsOpened;
  Importance? installedImportance;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    calls = [];
    allowed = settingsOpened = true;
    installedImportance = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          switch (call.method) {
            case 'initialize':
              return true;
            case 'areNotificationsEnabled':
              return allowed;
            case 'openAppNotificationSettings':
              return settingsOpened;
            case 'getNotificationChannels':
              return [
                if (installedImportance != null)
                  {
                    'id': 'care_tasks_v1',
                    'name': 'Care task reminders',
                    'importance': installedImportance!.value,
                    'showBadge': true,
                    'bypassDnd': false,
                    'playSound': true,
                    'enableLights': false,
                    'enableVibration': true,
                    'ledColor': 0,
                    'audioAttributesUsage': 5,
                  },
              ];
            default:
              return null;
          }
        });
    repository = PlatformReminderRepository(project: 'test-project');
    await repository.initialize((_) {});
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('native schedule is heads-up eligible, private and inexact', () async {
    final now = DateTime.now().toUtc();
    await repository.schedule(
      ScheduledReminder(
        42,
        ReminderTarget(
          userId: 'caregiver',
          circleId: 'circle',
          taskId: 'task',
          dueAt: now.add(const Duration(hours: 1)),
          expiresAt: now.add(const Duration(hours: 24)),
          zone: 'Asia/Manila',
        ),
      ),
    );
    final arguments =
        calls.singleWhere((c) => c.method == 'zonedSchedule').arguments as Map;
    final details = arguments['platformSpecifics'] as Map;
    expect(arguments['title'], ScheduledReminder.title);
    expect(arguments['body'], ScheduledReminder.body);
    expect(details['channelId'], 'care_tasks_v1');
    expect(details['importance'], Importance.high.value);
    expect(details['priority'], Priority.high.value);
    expect(details['visibility'], NotificationVisibility.private.index);
    expect(details['scheduleMode'], 'inexactAllowWhileIdle');
    expect(details['fullScreenIntent'], isFalse);
    expect(
      details['channelAction'],
      AndroidNotificationChannelAction.createIfNotExists.index,
    );
    expect(calls.any((c) => c.method.startsWith('request')), isFalse);
    expect(calls.any((c) => c.method == 'deleteNotificationChannel'), isFalse);
  });

  for (final importance in [
    null,
    Importance.defaultImportance,
    Importance.high,
    Importance.none,
  ]) {
    test(
      'permission respects installed channel $importance without resetting it',
      () async {
        installedImportance = importance;
        expect(
          await repository.permissionGranted(),
          importance != Importance.none,
        );
        expect(
          calls.any(
            (c) =>
                c.method == 'deleteNotificationChannel' ||
                c.method == 'createNotificationChannel' ||
                c.method.startsWith('request'),
          ),
          isFalse,
        );
      },
    );
  }

  test('app-wide denial overrides channel importance', () async {
    allowed = false;
    installedImportance = Importance.high;
    expect(await repository.permissionGranted(), isFalse);
  });
  test(
    'settings opens without requesting permission or replacing channels',
    () async {
      await repository.openSettings();
      expect(calls.last.method, 'openAppNotificationSettings');
      expect(
        calls.any(
          (c) =>
              c.method.startsWith('request') ||
              c.method == 'deleteNotificationChannel',
        ),
        isFalse,
      );
      settingsOpened = false;
      await expectLater(repository.openSettings(), throwsStateError);
    },
  );
}
