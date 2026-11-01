import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../shared/formatters.dart';
import '../../../shared/models/care_models.dart';
import '../../../shared/state/care_state.dart';
import '../../../shared/widgets/care_components.dart';

class HandoverRecordSummary extends StatelessWidget {
  const HandoverRecordSummary({
    super.key,
    required this.session,
    required this.handover,
    this.onOpen,
  });
  final CareState session;
  final Handover handover;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final outgoing = session.caregiverById(handover.outgoingCaregiverId);
    final incoming = session.caregiverById(handover.incomingCaregiverId);
    final acknowledgment = handover.acknowledgment;
    final cancellation = handover.cancellation;
    final canAcknowledge = session.canAcknowledge(handover.id);
    final recipientUnavailable =
        handover.isAwaiting &&
        !session.isCircleMember(handover.incomingCaregiverId);
    return CarePanel(
      glass: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: CareStatusChip(
              label: cancellation != null
                  ? 'Canceled'
                  : recipientUnavailable
                  ? 'Recipient no longer a member'
                  : acknowledgment == null
                  ? 'Needs review'
                  : 'Read and acknowledged',
              tone: cancellation != null
                  ? CareTone.neutral
                  : recipientUnavailable
                  ? CareTone.neutral
                  : acknowledgment == null
                  ? CareTone.warning
                  : CareTone.success,
              icon: cancellation != null
                  ? Icons.cancel_outlined
                  : recipientUnavailable
                  ? Icons.person_off_outlined
                  : acknowledgment == null
                  ? Icons.mark_email_unread_outlined
                  : Icons.check_circle_outline,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            cancellation != null
                ? 'Handover canceled'
                : recipientUnavailable
                ? 'Recipient no longer a member'
                : acknowledgment == null
                ? 'Awaiting acknowledgment'
                : 'Handover acknowledged',
            // Long status words stay readable at large text sizes; the page and
            // note section retain the editorial serif hierarchy.
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InitialsAvatar(name: outgoing.name, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'From ${outgoing.name} to ${incoming.name}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      'Written ${timestampLabel(handover.writtenAt)}',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: CareTokens.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          const CareHeading(
            'Outgoing caregiver’s note',
            icon: Icons.notes_rounded,
          ),
          const SizedBox(height: 8),
          Text(handover.note, style: Theme.of(context).textTheme.bodyLarge),
          if (onOpen != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: ValueKey('open-handover-${handover.id}'),
              onPressed: onOpen,
              icon: const Icon(Icons.open_in_new_outlined, size: 20),
              label: const Text('View handover details'),
            ),
          ],
          const Divider(height: 24),
          if (cancellation == null)
            const Text(
              'Acknowledging confirms you have read this handover. Complete tasks separately in Today.',
            ),
          const SizedBox(height: 12),
          if (cancellation != null) ...[
            const CareHeading(
              'Cancellation reason',
              icon: Icons.cancel_outlined,
            ),
            const SizedBox(height: 8),
            Text(cancellation.reason),
            const SizedBox(height: 12),
            Text(
              'Canceled by ${session.caregiverById(cancellation.caregiverId).name}\n${timestampLabel(cancellation.recordedAt)}',
            ),
            const SizedBox(height: 8),
            const Text(
              'The original handover and task snapshot are preserved. Tasks keep their own status.',
            ),
          ] else if (acknowledgment != null)
            Text(
              'Acknowledged by ${session.caregiverById(acknowledgment.caregiverId).name}\n${timestampLabel(acknowledgment.recordedAt)}',
            )
          else if (recipientUnavailable)
            const Text(
              'This recipient can no longer acknowledge the handover. The original note and snapshots are preserved. The sender can still cancel while a circle member.',
            )
          else ...[
            Text(
              'Receiving caregiver: ${incoming.name}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(
              'Acting as ${session.activeCaregiver.name} ${session.isDemo ? '(demo profile)' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (session.isDemo ||
                handover.incomingCaregiverId == session.activeCaregiver.id)
              FilledButton.icon(
                key: const ValueKey('acknowledge-handover'),
                onPressed: canAcknowledge
                    ? () => session.recordAcknowledgment(handover.id)
                    : null,
                icon: const Icon(Icons.fact_check_outlined, size: 20),
                label: const Text('Acknowledge handover'),
              ),
            if (!canAcknowledge) ...[
              const SizedBox(height: 8),
              Text(
                session.isReadOnly
                    ? 'Connect to the internet to acknowledge this handover.'
                    : session.isDemo
                    ? 'Switch to ${incoming.name} in Care Circle to acknowledge.'
                    : 'Only ${incoming.name} can acknowledge this handover.',
              ),
            ],
          ],
          const SizedBox(height: 8),
          if (session.isDemo)
            Text(
              'Profile switching in Care Circle is demo behavior.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: CareTokens.muted),
            ),
        ],
      ),
    );
  }
}
