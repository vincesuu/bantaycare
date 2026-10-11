import 'package:flutter/material.dart';

import '../../app/app_images.dart';
import '../../app/design_tokens.dart';

/// Illustrative local stock photography; never used as a demo profile portrait.
class CarePhoto extends StatelessWidget {
  const CarePhoto({super.key, this.alignment = const Alignment(0, -.6)});
  final Alignment alignment;
  @override
  Widget build(BuildContext context) => Image.asset(
    AppImages.caregivingPhoto,
    fit: BoxFit.cover,
    alignment: alignment,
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
  );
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
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(CareTokens.radius),
    child: Stack(
      children: [
        const Positioned.fill(child: CarePhoto()),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0xFF064F46),
                  Color(0xDD064F46),
                  Color(0xCC064F46),
                ],
                stops: [0, .55, 1],
              ),
            ),
          ),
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
              const Text(
                'Illustrative stock photo · ${AppImages.caregivingPhotoCredit}',
                style: TextStyle(color: Colors.white, fontSize: 10),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
