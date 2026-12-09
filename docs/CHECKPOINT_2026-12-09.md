# Approved UI and authenticated care imagery checkpoint

9 December 2026. This checkpoint supersedes the earlier local premium and Calm
Glass experiments. It records the approved Flutter presentation; no backend,
authentication, permission, repository, model, scheduling or care-state logic is
changed from the restored checkpoint `e48f6a5`.

## Approved presentation

- Today keeps its existing name, route, selected-date behavior, task actions and
  integrated patient/calendar masthead. Responsive task surfaces and floating
  navigation use the approved emerald, ivory and sage system.
- Handover uses a patient/caregiver identity rail, forest photo-led shift hero,
  paired compose/history actions, one connected transfer folio, and flat ruled
  notebook history. Original filters, recipient review, complete records,
  acknowledgment, cancellation and private drafts remain available.
- Care Circle retains patient name/initials, a care-photo banner, a vertical
  caregiver directory and grouped people, care tools, account and privacy actions.
- Auth, forms, task details/editor, recurrence settings, contacts, activity,
  reports, reminders and deletion flows use the shared presentation components,
  persistent labels and existing role/access controls.
- Reduced-transparency surfaces remain opaque. Forms and reading surfaces stay
  readable; glass is clipped and limited to appropriate navigation/control areas.

## Final image scopes

| AppImages source | Where used |
| --- | --- |
| `todayPatientHero` / `today_patient_demo.jpg` | Authenticated Today patient header only. |
| `authenticatedCareHero` / `authenticated_care_demo.jpg` | Authenticated Handover caregiver hero and Care Circle/patient profile only. |
| Existing default/authentication `care_hero.webp` | Welcome, login, signup, confirmation, recovery/reset, and isolated local demo. |

The supplied JPEGs are bundled unchanged. Source dimensions, protected face
bounds and paths remain centralized in `AppImages`; the existing proportional
renderer, rounded clipping, decorative semantics and error fallback remain.
Patient names, roles and saved account data are independent of the illustrations.
The supplied images have no verified distribution license and remain replaceable
demo assets. See [image provenance and replacement instructions](../assets/images/README.md).

## Final local verification

- `dart format lib test`: **142 files; zero changes**.
- `flutter analyze --no-pub`: **no issues**.
- `flutter test --no-pub --reporter expanded`: **455 tests passed**.
- The preceding image pass passed **16 focused photo checks** and produced
  **20 Today/Care Circle native test-engine captures** at 320dp/390dp,
  100%/200% text and both roles, plus 12 Handover regression captures.
- All 20 preserved Care Circle/Handover comparison captures were pixel-identical
  to their pre-Today-image counterparts. These are test-engine renders, not
  physical-device screenshots.
- The reviewed diff is confined to presentation, shared UI components, assets,
  regression tests, documentation and ignore rules. Supabase files, migrations,
  authentication controllers, care state, repositories, data models, notification
  scheduling and recurring-task generation remain unchanged from `e48f6a5`.
  Reminder and recurrence page changes are visual labels/surfaces only.
- Updated widget locators retain the existing business/action assertions. New
  layout tests cover narrow widths, large text, safe areas, keyboard insets,
  loading/error/empty, offline drafts and opaque surfaces.
- Credentials, private configurations, signing material, local design experiments,
  generated renders, SDK tooling and build outputs remain ignored and untracked.
  No packages, migrations, hosted configuration or real care data were changed.

Local verification artifacts remain under ignored `.dart_tool/ui_checkpoint/`,
`.dart_tool/today_patient_photo/` and earlier scoped review directories. Historical
source-design context remains in [the structural rebuild](REFERENCE_UI_REBUILD.md)
and [the notebook refinement](HANDOVER_CIRCLE_UI.md); their pass-specific layouts
and counts predate the final composition and imagery above. Superseded premium
prototype files and review notes remain local ignored archives.

## Remaining unverified checks

Physical Android/iOS keyboard/autofill, TalkBack/VoiceOver announcements, native
Reduce Transparency, touch feel, GPU/frame timing, secure storage, notification
delivery, dialer/PDF sharing, real email callbacks and hosted Supabase behavior
still require device/service checks. The existing shared bottom-navigation labels
can wrap at 320dp and 200% text; no unrelated shell change was introduced during
the image passes. Figma MCP inspection remained Starter-quota blocked; the user
authorized and approved direct Flutter implementation and local native review.
