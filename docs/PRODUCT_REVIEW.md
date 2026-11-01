# Product flow review — 2026-11-01

Started from a clean `main` at checkpoint `1a6448a`. This pass inspected the
existing UI, Supabase commands/RLS, immutable guards and foreign keys, encrypted
care/draft storage, reminders, and deletion worker. It preserves the existing
design and packages. No remote migrations, deployments, hosted settings changes,
real account deletion or live care writes were performed by the agent during
implementation or this checkpoint. The checkpoint saves the reviewed repair
changes and the user-reported migration result below.

## Concrete fixes

| Area | Finding and resulting behavior |
| --- | --- |
| Authentication/recovery | An expired email callback with HTTP 400/403 was treated as revocation of an unrelated current session. Known invalid/expired callback codes now retain that session and show the actionable link error; actual session denial still clears access. Recovery state cannot carry across an account change. |
| Circle invitations/removal | Existing membership checks, single-use/expiry rules, circle locks, removal/unassignment and retained identities are implemented and remain covered. The account controls now rebuild on active-session changes, so an offline-started circle's Delete account action becomes available after verified online sync. |
| Tasks/recurrence | A task completed by another session while its editor was open left a mutable form visible. The editor now shows the current completed details instead. Server completion protection, per-occurrence scope, generation uniqueness, stopping and removal rules remain intact. |
| Handovers | Existing sender/member details access, direction/history filters, recipient-only acknowledgment, sender-only cancellation and immutable snapshots remain implemented and tested. Deleted live tasks retain their original snapshot and show Task deleted; no deletion audit actor/time is invented. |
| Offline access/drafts | Disconnected views awaiting verification previously bypassed the normal age guard. They now respect the original 24-hour bound and expire even if a read is still waiting. Foreground returns require verification before shared writes. Private draft editing still requires valid caregiver access; sending still requires online validation/review and never occurs automatically. |
| Reminders | Existing generic content, caregiver-only planning, inexact scheduling, bounded capacity, permissions/settings, sync reconciliation, revocation/logout cleanup and authorized navigation remain covered. No cloud push, exact alarms or offline writes were introduced. |
| Account deletion/cancellation | An older active/pending status response could override a newer restriction or cancellation, including while a deletion request was in flight. Status reads now use revision guards, defer during mutations and recheck after invalidation. Confirmed JWT denial is mapped to access failure so local care/drafts/reminders are cleared instead of becoming an offline fallback. |
| Access-denial handling | A failing secondary account-status callback could replace a confirmed circle denial with a connection error. It can no longer mask the original denial. A missing own profile is also a confirmed access failure. |

## New migration, deployment distinction

**User-reported on 2026-11-01: migration
`20261101000900_account_status_guard.sql` was applied successfully.** This was
not independently checked against the hosted database. It replaces only
`get_account_deletion_status()` and retains authenticated-only grants. Missing or
detached Auth/profile identities without a restricted deletion job now receive
`42501`, rather than an active/canceled status. Own pending/finalizing/completed
jobs still report their actual state; the guard never fabricates completion.
There is no care-data rewrite, deadline change, new publication or worker change.
Applied migrations 001–008 are unchanged.

Successful migration installation does not establish hosted behavior, email
callbacks, deletion/cancellation/finalization, or device cleanup. Those checks,
including physical-device and iOS testing, remain **unverified**.

For the existing project, the user previously reported migration 008, both Edge
Functions, Vault and a 15-minute finalizer schedule configured. HTTP 200 with
`completed:0, deferred:0, failed:0` verified an empty batch only. Do not reapply
008 or 009, redeploy the unchanged functions or create another scheduled job for this
client fix. New environments still require the complete ordered migration and
function/secret/scheduler setup in [account deletion](ACCOUNT_DELETION.md).

The existing project is reported to include 009; do not reapply it for this
checkpoint. For another environment through 008, review/back up the target and
apply only 009 through the normal migration workflow or run that file once in
Supabase SQL Editor. An optional read-only administrator check for its installed
body is:

```sql
select pg_get_functiondef('public.get_account_deletion_status()'::regprocedure);
select has_function_privilege('anon',
  'public.get_account_deletion_status()', 'execute') as anon_allowed,
  has_function_privilege('authenticated',
  'public.get_account_deletion_status()', 'execute') as authenticated_allowed;
```

Expect the `private.account_active(auth.uid())` / restricted-job guard and
`anon_allowed=false`, `authenticated_allowed=true`. This inspection alone does
not validate the deployed Auth/RLS/device flows.

## Automated verification

