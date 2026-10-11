# BantayCare

Flutter care coordination with Supabase email/password authentication and patient-owned care circles. BantayCare coordinates scheduled tasks and caregiver handovers through a shared care circle.

Start with [Supabase setup](docs/SUPABASE_SETUP.md): apply the versioned SQL migrations, configure email confirmation/redirects, then supply the project URL and public publishable key using `--dart-define-from-file=config/supabase.json`. Without configuration the app displays a setup state.

## Current progress

- Welcome, login, and signup use emerald accents, locally bundled imagery, accessible controls, password visibility toggles, and keyboard-safe scrolling.
- Email/password signup collects a display name and Patient/Caregiver role. Login, confirmation/resend, password reset/recovery, session restoration, and logout are implemented.
- Patients create their own circle and issue expiring, single-use caregiver invites.
- Caregivers join with a server-validated invitation. Role alone grants no patient-record access.
- Members plan/edit pending tasks. Caregivers complete them with server-recorded identity/time, once.
- Caregivers send immutable handover notes and task snapshots to another caregiver. Only that recipient can acknowledge once; task completion is separate.
- Cloud writes await confirmation. A memory cache scoped by user/circle is cleared on logout/scope changes; refresh and errors are explicit.
- The former Hive demo stays isolated on the device and is never uploaded or seeded into authenticated accounts.
- Versioned SQL migrations define profiles, circles, memberships, invitations, tasks, handovers, immutable task snapshots, RLS, and server-validated commands using authenticated identity and server timestamps.

Architecture: thin `main.dart`, shared theme/tokens/images, feature folders, testable Auth/cloud repositories, and a shared `CareState` UI contract. The legacy Hive repository remains to preserve old demo data and regression tests. No service-role credentials belong in this app.

## Local verification

The latest local checks passed formatting, `flutter analyze` with no issues, and **103 Flutter tests**. Rendered account-entry screens were inspected at normal and small sizes, including large text and keyboard insets. The migration/security suite previously passed **53 pgTAP assertions** using PGlite with a minimal Auth stub; this is not a hosted Supabase integration test.

Run `flutter analyze` and `flutter test`. Run migration/RLS pgTAP checks with `npm.cmd ci --prefix tools/database_tests --ignore-scripts` followed by `node tools/database_tests/run.mjs`. The [setup guide](docs/SUPABASE_SETUP.md) explains the complete manual account checklist and the limits of the automated checks.

## Next steps

1. **Email delivery setup is still pending.** Configure the Supabase email provider/SMTP, sender, confirmation/reset templates, and redirect allowlist. Verify real signup confirmation, resend, and password-reset delivery and callbacks on the requesting device.
2. **Test a hosted patient and two caregivers.** Create and confirm three separate accounts. The patient creates a circle and two distinct invites; each caregiver redeems their own invite. Check malformed, expired, and reused codes, and confirm that another patient's circle stays inaccessible.
3. **Test hosted handover end to end.** Create/assign tasks, send a handover from caregiver A to caregiver B, then edit/complete tasks. Verify that the original snapshot stays intact, current status updates independently, only B can acknowledge once, and acknowledgment never completes a task. Inspect the server-recorded identities and timestamps.
4. Verify hosted session restoration, refresh across accounts/devices, failed-write messaging, logout/cache clearing, real token refresh, and concurrent invite/completion/acknowledgment requests. These hosted checks and real email callbacks have not run in this workspace.

## Configuration and images

Only placeholder configuration examples belong in Git: `.env.example` and `config/supabase.example.json`. Real `.env` variants, private `config/` files, admin/service-role credentials, signing keys, device databases, dependency caches, and build outputs are ignored. Supply only the public Supabase URL and publishable key to Flutter; never put an admin or service-role key in the app.

Image paths live in `lib/app/app_images.dart`. See the [photo replacement and source/license guide](assets/images/README.md) and the [original AI placeholder provenance/prompt](assets/images/AUTH_HERO_PROVENANCE.md).
