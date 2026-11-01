import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/app_images.dart';
import '../../app/design_tokens.dart';

/// Uniform scaling with a protected face region. Narrow/tall slots continue in
/// emerald instead of zooming far enough to cut off a person.
class CareHeroPlacement {
  CareHeroPlacement(Size viewport, Alignment alignment) {
    final photo = AppImages.careHeroPhoto;
    final faces = AppImages.careHeroFaces;
    scale = math.min(
      math.max(viewport.width / photo.width, viewport.height / photo.height),
      math.min(viewport.width / faces.width, viewport.height / faces.height),
    );
    final size = photo.size * scale;
    double offset(
      double available,
      double image,
      double start,
      double end,
      double align,
    ) {
      final lower = math.max(math.min(0, available - image), -start * scale);
      final upper = math.min(
        math.max(0, available - image),
        available - end * scale,
      );
      return ((available - image) * (align + 1) / 2)
          .clamp(lower, math.max(lower, upper))
          .toDouble();
    }

    destination = Rect.fromLTWH(
      offset(viewport.width, size.width, faces.left, faces.right, alignment.x),
      offset(
        viewport.height,
        size.height,
        faces.top,
        faces.bottom,
        alignment.y,
      ),
      size.width,
      size.height,
    );
  }

  late final double scale;
  late final Rect destination;
}

/// One source and one crop for account entry, care screens and the legacy demo.
/// Clipping happens in the widget tree; the supplied image is never rewritten.
class CareHeroImage extends StatelessWidget {
  const CareHeroImage({super.key, this.alignment = Alignment.topCenter});
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final viewport = constraints.biggest;
      if (viewport.isEmpty || !viewport.isFinite) {
        return const ColoredBox(color: CareTokens.deepTeal);
      }
      final placement = CareHeroPlacement(viewport, alignment);
      final photo = placement.destination;
      final fade = math.min(48.0, photo.height * .16);
      return ExcludeSemantics(
        child: ColoredBox(
          color: CareTokens.deepTeal,
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fromRect(
                  rect: photo,
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: SizedBox(
                      width: AppImages.careHeroPhoto.width,
                      height: AppImages.careHeroPhoto.height,
                      child: ClipRect(
                        child: OverflowBox(
                          alignment: Alignment.topLeft,
                          minWidth: AppImages.careHeroSize.width,
                          maxWidth: AppImages.careHeroSize.width,
                          minHeight: AppImages.careHeroSize.height,
                          maxHeight: AppImages.careHeroSize.height,
                          child: Image.asset(
                            AppImages.careHero,
                            width: AppImages.careHeroSize.width,
                            height: AppImages.careHeroSize.height,
                            fit: BoxFit.contain,
                            excludeFromSemantics: true,
                            errorBuilder: (_, _, _) => const ColoredBox(
                              color: CareTokens.deepTeal,
                              child: Center(
                                child: Icon(
                                  Icons.volunteer_activism_outlined,
                                  color: Colors.white,
                                  size: 48,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (photo.bottom < viewport.height - .5)
                  Positioned.fromRect(
                    rect: Rect.fromLTWH(
                      photo.left,
                      photo.bottom - fade,
                      photo.width,
                      fade,
                    ),
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x00064F46), CareTokens.deepTeal],
                        ),
                      ),
                    ),
                  ),
                if (photo.left > .5) ...[
                  Positioned.fromRect(
                    rect: Rect.fromLTWH(
                      photo.left,
                      photo.top,
                      fade,
                      photo.height,
                    ),
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [CareTokens.deepTeal, Color(0x00064F46)],
                        ),
                      ),
                    ),
                  ),
                  Positioned.fromRect(
                    rect: Rect.fromLTWH(
                      photo.right - fade,
                      photo.top,
                      fade,
                      photo.height,
                    ),
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0x00064F46), CareTokens.deepTeal],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}
