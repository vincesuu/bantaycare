import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../models/care_models.dart';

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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
    this.padding = CareTokens.inset,
  });
  final Widget child;
  final Color? color;
  final double padding;

  @override
  Widget build(BuildContext context) => Card(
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
                    style: Theme.of(context).textTheme.titleMedium,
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
          Text(patient.about),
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
  });
  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => CarePanel(
    color: CareTokens.mint,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: CareTokens.navy, size: 28),
        const SizedBox(height: CareTokens.medium),
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: CareTokens.small),
        Text(message),
      ],
    ),
  );
}
