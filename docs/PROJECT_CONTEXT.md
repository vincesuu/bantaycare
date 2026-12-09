# BantayCare Project Context

This document summarizes the repository's implemented product and technical
behavior. "Verified" means covered by local automated tests or an inspection
reported in repository documentation. "User-reported" means the repository
records a manual check, but this workspace did not independently repeat it.
"Unverified" means not established by automated or reported evidence.

## Purpose

The [approved UI and authenticated imagery checkpoint](CHECKPOINT_2026-12-09.md)
records the final presentation and **455 passing Flutter tests**. Today retains
its existing name and route with its own scoped patient-header portrait.
Authenticated Handover and Care Circle use the separate care-scene photo;
authentication and demo imagery remain unchanged. The final Handover composition
uses a photo-led shift hero, connected transfer folio and flat notebook history.
The earlier pass descriptions below provide design history; backend and product
contracts remain authoritative throughout.

The [reference-led structural rebuild](REFERENCE_UI_REBUILD.md) replaces the
rejected Calm Glass composition with an integrated patient/calendar masthead,
responsive task/caregiver/handover grids, white form sheets and independent
floating navigation controls. It builds from the restored checkpoint and retains
its cleanup-error, narrow time-picker and offline-contact fixes. Existing routes,
product behavior and backend contracts below remain in force. Figma inspection
is quota-blocked; native Flutter verification and device limits are documented.

The [focused Handover and Care Circle refinement](HANDOVER_CIRCLE_UI.md) replaces
their preview/profile grids with a shift notebook, recorded-event timeline,
patient initials header and vertical care-team directory. Today, authentication,
the global theme and floating navigation are unchanged by this focused pass.

BantayCare is a Flutter care-coordination app backed by Supabase. It coordinates
scheduled care tasks and caregiver handovers through a patient-owned shared care
circle. The existing demo is an isolated local experience; authenticated accounts
use hosted care data and do not import or seed it into the demo.

**Verified in repository code/documentation:** the README and application shell
describe this purpose, and the code implements authenticated circles, tasks,
handovers, care tools, offline cache behavior, reminders, and account deletion.

## Target users

- **Patients** who own a care circle and share it with one or more caregivers.
- **Caregivers** who join a patient's circle, receive assignments, complete tasks,
  send or acknowledge handovers, and, on mobile, may keep private local drafts.
- **Unregistered visitors** use welcome/login/signup/reset flows and cannot access
  care records until they authenticate and join or create a circle.

The repository does not establish a separate hospital, clinician, administrator,
or public-role experience. It does not document age demographics or other target
market details. Those items remain unverified.

## Roles and permissions

The signup form stores one immutable profile role: `patient` or `caregiver`.

| Area | Patient owner | Caregiver member | Unauthenticated/offline rules |
| --- | --- | --- | --- |
| Create/join circle | Can create own circle and invite caregivers | Can redeem an invite | Authentication required |
| Profile | Own display name; edit patient summary | Own display name | Own profile only |
| Emergency contacts | Add, edit, remove, and read | Read | Owner write; online or bounded cache read |
| Care activity | Read; patient cleanup exists for owned-circle deletion | Read | Members only; online-only history |
| Care reports | Preview/export inclusive date reports | No export route | Owner and freshly verified online access |
| Tasks | Plan/edit pending tasks and delete pending tasks | Plan/edit pending tasks and complete assigned or eligible pending tasks according to server rules | Shared writes require live authorization; no offline write queue |
| Recurring tasks | Create/stop rules | Create/stop rules | Creation/stop/sync require internet; cached viewing only |
| Handovers | View; patient acknowledgments are guidance, not sender controls | Send to another caregiver and only recipient may acknowledge | Sending/acknowledgment/cancellation require live authorization |
| Cancel handover | Original sender can cancel only while still a member | Original sender can cancel only while still a member | Original sender, member, awaiting record |
| Remove caregiver | Owner only, after confirmation | Cannot remove caregivers | Live, owner-authorized command |
| Account | Request/cancel deletion according to role-specific impact | Request/cancel deletion; memberships are removed while pending | Request/cancel require online password/session checks |
| Reminders | Cannot enable caregiver reminders | Can opt in on Android/iOS | No web/desktop native scheduling |

