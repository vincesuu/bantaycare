# On-device caregiver task reminders

Android/iOS caregivers can opt in from **Care Circle → Reminders** (also available
from the circle picker). Reminders are off by default. The setting explains the
purpose before requesting notification permission; startup and syncing never
prompt. If permission is denied, **Open notification settings** opens the native
app settings. **Check permission and reminders** refreshes permission/scheduling
without repeatedly prompting. Patients cannot enable caregiver reminders.

## Scheduling and access

- Only the current authenticated caregiver's assigned, unfinished tasks with
  timestamps strictly later than now are eligible. Successfully synced circles
  on this device are included, even when another circle is currently selected.
- Each circle must have a valid cached caregiver membership, with successful
  online verification less than 24 hours old. Reminders are scheduled only for
  tasks due **before** that verification expires. Syncing renews the window;
  local draft edits, viewing cached care, and listing circles do not renew it.
  Tasks beyond the window wait for another successful circle sync.
- The nearest **60** eligible tasks across circles are scheduled, below the iOS
  pending-notification limit. The setting shows scheduled/deferred counts.
  Foreground reconciliation refills slots as tasks pass; opening the app is
  needed to refill when its process has been suspended or stopped.
- These are one-shot notifications. Stable user/circle/task IDs, collision
  handling, comparison with OS pending requests, and serialized/coalesced updates
  prevent duplicate schedules. Past-due tasks never generate catch-up alerts.
  Already-scheduled alarms that are waiting on the OS get up to one hour of
  delivery grace, bounded by their original verification expiry, while the app
  runs. They are not rescheduled as past-due alerts and still consume a slot.
  Delivered reminders remain cancellable when the task resolves or access ends.
- Supabase task timestamps remain absolute UTC instants. `flutter_timezone`
  obtains the device's IANA zone and `timezone` converts each instant with DST
  rules before scheduling. Resume and foreground checks detect zone changes;
  a zone change does not reinterpret the task as a different UTC instant.
- Android uses `AndroidScheduleMode.inexactAllowWhileIdle`. Neither exact-alarm
  permission nor full-screen/critical-alert access is requested. Delivery can be
  delayed by Doze, battery saving, notification settings, or OS/vendor policy.

`ReminderAwareCache` decorates the existing encrypted cache. Successful care
reads/writes already save a membership-checked circle; that save now reconciles
reminders. Consequently edits, completion, deletion, reassignment, and synced
membership changes update the local schedule. Existing Realtime invalidation
refreshes the active circle; other circles retain their last successfully synced
data until refreshed. **Remote changes require syncing.** No background cloud
push, offline care write, or replay queue is added. Offline views and encrypted
handover drafts retain their existing behavior.

Recurring occurrences are ordinary tasks with separate IDs and completion
records. Successful server sync materializes occurrences before this cache save;
stopping a schedule, deleting an occurrence, or removing its assignee reconciles
reminders through the same path. The server's 35-day generation horizon does not
extend the reminder's 24-hour verification allowance or 60-slot cap. See
[recurring task generation and setup](RECURRING_TASKS.md).

Logout, account changes, confirmed Auth denial, and confirmed removal cancel
notifications through the same scope-cleanup paths as care data. Removing one
circle preserves the user's other circles. Expiry cancels scheduled reminders
while the app runs; no task at/after expiry is initially scheduled. Pending work
is invalidated before asynchronous account changes can restore an old schedule.
Opt-in is scoped to this user/project/device using the existing platform secure
storage; logout/account change discards it. Native failures are reported without
pretending that scheduling or cancellation succeeded, and do not convert a
confirmed care write into a failed cloud write.

Requesting or detecting account deletion also clears authenticated care/drafts
and cancels this device's reminders. Cancellation does not turn reminders back
on automatically. A pending account cannot use notification navigation into
care. Other disconnected devices can retain previously scheduled generic alerts
until they learn the status or their existing access/delivery allowance expires;
there is no remote device-wipe guarantee. Native cleanup failures remain visible
with retry. See [account deletion](ACCOUNT_DELETION.md).

**Offline revocation cannot be immediate.** A disconnected device cannot learn
about server removal before reconnect. A reminder can reflect the last verified
schedule until that allowance expires. If the process is suspended/terminated,
it cannot run a Dart cancellation at expiry. The due-time cutoff prevents
scheduling later tasks, but an OS-delayed generic notification or previously
delivered notification may remain. Opening the app reconciles it. These are
platform delivery limits, not a remote-wipe guarantee.

