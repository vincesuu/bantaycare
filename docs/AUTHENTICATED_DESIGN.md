# Authenticated interface redesign

This UI-only pass follows the supplied Handover/Overdue screenshots and preserves
the existing emerald identity, local photos, persistent form labels and hints.
The earlier uncommitted circle-tools and polish work is retained. No packages,
backend contracts, cache formats, migrations, live records or accounts were changed
by this redesign. Nothing was deployed, committed or pushed.

## What changed

- Pages use 20dp side padding at normal mobile widths, 16dp on narrow screens,
  clearer section headings, 14sp body text, white surfaces and subtle borders.
  Existing rounded navigation, photos, semantic colors and reduced-motion behavior
  remain. The small app header is aligned and no longer consumes a wrapping row.
- Handover summaries show sender/direction/recipient, sent time, status, a two-line
  note preview and **View handover**. Details retain the full note, original task
  snapshots/current status and authorized acknowledgment/cancellation controls.
  History remains newest-first with sent/received/all filters and terminal states.
- **Ready for review** and the Today acknowledgment banner count only awaiting
  records addressed to the current caregiver, with a current recipient membership.
  Patients get viewing guidance; senders have no recipient acknowledgment control.
  Canceled, acknowledged and unavailable-recipient records remain visible in history.
  This changes presentation/counting, not server authorization.
- Today has a dedicated local time column, stronger task titles, compact initials
  and caregiver names, status chips and existing completion/edit actions. The
  initial date list shows four rows; Overdue shows three with a restrained red
  accent and the full count. **Show all** expands each list independently;
  **Show fewer** collapses it. Changing date resets the date-list preview. Data,
  chronological ordering, date boundaries and completion attribution are unchanged.
- Care Circle groups Patient, People, invitations, Care tools, Your account and
  Account privacy. Icon-and-label rows replace the centered button stack. Removal
  is separated within each caregiver card; account deletion is in its own section.
  Existing confirmation, reason/reauthentication and access checks remain.
- Forms/details/history/contacts/activity/reports share the same page spacing,
  typography and surfaces. Profile guidance uses a quiet information panel;
  activity has a clear timeline heading and event icons. Reminder settings use a
  bounded switch panel and aligned system-settings/recheck rows. No new medical
  values, statistics, demo records, alerts or offline writes were added.

## Before/after evidence

Before PNGs were captured **before changing the widgets in this pass**. After PNGs
use the same fictional test fixture, clock, accounts and viewport sizes; they are
not screenshots of hosted accounts. Supplied screenshots containing real care
content were not copied into the repository. Renders use Flutter's test engine
with locally loaded readable fonts and Material icons, not a drawn UI mockup.

The local comparison page is `.dart_tool/authenticated_redesign/comparison.html`.
Captures are intentionally ignored/untracked. Before captures are frozen; do not
regenerate them from the redesigned source. After captures can be refreshed with:

```powershell
flutter test test/authenticated_redesign_test.dart --dart-define=CAPTURE_UI=true
```

| Screen | Before | After | Navigation |
| --- | --- | --- | --- |
| Handover, patient | [390dp](../.dart_tool/authenticated_redesign/before/handover-patient-390-100.png) | [390dp](../.dart_tool/authenticated_redesign/after/handover-patient-390-100.png) | Open a circle as patient → Handover → View handover |
| Today schedule | [390dp](../.dart_tool/authenticated_redesign/before/today-390-100.png) | [390dp](../.dart_tool/authenticated_redesign/after/today-390-100.png) | Today → date strip → Show all tasks → a task's details |
| Overdue | [390dp](../.dart_tool/authenticated_redesign/before/overdue-390-100.png) | [390dp](../.dart_tool/authenticated_redesign/after/overdue-390-100.png) | Today → overdue count/View → Show all overdue tasks |
| Care tools/settings | [390dp](../.dart_tool/authenticated_redesign/before/care-tools-390-100.png) | [390dp](../.dart_tool/authenticated_redesign/after/care-tools-390-100.png) | Care Circle → People → Care tools → Your account |
| Large-text Handover | [320dp, 200%](../.dart_tool/authenticated_redesign/before/handover-patient-320-200.png) | [320dp, 200%](../.dart_tool/authenticated_redesign/after/handover-patient-320-200.png) | Same patient Handover route; scroll as needed |
| Large-text Overdue | [320dp, 200%](../.dart_tool/authenticated_redesign/before/overdue-320-200.png) | [320dp, 200%](../.dart_tool/authenticated_redesign/after/overdue-320-200.png) | Same Today/Overdue route; expand to reach every task |

The comparison viewports are 390x844 at normal text and 320x844 at 200% text.
Existing UI matrix tests additionally exercise 320x640 at 200% text with keyboard
insets, scrolled forms, dialogs and all feature screens. Scroll positions can
clamp differently when a redesigned section is shorter than the old one.

The subsequent shared hero-photo replacement is documented separately in
[the current photo provenance/crop record](../assets/images/CARE_HERO_PROVENANCE.md).
Its latest 24 photo-screen renders are in `.dart_tool/care_hero/index.html`;
the frozen comparisons above record the interface redesign before that photo swap.

The later [glass interface](GLASS_INTERFACE.md) reuses these layouts and workflows.
Its current glass/opaque renders are in `.dart_tool/glass/index.html`; the frozen
comparison page is an earlier design-stage record rather than the current styling.

## Verification

Passed locally on 2026-11-01: formatting across **123 Dart files**,
`flutter analyze` with **no issues**, and the full **388 Flutter tests**.
The separate **16-test render/regression pass** also passed, including the five
new redesign scenarios, eight existing screen-matrix checks and three canceled-
history regressions. The final before/after PNGs were inspected at normal and
large text sizes; the comparison HTML embeds its images for a standalone review. New tests cover short-list expansion, all task access,
patient/sender/recipient summary-to-detail navigation, recipient-only counts and
acknowledgment without task completion. Updated existing tests follow the actual
navigation instead of trying to acknowledge on the overview, and retain their
checks for immutable/deleted snapshots, canceled history across login, offline
restrictions, assignment/completion identity, and 48dp controls.

No database/Edge Function checks or Android build are needed to validate a backend
change in this pass because none was made; they were not rerun here. Prior batch
results remain separately documented. Local tests/renders cannot verify hosted
Supabase behavior, real email links, native dialer/PDF/notification behavior,
physical devices, iOS, actual keyboards/autofill or TalkBack/VoiceOver speech.

For the remaining device review, use disposable staging accounts: open Today and
expand both lists, then navigate Handover as patient/sender/recipient and read the
full details. Visit Care Circle's people/tools/account/privacy groups, open each
form, contacts/activity/report and reminders. Repeat with large system text,
keyboard and screen reader. Exercise existing confirmations only on isolated test
data; do not alter real accounts or shorten deletion deadlines.
