import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import 'care_transparency.dart';

/// A single static wash behind a screen, never a full-screen blur.
class CareBackdrop extends StatelessWidget {
  const CareBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // An embedded CarePage reuses its shell's backdrop instead of repainting it.
    if (context.dependOnInheritedWidgetOfExactType<_BackdropScope>() != null) {
      return child;
    }
    return _BackdropScope(
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: CareTransparency.opaqueOf(context)
                    ? const ColoredBox(color: CareTokens.background)
                    : CustomPaint(painter: _WashPainter()),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _BackdropScope extends InheritedWidget {
  const _BackdropScope({required super.child});
  @override
  bool updateShouldNotify(_BackdropScope oldWidget) => false;
}

class _WashPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = CareTokens.background);
    void wash(Alignment alignment, double radius, Color color) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: alignment,
            radius: radius,
            colors: [color, color.withValues(alpha: 0)],
          ).createShader(rect),
      );
    }

    wash(const Alignment(1.05, -.85), .85, CareTokens.emeraldWash);
    wash(const Alignment(-1.1, .25), .7, CareTokens.mintWash);
    wash(const Alignment(.8, 1.1), .65, const Color(0x55C1E4D8));
  }

  @override
  bool shouldRepaint(_WashPainter oldDelegate) => false;
}

/// Clipped, bounded backdrop blur. Child text/ink is painted after the frost.
/// Nested panels become opaque so blur layers never stack within one another.
class CareGlassPanel extends StatelessWidget {
  const CareGlassPanel({
    super.key,
    required this.child,
    this.padding = CareTokens.inset,
    this.radius = CareTokens.glassRadius,
    this.tint,
  });
  final Widget child;
  final double padding;
  final double radius;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final nested =
        context.dependOnInheritedWidgetOfExactType<_GlassScope>() != null;
    final opaque = nested || CareTransparency.opaqueOf(context);
    final shape = BorderRadius.circular(radius);
    final fill = tint ?? Colors.white;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: opaque
            ? null
            : const [
                BoxShadow(
                  color: CareTokens.glassShadow,
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: Stack(
          children: [
            if (!opaque)
              Positioned.fill(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxHeight: CareTokens.maxGlassBlurHeight,
                    ),
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(
                        sigmaX: CareTokens.glassBlur,
                        sigmaY: CareTokens.glassBlur,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: opaque ? fill.withValues(alpha: 1) : null,
                  gradient: opaque
                      ? null
                      : LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: tint == null
                              ? const [
                                  CareTokens.glassTop,
                                  CareTokens.glassBottom,
                                ]
                              : [
                                  fill.withValues(
                                    alpha: CareTokens.glassTintOpacity,
                                  ),
                                  CareTokens.glassBottom,
                                ],
                        ),
                  borderRadius: shape,
                  border: Border.all(
                    color: opaque ? CareTokens.border : CareTokens.glassBorder,
                  ),
                ),
              ),
            ),
            _GlassScope(
              child: Material(
                type: MaterialType.transparency,
                child: Padding(padding: EdgeInsets.all(padding), child: child),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlassScope extends InheritedWidget {
  const _GlassScope({required super.child});
  @override
  bool updateShouldNotify(_GlassScope oldWidget) => false;
}
