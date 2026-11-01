# Archived AI account-entry placeholder

This file records the earlier `filipino_care_hero.png` asset. It is no longer
referenced by the app. The current shared photo and its separate licensing status
are documented in [CARE_HERO_PROVENANCE.md](CARE_HERO_PROVENANCE.md).

- File: `assets/images/filipino_care_hero.png` (1024 × 1536 PNG).
- Source: original image created for this project with the built-in imagegen
  tool on 11 October 2026. No CLI or external stock-photo source was used.
- Purpose: a replaceable AI-generated placeholder for welcome, login, and signup.
- Depicted people: synthetic, fictional Filipino doctor and older patient;
  no named individual, app user, or provider endorsement is represented.
- Licensing provenance: generated asset, with no third-party stock-photo
  license or photographer attribution. This file documents its origin rather
  than claiming a stock license or a real person's model release.
- Replacement: update `AppImages.authHero` in `lib/app/app_images.dart`, keep
  the replacement locally in `assets/images/`, and record its source and any
  required license/permission information here. The folder is already bundled.
- Composition: the two heads are side by side in the upper third. Flutter uses
  `BoxFit.cover` with `Alignment.topCenter`; gradients are UI overlays, not
  embedded in the image. Inspect both portrait and shallow header crops.

## Final generation prompt

Use case: photorealistic-natural. Create an original photographic-style portrait image for the BantayCare caregiver coordination app, vertical 2:3 composition. Scene: a bright, modest contemporary clinic in the Philippines, soft daylight, pale warm walls, subtle blurred greenery. Subjects: a Filipino woman doctor in her late thirties in a simple white coat with a stethoscope, sitting beside an older Filipino woman patient in her seventies wearing a light sage blouse. They share a warm, natural, reassuring smile, looking toward the camera. Respectful, relaxed body language, the doctor gently resting one hand on the patient's forearm. Natural skin texture, realistic ages and anatomy, candid editorial healthcare photography, soft warm light and restrained colors. Composition is important: both faces are side by side at approximately the same height, within the central 70 percent of the image width and the upper third of the image height. Both heads fully visible with generous headroom. Their shoulders and seated bodies fill the middle, leaving the lower half visually quiet for an app's gradient and headline overlay. The photo must also crop well into a shallow wide header while retaining both faces. No text, logos, watermark, embedded UI, borders, gradient, or medical procedure. These are fictional people, not depictions of real identifiable individuals.
