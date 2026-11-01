# Account deletion: deployment, retention and verification

**Deployment checkpoint — user-reported on 2026-10-16:** migration 008 was
applied successfully, both `account-deletion` and `finalize-account-deletions`
Edge Functions were deployed, and Vault was configured. The 15-minute scheduler
was verified with **HTTP 200** and **`completed:0, deferred:0, failed:0`**.
This confirms an empty-batch scheduled invocation, not account finalization.

**End-to-end account deletion remains unverified.** Live deletion requests,
cancellation, actual Auth deletion, device cleanup, physical-device and iOS
testing have not been verified. No migration, function deployment, scheduler
change or account deletion was performed while saving this checkpoint.

The **2026-11-01** [product flow review](PRODUCT_REVIEW.md) adds client status
revision guards and confirmed-denial cleanup, plus new migration
`20261101000900_account_status_guard.sql`. It rejects missing/detached identities
that would otherwise receive active/canceled status. **The user reports 009
applied successfully on 2026-11-01.** The agent did not apply or independently
inspect the hosted migration. Do not reapply 008/009 or redeploy the unchanged
Edge Functions for this checkpoint. Hosted behavior, email callbacks,
deletion/cancellation/finalization and device cleanup remain **unverified**, as
do physical-device and iOS checks. See the review for setup and acceptance checks.

## User flow and seven-day period

Signed-in patients/caregivers open **Care Circle → Delete account**, or the same
action in Your care circles. The role-specific impact summary precedes the current
password field, literal **DELETE** confirmation and impact checkbox. Requesting
requires internet. `account-deletion` validates the current JWT with Auth, verifies
the current password online for that same user, and submits the service-only
request RPC immediately (verification older than five minutes is rejected).
The client cannot provide another user ID, role, request time or deadline.
Passwords and temporary verification sessions are never stored in app/database
records, returned to the client, or logged by these functions.

The database records request time and a deadline exactly **168 elapsed hours**
later. Repeated requests for a pending job return the existing request/deadline;
they never restart the countdown. Cancellation needs a valid signed-in session,
internet and explicit confirmation, and must be accepted by the server before
the deadline. It is rejected at/after the deadline, even if the worker has not
run yet. A request waiting for a lock can reach its deadline before acceptance.
Client clock changes cannot extend the period.

Pending/finalizing/completed accounts use a restricted status screen with
refresh/cleanup retry, eligible **Cancel deletion**, and **Sign out**. Care routes,
notification navigation, profile switching, recovery forms and care writes are
not exposed. Auth remains available during the grace period so the user can
sign in to see status/cancel. There is no offline cancellation or request queue.
Missing status RPC/setup blocks care routing with an actionable setup error;
missing/unreachable request endpoints never show a successful request.

## Patient impact

Migration 010 adds emergency contacts and immutable care activity. Its cascading
circle references and scoped event guard let the existing patient finalizer
remove both tables within the existing transaction capability. Caregiver
finalization resolves retained activity actors/targets as **Deleted caregiver**
through circle identities. Free-text event titles and patient-managed contact
names/phone numbers are not automatically redacted. Exported PDF copies and
native share temporaries remain outside the encrypted care cache and cannot be
recalled by account deletion/logout. See [circle-tools retention and setup](CIRCLE_TOOLS.md).
010 deployment and the new hosted/native cleanup checks remain unverified; no
Edge Function redeployment or scheduler change is required for this batch.

- Requesting suspends the owned circle immediately through server authorization,
  without removing its current memberships. Both direct RLS reads and care RPCs
  deny access, including caregiver writes and optional recurrence generation.
- Existing member devices receive their own revocation signals. Other patients'
  circles remain accessible. A canceled patient request restores access for
  existing members whose own accounts are active. Removed/deleting caregivers
  are not readmitted. Caregivers may need to refresh/reopen the circle after
  restoration because a revoked view stops its old subscription.
- Finalization deletes the owned circle's tasks (including completed tasks),
  recurrences, occurrence ledger, handovers, immutable snapshots, invitations,
  memberships, scoped identities and circle signals, then the patient profile
  and Auth account. Other circles/accounts are preserved. Unexpected
  administrator-created foreign-key relationships outside the owned circle fail
  cleanup safely for review; the worker does not delete another circle to force
  profile deletion.

