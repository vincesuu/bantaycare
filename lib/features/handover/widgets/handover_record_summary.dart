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
  });
  final CareState session;
  final Handover handover;

  @override
  Widget build(BuildContext context) {
    final outgoing = session.caregiverById(handover.outgoingCaregiverId);
    final incoming = session.caregiverById(handover.incomingCaregiverId);
    final acknowledgment = handover.acknowledgment;
    final canAcknowledge = session.canAcknowledge(handover.id);
    return CarePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: CareStatusChip(
              label: acknowledgment == null
                  ? 'Needs review'
                  : 'Read and acknowledged',
              tone: acknowledgment == null
                  ? CareTone.warning
                  : CareTone.success,
              icon: acknowledgment == null
                  ? Icons.mark_email_unread_outlined
                  : Icons.check_circle_outline,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            acknowledgment == null
                ? 'Awaiting acknowledgment'
                : 'Handover acknowledged',
            style: Theme.of(context).textTheme.titleLarge,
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
          const Divider(height: 24),
          const Text(
            'Acknowledging confirms you have read this handover. Complete tasks separately in Today.',
          ),
          const SizedBox(height: 12),
          if (acknowledgment != null)
            Text(
              'Acknowledged by ${session.caregiverById(acknowledgment.caregiverId).name}\n${timestampLabel(acknowledgment.recordedAt)}',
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
                session.isDemo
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
