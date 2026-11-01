# Glass interface

This is a presentation-only update on top of the existing care product
work. It does not change data, authorization, repositories, offline expiry,
drafts, reminders, backend contracts or migrations. There is still one navigation
bar with Today, Handover and Care Circle. No fictional reference content, phone
frames, extra destinations, decorative medical values or statistics were added.

## Shared surfaces and typography

- `CareTokens` defines the warm ivory background, charcoal text, emerald/mint
  washes, frost opacity, white border, shadow and blur limits.
- `CareBackdrop` paints static radial washes once per screen. Embedded pages
  reuse their shell's wash. Decorative painting ignores pointers and semantics.
- `CareGlassPanel` uses a real `BackdropFilter` inside a rounded clip, under the
  translucent fill and independently painted text/actions. Blur sigma is 14;
  its area is limited to the first 360dp of each panel. Long details retain
  translucency below this limit over the static washes. There is no full-screen
  blur, animated background or blur on individual task rows. A nested glass
  panel becomes opaque instead of blurring its parent's blur. Navigation reserves
  its own layout space, so it does not overlap scrolled glass panels or controls.
- Glass is opt-in with `CarePanel(glass: true)`: patient summaries, the real task
  progress summary, caregiver/account/invitation panels and aligned action groups.
  Handover summaries/history/details and the floating navigation use the same
  component. Task lists, form fields, status chips and confirmations remain
  sufficiently opaque; status text and actions retain semantic colors.
- The existing task totals are now shown above the schedule. No completion or
  selected-date rules changed. All interface text now inherits the original
  Material sans-serif family from before the glass update. Only the family was
  restored; current sizes, weights, colors, line heights, spacing and glass
  styling are unchanged. The Lora experiment is no longer registered or used.
- Hero files, shared crop coordinates, white-strip exclusion and welcome/login/
  signup photo placement are unchanged by this pass. See the existing image
  provenance guide for the separately recorded, unverified photo license.

Clipping follows [Flutter's BackdropFilter guidance](https://api.flutter.dev/flutter/widgets/BackdropFilter-class.html).
The font and its original license/source are documented in [the font guide](../assets/fonts/README.md).
No Flutter packages were added or upgraded for this update. A full restart refreshes
the font manifest after restoring the original family; care records do not need a reset.

## Reduced transparency

`CareTransparency` provides an explicit opaque override. Flutter high-contrast
or accessible-navigation requests also remove all panel blur, translucent fills
and shadows, while keeping content/actions and navigation in place.

This installed Flutter SDK does not expose iOS Reduce Transparency in MediaQuery.
The small `bantaycare/appearance` channel in AppDelegate reads
[`UIAccessibility.isReduceTransparencyEnabled`](https://developer.apple.com/documentation/uikit/uiaccessibility/isreducetransparencyenabled)
and observes changes. Dart rechecks on resume and ignores stale reads. An unknown
or failed native read stays opaque. Rebuild the iOS binary for this bridge; hot
reload alone cannot install native Swift changes. No entitlement or permission
prompt is needed. Channel setup uses the existing implicit-engine registration
point described in [Flutter's platform-channel guide](https://docs.flutter.dev/platform-integration/platform-channels).

Android/web use Flutter's high-contrast/accessibility signals and the explicit
override. A separate vendor-specific Android or browser reduced-transparency
setting is not read by this implementation. There is no new in-app preference
switch or claim that every OS/browser exposes that setting through Flutter.

## Verification and remaining checks

Passed locally on 1 November 2026: formatting across **128 Dart files**,
`flutter analyze` with **no issues**, the full **403 Flutter tests**, then **28
affected screen tests** after the final status-heading refinement. The latter
includes **9 glass tests**, **8 UI-polish tests**, **5 authenticated redesign
scenarios** and **6 photo checks**. All affected tests passed; the status-word
regression covers both widths at 200% text.

The original glass test renderer generated **32 glass/opaque screen states**. Representative
normal/large-text panels, details, navigation and keyboard-scrolled forms were
visually inspected for visible frost and readability. The existing photo render
matrix also covers welcome/login/signup and other hero placements. No
physical/device or hosted success is inferred.

### Font-family restoration

On 1 November 2026, the earlier theme/diff confirmed that the interface previously
inherited Flutter's default Material sans-serif family without a custom override.
The three Lora overrides, font registration and unused token/test-font loaders
were removed. Current font sizes, weights, colors, spacing, glass parameters,
photo crops and layout code were retained. Font source/license files are archived.

Formatting and `flutter analyze` passed; **29 affected tests passed** across
glass, UI-polish, authenticated navigation and photo checks. A new regression
checks the original family/fallbacks together with unchanged heading metrics.
The local glass/photo renders were refreshed. The **403-test full-suite result
above belongs to the preceding glass pass**; the full suite was not rerun for
this family-only change. Native/device checks remain unverified.

The subsequent [backup checkpoint](CHECKPOINT_2026-11-01.md) reran the complete
suite after this restoration: **404 tests passed**, with clean formatting and
analysis. Earlier native/device limitations still apply.

The focused glass suite verifies clipped/bounded blur, a pixel-level background
edge being softened only inside the clip, nested-blur prevention, opaque
fallbacks, native-channel updates/failure behavior, composited text contrast,
and real navigation/forms at 390dp and 320dp with 100% and 200% text, 24dp top/
bottom safe areas and a 240dp keyboard inset. Source pixels and both-face bounds
are separately covered by the existing photo tests. Native APIs/cloud services
use test doubles; these tests do not establish hosted or device success.

Render with:

```powershell
flutter test test/glass_ui_test.dart --reporter expanded --dart-define=CAPTURE_UI=true
```

Captures and a review gallery are kept locally under ignored `.dart_tool/glass/`.
They contain isolated fictional fixtures, never real accounts or patient records.
Open Today for patient/progress/schedule, Handover for summaries and View handover
for full details, then Care Circle for the photo/patient/people and care tools.
Open Add task and scroll with the keyboard. Repeat at large system text sizes.

Actual Android/iOS GPU/frame-time profiling, physical-device rendering, iOS
compilation and native Reduce Transparency delivery, vendor/browser accessibility
settings, real keyboard/autofill behavior and TalkBack/VoiceOver speech remain
unverified. Local renderer blur checks cannot establish smooth scrolling on a
physical device. Captures use Flutter widget-test shadow defaults; native shadow
softness also needs device review. Use disposable staging accounts for any later manual review;
no real data, migrations, functions or hosted settings were changed here.
