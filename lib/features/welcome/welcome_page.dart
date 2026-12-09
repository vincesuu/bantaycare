import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_composition.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_photo.dart';

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, required this.session});
  final CareState session;
  @override
  Widget build(BuildContext context) => Scaffold(
    bottomNavigationBar: SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: FilledButton(
        key: const ValueKey('get-started'),
        onPressed: session.isCompletingOnboarding
            ? null
            : session.completeOnboarding,
        child: Text(session.isCompletingOnboarding ? 'Saving…' : 'Get started'),
      ),
    ),
    body: SafeArea(
      child: CarePage(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                const Icon(
                  Icons.health_and_safety_outlined,
                  color: CareTokens.teal,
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
          ),
          const SizedBox(height: 24),
          Text(
            'Care together.\nEvery day.',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontSize: 38, height: 1.08),
          ),
          const SizedBox(height: 14),
          const Text('A shared plan for the people you care for.'),
          const SizedBox(height: 24),
          ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: const SizedBox(height: 190, child: CarePhoto()),
          ),
          const SizedBox(height: 24),
          CareFormSheet(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Explore with fictional demo data. Your changes stay on this device.',
                ),
                const SizedBox(height: 20),
                if (session.saveError != null)
                  const CareFeedback(
                    'Could not save your welcome preference. Please try Get started again.',
                  ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
