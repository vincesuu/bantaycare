import 'package:flutter/material.dart';

import '../../../shared/widgets/care_hero_image.dart';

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
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton.filledTonal(
                tooltip: 'Back to welcome',
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'BantayCare',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, bounds) {
              final large = MediaQuery.textScalerOf(context).scale(14) > 20;
              final title = Text(
                'Care\nconnected.',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontSize: 36, height: 1.04, letterSpacing: -1.2),
              );
              final photo = ClipRRect(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(54),
                  topRight: Radius.circular(24),
                  bottomLeft: Radius.circular(24),
                  bottomRight: Radius.circular(54),
                ),
                child: SizedBox(
                  width: large ? bounds.maxWidth : bounds.maxWidth * .45,
                  height: 148,
                  child: const AuthHeroPhoto(),
                ),
              );
              return large
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [title, const SizedBox(height: 20), photo],
                    )
                  : Row(
                      children: [
                        Expanded(child: title),
                        const SizedBox(width: 12),
                        photo,
                      ],
                    );
            },
          ),
        ],
      ),
    ),
  );
}
