# Profiles, emergency contacts, activity and care reports

This batch extends checkpoint `9f258f7`; migrations 001–009 were reported deployed.
New migration **20261101001000_circle_tools.sql** is prepared; hosted deployment
remains **unconfirmed**. See the [completed backup checkpoint](CHECKPOINT_2026-11-01.md)
for fresh checks, earlier results and remaining unverified items.
Applied migrations are unchanged. No hosted data/settings/functions were changed,
real accounts deleted, or changes pushed while implementing this batch.

## Navigation and permissions

The existing three destinations remain Today, Handover and Care Circle. In Care
Circle's account section, signed-in users can open Edit profile, Emergency
contacts and Care activity. Patient owners also see Edit patient summary and
Care report. Edit profile is available from Your care circles before joining or
creating a circle. Loading, validation, empty states, errors and manual refresh
use the established Material theme and page components.

| Action | Server permission |
| --- | --- |
| Edit display name | Active authenticated account, own profile only |
| Edit patient summary | Active patient owner and current member of that circle |
| Add/edit/remove emergency contact | Active patient owner and current member |
| Read contacts/activity | Current authorized circle members; account/owner suspension checks apply |
| Preview/export a report | Current active patient owner, freshly verified online |

Normal clients have no table-write grants for profiles, contacts or activity.
Commands use authenticated identity, server timestamps and existing
profile-before-circle locks. Caregiver removal, owner suspension and pending
account deletion cannot be bypassed by selecting a role or sending another
actor/account ID. No offline write queue is introduced.

## Profile and summary editing

`save_display_name(text)` accepts only the name (1–100 characters, nonblank);
there is no account-ID or role argument. Roles remain immutable. The optional
patient summary allows up to 2000 characters and can be cleared. Inputs are
validated on the client and server. A failed/uncertain write is displayed rather
than treated as a successful update; users must refresh before retrying.

Display-name editing updates the live profile and invalidates current circles
through the existing per-user Realtime signals. It does not rewrite
`circle_identities`, action IDs/timestamps, task completions, notes or snapshots.
This follows the existing attribution rules: current rosters/task/report name
resolution can show the current member profile; former-member attribution uses
the retained circle identity. Activity uses the retained circle identity label.
Membership capture keeps the original circle label on rejoining. Caregiver
finalization still changes retained structured labels to **Deleted caregiver**.
No new profile read policy exposes a removed user's private profile.

## Emergency contacts

Each contact has a name (1–100), relationship (1–80) and phone number (3–15
digits, at most 40 formatted characters). Ordinary spaces, parentheses, periods,
hyphens and a leading plus are allowed; dial sequences such as `*123#`, pauses
and arbitrary URI schemes are rejected. There are at most 20 contacts per circle,
enforced under the circle lock. Removal requires name-specific confirmation.
An uncertain create response keeps the entered form and disables another create
attempt until the user returns to the list and refreshes/reviews existing contacts.
There is no automatic retry or queued contact creation.

The verified circle document now includes `emergency_contacts`. They are cached
inside the same encrypted authenticated store, separated by user/circle and
subject to its original 24-hour verification allowance. Old cache documents
without contacts read as an empty list; the legacy demo store is never reused.
Offline contacts are read-only. Known revocation/logout/account change/deletion
clears them through existing cache cleanup; disconnected devices retain the
existing bounded offline limitation.

**Open dialer does not send an emergency alert.** It launches the system phone
app with the chosen number; the user decides whether to place a call. BantayCare
does not dispatch emergency services or send SMS/push alerts. No direct-call
permission is requested. If no phone handler is available, the app shows an
actionable error and a selectable number. `launchUrl` is used directly, rather
than `canLaunchUrl`; no additional scheme-query configuration is required for
this implementation. Simulator/desktop availability still depends on the OS.

Contacts are patient-managed shared information, not Auth-account profile
fields. A caregiver's account deletion does not automatically redact a name or
phone number the patient entered as a contact. The patient can edit/remove it;
deleting the owned circle removes all of its contacts.

## Care activity and retention

`care_activity` records these **new** actions transactionally via source-table
triggers: task creation/material editing/completion/deletion, recurrence stopping,
handover creation/acknowledgment/cancellation, caregiver joining/removal.
Failed/rolled-back actions leave no event. Duplicate completion/terminal actions
remain rejected by existing commands and cannot create duplicate success events.
There is **no backfill or reconstruction** of pre-installation actions. Old
records can acquire a new completion/edit event without an invented creation
event. The timeline says when recording begins.

