# Completed features and UI checkpoint — 1 November 2026

This checkpoint extends `9f258f7`. It collects profile/patient-summary editing,
owner-managed emergency contacts and dialer access, transactional/paginated care
activity, owner-only date-filtered PDF reports, their tests and migration 010.
It also includes form/copy/accessibility polish, compact handover summaries,
schedule/overdue previews, grouped Care Circle tools/settings, the shared
face-preserving photo crop, glass surfaces and the restored original Material
sans-serif family. Current glass-era sizes/weights and behavior are retained.

Existing authentication/recovery, membership/invitation/removal, task/recurrence,
immutable handover history, encrypted offline access/drafts, reminders and
account-deletion restrictions remain in place. New circle tools reuse current
authorization and cache/expiry guards. Read the feature-specific permission and
retention details in [circle tools](CIRCLE_TOOLS.md), [glass UI](GLASS_INTERFACE.md),
and [the original product review](PRODUCT_REVIEW.md).

## Fresh automated checks for this backup

- `dart format --output=none --set-exit-if-changed lib test`: **128 files, no changes**.
- `flutter analyze`: **no issues**.
- `flutter test --reporter expanded`: **404 tests passed**, including the final
  sans-serif restoration, glass/opaque modes, contrast, photo crops, 390dp/320dp
  layouts at enlarged text, keyboard insets and safe-area regressions.
- `node --test tools/database_tests/account_deletion_service_test.mjs`:
  **11 tests passed**, using injected Auth/database APIs rather than real accounts.
- `git diff --check`: passed. The tracked/intended-file credential-pattern scan
  found **no matches**, and the private/output path audit found **no violations**.
  Private configs, real `.env` files, admin credentials, signing material and build
  outputs are ignored and untracked. Placeholder examples remain included.
  Ignore rules also cover Apple `.p8`, provisioning profiles and keychain files.

The full Flutter run is fresh after restoring the previous font family. The
preceding **29 affected tests** also passed and refreshed local glass/opaque and
photo renders; representative screens were visually inspected in earlier UI work.
Captures remain ignored under `.dart_tool/`; they use isolated fictional fixtures.
No hosted account or real patient screenshot is included in Git.

## Earlier checks, not rerun for this backup

The circle-tools implementation recorded **407 local database assertions** and
**55 upgrade checks**, both Edge Function type checks, **4 isolated Deno HTTP
adapter tests**, and an Android debug APK build without private configuration.
See [the original run and limits](CIRCLE_TOOLS.md#verification-and-consolidated-manual-walkthrough).
PGlite used a minimal Auth stub and one database connection; HTTP/native services
used fixtures/test doubles. These results are not hosted concurrency, Auth,
Realtime, email, native sharing/dialer or device verification.

Database/upgrade tests were **not rerun in this checkpoint** because they apply
migrations to isolated test databases. No migrations were applied anywhere during
this backup. Edge Function checks and the Android build were not rerun either.
No functions were redeployed, hosted settings/schedulers changed, real care
records modified or real accounts deleted.

## User-reported checks, separate from automation

Migrations **001–009 are reported deployed**. Migration 008's two Edge Functions,
Vault and the 15-minute scheduler were reported configured; HTTP 200 with
`completed:0, deferred:0, failed:0` verifies an empty batch only. It does not
verify a live deletion or successful Auth cleanup.

Earlier Android emulator reports cover caregiver removal, offline reopening and
reconnect sync, offline draft editing/restoration/manual sending, reminder
sound/banner delivery with inexact timing, independent recurring completions,
refresh without duplicates and Stop repeating preserving completed records.
They were not repeated during this backup. See the dated details in the README.

## Deployment and unverified items

- **Migration 010 is prepared; hosted installation remains unconfirmed.** Last
  reported deployment is through 009. Follow the reviewed
  [010 deployment order](CIRCLE_TOOLS.md#dependencies-and-deployment) separately;
  do not reapply older migrations or reset care data. No new Edge Function,
  secret, publication table or scheduler deployment is required for circle tools.
- SMTP/email delivery setup and real confirmation/recovery callbacks remain
  pending/unverified. Hosted patient/two-caregiver invitation, removal, RLS,
  reports/activity/contact flows, Realtime and simultaneous requests need the
  existing staging walkthroughs. Optional recurrence Cron remains unverified.
- Live deletion requests, cancellation, natural seven-day deadlines, actual Auth
  deletion/finalizer retries and cross-device cleanup remain unverified. Do not
  shorten hosted deadlines or delete real accounts to test them.
- Physical-device/iOS behavior, iOS compilation and Reduce Transparency bridge,
  GPU/scrolling performance, secure-storage/backup guarantees, manual cache expiry
  and offline revocation, notification permission/DND/reboot behavior, native
  dialer/PDF preview/share, keyboard/autofill and screen-reader speech need device
  checks. Android/web use the documented Flutter accessibility signals; separate
  vendor/browser reduced-transparency controls are not read. Disconnected devices
  retain the existing bounded offline-access limitation.
- The supplied hero photo's redistribution/license evidence remains **unverified**;
  the source identification and unchanged asset hash are retained in
  [photo provenance](../assets/images/CARE_HERO_PROVENANCE.md). Font licenses are
  bundled; the Lora experiment is archived and not registered by the interface.

No production readiness or end-to-end hosted success is claimed by this checkpoint.
