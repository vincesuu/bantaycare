import 'package:flutter/material.dart';

import '../../../shared/widgets/care_notebook_palette.dart';
import '../../../shared/formatters.dart';
import '../../../shared/models/care_models.dart';
import '../../../shared/state/care_state.dart';
import 'handover_review_preview.dart';

/// Compact notebook entry. Full notes and mutations stay in the details route.
class HandoverSummaryCard extends StatelessWidget {
  const HandoverSummaryCard({
    super.key,
    required this.session,
    required this.handover,
    required this.onOpen,
    this.history = false,
    this.keyPrefix = 'handover-history',
    this.primaryAction = false,
    this.alternate = false,
  });
  final CareState session;
  final Handover handover;
  final VoidCallback onOpen;
  final bool history;
  final String keyPrefix;
  final bool primaryAction;
  final bool alternate;

  @override
  Widget build(BuildContext context) {
    final sender = session.caregiverById(handover.outgoingCaregiverId).name;
    final recipient = session.caregiverById(handover.incomingCaregiverId).name;
    final unavailable =
        handover.isAwaiting &&
        !session.isCircleMember(handover.incomingCaregiverId);
    final forYou = handover.incomingCaregiverId == session.activeCaregiver.id;
    final label = handover.isCanceled
        ? 'Canceled'
        : unavailable
        ? 'Recipient no longer a member'
        : handover.acknowledgment != null
        ? 'Acknowledged'
        : 'Awaiting acknowledgment';
    final statusColor = handover.isCanceled
        ? CareNotebookColors.error
        : unavailable
        ? CareNotebookColors.muted
        : handover.acknowledgment != null
        ? CareNotebookColors.forest
        : CareNotebookColors.warning;
    final count = handover.pendingTaskSnapshot?.length;
    // Only the existing review queue receives the document treatment. History
    // and terminal/unavailable records retain their compact presentation.
    if (handover.isAwaiting &&
        !unavailable &&
        (!history || keyPrefix == 'awaiting')) {
      return ListTile(
        key: history ? ValueKey('$keyPrefix-${handover.id}') : null,
        onTap: onOpen,
        contentPadding: EdgeInsets.zero,
        title: HandoverReviewPreview(
          sender: sender,
          recipient: recipient,
          sentAt: timestampLabel(handover.writtenAt),
          note: handover.note,
          taskCount: count,
          taskSummary: handover.pendingTaskSnapshot
              ?.take(2)
              .map((task) => task.title)
              .join(' · '),
          onOpen: onOpen,
          actionKey: !history || primaryAction
              ? ValueKey('open-handover-${handover.id}')
              : null,
        ),
      );
    }
    return ListTile(
      key: history ? ValueKey('$keyPrefix-${handover.id}') : null,
      tileColor: alternate
          ? CareNotebookColors.alternating
          : CareNotebookColors.paper,
      onTap: onOpen,
      contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CareNotebookStatus(
            label: label,
            icon: handover.isCanceled
                ? Icons.cancel_outlined
                : unavailable
                ? Icons.person_off_outlined
                : handover.acknowledgment != null
                ? Icons.check_circle_outline
                : Icons.mark_email_unread_outlined,
            background: handover.isCanceled
                ? CareNotebookColors.rose
                : unavailable
                ? CareNotebookColors.transfer
                : handover.acknowledgment != null
                ? CareNotebookColors.sage
                : CareNotebookColors.amber,
            foreground: statusColor,
            iconColor: handover.isCanceled || unavailable
                ? statusColor
                : handover.acknowledgment != null
                ? CareNotebookColors.emerald
                : statusColor,
          ),
          const SizedBox(height: 8),
          Semantics(
            label: 'From $sender to $recipient',
            child: ExcludeSemantics(
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(sender, style: Theme.of(context).textTheme.titleSmall),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: CareNotebookColors.emerald,
                  ),
                  Text(
                    recipient,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Sent ${timestampLabel(handover.writtenAt)}',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: CareNotebookColors.muted),
          ),
          if (history)
            Text(
              handover.outgoingCaregiverId == session.activeCaregiver.id
                  ? 'Sent by you'
                  : forYou
                  ? 'Received by you'
                  : 'Care circle handover',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: CareNotebookColors.muted),
            ),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          Text(
            handover.note,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(height: 1.45),
          ),
          const SizedBox(height: 8),
          Text(
            count == null
                ? 'Task snapshot unavailable'
                : '$count ${count == 1 ? 'task' : 'tasks'} pending when sent',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: CareNotebookColors.muted),
          ),
          if (handover.cancellation case final cancellation?) ...[
            const SizedBox(height: 8),
            Text(
              'Reason: ${cancellation.reason}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              'Canceled by ${session.caregiverById(cancellation.caregiverId).name}\n${timestampLabel(cancellation.recordedAt)}',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: CareNotebookColors.muted),
            ),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: !history || primaryAction
                  ? ValueKey('open-handover-${handover.id}')
                  : null,
              onPressed: onOpen,
              child: const Text('View handover'),
            ),
          ),
        ],
      ),
    );
  }
}
