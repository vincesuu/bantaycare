import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_photo.dart';

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, required this.session});
  final CareState session;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: CareTokens.deepTeal),
        LayoutBuilder(
          builder: (context, constraints) => Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: constraints.maxWidth,
              height: constraints.maxHeight * .56,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Padding(
                    // Reserve the existing logo's area without moving the logo
                    // or changing this hero frame's height.
                    padding: EdgeInsets.only(
                      top: math.min(
                        constraints.maxHeight * .56 * .6,
                        MediaQuery.paddingOf(context).top +
                            28 +
                            math.max(
                              24,
                              MediaQuery.textScalerOf(context).scale(18) * 1.2,
                            ) +
                            28,
                      ),
                    ),
                    child: const CarePhoto(alignment: Alignment(-.25, 1)),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [.55, 1],
                        colors: [Colors.transparent, CareTokens.deepTeal],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, .15, .34, .64, 1],
              colors: [
                Color(0xB3064F46),
                Color(0x22064F46),
                Color(0x11064F46),
                Color(0xF0064F46),
                Color(0xFF007563),
              ],
            ),
          ),
        ),
        SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: CareTokens.deepTeal,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: const Row(
                            children: [
                              Icon(
                                Icons.health_and_safety_outlined,
                                color: Colors.white,
                                size: 24,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'BantayCare',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        const SizedBox(height: 240),
                        Semantics(
                          header: true,
                          child: Text(
                            'Care together.\nEvery day.',
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(
                                  color: Colors.white,
                                  fontSize: 36,
                                  height: 1.12,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'A shared plan for the people you care for.',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Explore with fictional demo data. Your changes stay on this device.',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 24),
                        if (session.saveError != null) ...[
                          Semantics(
                            liveRegion: true,
                            child: const Text(
                              'Could not save your welcome preference. Please try Get started again.',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        FilledButton(
                          key: const ValueKey('get-started'),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: CareTokens.deepTeal,
                            disabledBackgroundColor: CareTokens.mint,
                            disabledForegroundColor: CareTokens.deepTeal,
                          ),
                          onPressed: session.isCompletingOnboarding
                              ? null
                              : session.completeOnboarding,
                          child: Text(
                            session.isCompletingOnboarding
                                ? 'Saving…'
                                : 'Get started',
                          ),
                        ),
                        // Keep the existing footer's breathing room so reset
                        // feedback cannot cover the primary action.
                        const SizedBox(height: 48),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
