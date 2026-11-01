import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design_tokens.dart';
import 'widgets/auth_hero.dart';

/// Account entry only; never opens or seeds the isolated legacy demo store.
class AuthWelcomePage extends StatelessWidget {
  const AuthWelcomePage({
    super.key,
    required this.onGetStarted,
    required this.onLogIn,
  });

  final VoidCallback onGetStarted;
  final VoidCallback onLogIn;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: CareTokens.teal,
      body: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: constraints.maxHeight,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        const AuthHeroPhoto(),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                Color(0x00064F46),
                                Color(0xF5064F46),
                                CareTokens.teal,
                              ],
                              // On a short landscape viewport, keep the fade
                              // below the faces rather than darkening them.
                              stops: constraints.maxHeight < 500
                                  ? const [0, .6, .83, 1]
                                  : const [0, .3, .57, 1],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            height: math.max(270, constraints.maxHeight * .38),
                          ),
                          const Spacer(),
                          const Text(
                            'BantayCare',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              letterSpacing: .5,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Semantics(
                            header: true,
                            child: Text(
                              'Care together.\nEvery day.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: constraints.maxWidth < 360 ? 30 : 36,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -.8,
                                height: 1.12,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Stay connected to the people\nwho share your care.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 32),
                          FilledButton(
                            key: const ValueKey('welcome-get-started'),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: CareTokens.deepTeal,
                              minimumSize: const Size(48, 52),
                            ),
                            onPressed: onGetStarted,
                            child: const Text('Get started'),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            key: const ValueKey('welcome-log-in'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white),
                              minimumSize: const Size(48, 52),
                            ),
                            onPressed: onLogIn,
                            child: const Text('Log in'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
