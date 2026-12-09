import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'care_hero_image.dart';
import '../../app/app_images.dart';
import '../../app/design_tokens.dart';

/// Shared care hero; account/profile identities remain independent of the photo.
class CarePhoto extends StatelessWidget {
  const CarePhoto({
    super.key,
    this.alignment = const Alignment(0, -.6),
    this.image = AppImages.careHeroAsset,
  });
  final Alignment alignment;
  final CareHeroAsset image;
  @override
  Widget build(BuildContext context) =>
      CareHeroImage(alignment: alignment, image: image);
}

class CarePhotoBanner extends StatelessWidget {
  const CarePhotoBanner({
    super.key,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onPressed,
  });
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final label = TextPainter(
        text: TextSpan(
          text: actionLabel,
          style: Theme.of(context).textTheme.labelLarge,
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final photoWidth = math.max(
        48.0,
        math.min(
          constraints.maxWidth * .62,
          constraints.maxWidth - label.width - 54,
        ),
      );
      label.dispose();
      // At large text, the first heading line leaves more usable space than
      // the action row. Use that space so the photo never becomes a tiny crop.
      final heading = TextPainter(
        text: TextSpan(
          text: title,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: math.max(0, constraints.maxWidth - 32));
      final lines = heading.computeLineMetrics();
      final firstLineRoom = lines.isEmpty
          ? 0.0
          : constraints.maxWidth - lines.first.width - 28;
      final besideHeading =
          firstLineRoom >= 140 &&
          MediaQuery.textScalerOf(context).scale(20) >= 30;
      final imageWidth = besideHeading
          ? math.min(firstLineRoom, constraints.maxWidth * .62)
          : photoWidth;
      final imageHeight = besideHeading
          ? math.min(64.0, lines.first.height - 8)
          : 64.0;
      heading.dispose();
      return ClipRRect(
        borderRadius: BorderRadius.circular(CareTokens.radius),
        child: Stack(
          children: [
            const Positioned.fill(
              child: ColoredBox(color: CareTokens.deepTeal),
            ),
            // The original text/action layout is unchanged. Both heads occupy the
            // spare area beside the heading/action, with no obscuring overlay.
            PositionedDirectional(
              end: 0,
              top: besideHeading ? 16 : null,
              bottom: besideHeading ? null : 0,
              width: imageWidth,
              height: imageHeight,
              child: const CarePhoto(alignment: Alignment.topCenter),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: onPressed,
                      icon: const Icon(Icons.arrow_forward, size: 18),
                      label: Text(actionLabel),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