## Notification privacy and navigation

### Android heads-up banners

Reminders now request `Importance.high` on Android 8+ and `Priority.high` for
older Android versions. The previous default importance/priority allowed sound
and notification-tray delivery without heads-up eligibility. Scheduling remains
`inexactAllowWhileIdle`; banner eligibility does not require exact-alarm access.
Generic content and private lock-screen visibility are unchanged.

The channel ID remains **care_tasks_v1**, named **Care task reminders**. Android
keeps an installed channel's original importance and user preferences; raising
the code's default does not upgrade that channel. We never delete/replace it or
ask users to reinstall or clear app data. Already-pending notifications may also
retain their previous priority; fresh schedules use the new defaults.

If you hear sound but see no banner:

1. Open **Care Circle → Reminders → Open notification settings**. This action
   stays available even when notification permission is already granted.
2. Allow BantayCare notifications, then select **Care task reminders** under
   notification categories. The category appears once a reminder is scheduled.
   Some manufacturers first require enabling notification categories in system
   settings. Alternatively, touch and hold a delivered reminder to find its
   category settings.
3. Select the alerting/highest interruptive importance option and enable
   **Pop on screen**, **Show as pop-up**, or **banners**, depending on Android/OEM
   wording. Android's labels may call heads-up importance **Urgent**. Ensure the
   category is not silent. No channel reset is needed.
4. Review **Do Not Disturb/Modes** and its visual-notification restrictions,
   app/category settings, and manufacturer policies. These can suppress banners
   even with notification permission and high importance. Android notification
   cooldown can also reduce repeated interruptions. BantayCare does not bypass
   these settings or request DND policy access.
5. Return to BantayCare and tap **Check permission and reminders**, then test a
   future assigned task while the device is unlocked. Permission checking tests
   app-wide access and a blocked channel; permission granted is not a promise of
   heads-up delivery. Standard alarms can still arrive late.

