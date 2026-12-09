import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design_tokens.dart';
import '../../shared/widgets/care_glass.dart';
import '../../shared/widgets/care_composition.dart';
import 'widgets/auth_hero.dart';

/// Account entry only; never opens or seeds the isolated legacy demo store.
class AuthWelcomePage extends StatelessWidget {
  const AuthWelcomePage({
    super.key,
    required this.onGetStarted,
    required this.onLogIn,
  });
  final VoidCallback onGetStarted, onLogIn;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.dark,
    child: CareBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        bottomNavigationBar: SafeArea(
          top: false,
          child: CareFormSheet(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const CareGlassPanel(
                  padding: 14,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lock_outline,
                        size: 18,
                        color: CareTokens.deepTeal,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Private care circles, shared by invitation.',
                          style: TextStyle(color: CareTokens.deepTeal),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  key: const ValueKey('welcome-get-started'),
                  onPressed: onGetStarted,
                  child: const Text('Get started'),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  key: const ValueKey('welcome-log-in'),
                  onPressed: onLogIn,
                  child: const Text('Log in'),
                ),
              ],
            ),
          ),
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewport) => SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 520,
                    minHeight: viewport.maxHeight,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: const BoxDecoration(
                                color: CareTokens.deepTeal,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.health_and_safety_outlined,
                                size: 22,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'BantayCare',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        const SizedBox(height: 28),
                        Semantics(
                          header: true,
                          child: Text(
                            'Care together.\nEvery day.',
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(
                                  fontSize: viewport.maxWidth < 360 ? 32 : 38,
                                  height: 1.12,
                                  letterSpacing: -1.2,
                                ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Stay connected to the people who share your care.',
                          style: TextStyle(
                            color: CareTokens.muted,
                            fontSize: 16,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 24),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            CareTokens.heroRadius,
                          ),
                          child: SizedBox(
                            height: (viewport.maxWidth * .52).clamp(150, 260),
                            child: const AuthHeroPhoto(),
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
