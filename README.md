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
- Caregivers send immutable handover notes and task snapshots to another caregiver. Only that recipient can acknowledge once; task completion is separate.
- Handover history labels sent/received records, shows the newest first, and gives every circle member a clear details action. Successful creation confirms the recipient and opens the exact saved record. Original snapshots and current task status remain separate; deleted tasks show **Task deleted** without an invented deletion actor/time.
- View history provides direct access below the review queue. All/Received/Sent filters include awaiting, acknowledged and canceled records in the selected circle; terminal records leave review counts while retaining their details. Timeline entries size naturally for wrapped cancellation metadata.
- Only the original sender, still a circle member, can cancel an awaiting handover after confirmation with a reason. The server records actor/time and makes cancellation and acknowledgment mutually exclusive, once. Canceled history preserves notes/snapshots, displays its cancellation details, and leaves awaiting-review counts; existing Realtime signals refresh other members.
- Cloud writes await confirmation. A memory cache scoped by user/circle is cleared on logout/scope changes; refresh and errors are explicit.
- Active-circle Realtime signals refresh tasks, handovers and memberships. Events are coalesced; reconnects refresh missed changes. Revocation clears inaccessible data, and old subscriptions/responses cannot repopulate another account/circle.
- The former Hive demo stays isolated on the device and is never uploaded or seeded into authenticated accounts.
- Versioned SQL migrations define profiles, circles, memberships, invitations, tasks, handovers, immutable task snapshots, RLS, and server-validated commands using authenticated identity and server timestamps.

Architecture: thin `main.dart`, shared theme/tokens/images, feature folders, testable Auth/cloud repositories, and a shared `CareState` UI contract. The legacy Hive repository remains to preserve old demo data and regression tests. No service-role credentials belong in this app.

## Verification

### Automated checks — passed locally

- Dart formatting and `flutter analyze` with no issues.
- **192 Flutter tests**, covering selected-date boundaries/creation, authentication routing, membership isolation, task editing/completion/deletion, Realtime refresh/cleanup, handover creation/access, recipient-only acknowledgment, sender-only cancellation, and owner-only caregiver removal. Removal regressions cover confirmation/counts, failures, retained history, pending reassignment, invalidated editor selections, active-circle clearing and navigation to another circle. Navigation and accessibility checks include layouts at 320dp/200% text with keyboard insets.
- **189 pgTAP assertions** and **28 upgrade checks**: 8 for Realtime, 5 for task deletion, 6 for handover cancellation, and 9 for caregiver removal. These check authorization, revoked reads/writes, pending unassignment, cross-circle isolation, minimal historical identities, immutable snapshots, cancellation audit fields, existing-data preservation, and ordered write/status outcomes.

Flutter authentication/cloud tests use test doubles. Database tests run in PGlite with a minimal Auth stub on one database connection; they do not run Supabase Auth, PostgREST, hosted Realtime WebSockets, email delivery, or simultaneous transactions. These results do not establish that hosted multi-account workflows work.

To reproduce, run `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze`, and `flutter test`. Install the database test dependencies with `npm.cmd ci --prefix tools/database_tests --ignore-scripts`, then run `node tools/database_tests/run.mjs`.

### Manually verified

Rendered welcome, login, and signup screens were visually inspected during earlier UI work. The current schedule, deletion, cancellation, history, and caregiver removal changes were checked through automated widget tests; no hosted patient/caregiver workflow is marked manually verified. The previous backup review also checked the Git diff, ignore rules, and placeholder configuration examples without reading private configuration values.

### Outstanding hosted tests and setup

**Migration 006 deployment and hosted testing are unconfirmed.** This backup does not apply migrations or verify the hosted database.

1. Deploy unapplied migrations in filename order, through `20261011000600_caregiver_removal.sql`. Update all app sessions before using removal so they support null assignments and historical identities. Applied migrations are unchanged and no data reset is needed. See [Supabase setup](docs/SUPABASE_SETUP.md).
2. **Email delivery setup is still pending.** Configure the Supabase email provider/SMTP, sender, confirmation/reset templates, and redirect allowlist. Verify real signup confirmation, resend, and password-reset delivery and callbacks on the requesting device.
3. **Test a hosted patient and two caregivers.** Create and confirm three separate accounts. The patient creates a circle and two distinct invites; each caregiver redeems their own invite. Check malformed, expired, and reused codes, and confirm that another patient's circle stays inaccessible. Verify selected local dates, assignments, editing, and completion across sessions.
4. **Test hosted handovers end to end.** Follow the [handover access checklist](docs/SUPABASE_SETUP.md#handover-history-and-access). Send from caregiver A to B and verify confirmation, automatic opening, and All/Received/Sent history. Verify only B can acknowledge once and acknowledgment never completes tasks. Separately cancel an awaiting handover as A, then log in as B and open its canceled history/details in the same circle; verify reason/actor/time and unavailable acknowledgment. Check snapshot preservation and **Task deleted** after pending-task deletion. Follow the [deletion](docs/SUPABASE_SETUP.md#pending-task-deletion-migration) and [cancellation](docs/SUPABASE_SETUP.md#handover-cancellation-migration) checklists, including restart restoration and write failures.
5. Follow the [Realtime two-account checklist](docs/SUPABASE_SETUP.md#realtime-migration-and-setup). Verify live updates, reconnect/background recovery, membership removal, circle switching, logout, session restoration, token refresh, and uncertain-write messaging across accounts/devices. Run actual concurrent invite redemption, task completion/deletion, and handover cancellation/acknowledgment requests; local tests cover ordered outcomes only.
6. Follow the [caregiver removal checklist](docs/SUPABASE_SETUP.md#caregiver-removal-migration). Verify owner-only confirmation, immediate server revocation, Realtime clearing, pending reassignment, unavailable recipients, preserved identities/history and access to other circles. Run removal against waiting care writes on separate connections in both orders; hosted delivery and actual concurrency are still unverified.

## Configuration and images

Only placeholder configuration examples belong in Git: `.env.example` and `config/supabase.example.json`. Real `.env` variants, private `config/` files, admin/service-role credentials, signing keys, device databases, dependency caches, and build outputs are ignored. Supply only the public Supabase URL and publishable key to Flutter; never put an admin or service-role key in the app.

Image paths live in `lib/app/app_images.dart`. See the [photo replacement and source/license guide](assets/images/README.md) and the [original AI placeholder provenance/prompt](assets/images/AUTH_HERO_PROVENANCE.md).
