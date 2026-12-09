import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';

import '../state/care_state.dart';
import 'offline_notice.dart';

class SessionStorageStatus extends StatelessWidget {
  const SessionStorageStatus({super.key, required this.session});

  final CareState session;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, child) {
        final error =
            session.resetError ??
            session.saveError ??
            session.cacheError ??
            session.draftError ??
            session.realtimeError;
        final busy =
            session.isLoading || session.isSaving || session.isResetting;
        if (error == null && !busy && !session.isOffline) {
          return const SizedBox.shrink();
        }
        final colors = Theme.of(context).colorScheme;
        return Semantics(
          liveRegion: true,
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: error == null
                  ? colors.surfaceContainer
                  : colors.errorContainer,
              borderRadius: BorderRadius.circular(CareTokens.fieldRadius),
              border: Border.all(
                color: error == null ? CareTokens.border : CareTokens.error,
              ),
            ),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (session.isOffline) ...[
                  OfflineNotice(lastSyncedAt: session.lastSyncedAt),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: busy ? null : session.load,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reconnect and sync'),
                  ),
                ],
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
                  if (session.cacheError != null && session.cacheError != error)
                    Text(
                      session.cacheError!,
                      style: TextStyle(color: colors.onErrorContainer),
                    ),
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