## Caregiver impact and retained shared history

- Requesting immediately removes **all** memberships and unassigns unfinished
  tasks and recurring templates, under the existing circle locks. Existing
  completed assignments/completion attribution stay intact. Future generation
  cannot assign a removed user and shows Needs assignment.
- Cancellation restores account access only. It never restores memberships or
  assignments automatically; joining requires a valid patient invitation.
- During grace, current circle members retain the original minimal historical
  display identities, tasks, completion actors/times, handover sender/recipient,
  acknowledgment/cancellation actors/times, notes/reasons and task snapshots.
  The deleting caregiver cannot read these records while pending. A former
  recipient cannot acknowledge; a remaining member sender may still cancel.
- At final database cleanup, `circle_identities.display_name` and the retained
  profile tombstone label become **Deleted caregiver**. Stable opaque IDs and
  existing roles/timestamps remain to preserve structured history links; they
  are not reassigned to another account. The profile has `deleted_at`, and Auth
  deletion clears its nullable `auth_user_id` link. This tombstone is hidden by
  profile RLS; authorized members read the minimal circle-scoped label.
- **Free text is not anonymized automatically.** Shared task titles,
  instructions, patient summaries, handover notes and cancellation reasons can
  still contain names or other identifying information and remain unchanged.
  Snapshot task contents and IDs remain immutable in retained circles. This
  feature does not promise that retained shared history is unidentifiable.

Minimal deletion-job records (opaque user/request IDs, role, status, server times
and sanitized failure category) and per-user status signals remain for safe
retries and verified completion. They contain no password, email or display
name. Caregiver history tombstones remain as long as referenced shared history
remains. Provider backups/Auth logs follow the deployed Supabase retention
settings; this workflow is not an immediate backup/log purge or device wipe.

## Authorization, locking and privileged cleanup

New migration: **20261016000800_account_deletion.sql**. Applied migrations
001–007 are unchanged. The live `profiles.auth_user_id` link replaces the old
profile-ID lifetime dependency on Auth, while all historical IDs remain stable.
The migration backfills links without deleting/requesting any accounts.

`account_active`, `member_of`, profile sharing policies and every admission/write
path check deletion state and the circle owner's active state. Care commands
take the actor profile key-share lock before the circle lock; deletion takes
that profile's update lock, its job lock, then circle locks in sorted order.
Existing writers finish first, or waiting writers recheck after deletion commits
and fail. Invite redemption also rechecks suspension under the circle lock.
Old still-valid JWTs cannot bypass RLS after Auth deletion.

Cancellation and worker preparation use the same profile/job lock order and
recheck status/deadline after waiting. Each new request gets a distinct request
ID; a stale worker for a canceled/replaced request cannot operate on a new one.
The scheduled worker is idempotent, including overlapping invocations:

1. Select due pending/finalizing jobs, at most 20 per call. Least recently
   attempted jobs go first so repeated failures do not starve new jobs.
2. `prepare_account_finalization` verifies the current request/deadline, changes
   to finalizing, and performs database cleanup in one transaction. A failure
   rolls back the entire phase, including its temporary cleanup capability.
   Successful cleanup records `database_cleaned_at`; retries skip that phase.
3. The Edge Function checks Auth by ID, then requests **hard** Auth deletion.
   Only confirmed `user_not_found` means already deleted. Network/permission
   failures never count as success. A lost delete response is safe to retry.
4. `complete_account_finalization` checks the matching request, finalizing state,
   database checkpoint, and actual absence from `auth.users` before recording
   completed time. Database cleanup alone never reports account deletion complete.
   Failure remains pending/finalizing with a sanitized retry category.

Normal users still cannot delete completed tasks, mutate/delete handover history
or snapshots, or invoke finalization. Patient cleanup uses a private
transaction/backend/circle capability table, written only inside the
service-only finalizer. It allows DELETE only in that cleanup scope. A client
cannot forge it with `set_config`; no reusable bypass flag or disabled trigger/RLS
is introduced. Caregiver anonymization changes identity labels, not immutable
care records. No service-role credentials are present in Flutter.

