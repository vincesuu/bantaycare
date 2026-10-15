# Recurring care tasks

Add task supports **Does not repeat**, **Daily**, or **Selected weekdays**.
Repeating tasks collect a start calendar date, local wall time, optional inclusive
end date, explicit IANA time zone and a current caregiver assignment. The zone is
auto-filled from the device when available, with manual entry and validation.
Confirm it before saving. Existing one-off tasks keep their absolute timestamps.
No new Flutter packages are required; the existing timezone packages are reused.

Each generated occurrence is an ordinary task with its own ID and completion
record. Today filters by the viewing device's local date and calculates overdue
status as before. A schedule in another zone can therefore appear on a different
device calendar date. Details show the original occurrence date and schedule zone.
Completing one occurrence does not complete others or acknowledge a handover.

## Action scope and access

- Editing/deleting a task changes **only that occurrence**. The rule, other
  occurrences and original handover snapshots are unchanged. An edited occurrence
  retains its original series/date identity even when moved to another time.
  Deleting one leaves its generation ledger entry, so refresh cannot recreate it.
- **Repeating tasks**, available from Today even when no occurrences are visible,
  lists active/stopped schedules, dates, zone, assignment and generated-through
  date. Stop repeating also appears in occurrence details, including completed
  occurrences. Stopping requires a title-specific confirmation.
- Stop repeating is permanent for this rule. The server records authenticated
  actor/time, stops generation, and deletes only unfinished occurrences whose
  current scheduled timestamp is strictly after the server's locked cutoff.
  Earlier/due-now unfinished tasks and all completed tasks remain. Completed
  records cannot be deleted. Handover notes/snapshots remain immutable; details
  show **Task deleted** when a snapshotted occurrence no longer exists. This is
  not a task-deletion audit trail.
- Current circle members may create/stop rules. No role or known rule ID grants
  cross-circle access. RLS applies to schedules and the occurrence ledger;
  authenticated clients have SELECT only and use membership-checked RPCs for
  commands. The private generator and its clock argument have no client grants.
- Creation, stopping and occurrence writes require internet. Valid mobile offline
  access can view cached schedules/occurrences within the existing 24-hour window.
  There is no local recurrence generation or write queue. Existing drafts retain
  their behavior; web remains online-only. Older caches without recurrence fields
  remain readable and gain metadata on the next successful sync.
- Caregiver removal clears pending task assignments and the rule's assignment in
  the same transaction. Future generation also checks live caregiver membership;
  it creates **Needs assignment** tasks when no assignee remains. Rejoining does
  not silently restore the template assignment. Reassign individual occurrences
  from Today; template editing/reassignment is outside this version. Completed
  attribution, snapshots and minimal historical identities remain intact.

## Server generation and horizon

Migration **20261015000700_recurring_tasks.sql** adds `task_recurrences`, a
permanent `task_occurrences` ledger, and nullable recurrence metadata on tasks and
snapshots. Existing records become one-off records; no IDs, care contents or
timestamps are rewritten. Earlier migration files are unchanged.

The app now reads through **sync_care_circle(uuid)**. This command takes the
existing circle/member lock, generates any due batches, then returns the existing
membership-checked `read_care_circle` result, extended with recurrence metadata.
`read_care_circle` remains a read-only STABLE RPC. Creation also generates an
initial batch. Realtime reconnect/manual refresh and successful write refreshes
use the same sync path. Generation and rule changes emit existing per-user
invalidation signals; no new care-content publication is needed.

For each active rule, generation uses its stored zone's **today through today +
35 calendar days, inclusive** (up to 36 dates). It respects inclusive start/end
dates and ISO weekdays (Monday=1, Sunday=7). No occurrence predates the rule's
local creation date. A stored cursor advances only through a processed batch.
On a later sync/job, missed unmaterialized dates can be caught up for at most the
previous **30 calendar days**; older missing dates are skipped. Previously
materialized overdue tasks are never pruned by this horizon. A start beyond the
horizon is listed as a rule but creates no tasks until it enters the window.

The ledger has primary key **(recurrence_id, local_date)**, and tasks also have a
unique **(recurrence_id, occurrence_date)** constraint. Ledger insertion uses
`ON CONFLICT DO NOTHING`; only the transaction that inserts a new ledger row
inserts its task. Ledger and task insertion/cursor updates commit atomically.
Deleting a task retains the ledger. Concurrent sync, stop, task changes and
patient removal serialize on the same circle row; a waiting command rechecks
membership after removal. The optional job uses this lock too. Generation
attributes created tasks to the rule's original authenticated creator, rather
than falsely recording the refreshing member or Cron as a caregiver action.

