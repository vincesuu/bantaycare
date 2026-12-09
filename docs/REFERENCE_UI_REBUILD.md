# Reference-led structural UI rebuild

This direction supersedes the rejected Calm Glass composition. It adapts the
supplied video's integrated photo/calendar header, compact paired tiles,
directory grids, white form sheets and independent capsule/circle navigation.
The attached screenshot records the previous gallery and the layout being
replaced. The reference's branding, images, medical content, booking, pricing
and calling features are not copied into BantayCare.

The requested design-taste, mobile-native and Emil workflows guide hierarchy,
consistent edges, real existing imagery, touch feedback, safe areas, scalable
content and meaningful motion. This remains native Flutter/Dart. Website
marketing sections, CSS kits and website-only gates do not apply to this widget
tree. Playwright is limited to video/gallery and browser-responsive review;
Flutter test-engine images are the implementation evidence.

## Comparison and agreed screen map before editing

| Before | After | Why |
| --- | --- | --- |
| Tall patient/next-task/progress/schedule stack | Integrated patient-photo masthead and inset glass calendar, summary pair and task grid | Match the reference's hierarchy and density, rather than recoloring the old stack. |
| Separate Care Circle photo, patient card and people list | Patient profile masthead and responsive caregiver directory tiles | Rebuild the profile composition and visual rhythm. |
| Native equal-width navigation bar | Three independent floating controls; active capsule, inactive circles with small readable labels | Match the reference's proportions while preserving labeled access. |
| Generic framed record pages | Teal handover masthead, directional record grid, split task header and instruction sheet | Give each route a deliberate composition. |
| Framed photo above ordinary auth fields | Asymmetric photo/type header above a white form sheet; editorial welcome story | Rebuild authentication composition while keeping the same requests and validators. |

The pre-edit screen map retains all existing routes:

| Route family | Presentation | Existing behavior retained |
| --- | --- | --- |
| Welcome, login, signup, confirmation, reset/recovery | Editorial story, asymmetric photo header, white form sheet | Original auth mode transitions, form values/validation, password controls, email requests and callbacks. |
| Patient/caregiver account setup and circle selection | Shared field/button/identity tokens | Patient creation, caregiver code redemption, circle selection and existing access guards. |
| Today | Patient/calendar masthead, upcoming/progress pair, task tiles and separate overdue section | Selected date, ordering, preview/expand, task assignment/completion and handover link keep their existing calculations and actions. |
| Task details, editor, recurring tasks | Record header, instruction/form sheets, native date/time and recurrence controls | Original callbacks, save/delete/complete permissions, occurrence rules and stop confirmations. |
| Handover inbox, draft/editor, review, details/history | Teal masthead, directional tiles, readable notes and fresh-review sheet | Full history/filtering, original snapshots, acknowledgment/cancellation rules, local drafts and uncertain-send behavior. |
| Care Circle, profile/summary, invite/removal, circle switching | Patient masthead, caregiver directory, existing inline tools/account groups | Current owner/member permissions, removal confirmations, invitation and navigation scope. |
| Contacts, activity, reports, reminders, privacy | Shared opaque content and native form tokens | Dialer access, online-only history/export, report verification, native reminder settings and current account actions. |
| Account deletion and restricted routing | Readable native confirmation/status sheets | Unchanged impact text, server dates, cancellation, cleanup retries and sign-out behavior. |
| Offline, loading, empty, error, completed and overdue | Existing semantic states and actions in the new surfaces | No queued shared writes, automatic sends, new permissions or changed state transitions. |
| Legacy local demo welcome | New editorial/photo/sheet structure | Existing isolated local data, completion callback, saving/error behavior and Get started key. |

## Shared system and shell

`care_composition.dart` supplies `CareMasthead`, `CareTileGrid`,
`CareFloatingNavigation`, `CareFormSheet`, `CareInboxHeader` and
`CareTransferCallout`. They accept data and callbacks from the existing screens;
they contain no repositories, authorization or scheduling logic.

The masthead combines identity, the existing replaceable `CareHeroImage` and an
inset glass footer. Today passes its existing `WeekStrip` as that footer. Care
Circle passes the patient identity/summary. Photo crops and the abstraction's
source remain unchanged. The lower Today handover action becomes a text/action
callout rather than repeating the hero photo.

Tiles use two columns at ordinary 390dp widths and a single reading column at
320dp or 200% text. No functional label or saved field value is truncated to
force a compact layout. Grid items keep their original keyed actions. Handover
history retains all terminal states and cancellation metadata.

The shell retains its existing `IndexedStack`, three destinations, selected-tab
state, refresh action, lifecycle hooks, reset guard and account-error/offline
status handling. Its visible top strip now identifies the signed-in caregiver.
The new navigation receives the same selected index and guarded callback. The
test locators now identify the new widget instead of Material `NavigationBar`;
route, role, account-isolation and action assertions remain.

The palette uses a pale mint/ivory canvas (`#EEF5F1`), emerald (`#087362`), teal
feature surfaces (`#08695D`), white content and existing semantic status colors.
Typography uses the existing Material sans-serif family: editorial titles,
26dp patient names, 17dp tile titles and compact metadata. Text continues to
scale with the OS. Insets, 48dp minimum targets, 24–36dp radii, thin borders and
restrained shadows form one system.

