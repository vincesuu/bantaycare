import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../shared/formatters.dart';
import '../../../shared/models/care_models.dart';
import '../../../shared/state/care_state.dart';
import '../../../shared/widgets/care_components.dart';

/// Reading a record is available to circle members independently of acknowledgment.
class HandoverHistoryTile extends StatelessWidget {
  const HandoverHistoryTile({
    super.key,
    required this.session,
    required this.handover,
    required this.onOpen,
    this.keyPrefix = 'handover-history',
  });

  final CareState session;
  final Handover handover;
  final VoidCallback onOpen;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final sent = handover.outgoingCaregiverId == session.activeCaregiver.id;
    final received = handover.incomingCaregiverId == session.activeCaregiver.id;
    final outgoing = session.caregiverById(handover.outgoingCaregiverId);
    final incoming = session.caregiverById(handover.incomingCaregiverId);
    final acknowledged = handover.acknowledgment != null;
    final cancellation = handover.cancellation;
    final recipientUnavailable =
        handover.isAwaiting &&
        !session.isCircleMember(handover.incomingCaregiverId);
    return Semantics(
      button: true,
      child: Card(
        child: ListTile(
          key: ValueKey('$keyPrefix-${handover.id}'),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                sent
                    ? 'Sent by you'
                    : received
                    ? 'Received by you'
                    : 'Care circle handover',
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: CareTokens.teal),
              ),
              const SizedBox(height: CareTokens.small),
              Text('${outgoing.name} to ${incoming.name}'),
            ],
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Sent ${timestampLabel(handover.writtenAt)}'),
              const SizedBox(height: CareTokens.small),
              CareStatusChip(
                label: cancellation != null
                    ? 'Canceled'
                    : recipientUnavailable
                    ? 'Recipient no longer a member'
                    : acknowledged
                    ? 'Acknowledged'
                    : 'Not yet acknowledged',
                tone: cancellation != null
                    ? CareTone.neutral
                    : recipientUnavailable
                    ? CareTone.neutral
                    : acknowledged
                    ? CareTone.success
                    : CareTone.warning,
                icon: cancellation != null
                    ? Icons.cancel_outlined
                    : recipientUnavailable
                    ? Icons.person_off_outlined
                    : acknowledged
                    ? Icons.check_circle_outline
                    : Icons.schedule,
              ),
              if (cancellation != null) ...[
                const SizedBox(height: CareTokens.small),
                Text(
                  'Reason: ${cancellation.reason}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'Canceled by ${session.caregiverById(cancellation.caregiverId).name}\n${timestampLabel(cancellation.recordedAt)}',
                ),
              ],
              const SizedBox(height: CareTokens.small),
              Text(
                'View details',
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: CareTokens.teal),
              ),
            ],
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: onOpen,
        ),
      ),
    );
  }
}
