import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../shared/formatters.dart';
import '../../../shared/models/care_models.dart';
import '../../../shared/state/care_state.dart';
import '../../../shared/widgets/care_components.dart';
import '../../../shared/widgets/care_glass.dart';

/// Navigation summary only. Notes, snapshots and actions stay in details.
class HandoverSummaryCard extends StatelessWidget {
  const HandoverSummaryCard({
    super.key,
    required this.session,
    required this.handover,
    required this.onOpen,
    this.history = false,
    this.keyPrefix = 'handover-history',
  });
  final CareState session;
  final Handover handover;
  final VoidCallback onOpen;
  final bool history;
  final String keyPrefix;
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
    return CareGlassPanel(
      padding: 0,
      child: ListTile(
        key: history ? ValueKey('$keyPrefix-${handover.id}') : null,
        onTap: onOpen,
        contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (history) ...[
              Text(
                handover.outgoingCaregiverId == session.activeCaregiver.id
                    ? 'Sent by you'
                    : forYou
                    ? 'Received by you'
                    : 'Care circle handover',
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: CareTokens.teal),
              ),
              const SizedBox(height: 4),
            ],
            Semantics(
              label: 'From $sender to $recipient',
              child: ExcludeSemantics(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      sender,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 16,
                      color: CareTokens.teal,
                    ),
                    Text(
                      recipient,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 6),
            Text(
              'Sent ${timestampLabel(handover.writtenAt)}',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: CareTokens.muted),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: CareStatusChip(
                label: label,
                tone: handover.isCanceled || unavailable
                    ? CareTone.neutral
                    : handover.acknowledgment != null
                    ? CareTone.success
                    : forYou
                    ? CareTone.warning
                    : CareTone.info,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              handover.note,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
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
                    ?.copyWith(color: CareTokens.muted),
              ),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: history ? null : ValueKey('open-handover-${handover.id}'),
                onPressed: onOpen,
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: const Text('View handover'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
