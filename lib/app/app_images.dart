import 'dart:ui';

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
}