Role alone does not grant access: Supabase RLS and membership-checked RPCs remain
authoritative. Historical circle identities preserve attribution after membership
loss or caregiver-account deletion. Free-text care content is not automatically
anonymized.

**Verified:** role and permission rules are implemented in Dart and SQL and covered
by local unit/database suites. **Hosted enforcement remains unverified** unless a
manual result is separately reported.

## Complete implemented feature list

### Authentication and account setup

- Email/password login and signup.
- Signup display name plus Patient/Caregiver role.
- Email confirmation, resend, password reset, and password recovery.
- Restored sessions, logout, setup-state rendering, and recovery routing.
- PKCE auth flow and native redirect `io.bantaycare.app://auth-callback`.
- Patient/caregiver account deletion with a seven-day grace period, cancellation,
  server-timed status, local cleanup, and scheduled database/Auth finalization.
- Account-status restricted routing for pending/finalizing/completed deletion.

**Verified locally:** Flutter auth flows use test doubles and pass tests.
**Unverified:** real email callbacks, hosted account finalization, and native auth.

### Care circles

- Create a patient-owned circle.
- Issue expiring, single-use caregiver invitations.
- Redeem an invite as a caregiver.
- List circles and open one circle at a time.
- View patient summary and current circle members.
- Edit the signed-in user's display name.
- Patient owners edit their patient summary.
- Patient owners remove caregivers with pending-assignment confirmation.
- Removal revokes access, unassigns pending tasks and recurring-rule assignments,
  and retains completed attribution and handover history.
- Profile changes invalidate active-circle views through existing signals.

### Today and task management

- Current local date by default, previous/next date controls, Today shortcut,
  and a selectable week strip.
- Activities for the selected date ordered by scheduled time.
- Separate overdue section for unfinished tasks scheduled before now.
- Completed tasks never appear overdue.
- Preview and detail pages.
- Add/edit pending tasks with title, instructions, scheduled date/time, and
  caregiver assignment.
- Complete pending tasks once, with caregiver identity and server time.
- Delete pending tasks only after title-specific confirmation.
- Completed tasks cannot be deleted or changed.
- Reassign individual occurrences and remove pending tasks.
- Existing handover snapshots remain immutable and show `Task deleted` when the
  live task no longer exists.

### Recurring tasks

- Does not repeat, Daily, and Selected weekdays schedules.
- Local start/wall time, optional inclusive end date, IANA zone, and assignment.
- Server-generated ordinary task occurrences with independent IDs/completions.
- Repeating-tasks page for active/stopped schedules.
- One-occurrence editing/deletion; stop repeating is permanent.
- Stopping removes only future unfinished occurrences and preserves due/completed
  records and snapshots.
- 35-day materialization horizon, 30-day caught-up window, ledger idempotence,
  DST-aware server conversion, and an optional hourly generator job.

**Verified locally:** 13+ recurrence tests and database assertions.
**User-reported:** migration 007 and independent completion/refresh/stop behavior
on the Android emulator. **Unverified:** hosted Cron, simultaneous hosted requests,
physical devices, iOS, and the full zone matrix.

### Handovers

- Caregiver composition, immutable sent notes, recipient selection, and final
  pending-task snapshots.
- Recipient-only acknowledgment once.
- Awaiting/acknowledged/canceled states.
- All/Received/Sent history filters, newest-first history, and direct details.
- Ready-for-review counts include only awaiting records addressed to the current
  caregiver.
- Original snapshots remain separate from current task status.
- Original sender can cancel an awaiting handover with a reason.
- Cancellation and acknowledgment are mutually exclusive terminal actions.
- Canceled entries preserve full notes and snapshot history.

### Mobile local handover drafts

- Android/iOS caregivers can autosave one private draft per user/circle.
- Draft fields include note, optional recipient, save time, and send warning.
- Debounced autosave, save feedback, restore, flush on lifecycle, and confirmed
  discard.
- Editable only during valid cached mobile access.
- Review fetches fresh live care data and revalidates sender, recipient, and tasks.
- Confirmed/uncertain sends retain or mark the draft conservatively.
- Reconnect never sends the draft automatically.
- Web/desktop use an ephemeral online-only form.

