import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';

import '../state/care_state.dart';

class ResetDemoButton extends StatelessWidget {
  const ResetDemoButton({super.key, required this.session});

  final CareState session;

  Future<void> _confirmReset(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AnimationStyle(
        duration: CareMotion.duration(context),
        reverseDuration: CareMotion.duration(context),
      ),
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Reset demo data?'),
        content: const Text(
          'Replace all saved tasks, completion records, handover notes, '
          'acknowledgments, and caregiver selection on this device with '
          'the fictional starting data? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('confirm-reset-demo'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Reset demo data'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final reset = await session.resetDemoData();
    if (!context.mounted || !reset) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Demo data reset.')));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, child) => OutlinedButton.icon(
        key: const ValueKey('reset-demo-data'),
        onPressed: session.isLoading || session.isResetting
            ? null
            : () => _confirmReset(context),
        icon: const Icon(Icons.restart_alt),
        label: const Text('Reset demo data'),
      ),
    );
  }
}
