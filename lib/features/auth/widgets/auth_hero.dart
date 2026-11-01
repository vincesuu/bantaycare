import 'package:flutter/material.dart';

import '../../../shared/widgets/care_hero_image.dart';
import '../../../app/design_tokens.dart';

/// Decorative care image. The shared crop preserves both faces and keeps the
/// supplied source unchanged. See assets/images/README.md for provenance.
class AuthHeroPhoto extends StatelessWidget {
  const AuthHeroPhoto({super.key});

  @override
  Widget build(BuildContext context) => const CareHeroImage();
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