`account_status_updates` publishes only the caller's own user ID, restricted flag
and revision; the job table itself is not readable or published. Existing
care-circle publication tables/options remain. Account signals trigger immediate
client restriction and recheck; initial login, resume, reconnect and one-minute
polls verify status. Confirmed care-access denial also prompts a status recheck.

## Local cleanup and disconnected devices

A separate platform-secure-storage marker is scoped by project and user. Before
submitting a request, the app must persist the restriction and confirm local
care/draft/reminder cleanup; failures prevent submitting and show an error.
An uncertain response retains that marker and status-only routing across mobile
restarts, even offline. Online status must confirm active/canceled before the
marker is cleared; cleanup is retried before normal routes return. Canceling
does not restore deleted local drafts or turn reminders back on automatically.

Known pending detection clears all of that user's encrypted care circles,
drafts and local reminders on this device. Account changes/logout invalidate
subscriptions and late responses. Storage/native notification failures are
reported, with retry; do not assume a failed device cleanup succeeded.
The marker contains no care data or credentials and is retained while status is
restricted/uncertain. Web remains online-only and uses an in-memory marker.

**Disconnected devices cannot be cleared or revoked immediately.** An active
device that has not learned of the request can still view previously verified
read-only records and edit local drafts until its existing less-than-24-hour
verification allowance expires. Status checks never renew that allowance.
Previously scheduled generic notifications can remain until cancellation/sync;
OS-delayed delivery and stopped processes retain the existing reminder limits.
Reconnect rechecks membership/account status before live care resumes. A device
with known local restriction never uses cached care as an offline fallback.

## Required deployment, secrets and scheduler

**Finalization setup is required; SQL alone does not delete Auth accounts.**
The existing project's setup is reported complete as recorded above. The steps
below document provisioning for new environments; do not reapply migration 008,
redeploy functions or create a duplicate scheduled job merely for this checkpoint.

1. Review/apply **008 once**, after 007, through the normal migration workflow.
   Keep `private` out of API exposed schemas. Do not reapply earlier migrations,
   grant clients table writes, expose job/cleanup RPCs, or weaken immutable guards.
   Deploy backend support before rolling out this client, which requires the
   deletion-status RPC before opening care.
2. Review both functions under `supabase/functions/`. Hosted Supabase supplies
   `SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY`. Service-role
   credentials are server-only; never copy them into `config/supabase.json`, app
   dart-defines, assets, logs or Git. This app has no Supabase Storage uploads;
   if uploads are added, review Auth deletion's owned-object requirements first.
3. Generate a cryptographically random finalizer secret (at least 32 characters,
   preferably 64 random hex characters). Store it in Supabase function secrets as
   **ACCOUNT_DELETION_FINALIZER_SECRET**. The tracked `.env.example` has a rejected
   placeholder; real `.env.local` files remain ignored. For example, prepare a
   private `supabase/functions/.env.local`, then run these **deployment commands
   yourself after review**; none were run by this implementation:

   ```powershell
   npx.cmd supabase@latest secrets set --env-file supabase/functions/.env.local
   npx.cmd supabase@latest functions deploy account-deletion
   npx.cmd supabase@latest functions deploy finalize-account-deletions
   ```

   `account-deletion` retains platform JWT verification and also validates Auth
   server-side. `finalize-account-deletions` has platform JWT verification off
   because it accepts only a dedicated, constant-comparison secret in
   **x-finalizer-secret**, never an ordinary user JWT. The handler rejects
   missing/short/wrong secrets. Do not expose this secret to the app.