Glass uses the existing clipped, bounded real backdrop filter, never a
full-screen blur. The native reduced-transparency/high-contrast bridge remains
unchanged; opaque mode removes blur, translucency, shadows and backdrop washes.
Native forms keep persistent labels, neutral hints, keyboard types, autofill,
visibility toggles and validation scrolling. White sheets contain their own
transparent Material layer so ListTile ink stays visible.

No decorative scroll entrances or automatic tab changes are introduced. Existing
short route fades and Material press feedback remain; data and keyboard actions
are not delayed for animation.

## Figma and evidence

Figma MCP was attempted before edits using the connected direction file. Session
creation succeeded, but inspection was rejected by the Starter-plan tool quota.
No new Figma composition is claimed. The local native gallery, full render matrix
and the final source audit are the review artifacts for this rebuild.

Real Android/iOS keyboard/autofill, touch feel, screen-reader speech, native Reduce
Transparency, GPU timing and plugin behavior still require device checks.
No hosted service behavior is established by local fixtures.

## Final verification

- Formatting: **131 Dart files; final unchanged-format check passed**.
- Flutter analysis: **no issues**.
- Complete Flutter suite: **424 tests passed**, including the four new structural/responsive cases and screen-reader navigation actions.
- Four additional full-app navigation/render cases passed at 390dp/320dp and 100%/200% text.
- **304 fresh native captures** cover auth, roles, task/recurrence controls, handovers/drafts, tools, keyboard insets, safe areas, offline and opaque states. Representative normal and enlarged views were inspected; the rest have automated layout/state coverage.
- Playwright gallery review: **319 image elements loaded**, zero page errors, and no browser-gallery horizontal overflow at 390px/320px. This includes duplicate main/comparison views of the native captures.
- Source audit: **132 protected business/backend/asset/native/dependency files** match their initial byte hashes. The pre-build handler portions of **13 UI files** match after removing import/formatting differences. Route and permission behavior is also covered by the full suite.
- No backend, migrations, dependencies, repositories, models, authentication, Realtime, offline or reminder logic changed. No packages, hosted operations, commits or pushes.

The render gallery is `.dart_tool/reference_rebuild/review.html`. It opens with the five actual 390dp app screens, offers before/after comparison with the rejected pass, and includes the complete responsive/state matrix. `source-audit.json`, `render-inventory.json` and `browser-validation.json` beside it record the local evidence.

The review caught and fixed an inset-calendar overflow, sheet ink visibility, a reduced task metadata tap area, welcome-action reachability, pinned-footer/snackbar sizing, and missing screen-reader tap actions on the custom navigation. Test changes scope identity assertions to their actual controls instead of assuming names/initials appear once across the whole app; existing behavior assertions remain.

Physical Android/iOS touch feel, real keyboard/autofill, screen-reader speech, native Reduce Transparency, GPU/blur performance, secure storage, notification delivery, dialer/PDF sharing and hosted service interactions remain unverified. The repository has no separate `integration_test` target; no integration package was added.

## Exact files changed in this revision

These paths compare against the uncommitted Calm Glass state at the start of this request. Earlier uncommitted presentation work remains in the workspace. Historical design documents and archives were preserved.

Flutter presentation (21):

```text
lib/app/care_shell.dart
lib/app/design_tokens.dart
lib/features/account_deletion/deletion_pages.dart
lib/features/auth/auth_page.dart
lib/features/auth/auth_welcome_page.dart
lib/features/auth/widgets/auth_hero.dart
lib/features/care_circle/care_circle_page.dart
lib/features/circle_tools/care_report_page.dart
lib/features/circle_tools/profile_editor_page.dart
lib/features/handover/handover_editor_page.dart
lib/features/handover/handover_page.dart
lib/features/handover/handover_review_page.dart
lib/features/today/task_detail_page.dart
lib/features/today/task_editor_page.dart
lib/features/today/today_page.dart
lib/features/today/widgets/task_card.dart
lib/features/today/widgets/week_strip.dart
lib/features/welcome/welcome_page.dart
lib/shared/widgets/care_components.dart
lib/shared/widgets/care_composition.dart
lib/shared/widgets/care_page.dart
```

Tests (22):

```text
test/account_deletion_test.dart
test/authenticated_redesign_test.dart
test/authentication_test.dart
test/calm_glass_test.dart
test/canceled_handover_history_test.dart
test/care_hero_image_test.dart
test/caregiver_removal_test.dart
test/date_filter_test.dart
test/design_ui_test.dart
test/glass_ui_test.dart
test/handover_cancel_navigation_test.dart
test/handover_cancellation_test.dart
test/handover_discoverability_test.dart
test/handover_draft_test.dart
test/handover_widget_test.dart
test/onboarding_test.dart
test/reference_composition_test.dart
test/selected_date_schedule_test.dart
test/storage_ui_test.dart
test/task_management_test.dart
test/ui_polish_test.dart
test/widget_test.dart
```

Documentation (2):

```text
docs/PROJECT_CONTEXT.md
docs/REFERENCE_UI_REBUILD.md
```
