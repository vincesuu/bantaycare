# Bundled images

## Account welcome, login, and signup

`filipino_care_hero.png` is an original AI-generated photographic placeholder
created for this project on 11 October 2026 using the built-in imagegen tool.
It illustrates a fictional Filipino doctor and an older Filipino patient;
neither person represents an app account or an actual healthcare provider.
No stock photo was substituted, and no third-party stock-photo license applies
to this generated asset. See [AUTH_HERO_PROVENANCE.md](AUTH_HERO_PROVENANCE.md)
for its complete generation prompt and crop guidance.

To swap the account-entry photo, replace this PNG with your own permitted image,
or add another image in this directory and update `AppImages.authHero` in
`lib/app/app_images.dart`. Keep the two faces side by side in the upper third
of a portrait image. Both the full-screen welcome and the shorter login/signup
headers use this one asset, with top-aligned Flutter cropping. Update the
provenance file for your replacement, rebuild the asset bundle, and inspect all
three screens, including a small screen and large text. No account or Hive data
reset is necessary. This asset is independent of the existing care-screen photo.

## Existing care-screen stock photo

`caregiver_companion.jpg` is a locally bundled stock photograph by **Kampus Production**.

- Source: [An Elderly Man in Blue Sweater Sitting Beside the Woman in Yellow Cardigan, Pexels photo 7551610](https://www.pexels.com/photo/an-elderly-man-in-blue-sweater-sitting-beside-the-woman-in-yellow-cardigan-7551610/)
- Download: https://images.pexels.com/photos/7551610/pexels-photo-7551610.jpeg?auto=compress&cs=tinysrgb&w=1600
- License: [Pexels License](https://www.pexels.com/license/) and [Terms of Service](https://www.pexels.com/terms-of-service/), accessed 11 October 2026.
- The Pexels License permits free use and modification in applications, including commercial use. Attribution is optional; credit is retained here. The image must not be sold as an unaltered standalone copy, and depicted people must not be presented as endorsing BantayCare.
- Bundled as a resized JPEG; displayed with Flutter cropping and a teal gradient. No remote image requests are made by the app.

This is an illustrative stock photo, not a photograph of any app account. Elena Cruz, Ana Santos, and Marco Reyes belong only to the isolated legacy demo. The UI labels the stock photo and uses initials for profiles.

## Swap the care-screen stock photo

All bundled app photos belong in `assets/images/`. Their paths and visible
credits are centralized in `lib/app/app_images.dart`. The directory is already
registered in `pubspec.yaml`, so a new filename directly inside this directory
does not require another asset entry.

1. Choose a photo you have permission to bundle and distribute in the app.
   Replace `caregiver_companion.jpg` with your photo using the same filename, or
   put a new JPEG or PNG directly in this directory.
2. If the filename changes, update `AppImages.caregivingPhoto` in
   `lib/app/app_images.dart`, for example:

   ```dart
   static const caregivingPhoto = 'assets/images/shared_care.jpg';
   ```

3. Update `AppImages.caregivingPhotoCredit` for the new photographer/source.
   The legacy demo welcome and Today banner use this credit. Replace the source,
   download URL, and license details above with the new photo's information;
   retain any attribution or license notices its license requires.
4. Run `flutter pub get`, then stop and relaunch the app so Flutter rebuilds the
   asset bundle and clears the previous image from memory. Check the legacy demo
   welcome, Today banner, and Care Circle on a small screen and with large text.

The shared `CarePhoto` widget keeps the existing layout, `BoxFit.cover` crop,
alignment, gradient overlays, and error fallback. Prefer a landscape photo with
both people near the center, and inspect each crop before shipping. Profiles
continue to use initials; the stock photo is illustrative.

Swapping an asset does not require resetting Hive data or onboarding. On an
installation that already completed welcome, review it with a separate fresh
test installation rather than resetting saved care records. `flutter test
test/onboarding_test.dart test/design_ui_test.dart` exercises the existing
welcome and care-screen workflows with isolated demo storage.

Run `flutter test test/auth_entry_test.dart test/authentication_test.dart` to
check the authenticated welcome, login, signup, and recovery workflows. Supabase
session restoration still bypasses these screens for a signed-in user.

When adding another image, add its path constant to `AppImages` and use that
constant instead of repeating the asset path in widgets.
