# UI and copy polish

The subsequent [authenticated redesign](AUTHENTICATED_DESIGN.md) contains the
current overview layouts and before/after evidence. Results below record this
earlier polish pass.

This pass builds on the existing uncommitted circle-tools work. It preserves the
emerald/photo-led design, three destinations, real-data behavior and all server
permissions. It adds no backend changes, migrations, packages or sample records.
No real accounts or hosted records were used, and nothing was committed or pushed.
The earlier migration 010 remains a separate, undeployed feature requirement.

## Changes

- Persistent floating labels, neutral placeholder hints and readable field borders
  are shared by forms. Examples live in `care_field_hints.dart`; controllers never
  use hints as defaults. Existing saved values still populate edit forms.
- Password fields keep visibility controls and use password keyboards. Email,
  phone, invite-code and time-zone inputs use appropriate keyboards/actions.
  Name fields capitalize words; multiline care text capitalizes sentences.
- Form submission reveals the first invalid field. Pages retain keyboard-safe
  scrolling, drag-to-dismiss and logical reading/focus order.
- Shared announced feedback/loading components give errors a readable semantic
  color, icon and text. Name/summary saves confirm success. Uncertain cloud writes
  retain check-before-retry guidance; no automatic retries or offline queue exist.
- Contact forms separate validation messages from the next floating label, and
  clear field errors as the user corrects them.
  Dropdowns grow for wrapped selections; task actions move below the content on
  narrow screens/large text. Shorter labels keep optional/required guidance nearby.
- Empty contacts/activity/patient summaries say what is missing and explain the
  next action without inventing records. Invitation expiry uses the common local
  timestamp format; caregiver counts/roles and Today copy are clearer.
- Recurrence and notification guidance is spaced for scanning. Cancellation,
  recipient-only acknowledgment, immutable snapshots, offline limits, external PDF
  copies, seven-day deletion and free-text retention warnings remain explicit.
  The patient-deletion summary includes contacts/activity already covered by cleanup.

Reviewed screens: welcome, login, signup, reset/confirmation/new password, Today,
task forms/details and repeating schedules, Handover/draft/review/details/history,
Care Circle and invitations/removal, profile/summary, contacts, activity, reports,
reminders and account deletion/cancellation. Existing photo assets/theme colors
and shared workflow logic are retained.

## Verification

`test/ui_polish_test.dart` checks 390x844 logical pixels at normal text and 320x640
at 200% text. It exercises persistent labels/hints without prefilled values,
validation visibility, phone keyboard/focus traversal, dialogs, form/button
reachability, field contrast and labeled 48dp actions. It also traverses real
circle navigation to render invitation and membership forms. Existing regression
suites continue to cover role restrictions, offline drafts, completion/history,
revocation and privacy behavior.

Optional local fixture renders can be produced with:

```powershell
flutter test test/ui_polish_test.dart --dart-define=CAPTURE_UI=true
```

Screenshots are written under ignored `.dart_tool/ui_polish/`. These use fictional
test fixtures and a bundled readable font/icons; they are not screenshots of real
accounts or proof of device rendering. Normal/narrow layouts include scrolled
forms, 260dp keyboard insets and confirmation dialogs. Native PDF preview, phone
apps, OS notification settings, real keyboards/autofill and screen-reader speech
are not exercised by mocked/local renders.

Passed on 2026-11-01: formatting across **121 Dart files** (no remaining changes),
`flutter analyze` with **no issues**, and the full **383 Flutter tests**, including
**8 new UI checks**. The normal/narrow render pass also runs those eight checks
with local PNG output for visual inspection. The final **32 affected circle-tools
and UI tests** passed after the contact-validation fix, with fresh PNG captures.

Rendered inspection exposed and corrected clipped dropdown selections and tight
contact validation spacing at 200% text. The inspected fixtures include photo
entry, task/date views, draft/history/details, contacts, reports, invitations and
deletion confirmations. Debug banners are disabled in these captures; asset photos
and Material icons are loaded locally. Captures remain ignored/untracked.
No database tests are needed for this UI-only pass; prior batch database results
remain separately documented in CIRCLE_TOOLS.md.

## Remaining visual acceptance

On a staging build with disposable accounts, use normal and enlarged system text
on Android/iOS. Navigate from welcome through signup/recovery, then inspect Today,
a repeating task, draft/review/history, Care Circle/invitations, profile/contacts,
activity/report, reminders and deletion confirmation. Check the real keyboard,
TalkBack/VoiceOver announcements and focus order, phone/PDF handlers and system
settings. Keep destructive confirmations unsubmitted unless testing disposable
accounts under the existing documented lifecycle. Hosted email/callbacks and
physical-device/iOS behavior remain unverified by this polish pass.
