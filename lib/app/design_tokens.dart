import 'package:flutter/material.dart';

/// Shared colors, spacing, shapes and motion for the local care app.
abstract final class CareTokens {
  static const background = Color(0xFFEEF5F1);
  static const ink = Color(0xFF153E38);
  static const teal = Color(0xFF087362);
  static const deepTeal = Color(0xFF08695D);
  static const navy = ink;
  static const mint = Color(0xFFE3F3EC);
  static const surface = Colors.white;
  static const muted = Color(0xFF526D65);
  static const border = Color(0xFFD2DFD7);
  static const inputBorder = Color(0xFF738B80);
  static const snapshot = Color(0xFFF0F4EF);
  static const success = Color(0xFF165A3E);
  static const successSurface = Color(0xFFE4F4EA);
  static const warning = Color(0xFF744B00);
  static const warningSurface = Color(0xFFFFF0CB);
  static const error = Color(0xFF992A25);
  static const errorSurface = Color(0xFFFDE7E5);

  static const small = 8.0;
  static const medium = 12.0;
  static const large = 16.0;
  static const inset = 16.0;
  static const section = 20.0;
  static const radius = 24.0;
  static const fieldRadius = 16.0;
  static const heroRadius = 32.0;
  static const touchTarget = 48.0;
  static const fast = Duration(milliseconds: 160);

  static const glassRadius = 28.0;
  static const glassBlur = 16.0;
  static const maxGlassBlurHeight = 360.0;
  static const glassTop = Color(0xE6FFFFFF);
  static const glassBottom = Color(0xCFFFFFFF);
  static const glassTintOpacity = .86;
  static const glassBorder = Color(0xE6FFFFFF);
  static const emeraldWash = Color(0xFFC1E4D8);
  static const mintWash = Color(0xFFE7EEDB);
  static const glassShadow = Color(0x0A0A463B);
}

abstract final class CareMotion {
  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context);

  static Duration duration(BuildContext context) =>
      reduced(context) ? Duration.zero : CareTokens.fast;
}

class CarePageTransitions extends PageTransitionsBuilder {
  const CarePageTransitions({this.reducedMotion = false});
  final bool reducedMotion;

  @override
  Duration get transitionDuration =>
      reducedMotion ? Duration.zero : CareTokens.fast;
  @override
  Duration get reverseTransitionDuration => transitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (reducedMotion || CareMotion.reduced(context)) return child;
    return FadeTransition(
      opacity: animation.drive(CurveTween(curve: Curves.easeOutCubic)),
      child: child,
    );
  }
}
