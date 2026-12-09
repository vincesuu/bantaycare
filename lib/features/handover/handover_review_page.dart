import 'package:flutter/material.dart';

import '../../shared/formatters.dart';
import '../../shared/models/handover_review.dart';
import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_notebook.dart';
import '../../shared/widgets/care_unavailable_page.dart';
import '../../shared/widgets/session_storage_status.dart';

class HandoverReviewPage extends StatelessWidget {
  const HandoverReviewPage({
    super.key,
    required this.session,
    required this.review,
  });
  final CareState session;
  final HandoverReview review;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      if (!session.isLoaded) return CareUnavailablePage(session: session);
      final changed = !review.matchesTasks(session.pendingTasks);
      final recipientValid = session.caregivers.any(
        (c) => c.id == review.recipientId,
      );
      return Scaffold(
        appBar: AppBar(title: const Text('Review handover')),
        body: SafeArea(
          child: CareNotebookPage(
            sheet: true,
            children: [
              SessionStorageStatus(session: session),
              const CareHeading('Draft — not sent'),
              Text('To ${session.caregiverById(review.recipientId).name}'),
              const SizedBox(height: 12),
              Text(review.note),
              const SizedBox(height: 24),
              CareHeading('Current pending tasks (${review.tasks.length})'),
              const Text(
                'Review these current tasks before sending. The server captures the final immutable snapshot when sent; changes at that time may appear in the saved handover.',
              ),
              const SizedBox(height: 12),
              if (review.tasks.isEmpty)
                const Text('No tasks are currently pending.'),
              for (final task in review.tasks)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          task.title,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(timestampLabel(task.scheduledAt)),
                        Text(session.taskAssignmentLabel(task)),
                        if (task.details.isNotEmpty) Text(task.details),
                      ],
                    ),
                  ),
                ),
              if (changed || !recipientValid)
                const Text(
                  'Tasks or the recipient changed. Go back and review the current care data again.',
                ),
              if (session.isReadOnly)
                const Text(
                  'Internet and verified membership are required to send.',
                ),
              const SizedBox(height: 24),
              FilledButton.icon(
                key: const ValueKey('send-reviewed-handover'),
                onPressed:
                    session.isReadOnly ||
                        session.isLoading ||
                        session.isSaving ||
                        changed ||
                        !recipientValid
                    ? null
                    : () => Navigator.of(context).pop(true),
                icon: const Icon(Icons.send_outlined),
                label: const Text('Send handover'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Back to edit'),
              ),
            ],
          ),
        ),
      );
    },
  );
}
