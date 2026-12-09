import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../models/care_models.dart';
import 'care_glass.dart';

enum CareTone { neutral, info, success, warning, error }

class CarePageHeader extends StatelessWidget {
  const CarePageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.action,
  });
  final String title;
  final String subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 12,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          ?action,
        ],
      ),
      const SizedBox(height: 4),
      Text(
        subtitle,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: CareTokens.muted),
      ),
    ],
  );
}

extension CareToneColors on CareTone {
  Color get foreground => switch (this) {
    CareTone.success => CareTokens.success,
    CareTone.warning => CareTokens.warning,
    CareTone.error => CareTokens.error,
    CareTone.neutral || CareTone.info => CareTokens.navy,
  };
  Color get background => switch (this) {
    CareTone.success => CareTokens.successSurface,
    CareTone.warning => CareTokens.warningSurface,
    CareTone.error => CareTokens.errorSurface,
    CareTone.info => CareTokens.mint,
    CareTone.neutral => CareTokens.snapshot,
  };
}

class CareStatusChip extends StatelessWidget {
  const CareStatusChip({
    super.key,
    required this.label,
    this.tone = CareTone.neutral,
    this.icon,
  });
  final String label;
  final CareTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: tone.background,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: tone.foreground),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: tone.foreground),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class CarePanel extends StatelessWidget {
  const CarePanel({
    super.key,
    required this.child,
    this.color,
    this.padding = CareTokens.section,
    this.glass = false,
  });
  final Widget child;
  final Color? color;
  final double padding;
  final bool glass;

  @override
  Widget build(BuildContext context) => glass
      ? CareGlassPanel(tint: color, padding: padding, child: child)
      : Card(
          clipBehavior: Clip.antiAlias,
          color: color,
          child: Padding(padding: EdgeInsets.all(padding), child: child),
        );
}

class CareHeading extends StatelessWidget {
  const CareHeading(this.title, {super.key, this.subtitle, this.icon});
  final String title;
  final String? subtitle;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon != null) ...[
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Icon(icon, size: 24),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
          ],
        ),
      ),
      if (subtitle != null) ...[
        const SizedBox(height: 4),
        Text(
          subtitle!,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: CareTokens.muted),
        ),
      ],
    ],
  );
}

class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({super.key, required this.name, this.size = 48});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    final initials = words.isEmpty
        ? ''
        : '${words.first.characters.first}${words.length > 1 ? words.last.characters.first : ''}'
              .toUpperCase();
    // The adjacent full name supplies the accessible identity.
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: CareTokens.mint,
          shape: BoxShape.circle,
        ),
        child: Text(
          initials,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: size * .34,
            fontWeight: FontWeight.w800,
            color: CareTokens.navy,
          ),
        ),
      ),
    );
  }
}

class PatientSummary extends StatelessWidget {
  const PatientSummary({
    super.key,
    required this.patient,
    this.compact = false,
    this.isDemo = true,
  });
  final Patient patient;
  final bool compact;
  final bool isDemo;

  @override
  Widget build(BuildContext context) => CarePanel(
    glass: true,
    padding: compact ? CareTokens.large : CareTokens.inset,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            InitialsAvatar(name: patient.name),
            const SizedBox(width: CareTokens.medium),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    patient.name,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text(
                    compact || !isDemo
                        ? 'Shared patient care'
                        : 'Fictional demo patient',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: CareTokens.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (!compact) ...[
          const SizedBox(height: CareTokens.large),
          Text(
            patient.about.isEmpty
                ? 'No patient summary added yet.'
                : patient.about,
          ),
        ],
      ],
    ),
  );
}

class CareEmptyState extends StatelessWidget {
  const CareEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.check_circle_outline,
    this.action,
  });
  final String title;
  final String message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => CarePanel(
    color: CareTokens.mint,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Icon(icon, color: CareTokens.navy, size: 28)),
        const SizedBox(height: CareTokens.medium),
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        const SizedBox(height: CareTokens.small),
        Text(message),
        if (action != null) ...[
          const SizedBox(height: CareTokens.medium),
          action!,
        ],
      ],
    ),
  );
}