Each immutable event stores its circle, server time, kind, entity ID, authenticated
actor ID when present, optional target caregiver ID, and minimal details such as
the task title. Privileged/background actions without an authenticated actor are
labeled **System**, rather than inventing a caregiver. Creation of a generated
occurrence is a real task creation; recurrence sync/generation retains its
idempotent ledger. Unassigning an unfinished task during removal is a material
task edit. Activity titles can contain user-entered free text.

Pagination uses newest-first `(recorded_at, id)` keyset cursors, 20 visible events
plus one lookahead (server maximum 50). Timestamp strings retain microseconds and
IDs remain strings, avoiding lossy browser cursor conversions. Load older activity
is explicit. Realtime source signals refresh the first page; no raw contacts or
activity contents are added to the publication. History is online-only and is not
persisted in the offline store. Late responses are ignored after access changes.

Normal clients cannot insert, update or delete activity. Actors/targets resolve
through minimal circle identities, including **Deleted caregiver** after
finalization. IDs and event times stay unchanged. Free-text titles, existing
notes/reasons/instructions and patient-managed contact information are **not
automatically anonymized**. This does not promise that retained shared history
is unidentifiable.

Patient finalization uses the existing private transaction/backend/circle cleanup
capability. Contacts and activity reference the circle with cascading deletion;
the event guard permits that narrowly scoped cleanup and source capture skips
cleanup-generated events. Ordinary task/snapshot/handover immutability is
unchanged. Other circles survive. Existing finalizer RPCs/Edge Functions require
no replacement; deletion completion still requires confirmed Auth cleanup.

## Care-report preview/export

Owners select inclusive start/end local calendar dates and an explicit IANA time
zone. The initial period is the last seven dates ending today. The current device
zone is suggested when available; otherwise **UTC** is visibly selected and
editable. The server validates the zone and converts local midnight through the
exclusive following midnight, including DST. Periods are limited to 1–366 dates.

- Task inclusion uses **scheduled date**, showing pending/overdue/completed state,
  schedule time, assignment, instructions and completion actor/time.
- Handover inclusion uses **sent date**, showing the original note, sender,
  recipient, sent time, current awaiting/acknowledged/canceled state and recorded
  acknowledgment/cancellation actor/time/reason. Resolution times can fall outside
  the selected period.
- Original task snapshots remain separate from current task status, including
  **Task deleted**. Snapshots can refer to tasks scheduled outside the period.
  Deleted live tasks cannot be reconstructed as ordinary schedule rows; only
  retained snapshots show their original contents. No deletion actor/time is
  invented in the report.
- The document includes patient, reporting period, explicit time zone/UTC offsets,
  server verification time and page numbers. Names follow existing current-member
  and retained-identity resolution. Contacts, unrelated recurrence templates and
  another circle's data are excluded.

`read_care_report` performs fresh online owner/membership/account checks under
the existing locks. The client rejects a foreign circle/patient response. PDF
generation uses only that authorized response, not cached care. Authorization is
checked again after PDF generation and immediately before handing bytes to the
OS. **Export always refetches and regenerates**, even when a preview exists.
Known revocation, offline/read-only state, scope changes and Realtime updates hide
or invalidate the preview and prevent stale responses from exporting. Built-in
preview sharing/printing is disabled so it cannot bypass these checks.

Oversized reports fail with a shorter-period prompt instead of silently truncating:
at most 2000 task rows, 500 handovers, 10,000 snapshot rows and 2,000,000 serialized
characters. Long free text is split across PDF pages without changing source
history. Verify the rendered preview before sharing, especially less common
scripts or emoji outside the bundled font coverage.

**Exported files remain outside the app's control.** Sharing/saving creates
copies that account removal, logout and deletion cannot recall. Native share
handlers may create temporary files outside the encrypted care cache; recipient
apps and OS storage control their own retention. The app does not claim those
copies are encrypted by BantayCare or wiped on logout. No care data is uploaded
to a PDF service or font service. Native preview/share behavior remains a device
acceptance check, not a result established by mocked exporters.
Each export uses a fresh random generic filename with no patient/account name;
it never overwrites a previous export's native share URI across users/circles.

## Dependencies and deployment

Direct additions: `pdf ^3.13.1` for local PDF generation and `printing ^5.15.1` for
preview/native sharing. `url_launcher ^6.3.3` was already transitive and is now
declared directly for the dialer. Necessary PDF transitive packages are locked;
unrelated dependency versions were not bulk-upgraded. The bundled Noto Sans font
and SIL OFL license/source are in [assets/fonts](../assets/fonts/README.md).
The accepted app theme, photos and bottom navigation are unchanged.

