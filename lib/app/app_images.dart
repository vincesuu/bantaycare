import 'dart:ui';

/// A bundled photo and its source-pixel display bounds.
class CareHeroAsset {
  const CareHeroAsset({
    required this.path,
    required this.size,
    required this.photo,
    required this.faces,
  });

  final String path;
  final Size size;
  final Rect photo;
  final Rect faces;
}

/// Locally bundled images and display crops.
/// See assets/images/README.md for replacement and licensing instructions.
abstract final class AppImages {
  static const careHero = 'assets/images/care_hero.webp';
  static const careHeroSize = Size(477, 280);
  // The original file stays intact. Its bottom attribution strip is outside
  // this display window; source/licensing information stays in the asset docs.
  static const careHeroPhoto = Rect.fromLTWH(0, 0, 477, 260);
  // Both heads plus breathing room, measured in original image pixels.
  static const careHeroFaces = Rect.fromLTRB(112, 42, 420, 194);

  static const caregivingPhoto = careHero;
  static const authHero = careHero;

  static const careHeroAsset = CareHeroAsset(
    path: careHero,
    size: careHeroSize,
    photo: careHeroPhoto,
    faces: careHeroFaces,
  );

  // User-supplied, replaceable demo photo. License not supplied or verified.
  // Only authenticated Handover and Care Circle opt into this source.
  static const authenticatedCareHero = CareHeroAsset(
    path: 'assets/images/authenticated_care_demo.jpg',
    size: Size(701, 437),
    photo: Rect.fromLTWH(0, 0, 701, 437),
    faces: Rect.fromLTRB(198, 8, 590, 280),
  );

  // User-supplied, replaceable demo portrait; authenticated Today header only.
  static const todayPatientHero = CareHeroAsset(
    path: 'assets/images/today_patient_demo.jpg',
    size: Size(1224, 1632),
    photo: Rect.fromLTWH(0, 0, 1224, 1632),
    faces: Rect.fromLTRB(300, 480, 820, 1240),
  );
}
