# Supabase setup

No Supabase project or credentials are bundled. Missing configuration displays
**Connect BantayCare**; it never falls back to demo records.

## Backend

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
5. **Refresh care data**, or resume the app, to fetch other members' changes.
   Restart to verify session restoration and saved cloud IDs/timestamps/history.
   No realtime subscription or offline write queue is included.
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
deleted; acknowledgment changes only its separate actor/time fields once.
Completed tasks cannot be edited or completed again.

Cloud care data is cached **in memory only**, scoped by both user ID and circle
ID. Circle/auth changes, logout and a failed membership refresh discard the view.
Late responses cannot refill a disposed session. Supabase persists the auth
session/PKCE verifier; sign-out clears the local auth session.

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

To test the complete local stack, install Docker/Supabase CLI and use an isolated
development project:

```powershell
npx.cmd supabase@latest start
npx.cmd supabase@latest db reset
npx.cmd supabase@latest test db supabase/tests/care_security_test.sql
```

This `db reset` resets **local** development data; do not add `--linked` or a remote
URL. Use the CLI's local API URL/public key/mail inbox. Android emulator requests
to the host use `10.0.2.2`; HTTP also needs a development-only Android cleartext
network policy. A hosted HTTPS project avoids that extra setup.

No hosted Supabase project, GoTrue email delivery, PostgREST HTTP authorization,
real token refresh, multiple concurrent DB connections or real email callbacks
ran in this workspace. Run the account checklist against your configured backend
before deployment. Local SQL tests do not replace those integration checks.

References: [Flutter setup](https://supabase.com/docs/guides/getting-started/quickstarts/flutter),
[native redirects](https://supabase.com/docs/guides/auth/native-mobile-deep-linking),
[RLS](https://supabase.com/docs/guides/database/postgres/row-level-security),
[database testing](https://supabase.com/docs/guides/database/testing).