**Verified:** draft tests and encrypted-cache tests use local doubles/files.
**User-reported:** Android emulator editing/restoration/manual reconnect send.
**Unverified:** native storage on physical devices, iOS, full hosted send races,
offline revocation, and exact cache-expiry behavior.

### Circle tools

- Edit the current user's display name.
- Patient owner edits the patient summary.
- Owner-managed emergency contacts with name, relationship, and validated phone.
- Members view contacts and launch the system dialer.
- Immutable care-activity history, newest-first with pagination.
- Patient-owner PDF schedule/completion/handover reports with inclusive local
  dates and an explicit IANA reporting zone.
- Fresh server verification for every report preview/export.
- Care reports include current statuses and immutable handover/task snapshots,
  with caregiver attribution and server verification time.

Opening the dialer does not place a call or send an emergency alert.

**Migration 010 status:** prepared locally. Hosted deployment is unconfirmed.
No migration or hosted setting was changed while this context was documented.

### Offline behavior

- Android/iOS cache the last successfully membership-verified care-circle data
  for less than 24 hours after online verification.
- Cached data includes tasks, completion attribution, handover records/snapshots,
  patient summary, member identities, recurrence metadata, and emergency contacts.
- The cache excludes invitations, other users' email addresses, private profiles,
  credentials, activity, and PDF exports.
- Cached views are read-only. No shared writes or retries are queued.
- The only editable cached content is an authorized caregiver handover draft.
- Reconnect requires a fresh membership-checked read before live writes return.
- Logout, account change, auth denial, membership revocation, deletion, and
  project/user scope changes clear or invalidate cache access.
- Web/desktop remain online-only.
- Revocation may remain discoverable offline until the 24-hour allowance expires;
  reconnect purges denied access.

**Verified:** focused Flutter/PGlite/cache tests.
**User-reported:** Android emulator offline reopen and reconnect.
**Unverified:** physical-device Keychain/Keystore guarantees, iOS, manual expiry,
offline revocation, backup/transfer, corrupt storage recovery, and hosted races.

### Reminders

- Android/iOS caregivers can opt in from Care Circle → Reminders.
- Only assigned, unfinished, future tasks are eligible.
- Eligible tasks across successfully synced circles share a nearest-60-task limit.
- Scheduling stops when that circle's 24-hour verification expires.
- Generic notification text does not expose patient/task/private care content.
- Tapping a reminder requires a fresh online membership-checked task read.
- Inexact Allow While Idle/Doze scheduling; no exact-alarm or boot behavior.
- Sync/edit/completion/deletion/reassignment/removal reconciles schedules.
- Logout, account change, denial, removal, expiry, and deletion cancel scopes.
- Android high heads-up importance/priority is requested when fresh schedules
  are added; OS-channel settings remain outside app control.
- Web/desktop expose no scheduling UI or native initialization.

**Verified locally:** reminder/controller/native repository tests and Android APK
build. **User-reported:** Android emulator sound/tray and banner behavior.
**Unverified:** physical-device/iOS delivery, reboot/force-stop, Doze, native
expiry/revocation, and vendor settings.

## User navigation flow

1. App starts in `AuthGate`, or in `CareShell` directly when injected with a
   repository for tests/local demo use.
2. Without configuration or initialization, the app shows `Connect BantayCare`.
3. Signed-out visitors navigate Welcome → Login or Signup, with reset,
   confirmation, and recovery modes.
4. A signed-in, non-restricted account opens `AccountCirclesPage`.
5. The account page shows profile and circle controls. It can create a circle,
   redeem an invite, edit profile, or open one of the user's circles.
6. Opening a circle creates a `CareShell` with three bottom destinations:
   **Today**, **Handover**, **Care Circle**.
7. Today opens task details/editors and repeating schedules.
8. Handover opens compose/draft, review, history, details, acknowledgment, and
   cancellation flows.
9. Care Circle opens patient/people/tools/account sections. Care tools include
   profile and patient summary editing, emergency contacts, activity, reports,
   reminders, and account privacy/deletion.
10. Restricted deletion status replaces care routing until the account is active
   or signs out/cancels, according to server status.
11. Reminder taps can open a dedicated task route after fresh authorized routing.

## Supabase architecture