For an existing environment through 009:

1. Review/back up the intended environment, then apply only
   **20261101001000_circle_tools.sql** through the normal migration workflow or
   SQL Editor. Do not reapply older migrations or reset data. The upgrade creates
   empty contacts/activity tables and does not fabricate historical entries.
2. Keep `private` outside exposed API schemas and retain RLS/table-write
   restrictions. No service-role key belongs in the app. Keep the existing
   `care_circle_updates` publication setup; no new table must be published.
3. Rebuild/release the Flutter client with the locked dependencies and bundled
   font asset. No new secrets, Edge Function deployment or scheduler change is
   required. Existing account finalization setup remains required.
4. A missing command/table produces a migration-010 setup message in the new
   screens. Do not treat it as a confirmed save/export. Check hosted grants/RLS
   and complete the consolidated acceptance walkthrough below.

New environments apply all migrations in filename order before the normal Auth,
Realtime and deletion-function/scheduler setup. None of those remote operations
were run by this implementation.

## Verification and consolidated manual walkthrough

Passed locally: formatting (119 Dart files unchanged), `flutter analyze` with no
issues, **375 Flutter tests** including **28 new circle-tools tests**, **407
database assertions** including **71 new assertions**, **55 upgrade checks**
including **8 new checks**, **11 Node server orchestration tests**, both existing
Edge Function type checks and **4 isolated Deno HTTP tests**. The final **50
affected account-deletion/circle-tools tests** passed after the cleanup-warning
copy update. An Android debug APK built successfully without private Supabase
configuration, then rebuilt with the final UI wording. Gradle installed required
SDK Platform 34; Java native-access/obsolete-source warnings did not fail the
build. The APK was not installed or visually inspected on a device.

Tests cover RPC payloads/scope rejection, immutable roles/identities, contact CRUD
and phone validation, denied writes, encrypted contact roundtrips/logout, offline
expiry, exact cursor values/pagination/Realtime, PDF content and long accented
notes, fresh export verification, revocation during generation and unique share
filenames. Database tests cover both roles, cross-circle denial, rollback and
duplicate protection, DST boundaries, new-event capture with no backfill, minimal
current-status payloads, anonymized labels, suspension/cancellation and privileged
cleanup. Existing migration files remain unchanged. Credentials/private configs,
signing material and build outputs remain ignored/untracked; the credential-pattern
scan found no matches in tracked/intended files.

Reproduce with `dart format --output=none --set-exit-if-changed lib test`,
`flutter analyze`, `flutter test`, `node tools/database_tests/run.mjs`,
`node --test tools/database_tests/account_deletion_service_test.mjs`, the Deno
checks documented in [product review](PRODUCT_REVIEW.md#automated-verification),
and `flutter build apk --debug` without private configuration.

New tests use isolated PGlite/Auth stubs, HTTP fixtures, encrypted temporary
stores and fake phone/share handlers. They cannot establish hosted Supabase,
actual simultaneous transactions, native dialer/PDF sharing, or physical-device
and iOS behavior. Migration 010 deployment and all new hosted/device checks
remain **unverified**.

On an isolated hosted project with disposable patient/two-caregiver accounts and
reviewed migration 010: rename a caregiver and edit the patient summary across
devices; confirm live roster updates, retained historical identities and denied
caregiver summary edits. Add/edit/remove a named contact as the patient; open its
dialer as a caregiver and verify that no alert is sent, including no-handler and
offline/expired-cache cases. Perform task/recurrence, handover and membership
actions across both sessions; page through live activity and check real concurrent
denials and immutable history. Preview/export a report spanning a DST/local-date
boundary; inspect accented names, completion attribution, canceled handovers and
deleted snapshots, save it through Android/iOS share handlers, and verify it
cannot export after revocation/suspension or while offline. Finally, on disposable
deletion requests only, verify cancellation and natural seven-day cleanup of new
tables plus retained **Deleted caregiver** labels; do not shorten hosted deadlines
or delete real accounts. Exported copies must remain clearly outside app control.
When switching accounts/circles, verify separate generic filenames and confirm
an older shared file is not overwritten by a later export.

Sources: [url_launcher](https://pub.dev/packages/url_launcher),
[pdf](https://pub.dev/packages/pdf), [printing](https://pub.dev/packages/printing),
and [PdfPreview controls](https://pub.dev/documentation/printing/latest/printing/PdfPreview-class.html).
