import 'package:flutter/material.dart';

import 'care_components.dart';

/// Scoped to the Handover notebook and Care Circle; never changes the app theme.
abstract final class CareNotebookColors {
  static const ivory = Color(0xFFF6F4EC);
  static const washTop = Color(0xFFEEF6F0);
  static const washMiddle = Color(0xFFF6F2E9);
  static const washBottom = Color(0xFFE7F0EB);
  static const alternating = Color(0xFFF0F5EF);
  static const placeholder = Color(0xFF71877E);
  static const helper = Color(0xFF60766D);
  static const disabled = Color(0xFF9AA9A3);
  static const field = Color(0xFFF7F8F2);
  static const paper = Color(0xFFFAF9F3);
  static const forest = Color(0xFF0B5547);
  static const ink = Color(0xFF183B35);
  static const emerald = Color(0xFF16856F);
  static const muted = Color(0xFF50685F);
  static const sage = Color(0xFFE4F1E9);
  static const transfer = Color(0xFFEEF3E9);
  static const tasks = Color(0xFFE3F0F1);
  static const amber = Color(0xFFF6E5B5);
  static const warning = Color(0xFF77551A);
  static const rose = Color(0xFFF7E3E1);
  static const error = Color(0xFF8D3A35);
  static const border = Color(0xFFC9D9D0);
}

class CareNotebookTheme extends StatelessWidget {
  const CareNotebookTheme({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (context.dependOnInheritedWidgetOfExactType<_NotebookThemeMarker>() !=
        null) {
      return child;
    }
    final base = Theme.of(context);
    return Theme(
      data: base.copyWith(
        disabledColor: CareNotebookColors.disabled,
        cardTheme: base.cardTheme.copyWith(
          color: CareNotebookColors.paper,
          surfaceTintColor: Colors.transparent,
        ),
        dialogTheme: base.dialogTheme.copyWith(
          backgroundColor: CareNotebookColors.paper,
        ),
        inputDecorationTheme: base.inputDecorationTheme.copyWith(
          floatingLabelBehavior: FloatingLabelBehavior.always,
          // The requested slate is the field edge; its darker helper variant
          // gives normal-size hint text sufficient contrast on the opaque fill.
          hintStyle: WidgetStateTextStyle.resolveWith(
            (states) => TextStyle(
              color: states.contains(WidgetState.disabled)
                  ? CareNotebookColors.disabled
                  : CareNotebookColors.helper,
              fontSize: 14,
            ),
          ),
          labelStyle: WidgetStateTextStyle.resolveWith(
            (states) => TextStyle(
              color: states.contains(WidgetState.disabled)
                  ? CareNotebookColors.disabled
                  : CareNotebookColors.ink,
              fontSize: 14,
            ),
          ),
          floatingLabelStyle: WidgetStateTextStyle.resolveWith(
            (states) => TextStyle(
              color: states.contains(WidgetState.disabled)
                  ? CareNotebookColors.disabled
                  : states.contains(WidgetState.error)
                  ? CareNotebookColors.error
                  : CareNotebookColors.forest,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          helperStyle: const TextStyle(
            color: CareNotebookColors.helper,
            height: 1.4,
          ),
          errorStyle: const TextStyle(
            color: CareNotebookColors.error,
            height: 1.4,
          ),
          helperMaxLines: 6,
          errorMaxLines: 6,
          hintMaxLines: 4,
          filled: true,
          fillColor: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? CareNotebookColors.alternating
                : CareNotebookColors.field,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: CareNotebookColors.placeholder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(
              color: CareNotebookColors.forest,
              width: 2,
            ),
          ),
          disabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: CareNotebookColors.border),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: CareNotebookColors.error),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(
              color: CareNotebookColors.error,
              width: 2,
            ),
          ),
        ),
        colorScheme: base.colorScheme.copyWith(
          primary: CareNotebookColors.forest,
          onPrimary: Colors.white,
          secondary: CareNotebookColors.emerald,
          surface: CareNotebookColors.paper,
          onSurface: CareNotebookColors.ink,
          error: CareNotebookColors.error,
          errorContainer: CareNotebookColors.rose,
          onErrorContainer: CareNotebookColors.error,
          outline: CareNotebookColors.border,
        ),
        textTheme: base.textTheme
            .apply(
              bodyColor: CareNotebookColors.ink,
              displayColor: CareNotebookColors.forest,
            )
            .copyWith(
              titleLarge: base.textTheme.titleLarge?.copyWith(
                color: CareNotebookColors.forest,
              ),
              titleMedium: base.textTheme.titleMedium?.copyWith(
                color: CareNotebookColors.forest,
              ),
              titleSmall: base.textTheme.titleSmall?.copyWith(
                color: CareNotebookColors.forest,
              ),
            ),
        dividerTheme: base.dividerTheme.copyWith(
          color: CareNotebookColors.border,
        ),
        iconTheme: base.iconTheme.copyWith(color: CareNotebookColors.forest),
        filledButtonTheme: FilledButtonThemeData(
          style: base.filledButtonTheme.style?.copyWith(
            backgroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? base.disabledColor.withValues(alpha: .12)
                  : CareNotebookColors.forest,
            ),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? base.disabledColor
                  : Colors.white,
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: base.textButtonTheme.style?.copyWith(
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? base.disabledColor
                  : CareNotebookColors.forest,
            ),
          ),
        ),
      ),
      child: _NotebookThemeMarker(child: child),
    );
  }
}

class _NotebookThemeMarker extends InheritedWidget {
  const _NotebookThemeMarker({required super.child});
  @override
  bool updateShouldNotify(_NotebookThemeMarker oldWidget) => false;
}

class CareNotebookTint extends StatelessWidget {
  const CareNotebookTint({
    super.key,
    required this.color,
    required this.child,
    this.padding = 12,
  });
  final Color color;
  final Widget child;
  final double padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(padding),
    decoration: BoxDecoration(
      color: color,
      border: Border.all(color: CareNotebookColors.border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );
}

class CareNotebookIcon extends StatelessWidget {
  const CareNotebookIcon(
    this.icon, {
    super.key,
    this.color = CareNotebookColors.forest,
    this.background = CareNotebookColors.sage,
  });
  final IconData icon;
  final Color color;
  final Color background;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, size: 17, color: color),
    ),
  );
}

class CareNotebookAvatar extends StatelessWidget {
  const CareNotebookAvatar({super.key, required this.name, this.size = 32});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(2),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(
        color: CareNotebookColors.emerald.withValues(alpha: .4),
      ),
    ),
    child: InitialsAvatar(name: name, size: size),
  );
}

class CareNotebookStatus extends StatelessWidget {
  const CareNotebookStatus({
    super.key,
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    this.iconColor,
  });
  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final Color? iconColor;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(8),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final symbol = ExcludeSemantics(
          child: Icon(icon, size: 18, color: iconColor ?? foreground),
        );
        final text = Text(
          label,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: foreground, fontSize: 13),
        );
        if (constraints.maxWidth < 260 &&
            MediaQuery.textScalerOf(context).scale(13) > 20) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [symbol, const SizedBox(height: 6), text],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(top: 2), child: symbol),
            const SizedBox(width: 8),
            Expanded(child: text),
          ],
        );
      },
    ),
  );
}