Passed in this pass: Dart formatting (108 files unchanged), `flutter analyze`
with no issues, **347 Flutter tests**, **336 pgTAP assertions**, **47 upgrade
checks**, **11 Node server orchestration tests**, both Edge Function Deno type
checks, **4 Deno HTTP adapter tests**, test formatting/lint and an **Android
debug APK build** without private configuration. The build emitted Java native
access warnings but completed successfully. The APK was not installed or
visually inspected on a device. Credentials/private config/build outputs were
checked as ignored and untracked; a tracked/intended-file credential-pattern
scan found no matches. See also the README. Reproduce with:

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
node tools/database_tests/run.mjs
node --test tools/database_tests/account_deletion_service_test.mjs
npx.cmd --yes --package=deno deno check --no-lock supabase/functions/account-deletion/index.ts supabase/functions/finalize-account-deletions/index.ts
npx.cmd --yes --package=deno deno lint tools/edge_tests/handlers_test.ts
npx.cmd --yes --package=deno deno test --no-lock --allow-env=SUPABASE_URL,SUPABASE_ANON_KEY,SUPABASE_SERVICE_ROLE_KEY,ACCOUNT_DELETION_FINALIZER_SECRET tools/edge_tests/handlers_test.ts
flutter build apk --debug
```

The Android command deliberately omits private dart-defines. It verifies debug
compilation/packaging and launches the configuration setup state. Never package
service-role/finalizer secrets in Flutter. Deno is a verification tool only;
no Flutter dependency or hosted configuration change is needed.

The new Deno tests exercise the real entry modules and Supabase JavaScript SDK
with isolated HTTP fixtures, including same-user password verification,
temporary-session signout, identity tampering, restricted methods/CORS, dedicated
worker secret checks, an empty batch and failed cleanup. They have **no network
permission** and cannot contact deployed Auth/functions or delete real accounts.
The 11 Node tests exercise finalizer retry/lost-response/overlap behavior using
injected APIs. PGlite still uses an Auth stub and a single database connection;
it verifies ordered outcomes rather than simultaneous hosted transactions.

## Remaining requirements and unverified behavior

- **Deployment:** 009 was applied successfully according to the user; its hosted
  behavior remains unverified. SMTP/email
  delivery and native redirect allowlists still need the setup/acceptance checks
  already documented; this is configuration work, not a missing local form.
- **Hosted:** initial login/confirmation/recovery callbacks, patient/two-caregiver
  invitations/removal, actual simultaneous commands, two-device Realtime,
  reconnect/token refresh, account-deletion requests/cancellation, actual Auth
  hard deletion, finalizer retries with real services, and local cleanup after
  a remote deletion request remain unverified beyond the specific earlier
  user-reported emulator checks. This review does not establish end-to-end or
  production readiness.
- **Devices:** Android physical-device and iOS builds/delivery, secure-storage
  backup/transfer behavior, native permission/channel/DND combinations,
  reboot/force-stop, physical cache expiry and offline revocation remain
  unverified. Disconnected devices cannot be cleared immediately and retain the
  existing verification allowance. OS-delayed generic notifications may remain
  until cancellation can run.
- **Release:** app identity, release signing/distribution, hosted service
  monitoring, provider retention and secrets rotation require deployment-owner
  configuration. The existing debug application ID/signing are not a release
  setup. No new product features are proposed here.

## One manual walkthrough for checks automation cannot establish

Use an isolated hosted project and disposable accounts only; never existing care
records or real accounts. After reviewed setup/009 deployment: on Android and
iOS devices, confirm a patient and two caregivers through actual email links,
then exercise a password-reset link (including an expired link). Have the patient
invite both caregivers, schedule a short recurring task, and send/acknowledge a
handover across devices while checking live updates. Complete/stop and remove a
caregiver with concurrent requests from the other device; verify permissions,
retained snapshots and other-circle isolation. Check a generic inexact reminder
and notification tap under the device's permission/channel/DND settings. Disconnect,
reopen, edit a private draft, reconnect and send manually; leave a separate device
offline past the full 24-hour allowance to verify native expiry/cleanup. Finally,
request and cancel deletion for each disposable role and check suspended-circle
access, non-restored caregiver memberships and device cleanup. Leave a separate
disposable request for the **natural seven-day deadline** and verify actual Auth
deletion plus the role-specific retained/deleted history and worker checkpoints.
Do not shorten hosted deadlines or manually mark jobs completed. These steps
remain unperformed in this pass.

References: [Supabase Auth error codes](https://supabase.com/docs/guides/auth/debugging/error-codes),
[Deno installation](https://docs.deno.com/runtime/getting_started/installation/),
and the platform guidance linked in [reminders](REMINDERS.md).
