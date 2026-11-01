# Supabase setup

No Supabase project or credentials are bundled. Missing configuration displays
**Connect BantayCare**; it never falls back to demo records.

## Backend

**Circle-tools batch after checkpoint 9f258f7:** migration
`20261101001000_circle_tools.sql` is prepared; hosted deployment is **unconfirmed**.
The [backup checkpoint](CHECKPOINT_2026-11-01.md) records fresh local checks and
unverified setup/device items. No migrations or hosted settings changed during
that backup. Existing
environments through 009 need only that reviewed new migration for profile and
summary editing, contacts, activity and owner reports. Do not reapply older
migrations, deploy functions or change scheduling for this batch. It reuses the
existing per-user Realtime signals and private account-cleanup capability; new
table contents do not need publication. See [exact deployment order, permissions,
retention, dependency setup and manual walkthrough](CIRCLE_TOOLS.md).

**Account deletion rollout requires migration 008, the account-deletion and
finalize-account-deletions Edge Functions, server-only secrets and a scheduled
finalizer. SQL alone cannot finalize Auth deletion.** On 2026-10-16 the user
reported migration 008 applied, both Edge Functions deployed, Vault configured,
and the 15-minute scheduler verified with HTTP 200 and
`completed:0, deferred:0, failed:0`. This is an empty-batch check, not end-to-end
success. Live deletion requests, cancellation, actual Auth deletion, device
cleanup, physical-device and iOS testing remain unverified. See
[exact deployment, scheduling and retention steps](ACCOUNT_DELETION.md).
Deploy backend support before this app version; account-status verification
blocks care routing when its RPC/setup is unavailable. Migration 007 was
previously reported applied; 008 is now also reported applied. Do not reapply
either migration to the existing project or duplicate its scheduled job.

**2026-11-01 follow-up:** the user reports migration
`20261101000900_account_status_guard.sql` applied successfully. This was not
independently verified against the hosted database. It guards deletion-status
reads for missing/detached identities, without
changing deadlines, care data, worker functions or scheduling. Existing projects
through 008 need only this reviewed new migration for the guard. The current
project is reported through 009; do not reapply it or older files, redeploy
unchanged functions, or duplicate the scheduler for this checkpoint. Hosted
behavior, email callbacks, deletion/cancellation/finalization, device cleanup,
physical-device and iOS checks remain **unverified**. See the
[product review, exact deployment checks and manual walkthrough](PRODUCT_REVIEW.md).

Create a new Supabase project. Enable Email authentication, **Confirm email**,
and a minimum password length of **8** or stronger. Configure SMTP for real users;
the default development email service has recipient restrictions/rate limits.
Keep email templates using `{{ .ConfirmationURL }}` so they honor redirects.

In Authentication → URL Configuration, set Site URL to your web app URL if
applicable. Add the exact native redirect **`io.bantaycare.app://auth-callback`**.
For browser development also allow **`http://localhost:3000/`**.

Apply `supabase/migrations/*.sql` **in filename order** in the SQL editor on a
new project, or use the CLI:

```powershell
npx.cmd supabase@latest login
npx.cmd supabase@latest link --project-ref YOUR_PROJECT_REF
npx.cmd supabase@latest db push
```

Review the target before `db push`. No demo seed runs. These migrations create
profiles, patient circles, memberships, invites, tasks, handovers, snapshots,
the signup trigger, RLS, immutable-history guards and authenticated RPCs.
Users created before the signup trigger need an administrator-reviewed profile
backfill (display name/validated role). Begin with new accounts on a fresh project.

Keep `private` out of API exposed schemas; only `public` is needed. Do not disable
RLS, grant client table writes, or auto-admit accounts based on role/email domain.

## Realtime migration and setup

