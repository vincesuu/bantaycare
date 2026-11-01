# Read-only mobile offline access


The new [circle-tools batch](CIRCLE_TOOLS.md) caches emergency contacts inside
this same encrypted, user/circle-scoped store and 24-hour allowance. Missing
contact fields in old cache documents are compatible; the legacy demo remains
isolated. Contact management, profile/summary changes and report preview/export
require online authorization. Activity history is online-only. Valid offline
contacts can open the system dialer without any automatic emergency alert.
PDF exports/native share copies are outside this encrypted cache and cannot be
recalled or promised erased by logout/account deletion.

Android and iOS can display the last successfully fetched care-circle data for
**less than 24 hours after online membership verification**. The existing
Supabase session must still identify the user. Initial login, joining/creating a
circle, invitations, and every care write require internet. There is no write
queue or automatic replay. Caregiver members can also edit a private local
[handover draft](HANDOVER_DRAFTS.md) during valid access; this never changes shared
care records. Web and desktop remain online-only.

## Storage and authorization

Account deletion adds a separate project/user restriction marker in platform
secure storage. Requests require online password verification and confirmed
local care/draft/reminder cleanup first. Known pending status blocks offline
fallback across restart and clears this user's caches. Other disconnected
devices cannot be cleared immediately; their existing verification allowance
still expires within 24 hours. Status checks never extend it. See
[account deletion and cleanup limits](ACCOUNT_DELETION.md#local-cleanup-and-disconnected-devices).

`OfflineCareCache` is the repository interface; `EncryptedCareCache` is the
mobile implementation. Successful `sync_care_circle` responses (server generation
followed by membership-checked `read_care_circle`) must contain the
authenticated user's live membership before being cached. A circle-list fetch
does not extend the verification time of cached care contents.

- The cache contains tasks, completion attribution, original handover notes and
  snapshots, acknowledgment/cancellation records, the patient summary, and minimal
  circle identities (ID, display name, role). It excludes invitations, other
  users' emails, private profiles, and credentials. IDs and timestamps retain
  their precision; serialization uses UTC and display uses local time.
- Recurring schedules and occurrence IDs/dates use the same encrypted, scoped
  cache and verification lifetime. Their explicit calendar dates, wall times and
  IANA zones retain their meaning. Offline viewing never generates occurrences
  or changes/stops a rule; these require authenticated server sync/commands. See
  [recurring tasks](RECURRING_TASKS.md).
- Hive CE's `HiveAesCipher` encrypts the new
  `bantaycare_authenticated_cache_v1` box with a random 256-bit key. It lives in
  the app-support `authenticated_care` directory, with an explicit path rather
  than Hive's global demo directory.
- `flutter_secure_storage` protects that key and account/project scope metadata
  under `bantaycare.authenticated.cache.v1`. iOS uses Keychain
  `unlocked_this_device`; Android uses the plugin's default Keystore-backed
  encryption. No encryption key is included in configuration or source code.
- Entries are keyed and validated by authenticated user ID and circle ID. A
  Supabase project change or account change destroys the previous cache key/data.
  Switching circles retains that user's other verified circles.
- Local handover drafts share this encrypted store and protected key, with one
  note/optional recipient per user/circle. Their saves never renew membership
  verification. Expiry and logout/account-change/revocation rules also apply to
  drafts. No care writes are queued in this store.
- The old `bantaycare_demo` box is never opened, imported, reused, or uploaded by
  the authenticated cache.

Only transport failures (socket/HTTP-client failures, timeouts, or Auth fetch
failures without an HTTP status) permit fallback. Confirmed membership denial
purges that circle; confirmed Auth denial purges the user's caches. SQL validation
errors, HTTP server errors, and malformed responses are not treated as offline.
A successful online circle list also removes caches for circles absent from its
RLS-filtered results. RLS and RPC authorization are unchanged.

Logout clears cached access before contacting Auth, including offline logout.
Account changes invalidate pending cache operations immediately. Membership
revocation first blocks the circle in memory and secure metadata, then deletes
its ciphertext entry. If saving the revocation marker fails, cached access is
disabled and both key deletion and ciphertext cleanup are attempted.
Storage/cleanup failures are visible; online reads can continue without a working
cache. Corrupt storage is reported,
not silently replaced with fictional or legacy data.

## Offline and reconnect behavior

The UI shows **Offline — read-only**, the last successful sync time, and an
explanation that updates from others are unavailable. Viewing dates, task details,
handover history/snapshots, and circle members remains available. Creating or
editing shared records, completing/deleting tasks, sending/acknowledging/canceling
handovers, removing caregivers, and issuing invitations are disabled while using
cached care data. Local handover drafts are the only editable offline content;
they are clearly labeled **Draft — not sent** and never sent on reconnect.

An uncertain cloud write never reports success or queues a retry. On mobile,
its last verified cache may be shown with the unconfirmed-write warning. Without
a usable mobile cache, care data becomes unavailable until a successful refresh.

Reconnect performs the membership-checked cloud read before restoring writes or
replacing cached contents. Existing Realtime reconnects and app resume refresh
data; while a valid offline circle is open, a coalesced probe also runs every
30 seconds. **Reconnect and sync**, **Refresh care data**, and **Refresh circles**
remain available. Network requests time out after 15 seconds. Repeated events,
late reads, circle changes, logout, and revocation use generation/scope guards.

Offline views and the offline circle picker expire without requiring another
tap. Future verification timestamps are rejected. Expired entries may remain
encrypted on disk but cannot restore a care view; a new online verification is
required.

**Revocation cannot be immediate offline.** Removal on the server blocks further
server reads/writes immediately, but a disconnected device can retain an already
verified view until its 24-hour allowance ends. Reconnect must verify membership
again and purge denied data. The allowance uses the device UTC clock; clock
tampering, compromised devices, and screenshots are outside this implementation's
protection. Platform encryption does not provide a remote wipe or replace device
access controls.

## Dependencies and platform setup

Run `flutter pub get` after updating. The only new storage package is
[`flutter_secure_storage` 11.2.0](https://pub.dev/packages/flutter_secure_storage).
It is paired with the project's existing Hive CE. `http` and `path_provider`,
already transitive dependencies, are now declared directly for typed transport
errors and a separate app-support path. No connectivity package is needed:
membership-checked requests, rather than a network-interface indicator, establish
whether care data can be used live.

- **Android:** minimum SDK is at least 23; `android:allowBackup="false"` disables
  app backup as recommended by the storage package. Rebuild the app after adding
  the native plugin. Check backup/device-transfer behavior on supported devices;
  copying ciphertext alone must not make it usable without its protected key.
- **iOS:** `Runner/Runner.entitlements` contains the app's Keychain access group,
  and Debug/Profile/Release Runner configurations reference it. On macOS, run
  `flutter pub get`, resolve CocoaPods normally, then open the Runner workspace
  and verify the signing team/provisioning supports the Keychain entitlement.
  Verify on a real signed device; Windows cannot build or validate iOS signing.
- **Web/desktop:** the default cache repository does nothing and never opens
  platform secure storage or care-data files. Existing Supabase Auth session
  persistence is separate and unchanged.

No new SQL migration, RLS grant, publication change, remote setup command, or
credential is needed for this cache. Existing migrations, including 006 for
caregiver removal/historical identities, must already be installed to exercise
their features. **The user reports migration 006 was applied successfully
(2026-10-13).** This client change does not apply migrations or independently inspect the
hosted database.

## Verification and remaining device checks

Run:

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Focused tests in `offline_access_test.dart`, `handover_draft_test.dart`, `encrypted_care_cache_test.dart`, and
`cloud_failure_policy_test.dart` cover offline restart/restoration, exact expiry
and open-view/picker expiry, account/circle/project isolation, disabled writes,
uncertain writes without replay, logout, revoked access, reconnect verification,
stale responses, cache failures, immutable snapshots, and small-screen/large-text
layouts. Cache tests write actual encrypted Hive files with a fake key store;
adapter tests use the installed Supabase/PostgREST client with mocked HTTP. They
do not prove Android Keystore/iOS Keychain behavior or hosted account flows.

### User-reported Android emulator results

On **2026-10-13**, the user reported successful migration 006 deployment, working
caregiver removal, offline records remaining after reopening the app, and
automatic sync resuming after reconnecting on the Android emulator. These results
also include offline handover draft editing, draft restoration after reopening,
and successful manual sending after reconnecting. They were not independently
repeated during this work and do not establish every hosted authorization, native
storage, reconnect, or draft send/failure scenario.

### Remaining unverified checks

**Physical-device, iOS, manual cache-expiry, and offline-revocation checks remain
unverified.** The following full device/hosted checklist is still outstanding;
the reported emulator results cover basic removal, offline reopening, automatic
reconnect sync, and draft editing/restoration/manual sending after reconnect:

1. On signed Android and iOS builds, sign in online, open two circles, sync, then
   enable airplane mode and force-stop/relaunch. Verify the identity, cached
   records, sync time, details, assignments, canceled/deleted-task history, and
   disabled write controls. A fresh installation cannot sign in offline.
2. Leave a cached circle and the multi-circle picker open through expiry; repeat
   after restart with an expired cache. Confirm both refuse access at 24 hours.
3. Restore internet and confirm membership verification precedes live writes.
   Check foreground/background recovery, token refresh, manual refresh, and
   incoming updates from a second account.
4. Remove the offline caregiver as the patient, then reconnect the caregiver.
   Confirm the revoked circle and its persisted cache disappear, its other
   circle remains usable, and a restart cannot restore the removed circle.
5. Sign out offline, relaunch, and switch accounts. Confirm prior cached data is
   inaccessible. Test expired/invalid refresh tokens and confirmed server denials.
6. Check device-lock/key-store errors, storage-full/corrupt-cache errors, reinstall,
   backup/restore/device transfer, iOS provisioning, screen readers, large text,
   and keyboards. Verify failed/uncertain writes never produce success or replay.

The 2026-11-01 [product review](PRODUCT_REVIEW.md) reran the database/upgrade suites
and adds a separately deployed account-status guard in migration 009. It also
guards disconnected in-memory views at the original verification expiry and
rechecks foreground access before enabling shared writes. This does not extend
the offline allowance or add offline writes; valid private drafts remain editable.
The user reports 009 applied successfully on 2026-11-01. Hosted behavior and
native/device cleanup remain unverified; the migration report does not verify
email callbacks, deletion/cancellation/finalization, physical devices or iOS.
