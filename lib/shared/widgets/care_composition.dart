import 'package:flutter/material.dart';

import '../../app/app_images.dart';
import '../../app/design_tokens.dart';
import 'care_glass.dart';
import 'care_photo.dart';

/// Reference-led photo/identity masthead. The caller owns all care data.
class CareMasthead extends StatelessWidget {
  const CareMasthead({
    super.key,
    required this.label,
    required this.title,
    required this.subtitle,
    this.footer,
    this.image = AppImages.careHeroAsset,
  });
  final String label, title, subtitle;
  final Widget? footer;
  final CareHeroAsset image;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('care-masthead'),
    decoration: BoxDecoration(
      color: CareTokens.mint,
      borderRadius: BorderRadius.circular(32),
      border: Border.all(color: CareTokens.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: LayoutBuilder(
            builder: (context, bounds) {
              final large = MediaQuery.textScalerOf(context).scale(14) > 20;
              final identity = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(color: CareTokens.teal, letterSpacing: .6),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    title,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontSize: 26,
                      fontWeight: FontWeight.w600,
                      height: 1.12,
                      letterSpacing: -.8,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: CareTokens.muted),
                  ),
                ],
              );
              Widget photo(double width, double height) => ClipRRect(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(44),
                  topRight: Radius.circular(24),
                  bottomLeft: Radius.circular(24),
                  bottomRight: Radius.circular(44),
                ),
                child: SizedBox(
                  width: width,
                  height: height,
                  child: CarePhoto(image: image),
                ),
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (large) ...[
                    identity,
                    const SizedBox(height: 16),
                    photo(bounds.maxWidth, 140),
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: identity),
                        const SizedBox(width: 12),
                        photo(bounds.maxWidth * .43, 138),
                      ],
                    ),
                ],
              );
            },
          ),
        ),
        if (footer != null)
          CareGlassPanel(padding: 0, radius: 24, child: footer!),
        const SizedBox(height: 4),
      ],
    ),
  );
}

/// Intrinsic-height tiles, two across on the reference's normal phone layout.
/// Enlarged text and narrow phones retain the same reading order in one column.
class CareTileGrid extends StatelessWidget {
  const CareTileGrid({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final columns =
          bounds.maxWidth >= 340 &&
              MediaQuery.textScalerOf(context).scale(14) <= 20
          ? 2
          : 1;
      final width = (bounds.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

/// Three existing destinations, rendered as separate physical controls.
class CareFloatingNavigation extends StatelessWidget {
  const CareFloatingNavigation({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.animationDuration,
  });
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Duration animationDuration;
  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(12) > 18;
    const labels = ['Today', 'Handover', 'Care Circle'];
    const icons = [
      Icons.grid_view_rounded,
      Icons.swap_horiz_rounded,
      Icons.person_outline_rounded,
    ];
    return Row(
      key: const ValueKey('care-navigation'),
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            flex: !large && selectedIndex == i ? 2 : 1,
            child: Semantics(
              button: true,
              selected: selectedIndex == i,
              label: labels[i],
              onTap: () => onDestinationSelected(i),
              child: ExcludeSemantics(
                child: InkWell(
                  key: ValueKey('nav-$i'),
                  onTap: () => onDestinationSelected(i),
                  borderRadius: BorderRadius.circular(40),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: !large && selectedIndex == i
                            ? double.infinity
                            : 56,
                        child: CareGlassPanel(
                          padding: 0,
                          radius: 40,
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 56),
                            padding: EdgeInsets.symmetric(
                              horizontal: selectedIndex == i && !large ? 14 : 0,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(40),
                              border: Border.all(
                                color: selectedIndex == i
                                    ? CareTokens.teal
                                    : CareTokens.border,
                                width: selectedIndex == i ? 2 : 1,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  icons[i],
                                  color: CareTokens.deepTeal,
                                  size: 24,
                                ),
                                if (!large && selectedIndex == i) ...[
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      labels[i],
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: CareTokens.deepTeal,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (large || selectedIndex != i) ...[
                        const SizedBox(height: 4),
                        Text(
                          labels[i],
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// White native form/content sheet, not a modal or a new route.
class CareFormSheet extends StatelessWidget {
  const CareFormSheet({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('care-form-sheet'),
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
    decoration: const BoxDecoration(
      color: CareTokens.surface,
      borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
    ),
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                color: CareTokens.border,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 24),
          child,
        ],
      ),
    ),
  );
}

class CareTransferCallout extends StatelessWidget {
  const CareTransferCallout({
    super.key,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onPressed,
  });
  final String title, subtitle, actionLabel;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => CareGlassPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(subtitle),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: onPressed,
          icon: const Icon(Icons.swap_horiz_rounded),
          label: Text(actionLabel),
        ),
      ],
    ),
  );
}

class CareInboxHeader extends StatelessWidget {
  const CareInboxHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.action,
  });
  final String title, subtitle;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('handover-masthead'),
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: CareTokens.deepTeal,
      borderRadius: BorderRadius.circular(32),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(Icons.swap_horiz_rounded, color: Colors.white, size: 30),
        const SizedBox(height: 20),
        Semantics(
          header: true,
          child: Text(
            title,
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(color: Colors.white, fontSize: 36),
          ),
        ),
        const SizedBox(height: 8),
        Text(subtitle, style: const TextStyle(color: Colors.white)),
        if (action != null) ...[
          const SizedBox(height: 20),
          Theme(
            data: Theme.of(context).copyWith(
              filledButtonTheme: FilledButtonThemeData(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: CareTokens.deepTeal,
                  minimumSize: const Size(48, 48),
                ),
              ),
            ),
            child: action!,
          ),
        ],
      ],
    ),
  );
}
