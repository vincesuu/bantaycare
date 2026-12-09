import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../shared/formatters.dart';
import '../../../shared/models/care_models.dart';
import '../../../shared/state/care_state.dart';
import '../../../shared/widgets/care_components.dart';
import '../../../shared/widgets/care_notebook.dart';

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
    return CareNotebookSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            cancellation != null
                ? 'Handover canceled'
                : recipientUnavailable
                ? 'Recipient no longer a member'
                : acknowledgment == null
                ? 'Awaiting acknowledgment'
                : 'Handover acknowledged',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Text(
            'From ${outgoing.name} to ${incoming.name}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(
            'Written ${timestampLabel(handover.writtenAt)}',
            style: const TextStyle(color: CareTokens.muted),
          ),
          const Divider(height: 32),
          const CareHeading('Outgoing caregiver’s note'),
          const SizedBox(height: 12),
          Text(
            handover.note,
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(height: 1.55),
          ),
          if (onOpen != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: ValueKey('open-handover-${handover.id}'),
              onPressed: onOpen,
              icon: const Icon(Icons.open_in_new_outlined, size: 20),
              label: const Text('View handover details'),
            ),
          ],
          const CareNotebookSection('Handover timeline'),
          _TimelineEntry(
            title: 'Sent',
            detail:
                '${outgoing.name} to ${incoming.name}\n${timestampLabel(handover.writtenAt)}',
            connected: true,
          ),
          if (cancellation != null)
            _TimelineEntry(
              title: 'Canceled',
              detail:
                  'Canceled by ${session.caregiverById(cancellation.caregiverId).name}\n${timestampLabel(cancellation.recordedAt)}',
            )
          else if (acknowledgment != null)
            _TimelineEntry(
              title: 'Read and acknowledged',
              detail:
                  'Acknowledged by ${session.caregiverById(acknowledgment.caregiverId).name}\n${timestampLabel(acknowledgment.recordedAt)}',
            )
          else
            _TimelineEntry(
              title: recipientUnavailable
                  ? 'Recipient unavailable'
                  : 'Awaiting review',
              detail: recipientUnavailable
                  ? 'The recipient no longer has circle access.'
                  : '${incoming.name} has not acknowledged this note.',
              pending: true,
            ),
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
            const SizedBox(height: 8),
            const Text(
              'The original handover and task snapshot are preserved. Tasks keep their own status.',
            ),
          ] else if (acknowledgment != null)
            const SizedBox.shrink()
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

class _TimelineEntry extends StatelessWidget {
  const _TimelineEntry({
    required this.title,
    required this.detail,
    this.connected = false,
    this.pending = false,
  });
  final String title;
  final String detail;
  final bool connected;
  final bool pending;
  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 20,
          child: Column(
            children: [
              const SizedBox(height: 5),
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: pending ? CareTokens.surface : CareTokens.teal,
                  border: Border.all(
                    color: pending ? CareTokens.muted : CareTokens.teal,
                  ),
                ),
              ),
              if (connected)
                Expanded(
                  child: VerticalDivider(width: 1, color: CareTokens.border),
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(detail, style: const TextStyle(color: CareTokens.muted)),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