4. Enable **Cron, pg_net and Vault**. Store the functions base URL ending in
   `/functions/v1` as Vault secret **bantaycare_functions_url**, and the exact
   finalizer secret as **bantaycare_deletion_finalizer_secret**. Use the Dashboard
   or reviewed server-only SQL to create those secrets; keep values out of Git.
   Then provision one job (check existing jobs before scheduling):

   ```sql
   select cron.schedule('bantaycare-finalize-accounts','*/15 * * * *', $job$
     select net.http_post(
       url := (select decrypted_secret from vault.decrypted_secrets
               where name='bantaycare_functions_url') || '/finalize-account-deletions',
       headers := jsonb_build_object('Content-Type','application/json',
         'x-finalizer-secret',(select decrypted_secret from vault.decrypted_secrets
                              where name='bantaycare_deletion_finalizer_secret')),
       body := '{}'::jsonb,
       timeout_milliseconds := 60000
     );
   $job$);
   ```

   This is separate from the optional recurring-task generator. Running every
   15 minutes does not extend cancellation: the deadline is enforced by SQL.
   Cleanup may finish later because of schedule/network/retries. Monitor job
   records and HTTP response status/failure counts as well as Cron execution;
   `pg_net` submission alone does not prove function success. Retry failed jobs
   through the same authenticated finalizer, never by manually setting completed.
   Evaluate batch/runtime limits as usage grows. Rotate both function/Vault copies
   of the secret together.

Read-only administrator checks (do not select/log secret values):

```sql
select to_regclass('public.account_deletions'),
       to_regprocedure('public.get_account_deletion_status()'),
       to_regprocedure('public.prepare_account_finalization(uuid,uuid)');
select status,count(*) from public.account_deletions group by status;
select status,delete_after,database_cleaned_at,completed_at,last_failure,last_attempt_at
from public.account_deletions where status in ('pending','finalizing');
select jobname,schedule,active from cron.job
where jobname='bantaycare-finalize-accounts';
```

## Automated and unverified checks

Passed locally on 2026-11-01: Dart formatting (108 files unchanged), `flutter analyze` with no
issues, **347 Flutter tests** including **22 deletion regressions**, **336 pgTAP
assertions plus 47 upgrade checks** including **73 deletion assertions, 17 status
assertions, 7 deletion upgrade checks and 5 status upgrade checks**, and **11 Node server orchestration tests**. The full
suite includes the existing offline, draft, reminder and recurrence workflows.
Both Edge Functions pass Deno type checks. **4 Deno HTTP adapter tests pass** with
the real entry modules and Supabase SDK, isolated HTTP fixtures and no network
permission; test formatting/lint also pass. These do not run deployed functions.
See the current Android build result in the README; iOS builds and
physical-device checks remain unperformed.

Flutter tests exercise role-specific routing/validation, status-only navigation,
online cancellation, failed/uncertain responses, offline restart markers,
cache/draft/reminder cleanup, expiry/denial, account isolation, subscription
cleanup and large text. SQL tests exercise both roles, suspended-circle RLS,
cross-circle isolation, admissions/writes, grace retention, cancellation and
deadline/ordered finalization outcomes, database rollback/retry, Auth existence
checks, anonymized labels, unchanged free text and protected cleanup. The 008
upgrade test preserves pre-existing care/Auth/history and publication grants.
Node tests inject Auth/database APIs to exercise fresh same-user reauthentication,
lost responses, failed phases, overlapping workers and secret checks.

Run `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze`,
`flutter test`, `node tools/database_tests/run.mjs`, and
`node --test tools/database_tests/account_deletion_service_test.mjs`.
On a Deno-enabled machine also run `deno check` on both `index.ts` functions.

PGlite uses an Auth stub and one database connection; it is not hosted Supabase
Auth/PostgREST or simultaneous transactions. Node overlapping-worker tests use
fakes. The user-reported deployment and empty-batch scheduler check above do not
verify end-to-end deletion. Live deletion requests,
cancellation, actual Auth deletion, device cleanup, concurrent hosted requests,
two-device Realtime delivery, JWT expiry/refresh, physical-device and iOS checks
remain **unverified**. Do not
use real accounts to complete acceptance testing. Use disposable test accounts
in an isolated project and verify both cancellation and actual finalization,
service denial, partial failures/retries, cleanup/restoration, and retention.

Official guidance: [Auth hard deletion](https://supabase.com/docs/reference/javascript/auth-admin-deleteuser),
[user data and deletion limits](https://supabase.com/docs/guides/auth/managing-user-data),
[function authentication](https://supabase.com/docs/guides/functions/auth), and
[Cron/Vault function scheduling](https://supabase.com/docs/guides/functions/schedule-functions).
