import 'package:flutter/material.dart';

import '../../../app/app_images.dart';
import '../../../app/design_tokens.dart';

/// Decorative, fictional people. Cropping stays in Flutter so the source is
/// replaceable without modifying the original image.
class AuthHeroPhoto extends StatelessWidget {
  const AuthHeroPhoto({super.key});

  @override
  Widget build(BuildContext context) => Image.asset(
    AppImages.authHero,
    fit: BoxFit.cover,
    alignment: Alignment.topCenter,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => const ColoredBox(
      color: CareTokens.mint,
      child: Center(
        child: Icon(
          Icons.volunteer_activism_outlined,
          size: 56,
          color: CareTokens.deepTeal,
        ),
      ),
    ),
  );
}

class AuthPhotoHeader extends StatelessWidget {
  const AuthPhotoHeader({super.key, required this.onBack});
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
    child: LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        height: (constraints.maxWidth * .6).clamp(200, 340),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const AuthHeroPhoto(),
            Align(
              alignment: Alignment.topLeft,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: IconButton.filledTonal(
                    tooltip: 'Back to welcome',
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: CareTokens.deepTeal,
                    ),
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