- Flutter uses `supabase_flutter ^2.18.2`, email/password Auth, and PKCE.
- Public configuration consists of project URL and public publishable key only.
- No service-role credentials belong in the app or `config/supabase.json`.
- SQL uses a private schema for privileged helpers and public tables for data.
- Normal public table writes are removed from the client; reads use RLS.
- Server-validated public RPCs create circles/invites/tasks/handovers and perform
  authorized mutations.
- Profiles are created by an Auth signup trigger and role data is immutable in app
  flows.
- RLS authorizes profile sharing and circle membership.
- Handover and snapshot history is immutable; completed tasks cannot be changed.
- Task deletion, recurring rules, account deletion, caregiver removal, and circle
  tools use locked, membership-checked commands.
- `care_circle_updates` carries narrow membership/revision signals to Realtime.
- Only the narrow signal table is published for this app; raw care tables are
  not the Realtime payload source.
- Account-status updates are separately published to the own-account channel.
- Edge Functions support account deletion and finalization and require server
  secrets, Vault/database setup, and a scheduler for end-to-end deletion.

## Supabase migrations

Apply migrations in filename order on a new project:

1. `20261011000100_schema.sql` — profiles, circles, memberships, invites, tasks,
   handovers, snapshots, signup profile trigger, RLS, and immutability guards.
2. `20261011000200_commands.sql` — membership, circle, invite, task, handover,
   and read RPCs.
3. `20261011000300_realtime.sql` — narrow care-circle Realtime signals.
4. `20261011000400_task_deletion.sql` — pending-task deletion command and guards.
5. `20261011000500_handover_cancellation.sql` — sender-authorized cancellation.
6. `20261011000600_caregiver_removal.sql` — retained identities and removal command.
7. `20261015000700_recurring_tasks.sql` — recurrence rules, ledger, generation,
   sync, and stop commands.
8. `20261016000800_account_deletion.sql` — deletion jobs/status/finalization guards.
9. `20261101000900_account_status_guard.sql` — detached/missing identity status guard.
10. `20261101001000_circle_tools.sql` — contacts, activity, profile/summary,
   and report RPCs.

The repository reports 006, 007, 008, and 009 applied on the hosted project.
Migration 010 is prepared but not reported deployed. Its hosted state was not
independently checked for this document.

## Reminders and notification architecture

The reminder controller is separate from care UI. A decorated cache reconciles
notifications after successful membership-checked care reads/writes. Native
repositories handle scheduling, permissions, pending notifications, settings,
timezone conversion, and account/circle/task scope. Reminder payloads contain
only IDs, UTC due/expiry timestamps, IANA zone, and format version.

The app uses stable IDs, serialized/coalesced updates, and OS pending-request
comparison to limit duplicates. Past-due tasks are not catch-up notifications.
Already pending reminders may receive one hour of delivery grace, bounded by
their original verification expiry. Process shutdown, reboot, force-stop, and
OS policy can prevent or delay delivery.

## Current UI design decisions

- Pale mint/ivory and emerald Material 3 theme with deep green text.
- Existing Material sans-serif family; text continues to follow OS scaling.
- Three bottom destinations: Today, Handover, Care Circle.
- Independent floating capsule/circle navigation controls with readable labels.
- Integrated patient/calendar masthead and responsive task tiles on Today.
- Handover uses compact notebook rows, a review queue and complete direction-
  filtered history. Details show only recorded sent/resolved timeline events.
- Care Circle uses patient initials, a care-team directory, and grouped People,
  Care tools, Account and Privacy actions. Dense reading areas remain opaque.
- Static radial backdrop washes; no animated full-screen blur.
- Frosted surfaces use clipped `BackdropFilter` bounded to 360dp; task rows,
  fields, status chips, and confirmation surfaces remain opaque.
- Nested glass panels become opaque.
- Reduced transparency and high-contrast requests remove translucency, blur,
  and shadows. Unknown native iOS transparency reads stay opaque.
- Persistent form labels, neutral hints, visible field borders, keyboard-safe
  scrolling, 48dp controls, and logical focus order.
- 20dp normal side padding, 16dp narrow side padding.
- Long pages and dialogs scroll; action groups move below content at narrow widths.
- Locally bundled photos use documented crops and exclude the bottom strip.
- The interface does not use fictitious medical statistics or extra destinations.

