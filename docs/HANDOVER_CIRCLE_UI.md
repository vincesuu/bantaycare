# Handover and Care Circle refinement

This presentation-only pass follows the user's review of the structural rebuild.
It uses the supplied video for spacing, legibility and mobile interaction rhythm,
and the supplied screenshot as the Handover composition being replaced. It keeps
the emerald/ivory identity. Today, authentication, app shell/navigation, theme,
repositories, models, backend, permissions and all data rules remain unchanged.

## Hierarchy

- Handover opens with a typographic shift-notes header, the actual patient name,
  a short explanation and the existing compose/continue-draft action. Draft state
  remains distinct from sent records, including storage and uncertain-send guidance.
- A recipient-scoped review queue precedes the complete Handover history. The
  original All/Received/Sent filters, counts, ordering and terminal records remain.
  History is one divider-separated notebook surface, rather than a tile grid.
  There is no duplicate featured record when the review queue is empty.
- Each preview has an explicit status, sender-to-recipient names, sent time,
  a two-line note, the original snapshot task count and View handover. Avatars and
  pill decorations were removed from these entries. Canceled previews retain their
  reason and attribution; complete content remains available in details.
- Details retain the full note and original/current task sections. A timeline
  shows the actual sent timestamp and the recorded acknowledgment/cancellation,
  or an undated pending/unavailable state. No separate reviewed timestamp exists
  in the model and none is synthesized. Acknowledge and Cancel keep their original
  callbacks, guards and route locations.
- Care Circle opens with the patient's initials, name, summary and factual access
  context. The patient model has no personal-photo or family-relationship field;
  the interface does not pass off the stock caregiver photo as this person's photo
  or invent relationships, clinical status or staff availability.
- People are vertical rows with initials, full names, role, shared-access context,
  signed-in/demo identity and owner-only pending-assignment/removal controls.
  Existing invitation, Care tools, Your account and Account privacy groups follow.
  Single-use invitation handling, profile editing, reports, contacts, reminders,
  circle switching, sign-out and deletion keep all existing routes and guards.

## Shared presentation

`care_notebook.dart` provides an ivory scrolling page, opaque white bordered
surfaces, section labels, patient identity and divider-separated action groups.
The new surfaces use 16dp radii and no shadows or backdrop filters. Glass remains
in the existing shell/navigation. No global components or tokens were restyled.
Text follows OS scaling, reading order is sequential, action targets stay at least
48dp, and forms retain their existing persistent labels and keyboard behavior.

Confirmed issues caught during verification: the bundled font lacks the arrow
glyph used in preview text, so the direction now uses a Flutter icon; long status
words now use the readable status-label scale at 200%; empty-state headings remain
separate from their guidance. Tests retain count, permission and action assertions,
with locators updated for the new component and consolidated review-count label.

## Verification

- `dart format lib test`, then unchanged-format verification.
- Complete Flutter suite: **430 passing tests** (424 existing plus six new cases).
- Eight additional actual authenticated-app navigation/render cases passed.
- **72 focused Flutter test-engine captures:** 320/390dp, 100/200% text, long notes,
  pending/canceled timelines, patient/caregiver visibility, owner removal controls,
  offline drafts, keyboard insets, safe areas and opaque surfaces. The full suite
  also exercises loading, errors, empty states, membership loss, acknowledgment,
  cancellation, history filters, offline access and account recovery.
- Native gallery: `.dart_tool/notebook_polish/review.html`. It includes the actual
  authenticated screens, previous/after comparisons and the responsive matrix.
- Source audit compares against the worktree at the start of this focused request:
  **135 protected source/backend/native/asset/dependency files** match their byte
  hashes; the four non-build handler prefixes are unchanged apart from imports
  and formatting. Existing unrelated changes and design archives are preserved.
- No packages, migrations, hosted operations, commits, staging or pushes.

- Final analysis: **no issues**. Final formatting: **133 Dart files, zero changes**.
- The six focused cases passed again after the capture alignment was improved;
  the keyboard cases explicitly verify that the floating field label is visible.
- Playwright reviewed the native gallery only: **80 image elements loaded**
  (72 unique current captures plus primary/comparison repeats), no page errors and
  no gallery horizontal overflow at 320px or 390px. `git diff --check` passed.

Physical Android/iOS keyboard/autofill, assistive speech,
touch feel, native transparency settings, GPU timing, notifications, dialer/PDF
sharing and live Supabase behavior remain unverified. The repository has no
separate `integration_test` target; no integration package was introduced.

## Presentation files changed in this request

```text
lib/features/care_circle/account_circles_page.dart
lib/features/care_circle/care_circle_page.dart
lib/features/handover/handover_detail_page.dart
lib/features/handover/handover_page.dart
lib/features/handover/widgets/handover_history_tile.dart
lib/features/handover/widgets/handover_record_summary.dart
lib/features/handover/widgets/handover_summary_card.dart
lib/shared/widgets/care_notebook.dart
```

`test/notebook_ui_test.dart` adds the focused cases. Eight existing UI test files
adapt only composition, text-label or component-type expectations; their business
assertions remain. `docs/PROJECT_CONTEXT.md` records the current composition.
Earlier uncommitted redesign files remain outside this focused change set.
