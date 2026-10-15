# BantayCare

Flutter care coordination with Supabase email/password authentication and patient-owned care circles. BantayCare coordinates scheduled tasks and caregiver handovers through a shared care circle.

Start with [Supabase setup](docs/SUPABASE_SETUP.md): apply the versioned SQL migrations, configure email confirmation/redirects, then supply the project URL and public publishable key using `--dart-define-from-file=config/supabase.json`. Without configuration the app displays a setup state.

## Current progress

- Welcome, login, and signup use emerald accents, locally bundled imagery, accessible controls, password visibility toggles, and keyboard-safe scrolling.
- Email/password signup collects a display name and Patient/Caregiver role. Login, confirmation/resend, password reset/recovery, session restoration, and logout are implemented.
- Patients create their own circle and issue expiring, single-use caregiver invites.
- Caregivers join with a server-validated invitation. Role alone grants no patient-record access.
- Only the patient owner can remove a caregiver after confirming their name and pending assignment count. The server revokes this circle's membership, clears pending assignments to **Needs assignment**, and preserves completed attribution and handover history using minimal circle-scoped historical identities. Removed recipients cannot acknowledge; member senders can still cancel. Other circles stay accessible.
- Today defaults to the current local date, with previous/next day controls, a Today shortcut, and a selectable week strip. Scheduled activities are ordered by time for the selected day; unfinished earlier tasks appear separately as overdue. Completed tasks never appear overdue, and new tasks default to the selected date.
- Members plan/edit pending tasks. Caregivers complete them with server-recorded identity/time, once. The patient owner and caregiver members can delete pending tasks after a title-specific confirmation; the server rejects completed tasks and preserves handover snapshots.
- Add task supports Does not repeat, Daily, and Selected weekdays, with local start/time, optional inclusive end, explicit schedule time zone and caregiver assignment. Server-generated occurrences are independent tasks with a permanent uniqueness ledger. Edit/delete applies only to one occurrence; confirmed Stop repeating stops generation and removes only future unfinished occurrences. Removal clears template assignments; future tasks show Needs assignment. See [recurring tasks, generation horizon and deployment](docs/RECURRING_TASKS.md). Migration 007 is applied successfully, as reported by the user; optional hourly Cron remains unverified.
- Caregivers send immutable handover notes and task snapshots to another caregiver. Only that recipient can acknowledge once; task completion is separate.
- Android/iOS caregivers can autosave one encrypted local handover draft per user/circle, with an optional recipient, save feedback, restart restoration, and confirmed discard. Valid offline access permits editing **Draft — not sent** only; shared records stay read-only. Sending requires internet, fresh membership/recipient checks, and review of current pending tasks. The server captures the final snapshot. Failed/uncertain sends retain the draft and a check-history warning; reconnect never sends it. Web remains an ephemeral online-only form. See [local handover drafts](docs/HANDOVER_DRAFTS.md).
- Handover history labels sent/received records, shows the newest first, and gives every circle member a clear details action. Successful creation confirms the recipient and opens the exact saved record. Original snapshots and current task status remain separate; deleted tasks show **Task deleted** without an invented deletion actor/time.
- View history provides direct access below the review queue. All/Received/Sent filters include awaiting, acknowledged and canceled records in the selected circle; terminal records leave review counts while retaining their details. Timeline entries size naturally for wrapped cancellation metadata.
- Only the original sender, still a circle member, can cancel an awaiting handover after confirmation with a reason. The server records actor/time and makes cancellation and acknowledgment mutually exclusive, once. Canceled history preserves notes/snapshots, displays its cancellation details, and leaves awaiting-review counts; existing Realtime signals refresh other members.
- Cloud writes await confirmation and are never queued offline. Android/iOS support encrypted, read-only cached care data for up to 24 hours after online membership verification, with a platform-protected key, user/circle isolation, last-sync messaging, expiry guards, and cleanup on logout/account change/revocation. Reconnect verifies membership before restoring writes. Web/desktop remain online-only. See [offline access and platform setup](docs/OFFLINE_ACCESS.md).
- Active-circle Realtime signals refresh tasks, handovers and memberships. Events are coalesced; reconnects refresh missed changes. Revocation clears inaccessible data, and old subscriptions/responses cannot repopulate another account/circle.
- Android/iOS caregivers can opt in to on-device task reminders from **Care Circle → Reminders**. Assigned, unfinished future tasks across successfully synced circles use generic lock-screen messages and standard inexact scheduling, without exact-alarm access. The nearest 60 tasks due within valid 24-hour verification are scheduled; sync changes and access cleanup reconcile them. Taps require fresh online account/circle checks. Web/desktop do not schedule reminders. See [reminder setup and limitations](docs/REMINDERS.md).
- The former Hive demo stays isolated on the device and is never uploaded or seeded into authenticated accounts.
- Versioned SQL migrations define profiles, circles, memberships, invitations, tasks, handovers, immutable task snapshots, RLS, and server-validated commands using authenticated identity and server timestamps.

