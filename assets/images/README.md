# Bundled images

## Today patient header photo

Only authenticated Today's patient header uses `today_patient_demo.jpg`, through
`AppImages.todayPatientHero`. It uses the same responsive face-safe renderer and
fallback; the Today route and heading are unchanged. This source is separate from
the care-scene photo in Handover and Care Circle and from authentication imagery.
See [TODAY_PATIENT_PROVENANCE.md](TODAY_PATIENT_PROVENANCE.md) for replacement and
provenance details. A usable distribution license has not been verified.

## Scoped authenticated care photo

Authenticated Handover and Care Circle/patient profile use the user-supplied
`authenticated_care_demo.jpg` through `AppImages.authenticatedCareHero`. This is a
**replaceable demo asset; a usable distribution license has not been established**.
See [AUTHENTICATED_CARE_PROVENANCE.md](AUTHENTICATED_CARE_PROVENANCE.md) for its
source hash, dimensions, scope and replacement instructions. No new image is used
in entry/authentication screens or the local demo. Today has its own scoped photo.

## Existing default photo

Default care hero slots use the user-supplied `care_hero.webp`, through
`AppImages.careHero`. Both `AppImages.authHero` and `AppImages.caregivingPhoto`
refer to this same path; do not put asset-path strings in individual screens.

The original 477 × 280 WebP is retained unchanged. The bottom white strip and
its text are excluded during display by the shared `CareHeroImage` crop. Both
faces are protected during proportional scaling; emerald fills/fades continue
where a slot cannot be filled safely. Existing page layouts and features remain.
There are no stock-photo captions in the app UI.

**Source/licensing:** the supplied image shows `shutterstock.com · 2547725865`.
No license receipt, redistribution permission or photographer details were
provided or verified. See [CARE_HERO_PROVENANCE.md](CARE_HERO_PROVENANCE.md) for
the source hash, crop information, licensing status and verification details.
The previous Pexels and AI-generated assets do not license this replacement.

## Swap a photo

1. Put an image you have permission to bundle/distribute in `assets/images/`.
   This directory is already registered in `pubspec.yaml`; no new package or asset
   entry is necessary for a new file directly in it.
2. Update `AppImages.careHero`, `careHeroSize`, `careHeroPhoto` (photo-only area,
   excluding any border) and `careHeroFaces` (both heads plus breathing room) in
   `lib/app/app_images.dart`. Keep coordinates in original image pixels. The
   current display window starts at `(0, 0)` and clips the bottom of the source.
3. Update the provenance document with the supplier/source, photographer,
   license/permission evidence and any attribution requirements. Do not assume
   a replacement inherits another asset's license.
4. For the scoped authenticated image, update the separate
   `AppImages.authenticatedCareHero` descriptor instead. Keep the default constants
   and source intact to preserve entry/authentication and demo imagery. Use the
   separate `AppImages.todayPatientHero` descriptor for authenticated Today.
5. Rebuild and fully relaunch the app to refresh the asset bundle. Inspect account
   welcome, login, signup, Today's photo banner, Care Circle and legacy welcome
   at normal/narrow/large-text and landscape sizes. No data or onboarding reset is
   necessary; use isolated test/demo storage to inspect legacy welcome.

```powershell
flutter test test/care_hero_image_test.dart --dart-define=CAPTURE_UI=true
```

Optional local screen captures are written under ignored `.dart_tool/care_hero/`.
They use fictional test accounts and do not establish native/device verification.

## Archived assets and original provenance

These files remain available but are no longer referenced by hero widgets:

- `filipino_care_hero.png`: original AI-generated photographic placeholder made
  for this project with imagegen on 11 October 2026. Its complete original prompt
  and provenance remain in [AUTH_HERO_PROVENANCE.md](AUTH_HERO_PROVENANCE.md).
- `caregiver_companion.jpg`: Kampus Production / Pexels photograph, originally
  obtained on 11 October 2026. Original source:
  [Pexels photo 7551610](https://www.pexels.com/photo/an-elderly-man-in-blue-sweater-sitting-beside-the-woman-in-yellow-cardigan-7551610/).
  Original download:
  `https://images.pexels.com/photos/7551610/pexels-photo-7551610.jpeg?auto=compress&cs=tinysrgb&w=1600`.
  Its recorded license references are the [Pexels License](https://www.pexels.com/license/)
  and [Terms of Service](https://www.pexels.com/terms-of-service/), accessed on that
  original date. No claim is made that this covers the newly supplied image.

Photo identity and app-account identity are separate. No remote photo requests
are made, no new demo records are seeded, and no existing care data is changed
by replacing the hero asset.