Dates and wall times convert server-side with PostgreSQL `AT TIME ZONE`, not
by adding 24 hours to a UTC task. At a forward clock jump, a nonexistent time
uses the pre-transition offset and shifts forward across the gap; at a backward
jump, an ambiguous time uses the post-transition offset (the later occurrence).
There is one task per selected calendar date, including at a DST fold. Keep
server timezone data updated. See [PostgreSQL DST resolution](https://www.postgresql.org/docs/current/datetime-invalid-input.html)
and [date/time conversion](https://www.postgresql.org/docs/current/functions-datetime.html).

Reminders continue to use individual task IDs/absolute timestamps and the same
caregiver assignment, future/unfinished and verified-access checks. A successful
sync reconciles generated/edited/deleted/stopped/unassigned occurrences. The
35-day server horizon does **not** expand reminder access: only the nearest 60
tasks due before the circle's existing 24-hour verification expires can be
scheduled. Remote changes require syncing; no cloud push is added.

## Deployment and optional unattended generation

**Migration 007 was applied successfully, as reported by the user on 2026-10-15.**
Migration 006 was previously reported applied. Do not reapply either migration to
that project. This backup does **not** apply migrations or configure a hosted job;
Cron remains **unverified**. New projects need migrations in filename order
through 007 before running this app version. Keep `private` out of
API exposed schemas and retain existing RLS/grants. No new app credentials or
service-role key are needed.

Without a job, creation and authenticated sync generate tasks. The backend will
not fill the horizon just because a device's clock advances or while the app is
offline. For unattended generation, enable **Supabase Cron (pg_cron)** in the
Dashboard and schedule this database-only command as the administrator, once:

```sql
select cron.schedule(
  'bantaycare-recurring-tasks',
  '0 * * * *',
  $$select private.generate_all_care_occurrences();$$
);
```

The hourly schedule is UTC; each rule still computes dates in its own zone.
Do not expose the private function or grant it to anon/authenticated. Check for
an existing job before provisioning and monitor execution/failures in Cron.
The initial job handles all active circles in one transaction; evaluate runtime
and batching before scaling to a large deployment. No notifications or care
data are sent to an external service. See [official Supabase Cron setup](https://supabase.com/docs/guides/cron).

Read-only deployment checks:

```sql
select to_regclass('public.task_recurrences'), to_regclass('public.task_occurrences'),
       to_regprocedure('public.sync_care_circle(uuid)'),
       to_regprocedure('public.stop_recurring_care_task(uuid,uuid)');
select jobid,jobname,schedule,active from cron.job
where jobname='bantaycare-recurring-tasks'; -- Only if Cron is installed.
```

## Verification and remaining checks

Passed locally: Dart formatting (102 files unchanged), `flutter analyze` with no
issues, **313 Flutter tests** including **13 recurrence regressions**, and
**246 pgTAP assertions plus 35 upgrade checks** including **57 recurrence
assertions and 7 recurrence upgrade checks**. The Android APK was not rebuilt for
this change; iOS/native device checks were not run. Earlier reminder changes were
preserved and are included in the passing Flutter suite.

Run Dart formatting, `flutter analyze`, `flutter test`, and
`node tools/database_tests/run.mjs` (install its locked dependencies with
`npm.cmd ci --prefix tools/database_tests --ignore-scripts` if needed).

Flutter tests cover weekday/zone/end-date validation, selected-date submission,
occurrence editing and completion independence, navigation/confirmation,
read-only offline restoration, failed writes, reminders, immutable/deleted
snapshots, Realtime refresh, and small-screen/large-text layout. SQL tests cover
calendar/DST boundaries, inclusive end dates, generation horizon/catch-up,
idempotence/uniqueness, authorization/RLS, preserved history, stopping, ordered
completion/stop outcomes, removal/rejoining and cross-circle isolation. An
upgrade check runs 007 over real pre-007 task/completion/handover/snapshot rows.

### User-reported Android emulator checks

On **2026-10-15**, the user reports successful migration 007 deployment and:

- Occurrences complete independently.
- Refreshing does not create duplicates.
- Stop repeating preserves completed records and removes future unfinished occurrences.
- Reminder sound and banner delivery work with inexact timing after the fix.

These results were not independently repeated during this backup. The earlier
two-minute notification delay is an observation, not a delivery-time guarantee.
Sequential refreshes do not establish simultaneous-request safety.
**Cron, concurrent hosted requests, physical-device and iOS checks remain unverified.**
The full zone/DST, authorization, removal, offline and notification matrices below
remain outstanding beyond these specific reported checks.

The database harness uses PGlite and an Auth stub on one connection. It does not
exercise hosted Supabase Auth/PostgREST, simultaneous transactions, Cron or live
Realtime delivery. Remaining checks with a hosted patient and two caregivers:

1. For a new environment, apply 007 once after its prerequisites; do not reapply
   it to the project with reported success. Verify RPCs and daily/weekday rules in multiple zones,
   including starts beyond the horizon, end boundaries, DST gaps/folds and long
   gaps between syncs. Verify actual Cron activation/failures/horizon renewal.
2. Run simultaneous syncs from separate connections, completion versus stopping,
   and caregiver removal versus generation/writes in both orders. Confirm one
   occurrence/date, no completed deletions and no unauthorized late writes.
3. Verify cross-session Realtime updates, selected device-local dates, overdue
   tasks, independent completions, deletion without regeneration, and immutable
   handover snapshots after stopping/removal. Verify **Needs assignment** for
   newly generated tasks after removal, including when a former creator left.
4. On Android/iOS, verify valid offline restart/viewing and disabled recurrence
   writes, reconnect/cache expiry/revocation, and reminder cancellation following
   stop/removal/reassignment. Confirm separate reminders per eligible occurrence
   without past-due floods. Physical-device and iOS recurrence flows are unverified.

Reported emulator sound/banner delivery and basic recurrence flows do not verify
hosted concurrency, Cron, or physical-device/iOS behavior. This backup does not
apply migrations or independently inspect the hosted database.