Architecture: thin `main.dart`, shared theme/tokens/images, feature folders, testable Auth/cloud/offline-cache/reminder repositories, and a shared `CareState` UI contract. Reminder reconciliation decorates successful cache sync and cleanup; notification navigation reuses the cloud session. The encrypted authenticated cache uses a separate Hive box/path from the legacy demo repository. No service-role credentials belong in this app.

## Verification

### Automated checks — passed locally

- Dart formatting and `flutter analyze` with no issues.
- **313 Flutter tests passed**, covering schedules, authentication, care-circle isolation, tasks, Realtime, handovers, caregiver removal, encrypted offline access, drafts, and large-text/small-screen layouts. The 13 recurrence tests cover validation, selected calendar date/time-zone submission, occurrence scope, stopping, independent completion, offline restoration, failed writes, reminder reconciliation, snapshots, Realtime and accessibility. The 45 reminder tests cover eligibility, limits, permissions, cancellation, expiry, inexact-delivery grace, DST/time zones, scope and race isolation, storage/native failures, restart, authenticated notification navigation, Android heads-up configuration, installed/blocked channels, and settings access with permission granted. Notification APIs, native secure storage, Auth and cloud services use test doubles.
- **Previously passed; not rebuilt for the banner/recurrence changes:** Android debug APK build, without private Supabase configuration. This verifies compilation/native packaging, not notification delivery; the unconfigured build shows the existing setup state. Device/emulator checks were not independently repeated for these changes; user-reported emulator results are recorded below.
- **246 pgTAP assertions and 35 upgrade checks passed locally** (8 Realtime, 5 task deletion, 6 cancellation, 9 caregiver removal, 7 recurrence upgrade checks). The 57 new recurrence assertions cover generation boundaries, DST, duplicate prevention, stop/completion outcomes, removal, authorization and isolation. Existing authorization, history preservation and upgrade suites also pass. Automated checks applied migration 007 only to the local PGlite database. The user's hosted deployment is reported separately below; this backup does not change it.

Flutter authentication/cloud tests use test doubles. Database tests run in PGlite with a minimal Auth stub on one database connection; they do not run Supabase Auth, PostgREST, hosted Realtime WebSockets, email delivery, or simultaneous transactions. These results do not establish that hosted multi-account workflows work.

To reproduce, run `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze`, and `flutter test`. Install the database test dependencies with `npm.cmd ci --prefix tools/database_tests --ignore-scripts`, then run `node tools/database_tests/run.mjs`.

### Manually verified

On **2026-10-13**, the user reported that **migration 006 was applied successfully** and that the following flows work on the **Android emulator**:

- Caregiver removal works.
- Offline records remain available after reopening the app.
- Automatic sync resumes after reconnecting.
- Local handover drafts can be edited offline.
- Drafts restore after reopening the app.
- Manually sending a saved draft after reconnecting succeeds.

These are user-reported results, not independently repeated during the current work. They verify only the reported Android emulator flows. Physical-device, iOS, manual cache-expiry, and offline-revocation checks remain **unverified**, as do native secure-storage guarantees, signing, and backup/transfer behavior. Automated expiry/revocation tests passing does not establish those device-level results.

