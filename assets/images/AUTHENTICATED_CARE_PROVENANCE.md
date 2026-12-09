# Authenticated care photo — replaceable demo asset

- File: `authenticated_care_demo.jpg`.
- Supplied by the user as `images.jpg` on 9 December 2026.
- Bundled byte-for-byte, without image editing or recompression.
- Dimensions: 701 × 437 pixels.
- SHA-256: `0bfbcde1d40dfbd843302d215e3f967e92ca4b67c0b888876da3c1478148a6e2`.
- Photographer, original source URL, license, redistribution permission and model-release evidence were not supplied or verified. **A usable distribution license has not been established. Treat this as a replaceable demo asset.** Replace it with a permitted image or record permission before production distribution. No license from another bundled image applies to it.

Only authenticated Handover and Care Circle/patient profile use this source, through `AppImages.authenticatedCareHero`. Welcome, login, signup, confirmation, recovery, reset and the local demo keep their existing source. Authenticated Today uses its separate [patient header photo](TODAY_PATIENT_PROVENANCE.md). The people pictured are an illustrative care scene; patient/account identity still uses the actual name and initials. No patient data or photo upload feature is introduced.

The source rectangle and protected bounds around both heads live with the path in `AppImages`. The existing `CareHeroImage` proportional scaling, alignment, face protection, emerald continuation, clipping, decorative-image semantics and error fallback are reused. Handover retains its original slot dimensions and rounded clipping. Care Circle retains the initials-based patient identity and adds a 140dp, rounded care-photo banner above it.

To replace this image later, update only the `authenticatedCareHero` path, source size, photo window and protected face bounds, then verify both scoped screens. Do not change `careHero`, `authHero` or `caregivingPhoto` to replace just this authenticated photo.
