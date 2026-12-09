import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/app_images.dart';
import '../../app/design_tokens.dart';

/// Uniform scaling with a protected face region. Narrow/tall slots continue in
/// emerald instead of zooming far enough to cut off a person.
class CareHeroPlacement {
  CareHeroPlacement(
    Size viewport,
    Alignment alignment, {
    CareHeroAsset image = AppImages.careHeroAsset,
  }) {
    final photo = image.photo;
    final faces = image.faces;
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

/// The default source stays with account entry and the legacy demo.
/// Clipping happens in the widget tree; the supplied image is never rewritten.
class CareHeroImage extends StatelessWidget {
  const CareHeroImage({
    super.key,
    this.alignment = Alignment.topCenter,
    this.image = AppImages.careHeroAsset,
  });
  final Alignment alignment;
  final CareHeroAsset image;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final viewport = constraints.biggest;
      if (viewport.isEmpty || !viewport.isFinite) {
        return const ColoredBox(color: CareTokens.deepTeal);
      }
      final placement = CareHeroPlacement(viewport, alignment, image: image);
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
                      width: image.photo.width,
                      height: image.photo.height,
                      child: ClipRect(
                        child: OverflowBox(
                          alignment: Alignment.topLeft,
                          minWidth: image.size.width,
                          maxWidth: image.size.width,
                          minHeight: image.size.height,
                          maxHeight: image.size.height,
                          child: Image.asset(
                            image.path,
                            width: image.size.width,
                            height: image.size.height,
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