See [Android channel importance and immutable settings](https://developer.android.com/develop/ui/compose/notifications/channels)
and [notification importance, Do Not Disturb, and cooldown](https://developer.android.com/develop/ui/compose/notifications).

### Private content and authorized task access

The notification title is **BantayCare reminder**; its generic message asks the
user to open the app to check a scheduled care task. No patient names, task titles,
instructions, care notes, or historical identities are sent to the OS. Android
also uses private lock-screen visibility. Payloads contain only scope/task IDs,
UTC due/expiry timestamps, a zone, and a format version, with no credentials.
The OS notification subsystem retains this metadata outside the encrypted care
cache.

Taps from a running app or cold launch pass through restored authenticated
routing. A payload is an untrusted locator, not authorization. The account must
match; a fresh online membership-checked circle read must succeed before task
details are shown. Offline cached data is not used to authorize a notification
tap, even when ordinary offline viewing is allowed. Auth changes discard the
route and in-flight results. Confirmed denial during a reminder access check
also clears an existing active view of that circle, without clearing other
circles; confirmed Auth denial clears every scope. Removed circles show access
feedback. A task missing
from an authorized read shows **Task deleted**, without inventing deletion audit
information. Tapping never completes or modifies a task.

## Packages and native setup

Run `flutter pub get`, then rebuild the native app:

- `flutter_local_notifications` **22.3.2** supplies notifications, permission
  checks/requests, settings links, pending requests, and response callbacks.
- `flutter_timezone` **5.1.1** supplies the device IANA zone.
- `timezone` **0.11.2** supplies zone-aware conversion and bundled timezone data.
  Keep the dependency/data updated when governments change time-zone rules.

Android adds `POST_NOTIFICATIONS`, the plugin's non-exported scheduled-notification
receiver, a local monochrome icon and shrinker keep rule, and core-library
desugaring (`desugar_jdk_libs:2.1.4`). The existing Java 17, AGP 9.1, and Flutter
compile SDK meet the plugin requirements. There is no exact-alarm permission,
boot receiver, boot permission, background service, or battery-exemption request.

**Android reboot/force-stop:** alarms may be cleared or blocked. Reopen the app to
rebuild eligible reminders and sync for remote changes. A boot receiver that
blindly reschedules the plugin's old saved list is deliberately omitted: it could
replay past-due or expired reminders. Clearing the app from recents is not the
same as force-stop, and vendor behavior varies. Do not promise delivery while
force-stopped. Process shutdown also prevents foreground slot refilling.

iOS sets the existing Flutter AppDelegate as `UNUserNotificationCenter` delegate.
Initialization disables automatic permission prompts and requests no badges,
critical alerts, or background modes. Existing Keychain setup protects the opt-in
setting. Build/sign on macOS and verify delivery, settings, cold launches, and
app lifecycle on a signed device. Windows cannot validate iOS native integration.

Web/desktop expose an unavailable setting and do not initialize native reminders
or schedule browser/desktop notifications. Supabase session persistence is
unchanged. No SQL migration, cloud push service, or backend configuration is added.

## Verification

Passed locally for the banner fix: formatting (99 files unchanged),
`flutter analyze` with no issues, and **300 Flutter tests** (45 reminder tests
across the controller/UI and Android repository suites). Eight new regressions
cover native high importance/priority with private/inexact configuration,
installed/blocked channels, app-wide denial, settings failures, and access to
settings while permission is granted. Native method calls are intercepted; these
checks do not prove OS banner delivery.

Previously passed, not rebuilt for this fix: the Android debug APK build without
private Supabase configuration. The merged Android manifest was checked for notification
permission and the scheduling receiver; no exact-alarm or boot permissions are
present. SQL objects did not change, so database tests were not rerun. No iOS build
was possible on this Windows workspace.

Run `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze`,
`flutter test`, and `flutter build apk --debug`. The debug build can compile without
private Supabase configuration; it then displays the existing setup state.

`reminders_test.dart` and `android_reminder_repository_test.dart` exercise planning,
native notification configuration/settings, limits, timestamp/expiry boundaries,
DST, stable IDs, multiple circles, sync reconciliation, permission denial,
failures, logout/account isolation, removal, expiry, restart, and authenticated
notification navigation. Notification APIs, secure settings, Auth and cloud
services are test doubles. Existing offline/draft tests remain part of the full
suite. Automated checks and an Android build do not establish actual OS delivery.

On **2026-10-15**, the user reported manually verified reminder sound and tray
delivery on the **Android emulator**, with a **two-minute delay**. No heads-up
banner appeared in that initial check. After the fix, the user reports **sound
and banner delivery working with inexact timing** on the emulator. These are
user-reported observations, not a timing guarantee or independently repeated
tests. Physical-device and iOS delivery remain **unverified**, as do the full
permission/settings, lifecycle and timing checks below. Still check:

1. On Android 13+ and signed iOS, enable reminders with context; deny, grant in
   settings, revoke, and re-enable. Confirm no prompt on login or sync, no patient
   reminders, generic lock-screen text, and actionable native failure feedback.
2. Sync multiple circles and compare reminders with assigned future tasks. Edit,
   complete, delete, reassign, remove membership, log out, and switch accounts.
   Exercise pending native schedules and cloud reads during those changes.
3. Test actual delivery under Doze, vendor battery restrictions, background,
   process death, reboot, and force-stop. Reopen and ensure no past-due floods.
   Confirm slot refilling after exceeding the cap and the verification cutoff.
4. Test timezone changes and both DST transitions, manual clock changes, expiry,
   and removal while offline. Verify the documented delayed-delivery limits and
   online revalidation before task details on taps.
5. Tap while foreground/background/terminated, with another account, after a
   deleted task or revoked circle, and during interrupted/failed network reads.
   Check accessibility, 200% text, small screens, and permission/settings return.

Beyond the reported emulator sound/banner delivery, physical-device, iOS, hosted
multi-account, and native expiry/revocation/force-stop/reboot checks remain
unverified. Cron and simultaneous hosted recurrence requests are also unverified;
emulator notification delivery does not establish either.
No remote migrations were applied. Existing versioned SQL migrations are unchanged.

Official sources: [plugin setup and limitations](https://pub.dev/packages/flutter_local_notifications),
[device time zones](https://pub.dev/packages/flutter_timezone),
[timezone conversion](https://pub.dev/packages/timezone),
[Android inexact alarms](https://developer.android.com/develop/background-work/services/alarms),
[Android notification permission](https://developer.android.com/develop/ui/compose/notifications/notification-permission),
and [Apple notification authorization](https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications).
