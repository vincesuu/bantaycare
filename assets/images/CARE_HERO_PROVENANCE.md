# Active shared care hero

Scope update, 9 December 2026: this remains the unchanged default/authentication
and demo photo. Authenticated Today uses its separate
[patient header photo](TODAY_PATIENT_PROVENANCE.md). Handover and Care Circle use the
separate [replaceable demo care photo](AUTHENTICATED_CARE_PROVENANCE.md). The
original source and historical verification below remain intact.

- Active file: `assets/images/care_hero.webp`.
- Supplied by the user as `image-1.webp` on 1 November 2026. The bundled file is
  a byte-for-byte copy of that attachment, not an AI-generated replacement.
- Original size: 477 × 280 pixels. SHA-256: `464ab388d5100734db6dfce1b29e197846b6a27ca64fca3a1785f0efb42b21a4`.
- Visible source identification in the original bottom strip:
  **shutterstock.com · 2547725865**.
- A photographer name, source-page URL, purchase/license receipt, permission
  scope and model-release documentation were **not supplied or verified**.
  This project does not claim a free, public-domain, AI-generated or Pexels license
  for this image. Record the appropriate stock license/permission before distribution.
- The source's attribution strip is retained in the original asset. Flutter
  displays only the photographic window above it; there is no altered source file.
  Removing an on-screen caption does not establish image licensing rights.
- The people pictured are not used as app-account/profile identities. Profiles
  continue to use their actual account names and initials; legacy demo identities
  remain explicitly fictional. No provider endorsement is claimed.

## Display and replacement

`AppImages.careHero` is the single asset path. `authHero` and `caregivingPhoto`
are aliases, so welcome/login/signup, Today, Care Circle and the isolated legacy
welcome all use the same source. `AppImages` also centralizes the original size,
the photo-only display window and a protected rectangle around both heads.

`CareHeroImage` clips the bottom strip before uniform scaling. It fills a slot
only while both heads remain inside it. Tall or very wide slots use an emerald
continuation/fade instead of stretching the photo or cutting off a person. Existing
page dimensions, navigation, forms and actions remain in place. Today's banner
places the photo beside its action, or beside the first heading line at large
text sizes, so neither text nor an opaque overlay covers the faces. The legacy
welcome reserves space for its existing logo. The account welcome's landscape
gradient starts lower to keep faces clear. The removed legacy footer's spacing
is retained so reset-success feedback does not cover Get started.

For a replacement, bundle a permitted image in this directory, update the path,
source dimensions, photo-only window and both-head bounds in `app_images.dart`,
and update this provenance record. The current photo window starts at the top-left;
its height excludes the bottom white strip. Do not copy old crop coordinates onto
a differently composed image without inspecting it. Full restart/rebuild refreshes
the asset bundle; no care data, login, onboarding or cache reset is needed.

## Verification

On 1 November 2026, all **6 focused photo tests passed**. The tests verify uniform
scaling, protected face bounds and text/logo/back-button separation. A pixel
comparison verifies that the display uses the original first 260 rows, excluding
the 20-pixel attribution strip without changing the bundled source bytes.

The Flutter test renderer produced **24 screen captures**, inspected for all six
photo-bearing screens: account welcome, login, signup, Today, Care Circle and
isolated legacy welcome. Sizes were 390 × 844 at 100% text, 320 × 640 at 200%,
844 × 390 landscape at 100%, and 720 × 1024 at 100%. Both faces remain visible
with natural proportions; no source strip or stock-photo caption is displayed.
These captures use isolated fictional test data, not live patient records.

```powershell
flutter test test/care_hero_image_test.dart --reporter expanded --dart-define=CAPTURE_UI=true
```

PNGs and a local review gallery are under ignored `.dart_tool/care_hero/`.
Navigation: signed out → Get started / Log in; signed in → Today → scroll to
the handover banner, or Care Circle → top photo. The legacy welcome is exercised
only by its isolated test/demo entry point; do not clear saved care data to view it.

These are local Flutter-renderer checks. Physical-device/emulator and iOS
rendering, hosted behavior, and licensing rights remain unverified by this pass.

The combined photo, onboarding and storage regression run passed **19 tests**,
including a hit-test check that Get started stays usable while reset confirmation
is displayed. No data reset is performed outside these isolated test repositories.

Final verification passed: `dart format --output=none --set-exit-if-changed lib test`
(125 files, no changes), `flutter analyze` (no issues) and `flutter test --reporter
expanded` (**394 tests passed**). No backend contracts, dependencies, migrations,
hosted configuration or real care data were changed for this photo replacement.
