import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_components.dart';
import 'reminder_controller.dart';

class RemindersPage extends StatelessWidget {
  const RemindersPage({
    super.key,
    required this.reminders,
    required this.isCaregiver,
  });
  final ReminderController reminders;
  final bool isCaregiver;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: reminders,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      body: SafeArea(
        child: CarePage(
          children: [
            Text(
              'Task reminders on this device',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            const Text(
              'Get a notification for your assigned, unfinished future tasks. Lock-screen messages contain no patient names, task details, or care notes.',
            ),
            const SizedBox(height: 16),
            if (!reminders.supported)
              const Text(
                'Local reminders are available on Android and iOS. This platform stays online-only.',
              )
            else if (!isCaregiver)
              const Text(
                'Task reminders are for caregiver accounts. Patient accounts do not receive them.',
              )
            else ...[
              CarePanel(
                padding: 12,
                child: SwitchListTile.adaptive(
                  key: const ValueKey('enable-reminders'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enable task reminders'),
                  subtitle: const Text(
                    'Only on this device; no cloud push notifications.',
                  ),
                  value: reminders.enabled,
                  onChanged:
                      reminders.busy ||
                          !reminders.canEnable && !reminders.enabled
                      ? null
                      : (value) => reminders.setEnabled(value),
                ),
              ),
              if (!reminders.canEnable)
                const Text(
                  'Sync a care circle online with your caregiver membership first. Verified access expires after 24 hours.',
                ),
              if (!reminders.permissionGranted)
                const Text(
                  'Notifications are not allowed. Enabling reminders requests access. If you already denied access, allow BantayCare notifications in system settings, then return here.',
                ),
              if (!kIsWeb &&
                  defaultTargetPlatform == TargetPlatform.android) ...[
                const SizedBox(height: 20),
                const CareHeading(
                  'Sound but no banner?',
                  icon: Icons.notifications_active_outlined,
                ),
                const SizedBox(height: 8),
                const Text(
                  'In system notification settings, select Care task reminders, choose Alerting or High importance, and enable Pop on screen, Show as pop-up, or banners (names vary by device). If categories are hidden, enable notification categories in system settings first. The category appears after your first reminder is scheduled.',
                ),
                const SizedBox(height: 8),
                const Text(
                  'Existing installations keep their previous channel settings; an app update cannot raise them. Notification permission alone does not enable banners. Android settings, Do Not Disturb, and device policies can suppress banners even when reminders make a sound. Return here and check permission and reminders after changing settings.',
                ),
              ],
              CareActionRow(
                key: const ValueKey('reminder-system-settings'),
                label: 'Open notification settings',
                icon: Icons.settings_outlined,
                onTap: reminders.busy ? null : reminders.openSettings,
              ),
              Semantics(
                liveRegion: true,
                child: Text(
                  reminders.busy
                      ? 'Updating local reminders…'
                      : '${reminders.scheduledCount} reminders scheduled${reminders.deferredCount > 0 ? ', ${reminders.deferredCount} waiting for a scheduling slot' : ''}.',
                ),
              ),
            ],
            if (reminders.busy) const CareLoading('Updating local reminders…'),
            if (reminders.error != null) CareFeedback(reminders.error!),
            if (reminders.supported)
              CareActionRow(
                key: const ValueKey('refresh-reminders'),
                label: 'Check permission and reminders',
                icon: Icons.refresh,
                onTap: reminders.busy ? null : reminders.retry,
              ),
            const SizedBox(height: 24),
            const CareHeading('Sync and delivery', icon: Icons.sync),
            const SizedBox(height: 8),
            const Text(
              'Reminders include successfully synced circles on this device. Refresh each circle to get schedule, assignment, and membership changes from others.',
            ),
            const SizedBox(height: 12),
            const Text(
              'Up to 60 nearest tasks are scheduled, only when due before the circle’s verified 24-hour access expires. Open and sync regularly to renew access and refill the schedule. Past-due tasks do not generate catch-up alerts.',
            ),
            const SizedBox(height: 12),
            const Text(
              'Delivery may be delayed by battery saving or device settings. Exact-alarm access is not requested. On Android, force-stop or reboot can interrupt reminders; reopen the app to rebuild them.',
            ),
            const SizedBox(height: 12),
            const Text(
              'Tapping a reminder requires internet to check your current account and circle access before opening the task. Other offline viewing and local drafts remain available within valid access.',
            ),
          ],
        ),
      ),
    ),
  );
}
