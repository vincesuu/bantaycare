import 'package:flutter/material.dart';

/// Shared colors, spacing, shapes and motion for the local care app.
abstract final class CareTokens {
  static const background = Color(0xFFF2F7F9);
  static const ink = Color(0xFF19332F);
  static const teal = Color(0xFF007563);
  static const deepTeal = Color(0xFF064F46);
  static const navy = ink;
  static const mint = Color(0xFFDFF3ED);
  static const surface = Colors.white;
  static const muted = Color(0xFF546963);
  static const border = Color(0xFFD5E7E3);
  static const snapshot = Color(0xFFEDF2F5);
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
  static const radius = 16.0;
  static const touchTarget = 48.0;
  static const fast = Duration(milliseconds: 180);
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