**Verified:** the final checkpoint passes 455 Flutter tests. Earlier scoped passes
include six notebook/responsive cases, eight authenticated-app render cases and
72 focused native captures; the reference pass recorded 304 broader captures.
The final image pass adds 20 focused Today/Care Circle native captures and 12
Handover regression views. **Unverified:** physical-device/iOS GPU rendering, native reduce-
transparency behavior, real keyboard/autofill, and TalkBack/VoiceOver behavior.

## Known limitations

- No offline/queued shared writes, mutation replay, or automatic handover send.
- Cached care validity is bounded by less-than-24-hour membership verification.
- Device clocks, compromise, screenshots, and remote wipe are outside protection.
- Revocation is not immediately known offline.
- Web/desktop have no care cache or native reminder support.
- Expired or corrupt cache storage may disable cached access and is not silently
  replaced with demo data.
- Transport failures can permit cache fallback; confirmed HTTP/SQL/Auth denial
  purges or blocks access according to scope.
- Uncertain writes are never presented as confirmed success.
- PDF exports and native share copies are outside the app and cannot be recalled
  or erased by logout/deletion.
- Shared free text and patient-managed contacts are not automatically anonymized
  after deletion.
- Account finalization requires deployed Edge Functions and scheduler setup.
- Supabase Cron is optional and remains unverified unless installed and checked.
- Native reminder delivery depends on Android OEM settings, Doze, DND, reboot,
  force-stop, and iOS authorization.
- Native dialer/PDF/notification behavior requires physical or signed-device checks.
- The legacy demo is not authenticated cloud data and can only be reset locally.
- Hosted Auth, PostgREST, Realtime, email callbacks, and live multi-account races
  are not established by PGlite or widget test doubles.

## Important implementation rules

1. Preserve the separation between legacy demo `CareSession` and authenticated
   `CloudCareSession`; never upload or import demo records.
2. Implement new features through repository and `CareState` abstractions so UI,
   tests, demo, and cloud implementations remain separated.
3. Treat every Supabase mutation as confirmed only after the RPC/read returns the
   expected result. On uncertain or failed writes, retain entered data and guide
   the user to refresh/check history; never queue or silently retry.
4. Do not bypass RLS or membership checks in Flutter. Normal clients must not
   receive service-role keys or client table-write grants.
5. Validate identity/role/content on both the client and server. Do not accept
   actor, role, or owner IDs from UI state as authorization.
6. Keep immutable task/handover/snapshot history immutable. Completed tasks cannot
   be edited/deleted. Handover snapshots stay separate from current task status.
7. Use server timestamps and opaque IDs for records and history. Do not synthesize
   deleted-at, acknowledgment, cancellation, or completion audit data.
8. Serialize/coalesce writes and Realtime refreshes. Ignore late responses after
   account/circle/logout/revocation generation changes.
9. Cache only after a successful membership-checked read/sync. Scope cache entries
   by project, authenticated user, and circle.
10. Keep the cache read-only. Local drafts are private and never synchronize as
    shared handovers or queue sends.
11. Enforce cache expiry in memory and after restart. Missing, corrupt, or future
    timestamps must disable access and show actionable errors.
12. Logout/account change/revocation/deletion must invalidate subscriptions,
    pending responses, drafts, cache access, and reminders for the affected scope.
13. Reconcile reminders only after successful care scope verification. Never put
    names, task titles, instructions, or notes in notification payload content.
14. Apply migrations in filename order. Review hosted grants/RLS/publications.
    Do not reapply 006-009 or redeploy unchanged account functions merely to update
    a client. Do not apply migration 010 until its hosted deployment is intended.
15. Preserve 48dp controls, focus order, keyboard-safe scrolling, large-text layouts,
    semantic feedback, and reduced-motion/reduced-transparency fallbacks.
16. Keep shared UI components and page spacing consistent. Task/form surfaces remain
    opaque; glass is presentation only and may not hide readability or controls.
17. Run before completing a change:
    `dart format --output=none --set-exit-if-changed lib test`,
    `flutter analyze`, and `flutter test`.
18. Run `node tools/database_tests/run.mjs` after SQL/migration or RPC/RLS changes.
    Database tests use PGlite/Auth stubs and do not prove hosted Auth, Realtime,
    PostgREST, email, or simultaneous transactions.