For recurring tasks, **20261015000700_recurring_tasks.sql** was applied successfully,
as reported by the user on **2026-10-15**. Do not reapply it to that project.
Recurrence requires migrations through 007; new environments running the current
client need all versioned migrations through 010 in filename order. The client uses `sync_care_circle`,
which generates bounded occurrences before calling the read-only
`read_care_circle`. See [recurring task deployment and optional Cron](RECURRING_TASKS.md#deployment-and-optional-unattended-generation).
Independent completion, refresh without duplicates, and stopping while preserving
completed records/removing future unfinished occurrences are user-reported working
on the Android emulator. Cron, simultaneous hosted requests, physical-device and
iOS checks remain unverified. This backup does not apply migrations or independently
inspect the hosted database.

For an existing project with migrations `00100` and `00200` already applied,
apply **`20261011000300_realtime.sql`** using `supabase db push` as above, or run
only that new file in the SQL editor. Rebuild/restart the app after updating it.
No saved care records are rewritten or seeded by this migration.

The migration creates `public.care_circle_updates`, backfills one signal per
existing membership, and attaches transactional triggers to tasks, handovers,
and memberships. It adds **only this signal table** to `supabase_realtime`,
creating the publication if absent. Existing published tables/options are kept.
If an existing publication excludes INSERT or UPDATE, the migration stops
before schema changes with an actionable error; review/enable those two options
without removing its existing DELETE/TRUNCATE settings, then apply again.

Verify in the SQL editor (or Database → Publications):

```sql
select pubname, pubinsert, pubupdate, pubdelete, pubtruncate
from pg_publication where pubname = 'supabase_realtime';
select schemaname, tablename from pg_publication_tables
where pubname = 'supabase_realtime' and schemaname = 'public'
  and tablename = 'care_circle_updates';
```

INSERT/UPDATE must be enabled and the signal table must appear. Realtime must
also be enabled/running for the project, and the device/network must permit its
WebSocket connection. No additional client credentials or packages are needed.
There is no need to publish profiles, invites, tasks, handovers or snapshots for
this implementation. Keep all care-table RLS policies and RPC checks enabled.

Signals contain only circle/user IDs, a revision counter, and an `is_member`
flag. RLS permits a user to read their own active membership signals, or their
own revoked-membership tombstone. This narrow tombstone exception lets a removed
user clear their screen; it grants no access to care records or anyone else's
signals. Removed accounts receive no later activity signals for that circle.
Clients cannot insert/update/delete signals or call the private trigger helpers.
Raw DELETE events are not subscribed to; an administrative membership deletion
instead produces an INSERT/UPDATE revocation signal in the same transaction.

The app subscribes to only the selected circle and its authenticated user. It
coalesces events for 250 ms, serializes refreshes with writes, and rereads via
`sync_care_circle` (generation followed by `read_care_circle`); it never applies event payloads as care data. Successful joins,
replication setup and reconnects request a fresh read. Scope changes/logout
close the subscription, cancel pending refreshes, clear memory and invalidate
late responses. Membership revocation clears memory immediately, including open
detail/editor routes. A failed membership verification also clears the view.
Disconnected updates show a message; **Refresh care data**, retry and app-resume
refresh remain available. Unconfirmed-write warnings require a manual refresh
and are not silently cleared by background updates. There is no offline write queue.

### Live Realtime checks (not run by the automated tests)

Use separate browser profiles/devices for caregiver A and caregiver B in one
patient's circle. Apply the migration first, then:

1. With both accounts open, create/edit/complete tasks and send/acknowledge a
   handover. Confirm the other account updates without pressing refresh, task
   assignments/actor/time remain correct, snapshots stay unchanged, and only the
   recipient can acknowledge once. Check membership joins update Care Circle.
2. Disconnect B, change data as A, then reconnect B. Confirm missed changes are
   restored and the disconnected message clears. Repeat with background/resume.
3. Give B access to a second patient's circle. Switch circles and sign out while
   A makes changes. Old-circle events or delayed requests must not restore the
   old patient, including on previously open detail/editor routes. Sign in as
   another account to verify the previous account's data/subscription is gone.
4. Invite a fresh caregiver with no action/history references. As an administrator,
   remove only that test account's membership in the SQL editor while it views
   care. Its screen must clear and retry/API reads must be denied; remaining
   members must see the changed circle. The existing history foreign keys still
   prevent deleting referenced memberships; do not disable them for this check.
   No membership-removal or admin-credential control has been added to Flutter.
5. Using another patient's account (or an uninvited caregiver), try subscribing
   to a known circle ID. Verify no care records or other users' signals arrive.
   Check manual refresh and error messages with Realtime/networking unavailable.

These require real Supabase Auth, PostgREST, replication and WebSockets. Local
spies/PGlite do not exercise the hosted Realtime service or JWT delivery.

## Pending-task deletion migration

After migrations `00100`–`00300`, apply **`20261011000400_task_deletion.sql`**
with `supabase db push`, or run only this new file in the SQL editor. Do not
rerun the older migrations or reset saved data. Deploy the migration before
using the updated app; an unavailable RPC is shown as an unconfirmed write.

`delete_care_task(p_circle_id, p_task_id)` accepts only the authenticated patient
owner or caregiver members of that circle. It checks membership, locks the
circle in the same order as completion/editing/handover creation, rechecks and
locks membership, and deletes only a pending task in that circle. A missing,
already-deleted, completed, or different-circle task is rejected. A separate
trigger also blocks completed-task deletion through privileged SQL. No direct
client table DELETE permission is added; RLS stays enabled.

The migration removes only the live-task foreign key from immutable snapshots.
An insertion trigger still requires the original task to exist in the same
circle. Snapshot task IDs, title, instructions, assignment and schedule stay
unchanged after deletion, along with notes and acknowledgment records. The
handover foreign key and immutable update/delete guards remain in place. No
existing records are rewritten. Deleted tasks are absent from fresh circle
reads; their handover current-status panels show **Task deleted**.

In Task details, **Delete task** asks for confirmation showing its title. The
shared session waits for the RPC and a membership-checked read before reporting
success. Failed/uncertain writes show a warning and require manual refresh;
they are never queued or automatically retried. This includes a response lost
after a committed delete. The existing task DELETE trigger sends per-user
Realtime invalidation signals. No new publication setup or client package is
needed beyond migration `00300`.

### Hosted deletion checks (still required)

1. Use a disposable pending task assigned to caregiver B, included in a handover
   snapshot. As the patient owner and then caregiver A, cancel and confirm
   deletion of separate tasks. Verify the confirmation title, active Today and
   Handover lists, and B's open detail/editor screen update through Realtime.
2. Restart/refresh both accounts. Verify the snapshot still has its original
   ID, instructions, assignment and timestamp; current status says **Task
   deleted**. Check an existing acknowledgment is unchanged and a still-pending
   acknowledgment can be recorded by its recipient without restoring the task.
3. Through authenticated API calls, verify a nonmember, another patient's
   account, a removed member, and an anonymous client cannot delete a known task
   ID. A completed task must be rejected for both its owner and caregivers.
4. With two independent authenticated sessions, submit `complete_care_task` and
   `delete_care_task` for the same fresh pending task at the same time. Repeat on
   fresh tasks. Exactly one RPC should succeed: completion leaves its actor/time
   intact and deletion fails, or deletion removes the task and completion fails.
   Inspect the stored state after both requests, rather than relying on UI timing.
   For deterministic lock-order checks on a development database, use two
   independent PostgreSQL connections: hold the first RPC's transaction open,
   start the other RPC, then commit the first. Repeat reversing their order.
5. Interrupt networking during deletion. Never show confirmed success on an
   error. Refresh before retrying; a committed delete with a lost response must
   resolve to **Task deleted**, with history preserved.

## Handover history and access

No new migration is needed for the handover navigation fix. Migrations `00100`
and `00200` already allow circle members (including the sender and patient owner)
to read handovers and snapshots. Only the selected recipient can acknowledge an
unacknowledged handover. Keep those RLS policies and RPC rules intact; sender
access does not require weakening acknowledgment restrictions.

Previously the featured card offered only acknowledgment, which was disabled
for the sender. Details were available through the lower history list, but the
featured card had no details action. Creation also discarded the UUID returned
by `send_care_handover` and closed without confirmation or navigation.

The featured card now has a separate **View handover details** action. History
includes all authorized circle handovers, newest first, labeled **Sent by you**,
**Received by you**, or **Care circle handover** for other members' records. Each
entry shows sender, recipient, sent time, acknowledgment status, a chevron and
**View details**. Successful creation passes the returned UUID through the
repository/session, confirms the recipient and opens that exact saved record
after the membership-checked refresh. Back returns to history. Failed or
unconfirmed writes stay on the form with an error and require refresh before
retry; the client never guesses the saved record from the newest list entry.

Details separate the original task snapshot from current task status. A missing
live task is labeled **Task deleted**, while its snapshot stays unchanged.
Snapshots preserve the original handover contents; **no deletion audit trail,
deletion actor or deletion timestamp is stored or displayed**. Existing migration
`00400` is still required for pending-task deletion, and `00300` for Realtime;
neither needs changes for handover discoverability.

If the assignee of a deleted, snapshotted task has left the circle, details show
**Assigned caregiver: name unavailable**. The original assignment ID remains in
the immutable snapshot; the app does not fetch inaccessible profile data or
invent a historical name.

Hosted check: create as caregiver A, verify confirmation and automatic opening,
return to the sent history entry and reopen it. As caregiver B, open the received
entry and acknowledge once; verify tasks remain pending. As the patient owner,
open the same details with acknowledgment unavailable. Delete a snapshotted
pending task, refresh/restart each account and confirm the original snapshot and
**Task deleted** status. Verify a nonmember still cannot read any of these records.

## Handover cancellation migration

After migrations `00100`–`00400`, apply
**`20261011000500_handover_cancellation.sql`** with `supabase db push`, or run
only that new file in the SQL editor. Do not rerun applied migrations or reset
care data. Deploy this migration first, then rebuild/restart the updated app
in all sessions so canceled handovers are displayed correctly. Older clients
cannot acknowledge a canceled handover, but do not recognize its canceled status.
An unavailable cancellation RPC produces an unconfirmed-write warning.

The additive upgrade adds nullable `canceled_by`, `canceled_at` and
`cancellation_reason` columns. Existing notes, snapshot IDs/contents, tasks,
send times and prior acknowledgments stay unchanged. Awaiting means neither
acknowledged nor canceled. Cancellation is permanent and does not complete tasks.

`cancel_care_handover(p_circle_id, p_handover_id, p_reason)` requires the original
sender's current membership and a nonblank reason of at most 2,000 characters.
The server trims the reason and records `auth.uid()` and `clock_timestamp()`;
the client supplies neither actor nor time. Membership is locked until commit.
Both cancellation and the replaced acknowledgment RPC conditionally update the
same handover row only while awaiting. A competing update waits and rechecks
that condition after the winner commits; the second action is rejected.
This uses PostgreSQL's documented [Read Committed update rules](https://www.postgresql.org/docs/current/transaction-iso.html#XACT-READ-COMMITTED).
Duplicate actions also fail. Constraints prevent mixed acknowledgment/cancellation
states, and the immutable-history trigger blocks changes to resolved records,
original notes and snapshot history. RLS and client table-write permissions
remain unchanged.

In an awaiting handover's details, only the sender sees **Cancel handover**.
The action is fixed below the scrolling content, with a safe-area inset and a
48dp minimum target. It stays visible with long notes, snapshots and large text;
loading or an unconfirmed write disables it until a successful refresh.
Confirmation identifies the recipient, sent time and note, and requires a reason.
Details/history show **Canceled**, reason, actor and time; canceled records stay
readable to authorized circle members and leave the awaiting-review counts on
Today and Handover. Original snapshots remain distinct from current task status,
including **Task deleted**. The cancellation fields are an actual cancellation
record; they do not provide a task-deletion actor/time or deletion audit trail.

The existing handover UPDATE trigger emits per-user Realtime signals in the same
transaction. No publication changes are needed beyond migration `00300`.
The session confirms writes with a membership-checked read, never changes the
handover optimistically, and reports failures or lost responses honestly. Use
**Refresh care data** before another attempt; no cancellation is queued/replayed.

### Hosted cancellation checks (not yet performed)

1. In separate caregiver A/B sessions, send from A to B. As B, the patient owner,
   another member and a nonmember, verify cancellation RPC calls are denied.
   As A, verify dismissing confirmation and blank reasons leave the record intact.
2. Cancel as A with a reason. Verify both sessions update without manual refresh,
   counts exclude it, B cannot acknowledge it, and both can reopen its history.
   Restart both sessions and inspect the stored cancellation actor/time/reason,
   original note and task snapshots. Tasks must keep their independent status.
3. Acknowledge a different handover as B, then try cancellation as A. Repeat
   acknowledgment and cancellation calls against resolved records; each must fail
   without changing either action record or history.
4. Use two independent authenticated requests to cancel as A and acknowledge as
   B on the same fresh handover simultaneously. Repeat with fresh records and
   inspect stored state: exactly one succeeds, with only its actor/time present.
   To exercise each lock order deterministically on a development database, hold
   the first RPC's PostgreSQL transaction open, start the competing RPC on another
   connection, then commit the first. Repeat reversing the order. Also try two
   cancellations and two acknowledgments; only one of each pair may succeed.
5. Interrupt networking during cancellation, including after a possible commit.
   Expect no confirmed success on error. Refresh to resolve actual server status
   before trying again. Check reconnect/background recovery and logout while a
   cancellation is in flight; inaccessible data must stay cleared.

Existing foreign keys normally prevent deleting a membership referenced by care
history; this change does not add removal controls or weaken those constraints.
The cancellation RPC independently requires current membership. The local SQL
test proves this with an administratively removed sender in a rolled-back fixture
that temporarily drops only the relevant foreign keys; do not do that in production.

Cancellation visibility was previously tied to the bottom of the scrolling
summary, after the entire original note and recipient acknowledgment controls.
Through the authenticated app's actual history/featured-details navigation,
long notes put the enabled sender action outside the viewport. The profile/session
ID still matched `sender_id`, and null `acknowledged_at`/`canceled_at` correctly
mapped to awaiting. Moving the action into the detail screen's fixed footer
requires no backend change beyond the existing `00500` cancellation migration.
Navigation regression tests restore fictional authenticated UUIDs, use the
production Supabase document decoder, and verify sender visibility, other-member
restrictions, terminal statuses, required reasons and 320dp/200% text. They do not
inspect a live account or the currently installed device build.

### Canceled history for recipients

`read_care_circle` reads every handover in the selected circle after checking
current membership; it has no status, sender or recipient filter. The decoder
keeps every returned record and restores cancellation reason/actor/time. The
history list uses those complete records, while only the separate review queue
and its counts filter to awaiting status. The existing member SELECT policy
also includes canceled records. No new migration or RLS change is needed for
recipient history; migration `00500` remains required to record cancellations.

The local sender-cancellation → logout → recipient-login regression received the
canceled record in the recipient's fresh, circle-scoped session. The reproduced
UI problems were history below a long awaiting note, and a timeline wrapper
whose intrinsic height underestimated wrapped cancellation metadata. That could
put text outside the row's visible/tappable bounds on small screens. The timeline
now sizes naturally. **View history** jumps to the full list, and **All**, **Received**
and **Sent** filters each include all statuses, newest first. Filters reset on
account/circle changes. Canceled details show reason, actor/time and original
snapshots, with acknowledgment unavailable; tasks keep their independent status.

The regression uses shared server-shaped documents, the production decoder and
real app navigation with injected Auth/cloud transport. It also checks a recipient
with two circles and a patient member at 320dp/200% text. Hosted diagnosis still
requires checking both accounts against the same deployed schema and selecting
the same patient's circle. After canceling as A, log in as B, open that circle,
choose **View history → Received** and verify the record/audit fields; refresh
and reopen it. If it is absent from **All** in that circle, check the deployed
`read_care_circle` and member policies against these migrations rather than
granting wider access. Live hosted accounts were not inspected by these tests.

## Caregiver removal migration

**Deployment status: applied successfully, as reported by the user on
2026-10-13.** The user also reports working caregiver removal on the Android
emulator. This backup does not apply migrations or independently inspect the
hosted database. The detailed isolation, revocation and concurrency checks below
remain outstanding.

For a new environment, apply `20261011000600_caregiver_removal.sql` after
migrations `00100` through `00500`, using the normal migration runner
(`supabase db push`) or the complete
file in the Supabase SQL editor. Never edit already applied migrations or reset
care data. Update all app sessions before using removal: pending assignments and
new snapshots can now contain a null assignee, which older app versions cannot
display. No additional package, publication table, Auth setting or service-role
credential in Flutter is required. Do not reapply 006 to the project where its
deployment has already succeeded.

Only the current patient owner can call
`remove_circle_caregiver(p_circle_id, p_caregiver_id)`. The RPC rejects the owner,
nonmembers, non-caregivers and duplicate removals. Care Circle confirms the
caregiver's name and pending assignment count; that count excludes completed
tasks and can change before the server processes confirmation. Failed or
unconfirmed writes keep an explicit refresh warning rather than reporting success.

The migration backfills `circle_identities` with **only** circle ID, user ID,
display name and role, including historical snapshot-only assignees. This table
has member-only SELECT RLS and no client write grant. Task and handover identity
references use these retained circle identities instead of requiring a live
membership. Completed rows, original notes, snapshots, acknowledgment and
cancellation identities/times are unchanged. The profile SELECT policy is not
expanded; history reads do not fetch a removed user's private profile. If people
still share another circle, the existing profile-sharing policy continues to
apply to that separate relationship.

Removal clears only the caregiver's **pending** assignments in this circle and
deletes only this membership. Live tasks show **Needs assignment** and can be
edited to choose a current caregiver. New snapshots can honestly preserve an
unassigned task; older snapshots retain their original assignment and resolve
retained display names. A handover
to a removed recipient remains in history with **Recipient no longer a member**
and no acknowledgment control. It stays unacknowledged and the member sender can
still cancel it. Such records are excluded from the actionable review count.

Every circle mutation now obtains a circle row lock, then locks/rechecks the
actor's live membership. Removal uses the same order. A write that wins first
commits before removal; a write waiting behind removal cannot rely on its earlier
membership check. The save, completion, deletion, send, acknowledgment,
cancellation and invite commands use this rule. Invite redemption also serializes
joining against removal; a valid unused invitation can intentionally grant new
membership. Selecting a role or retaining a historical identity never grants it.

The existing task/membership triggers update `care_circle_updates`, including the
removed user's own revocation tombstone. Current members refresh their data; the
removed active-circle session clears its view and invalidates in-flight responses.
**Your care circles** reloads memberships so the removed circle disappears while
other circles remain accessible. Server RLS/RPC access is revoked on commit;
device notification still depends on Realtime connectivity. Reconnect/manual
refresh verifies access again. This is not a global logout or account deletion.

### Hosted caregiver removal checks (not performed locally)

Basic caregiver removal is user-reported working on the Android emulator. This
does not mark the complete checklist verified. Offline reopening and automatic
sync after reconnect are also reported working; physical-device, iOS, manual
cache-expiry and offline-revocation checks remain unverified. See
[offline verification](OFFLINE_ACCESS.md#verification-and-remaining-device-checks).

1. Confirm migration `00600` is installed and update clients; the user reports it
   already applied successfully in their project. Use a patient owner and two
   caregivers, with one caregiver also belonging to a different patient's circle.
2. Create pending assignments for the caregiver, a completed task attributed to
   them, original snapshots, acknowledged/canceled history, and an awaiting
   handover addressed to them. Check name/count confirmation, Keep caregiver,
   owner-only removal, duplicate removal and owner protection.
3. Remove them with their other device viewing Today, handover details, or an open
   editor. Verify the active view clears, the old circle disappears after **Your
   care circles**, and their other circle remains usable. Repeat while disconnected
   and reconnect; old responses must not restore the removed circle.
4. From the removed account, attempt fresh reads and every circle RPC with known
   IDs; all must fail. Verify other-circle reads/writes still succeed. Remaining
   members see Needs assignment, preserved completed attribution and historical
   names, and cannot query the removed private profile through the old circle.
5. Check unavailable-recipient history/details, absent acknowledgment, sender
   cancellation, reassignment to a current caregiver, and new handovers containing
   unassigned snapshots. Confirm live changes in both remaining sessions.
6. Run actual competing removal versus save/completion/deletion/send/acknowledgment/
   cancellation requests on separate connections, in both lock orders. Writes
   committed first remain valid; requests queued behind removal must fail without
   changing records. Test uncertain responses and restoration after restart.

The local pgTAP suite checks owner-only removal, revoked reads/writes, other-circle
isolation, pending unassignment, immutable history, minimal identities and ordered
write/removal outcomes. The upgrade test checks existing data and snapshot-only
identity backfill. Flutter tests cover the confirmation, failure feedback, history,
editor selection invalidation, Realtime clearing and navigation to another circle.
These tests use PGlite on one database connection and Auth/cloud test doubles;
full hosted Auth, two-device Realtime delivery and simultaneous transactions
remain unverified beyond the specific user-reported emulator flows above.

## Flutter configuration

Copy `config/supabase.example.json` to `config/supabase.json`. Replace the URL and
key with the project's URL and **publishable** key from Connect/API Keys.
Legacy `anon` JWT keys are accepted. Secret/service-role keys are rejected.

```powershell
Copy-Item config/supabase.example.json config/supabase.json
# Edit the copied file.
flutter pub get
flutter run --dart-define-from-file=config/supabase.json
```

Alternatively copy `.env.example` to `.env`, edit it and pass
`--dart-define-from-file=.env`. The installed Flutter SDK supports JSON and env
files. Neither file loads automatically or is bundled as an asset; both real
files are gitignored. These are public compile-time settings, visible in the app
binary. Rebuild after changing defines.

For browser development change the redirect define to `http://localhost:3000/`:

```powershell
flutter run -d chrome --web-port=3000 --dart-define-from-file=config/supabase.json
```

Use your deployed HTTPS origin and allow that exact root URL for a deployed web
app. Android and iOS already register the native scheme. Supabase's link observer
handles PKCE callbacks; Flutter's competing default handler is disabled there.
Changing the scheme requires updating AndroidManifest.xml, Info.plist, the define
and the Supabase allowlist together. Open confirmation/recovery links on the
device/browser that requested them because the PKCE verifier is stored there.
Expired/wrong-device links can be requested again.

Windows/macOS need their own OS protocol registration for native callbacks.
Desktop callback registration and iOS execution have not been verified here.

## Manual account checks still required

1. Sign up/confirm a **Patient** account with display name/email/password. Create
   its circle and optional summary. It must have no seeded tasks or caregivers.
2. In **Care Circle**, create a single-use invite, select/copy its code, and share
   it with the intended caregiver. Each code expires in 24 hours and is displayed
   only while that panel remains open. The database stores its SHA-256 hash.
3. Sign up/confirm a **Caregiver** account and redeem its invite. Test malformed,
   expired and reused codes. Role alone must not expose any circle. Invite a
   second caregiver with a different code. Caregivers can join multiple circles;
   **Your care circles** lets them select another circle or redeem another code.
4. Create/edit a pending task. Complete it as a caregiver and inspect actor/time.
   Send a handover to the other caregiver, then edit/complete a task. Its original
   snapshot must stay intact. Only the selected recipient may acknowledge, once;
   acknowledgment must not complete any tasks.
5. Check active-circle Realtime updates using the checklist above. **Refresh care
   data** and app resume also fetch changes. Restart to verify session restoration
   and saved cloud IDs/timestamps/history. There is no offline write queue.
6. Test wrong passwords, unconfirmed login, resend confirmation, forgot password,
   expired links, password replacement and logout. Disable networking during a
   write: success must not be shown. A failed response may follow a committed
   request; refresh/inspect records before repeating creation. Completion and
   acknowledgment cannot be applied twice.
7. Create another patient/circle. Verify it cannot read the first patient's
   profiles, memberships, tasks, handovers or snapshots, even with known UUIDs
   through the API. Exercise simultaneous invite redemption/completion/ack requests
   using separate sessions to check locking on the deployed database.

## Data boundaries

The signup trigger copies role/display name once into a server profile. Editing
user-controlled auth metadata cannot change that role. A patient creates only
their own circle. An invite row lock and server-clock expiry check protect
redemption. Tables allow member SELECT; mutations use RPCs that check membership
and record `auth.uid()` and server timestamps. Clients cannot supply action actors
or times. Only caregiver members can be assigned tasks, complete them, or send
handovers to another caregiver. Patient members can plan/edit pending tasks.

Handover and snapshot insertion happens in one transaction, with a circle lock
serializing task changes/snapshot creation. Snapshots preserve task IDs, title,
instructions, schedule and assignment. Snapshots/notes cannot be rewritten or
deleted. Acknowledgment records recipient/time once; cancellation records only
the member sender/time/reason once. These terminal actions are mutually exclusive.
Completed tasks cannot be edited, deleted or completed again. Only the patient
owner and caregiver members can delete pending tasks; deletion preserves history.

Cloud care views are scoped by user ID and circle ID. Android/iOS also support a
separate encrypted, read-only cache for less than 24 hours after online membership
verification; web/desktop remain online-only. Confirmed access denial never falls
back to cached data. Logout/account change purge cached access; circle revocation
clears that circle while preserving other memberships. Late responses cannot refill
a disposed or revoked session. Reconnect verifies membership before restoring live
data/writes. Supabase's auth session/PKCE persistence remains separate. See
[offline access](OFFLINE_ACCESS.md) for platform setup, limitations, and device tests.

The old **`bantaycare_demo` Hive store stays untouched**. Production routes never
open it or upload/import it. Explicit legacy repository injection remains for
regression tests only. Authenticated UI has no demo profile switch/reset controls.

## Automated checks and limits

```powershell
dart format lib test
flutter analyze
flutter test
npm.cmd ci --prefix tools/database_tests --ignore-scripts
node tools/database_tests/run.mjs
```

The Node tool executes the **actual migrations and pgTAP tests** on PGlite
(PostgreSQL WASM), with a minimal `auth.users`/`auth.uid()` stub and
`anon`/`authenticated` roles. It checks RLS, isolation, RPCs, invite expiry/replay,
snapshots, actor/time recording, duplicates and restoration reads. It is test
tooling, not a Flutter dependency. Flutter tests inject fake Auth/cloud repositories
to check routing/forms/recovery/errors/logout/cache disposal and prior workflows.
Realtime tests cover event coalescing, events during reads/writes, reconnect/setup
refreshes, subscription cleanup, revocation, late responses, user/circle isolation,
and persistent failed-write warnings. Adapter spies check the installed SDK's
filters/callbacks and account guards without opening a WebSocket. The SQL suite
passes **189 pgTAP assertions**; the runner also passes **8 Realtime upgrade checks**
for existing care data, signal backfill, publication validation/preservation and
triggers, and **5 task-deletion upgrade checks** with pre-existing tasks, completion,
snapshots and acknowledgments, plus **6 handover-cancellation upgrade checks**
over existing pending and acknowledged history, and **9 caregiver-removal upgrade
checks** over existing tasks, completed attribution, snapshots, acknowledgments,
cancellations and snapshot-only former identities. Removal tests check owner-only
authorization, revoked reads/writes, null assignments, retained display identities,
unavailable recipients, other-circle isolation and existing Realtime tombstones.
Cancellation tests check sender-only
authorization/current membership, reason validation, server actor/time, immutable
contents, restoration, Realtime signals, duplicate rejection and both ordered
outcomes against acknowledgment. The original **192 Flutter tests** cover caregiver
removal confirmation/authorization, pending reassignment, preserved historical
identities, unavailable recipients, failed writes, Realtime revocation and other-circle
navigation, plus cancellation
confirmation/validation, restricted controls, canceled history/counts, deleted-task
snapshots, failed/lost responses, reconnect refresh and revocation during writes.
The current client also adds offline-cache tests; see the [README verification
status](../README.md#verification) for the latest run and
[offline device checklist](OFFLINE_ACCESS.md#verification-and-remaining-device-checks).
Deletion tests exercise member/owner authorization,
direct-write denial, snapshot insertion integrity, history preservation, restoration,
Realtime signals, and both ordered outcomes of completion/deletion. Flutter tests
cover confirmation/cancel, failures including lost responses, shared-tab updates,
remote deletion of open details/editors, stale completion, revocation, restoration,
and small screens with 200% text. PGlite runs one connection: ordered-outcome tests
are **not simultaneous transaction tests**; run the hosted deletion, cancellation and removal
checklists above. The cancellation dialog also passes a 320dp/200% text widget check
with a simulated keyboard inset; no new physical-device visual check was performed.

To test the complete local stack, install Docker/Supabase CLI and use an isolated
development project:

```powershell
npx.cmd supabase@latest start
npx.cmd supabase@latest db reset
npx.cmd supabase@latest test db supabase/tests/care_security_test.sql
npx.cmd supabase@latest test db supabase/tests/care_realtime_test.sql
npx.cmd supabase@latest test db supabase/tests/task_deletion_test.sql
npx.cmd supabase@latest test db supabase/tests/handover_cancellation_test.sql
npx.cmd supabase@latest test db supabase/tests/caregiver_removal_test.sql
```

This `db reset` resets **local** development data; do not add `--linked` or a remote
URL. Use the CLI's local API URL/public key/mail inbox. Android emulator requests
to the host use `10.0.2.2`; HTTP also needs a development-only Android cleartext
network policy. A hosted HTTPS project avoids that extra setup.

No hosted Supabase project, GoTrue email delivery, PostgREST HTTP authorization,
real Realtime/WebSockets, token refresh, multiple concurrent DB connections or real email callbacks
ran in this workspace. Run the account checklist against your configured backend
before deployment. Local SQL tests do not replace those integration checks.

References: [Flutter setup](https://supabase.com/docs/guides/getting-started/quickstarts/flutter),
[native redirects](https://supabase.com/docs/guides/auth/native-mobile-deep-linking),
[RLS](https://supabase.com/docs/guides/database/postgres/row-level-security),
[Realtime and DELETE limitations](https://supabase.com/docs/guides/realtime/postgres-changes),
[Flutter subscriptions](https://supabase.com/docs/reference/dart/subscribe),
[database testing](https://supabase.com/docs/guides/database/testing).