On **2026-10-15**, the user initially reported Android emulator reminder sound/tray delivery with a two-minute delay and no heads-up banner. After the notification fix, the user reports **sound and banner delivery working with inexact timing**. This verifies the reported emulator delivery only, not a timing guarantee. Existing installed channels may still need user settings changes, explained in [Android banner guidance](docs/REMINDERS.md#android-heads-up-banners). Physical-device/iOS delivery, the full permission/settings matrix, reboot/force-stop, and native expiry/removal checks remain **unverified**.

The user also reports **migration 007 applied successfully** and these **Android emulator** recurrence checks working:

- Occurrences complete independently.
- Refreshing does not create duplicates.
- Stop repeating preserves completed records and removes future unfinished occurrences.

These are user-reported results, not independently repeated during this backup. They do not verify Cron, simultaneous hosted requests, the complete zone/DST/authorization matrix, physical devices, or iOS; those checks remain **unverified**.

Rendered welcome, login, and signup screens were visually inspected during earlier UI work. Draft layout has automated small-screen/large-text/keyboard checks; new rendered device and hosted multi-account checks remain outstanding. Private configuration and build outputs remain ignored.

### Outstanding hosted tests and setup

**Migrations 006 and 007 are applied successfully, as reported by the user.** The emulator care/draft flows, reminder sound/banner delivery with inexact timing, and recurrence checks described above are reported working. The remaining detailed hosted/device checks below are not implied by those results. Cron and simultaneous hosted requests remain unverified. This backup does not inspect or modify the hosted database.

1. For a new environment, deploy migrations in filename order through `20261015000700_recurring_tasks.sql`. Do not reapply 006 or 007 to the project where they are reported successful. Applied migration files are unchanged and no data reset is needed. Review the optional hourly Cron and horizon behavior in [recurring task setup](docs/RECURRING_TASKS.md). Cron and the remaining hosted recurrence checks are unverified. See [Supabase setup](docs/SUPABASE_SETUP.md).
2. **Email delivery setup is still pending.** Configure the Supabase email provider/SMTP, sender, confirmation/reset templates, and redirect allowlist. Verify real signup confirmation, resend, and password-reset delivery and callbacks on the requesting device.
3. **Test a hosted patient and two caregivers.** Create and confirm three separate accounts. The patient creates a circle and two distinct invites; each caregiver redeems their own invite. Check malformed, expired, and reused codes, and confirm that another patient's circle stays inaccessible. Verify selected local dates, assignments, editing, and completion across sessions.
4. **Test hosted handovers end to end.** Follow the [handover access checklist](docs/SUPABASE_SETUP.md#handover-history-and-access). Send from caregiver A to B and verify confirmation, automatic opening, and All/Received/Sent history. Verify only B can acknowledge once and acknowledgment never completes tasks. Separately cancel an awaiting handover as A, then log in as B and open its canceled history/details in the same circle; verify reason/actor/time and unavailable acknowledgment. Check snapshot preservation and **Task deleted** after pending-task deletion. Follow the [deletion](docs/SUPABASE_SETUP.md#pending-task-deletion-migration) and [cancellation](docs/SUPABASE_SETUP.md#handover-cancellation-migration) checklists, including restart restoration and write failures.
5. Follow the [Realtime two-account checklist](docs/SUPABASE_SETUP.md#realtime-migration-and-setup). Verify live updates, reconnect/background recovery, membership removal, circle switching, logout, session restoration, token refresh, and uncertain-write messaging across accounts/devices. Run actual concurrent invite redemption, task completion/deletion, and handover cancellation/acknowledgment requests; local tests cover ordered outcomes only.
6. Complete the [caregiver removal checklist](docs/SUPABASE_SETUP.md#caregiver-removal-migration) beyond the reported working removal flow. Verify owner-only restrictions, immediate server revocation, two-session Realtime clearing, pending reassignment, unavailable recipients, preserved identities/history and access to other circles. Run removal against waiting care writes on separate connections in both orders; the complete isolation, delivery and concurrency checks remain unverified.
7. Complete the [mobile offline checklist](docs/OFFLINE_ACCESS.md#verification-and-remaining-device-checks). Android emulator reopening and automatic sync after reconnect are user-reported working; **physical-device, iOS, manual cache-expiry and offline-revocation checks remain unverified**. Also verify logout, account isolation, secure storage errors, and backup/transfer. Offline revocation cannot be immediate; an already verified device can retain read-only access until its 24-hour allowance expires. No new backend migration is required for offline access.
8. Complete the [local draft checklist](docs/HANDOVER_DRAFTS.md#setup-and-verification) beyond the user-reported Android emulator offline editing, reopening/restoration, and successful manual send after reconnect. Physical-device, iOS, expiry/cleanup, changed recipients/tasks during review, interrupted sends and history before retry, no automatic send on reconnect, and the full hosted multi-account checks remain unverified. Offline access permits private draft edits within the same verification allowance.
9. Follow the [reminder device checklist](docs/REMINDERS.md#verification). Test on signed Android/iOS builds, including denial, permission/channel changes, generic lock-screen content, multiple circles, time-zone/DST changes, expiry/removal, task changes, logout, notification taps, reboot and force-stop. Delivery may be delayed; remote changes require circle syncing. No SQL migration or cloud push setup is added.
10. Follow the [recurrence hosted checklist](docs/RECURRING_TASKS.md#verification-and-remaining-checks) beyond the reported independent completions, refresh without duplicates, and Stop repeating preservation/removal behavior. Verify optional Cron, simultaneous refreshes and completion/stop/removal races on separate connections, schedule zones/DST/end boundaries, removal/rejoining, Realtime, snapshots, offline restoration and physical-device/iOS recurring reminders. Automated single-connection database tests and sequential emulator refreshes do not verify hosted concurrency.

## Configuration and images

Only placeholder configuration examples belong in Git: `.env.example` and `config/supabase.example.json`. Real `.env` variants, private `config/` files, admin/service-role credentials, signing keys, device databases, dependency caches, and build outputs are ignored. Supply only the public Supabase URL and publishable key to Flutter; never put an admin or service-role key in the app.

Image paths live in `lib/app/app_images.dart`. See the [photo replacement and source/license guide](assets/images/README.md) and the [original AI placeholder provenance/prompt](assets/images/AUTH_HERO_PROVENANCE.md).
