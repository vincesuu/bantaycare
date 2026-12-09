import 'package:flutter/material.dart';

import 'care_components.dart';
import 'care_notebook_palette.dart';
import 'care_notebook_backdrop.dart';

/// Reading surfaces for the shift inbox and circle directory; no care state.
class CareNotebookPage extends StatelessWidget {
  const CareNotebookPage({
    super.key,
    required this.children,
    this.sheet = false,
  });
  final List<Widget> children;
  final bool sheet;

  @override
  Widget build(BuildContext context) => CareNotebookTheme(
    child: CareNotebookBackdrop(
      child: FocusTraversalGroup(
        policy: ReadingOrderTraversalPolicy(),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  sheet
                      ? 0
                      : MediaQuery.sizeOf(context).width < 360
                      ? 16
                      : 20,
                  sheet ? 12 : 20,
                  sheet
                      ? 0
                      : MediaQuery.sizeOf(context).width < 360
                      ? 16
                      : 20,
                  32,
                ),
                child: sheet
                    ? CareNotebookSurface(
                        padding: MediaQuery.sizeOf(context).width < 360
                            ? 16
                            : 20,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: children,
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class CareNotebookSurface extends StatelessWidget {
  const CareNotebookSurface({
    super.key,
    required this.child,
    this.padding = 16,
    this.color = CareNotebookColors.paper,
  });
  final Widget child;
  final double padding;
  final Color color;

  @override
  Widget build(BuildContext context) => CareNotebookTheme(
    child: Material(
      color: color,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: CareNotebookColors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: EdgeInsets.all(padding), child: child),
    ),
  );
}

class CareNotebookSection extends StatelessWidget {
  const CareNotebookSection(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: const TextStyle(color: CareNotebookColors.muted),
          ),
        ],
      ],
    ),
  );
}

/// The patient model has no personal photo field, so identity uses initials.
class CareNotebookIdentity extends StatelessWidget {
  const CareNotebookIdentity({
    super.key,
    required this.name,
    required this.contextLabel,
    required this.summary,
  });
  final String name;
  final String contextLabel;
  final String summary;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 24),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CareNotebookAvatar(name: name, size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('PATIENT', style: Theme.of(context).textTheme.labelMedium),
                const SizedBox(height: 4),
                Semantics(
                  header: true,
                  child: Text(
                    name,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      Text(contextLabel, style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: 8),
      Text(
        summary,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.5),
      ),
      const SizedBox(height: 24),
      const Divider(height: 1),
    ],
  );
}

class CareNotebookAction extends StatelessWidget {
  const CareNotebookAction({
    super.key,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.destructive = false,
  });
  final String label;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool destructive;
  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    enabled: onTap != null,
    minTileHeight: 56,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    title: Text(
      label,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: destructive && onTap != null ? CareNotebookColors.error : null,
      ),
    ),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: const Icon(
      Icons.chevron_right,
      size: 18,
      color: CareNotebookColors.emerald,
    ),
  );
}

class CareNotebookActions extends StatelessWidget {
  const CareNotebookActions({
    super.key,
    required this.children,
    this.color = CareNotebookColors.paper,
  });
  final List<Widget> children;
  final Color color;
  @override
  Widget build(BuildContext context) => CareNotebookSurface(
    padding: 0,
    color: color,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
          children[i],
        ],
      ],
    ),
  );
}

/// The same live feedback and messages with this notebook's semantic colors.
class CareNotebookFeedback extends StatelessWidget {
  const CareNotebookFeedback(
    this.message, {
    super.key,
    this.tone = CareTone.error,
  });
  final String message;
  final CareTone tone;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: CareNotebookTint(
        color: tone == CareTone.error
            ? CareNotebookColors.rose
            : tone == CareTone.warning
            ? CareNotebookColors.amber
            : tone == CareTone.success
            ? CareNotebookColors.sage
            : CareNotebookColors.tasks,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Icon(
                Icons.info_outline,
                size: 20,
                color: tone == CareTone.error
                    ? CareNotebookColors.error
                    : CareNotebookColors.forest,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: tone == CareTone.error
                      ? CareNotebookColors.error
                      : CareNotebookColors.forest,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
