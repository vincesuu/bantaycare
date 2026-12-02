# Restored UI checkpoint - 2 December 2026

This checkpoint keeps the previous committed BantayCare presentation from
`86d9f23`, whose UI code matches `ea067e9`. The uncommitted premium redesign was
reverted before this checkpoint. Today, Handover, Care Circle, authentication,
task details and the shared theme/components retain the previous design.

The warm ivory/emerald Material theme, original sans-serif typography, existing
hero photo, three bottom destinations, bounded glass panels and opaque forms/task
rows remain. Existing reduced-transparency and high-contrast fallbacks remain.
See [authenticated design](AUTHENTICATED_DESIGN.md), [glass interface](GLASS_INTERFACE.md)
and [project context](PROJECT_CONTEXT.md) for the restored interface and contracts.

## Three retained fixes

| File | Retained behavior |
| --- | --- |
| `lib/features/auth/auth_gate.dart` | A reminder-cleanup failure after sign-out has a bounded, scrolling error panel and an opaque safe-area background. Login remains reachable with large text and an open keyboard; the existing cleanup retry action is unchanged. |
| `lib/features/today/task_editor_page.dart` | Narrow native time-picker padding and scalable AM/PM labels keep the controls and actions inside a 320dp dialog at 200% text. The help label is "Scheduled time"; selection and scheduling logic are unchanged. |
| `lib/features/circle_tools/emergency_contacts_page.dart` | An open contact editor shows the existing offline status and disables its three fields when online access is lost. Entered text is retained; fields re-enable after verified reconnection, with no automatic write. |

Only these three source files differ from the previous committed UI. README and
project context link to this checkpoint; the obsolete premium-design description
has been replaced. No feature was added or removed. Business logic, Supabase
contracts and permissions, repositories/controllers/models, offline access and
drafts, reminders, recurrence, handovers, contacts, reports/activity and account
deletion retain their existing behavior.

## Fresh checkpoint verification

- `dart format lib test`: **128 files, zero changes**.
- `flutter analyze`: **no issues**.
- `flutter test --reporter expanded`: **404 tests passed** in the complete
  committed suite. This includes authentication, permission and account flows,
  offline access/drafts, reminders, task/recurrence and handover behavior,
  contacts, reports/activity, accessibility and layout regressions.
- Supplemental local retained-fix harness: **8 checks passed**, covering both
  widths at enlarged text, keyboard/cleanup-error behavior, native time-picker
  actions, offline contact editing and deletion-status presentation. This
  restoration harness stays ignored and is separate from the 404-test suite.
- `git diff --check` and staged-file audit passed. Only the three source files,
  this checkpoint, README and project context are included. No credential-pattern
  matches were found in these staged files.

The preceding restoration also passed four local render/navigation cases,
producing **20 fictional-fixture images** of Today, Handover, Care Circle, login
and task details at **390dp/320dp** and **100%/200% text**. The source has not changed
since those renders. The gallery remains local at
`.dart_tool/ui_restore/review.html`; images and archives are excluded from Git.

No functionality regression was detected by the local suites. Fixture-based
tests and renders do not establish hosted-service or physical-device success.

## Remaining unverified checks

- Android/iOS physical-device rendering, GPU/scrolling performance, real keyboard
  and autofill behavior, TalkBack/VoiceOver speech, native Reduce Transparency,
  iOS compilation and safe-area behavior need device checks.
- Native secure storage/backup, cache expiry and offline revocation, notification
  delivery/permissions/Doze/reboot behavior, dialer launching and PDF preview/share
  need device checks. Existing bounded offline-access limitations still apply.
- Hosted email callbacks, Supabase authorization/Realtime, concurrent writes and
  full account-deletion request/cancel/finalization flows were not exercised.
  There is no separate `integration_test` target in this repository; widget and
  unit tests do not verify native plugin integration.
- Migration 010's hosted installation remains unconfirmed. Photo-license
  evidence remains unverified as recorded in the existing photo provenance doc.

No migrations, backend code, dependencies, hosted settings, schedulers, secrets,
private configuration or signing files were changed. No database migrations were
applied, including in test databases, and no hosted records were modified.

## Excluded local work

The premium experiment in `docs/design/`, `docs/PREMIUM_UI_IMPLEMENTATION.md` and
`docs/FINAL_UI_REVIEW.md` remains untracked and is excluded from this checkpoint.
Its earlier test totals describe the discarded redesign, not this interface.
Those files were preserved. `.dart_tool/` archives, adapted test harnesses,
generated renders, caches and build outputs remain ignored and uncommitted.