/// Readable, announced feedback that does not rely on color alone.
class CareFeedback extends StatelessWidget {
  const CareFeedback(this.message, {super.key, this.tone = CareTone.error});
  final String message;
  final CareTone tone;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      margin: const EdgeInsets.symmetric(vertical: CareTokens.small),
      padding: const EdgeInsets.all(CareTokens.medium),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Icon(
              tone == CareTone.success
                  ? Icons.check_circle_outline
                  : Icons.info_outline,
              color: tone.foreground,
              size: 20,
            ),
          ),
          const SizedBox(width: CareTokens.small),
          Expanded(
            child: Text(message, style: TextStyle(color: tone.foreground)),
          ),
        ],
      ),
    ),
  );
}

class CareLoading extends StatelessWidget {
  const CareLoading(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: label,
    child: ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: CareTokens.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label),
            const SizedBox(height: CareTokens.small),
            LinearProgressIndicator(
              value: CareMotion.reduced(context) ? .5 : null,
            ),
          ],
        ),
      ),
    ),
  );
}

/// Aligned navigation/settings control. Disabled rows keep their access state.
class CareActionRow extends StatelessWidget {
  const CareActionRow({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.subtitle,
    this.destructive = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final String? subtitle;
  final bool destructive;
  @override
  Widget build(BuildContext context) {
    final color = destructive ? CareTokens.error : CareTokens.teal;
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: ListTile(
        enabled: onTap != null,
        onTap: onTap,
        minTileHeight: 56,
        minLeadingWidth: 32,
        horizontalTitleGap: 12,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: destructive ? CareTokens.errorSurface : CareTokens.mint,
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: 20,
            color: onTap == null ? Theme.of(context).disabledColor : color,
          ),
        ),
        title: Text(
          label,
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(color: destructive && onTap != null ? color : null),
        ),
        subtitle: subtitle == null ? null : Text(subtitle!),
        trailing: const Icon(Icons.chevron_right, size: 18),
      ),
    );
  }
}

class CareActionGroup extends StatelessWidget {
  const CareActionGroup({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => CarePanel(
    padding: 0,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Divider(),
            ),
          children[i],
        ],
      ],
    ),
  );
}

/// The one prominent care item on a page. All data and actions come from the
/// caller; this surface never decides which task is next or who may act.
class CareFeature extends StatelessWidget {
  const CareFeature({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.footer,
  });
  final String eyebrow, title, subtitle;
  final String? footer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: CareTokens.deepTeal,
    borderRadius: BorderRadius.circular(CareTokens.heroRadius),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(CareTokens.heroRadius),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    eyebrow,
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: Colors.white),
                  ),
                ),
                const SizedBox(width: 12),
                const Icon(
                  Icons.arrow_outward_rounded,
                  size: 22,
                  color: Colors.white,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: Colors.white, fontSize: 20, height: 1.25),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: const TextStyle(
                color: Colors.white,
                height: 1.5,
                fontSize: 12,
              ),
            ),
            if (footer != null) ...[
              const SizedBox(height: 16),
              const Divider(color: Color(0x66FFFFFF)),
              const SizedBox(height: 12),
              Text(footer!, style: const TextStyle(color: Colors.white)),
            ],
          ],
        ),
      ),
    ),
  );
}

class CareDetailRow extends StatelessWidget {
  const CareDetailRow({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
  });
  final String label, value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: const BoxDecoration(
            color: CareTokens.mint,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 18, color: CareTokens.deepTeal),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: CareTokens.muted),
              ),
              const SizedBox(height: 3),
              Text(value, style: Theme.of(context).textTheme.titleSmall),
            ],
          ),
        ),
      ],
    ),
  );
}
