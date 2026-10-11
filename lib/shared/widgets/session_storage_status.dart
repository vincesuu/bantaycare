import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';

import '../state/care_state.dart';

class SessionStorageStatus extends StatelessWidget {
  const SessionStorageStatus({super.key, required this.session});

  final CareState session;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, child) {
        final error =
            session.resetError ?? session.saveError ?? session.realtimeError;
        final busy =
            session.isLoading || session.isSaving || session.isResetting;
        if (error == null && !busy) return const SizedBox.shrink();
        final colors = Theme.of(context).colorScheme;
        return Semantics(
          liveRegion: true,
          child: Container(
            width: double.infinity,
            color: error == null
                ? colors.surfaceContainer
                : colors.errorContainer,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (busy) ...[
                  Text(
                    session.isLoading
                        ? 'Refreshing care data...'
                        : session.isResetting
                        ? 'Resetting demo data…'
                        : (session.isDemo
                              ? 'Saving locally…'
                              : 'Saving to your care circle…'),
                  ),
                  const SizedBox(height: 8),
                  if (!CareMotion.reduced(context))
                    const LinearProgressIndicator(),
                ],
                if (error != null) ...[
                  Text(error, style: TextStyle(color: colors.onErrorContainer)),
                  if (session.hasUnsavedChanges || !session.isDemo)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: busy ? null : session.savePendingChanges,
                        icon: const Icon(Icons.refresh),
                        label: Text(
                          session.isDemo ? 'Retry save' : 'Refresh care data',
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
