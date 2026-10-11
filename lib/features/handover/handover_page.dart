import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../shared/formatters.dart';
import '../../shared/models/care_models.dart';
import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_page.dart';
import 'handover_detail_page.dart';
import 'handover_editor_page.dart';
import 'widgets/handover_record_summary.dart';

class HandoverPage extends StatelessWidget {
  const HandoverPage({super.key, required this.session});
  final CareState session;

  void _open(BuildContext context, Handover record) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) =>
              HandoverDetailPage(session: session, handoverId: record.id),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pendingTasks = session.pendingTasks;
    final awaiting = session.handovers
        .where((record) => record.acknowledgment == null)
        .toList();
    final featured = awaiting.isEmpty
        ? session.handovers.firstOrNull
        : awaiting.first;
    return CarePage(
      key: const PageStorageKey('handover'),
      children: [
        CarePageHeader(
          title: 'Handover',
          subtitle: 'Shared care for ${session.patient.name}',
          action: FilledButton.icon(
            key: const ValueKey('create-handover'),
            onPressed:
                !session.canSendHandover ||
                    (session.isSaving || session.isLoading)
                ? null
                : () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => HandoverEditorPage(session: session),
                    ),
                  ),
            icon: const Icon(Icons.note_add_outlined),
            label: const Text('Create handover'),
          ),
        ),
        if (!session.canSendHandover)
          const Text(
            'A caregiver account and another caregiver in this circle are needed to send a handover.',
          ),
        const SizedBox(height: CareTokens.section),
        CareHeading(
          awaiting.isEmpty
              ? 'Latest handover'
              : 'Ready for review (${awaiting.length})',
        ),
        const SizedBox(height: CareTokens.medium),
        if (featured == null)
          const CareEmptyState(
            title: 'No handovers yet',
            message: 'Handovers need two caregivers in the circle. A caregiver can send a note and pending-task snapshot to another caregiver.',
          ),
        if (awaiting.isEmpty && featured != null) ...[
          const CareEmptyState(
            title: 'All handovers acknowledged',
            message: 'Your care circle has read every handover. Tasks still have their own completion status.',
          ),
          const SizedBox(height: CareTokens.medium),
        ],
        if (featured != null)
          HandoverRecordSummary(session: session, handover: featured),
        if (awaiting.length > 1) ...[
          const SizedBox(height: CareTokens.large),
          const CareHeading('Also awaiting a review'),
          const SizedBox(height: CareTokens.medium),
          for (final record in awaiting.skip(1)) ...[
            Card(
              child: ListTile(
                key: ValueKey('awaiting-${record.id}'),
                contentPadding: const EdgeInsets.all(16),
                leading: const Icon(Icons.mark_email_unread_outlined),
                title: Text(
                  'For ${session.caregiverById(record.incomingCaregiverId).name}',
                ),
                subtitle: Text(
                  '${session.caregiverById(record.outgoingCaregiverId).name} · ${timestampLabel(record.writtenAt)}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _open(context, record),
              ),
            ),
            const SizedBox(height: CareTokens.medium),
          ],
        ],
        const SizedBox(height: CareTokens.section),
        const CareHeading(
          'Handover history',
          subtitle: 'Newest first. Open a handover for its original snapshot and current task status.',
        ),
        const SizedBox(height: CareTokens.large),
        for (final record in session.handovers)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 24,
                  child: Column(
                    children: [
                      const SizedBox(height: 24),
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: record.acknowledgment == null
                              ? CareTokens.warning
                              : CareTokens.success,
                        ),
                      ),
                      const Expanded(
                        child: VerticalDivider(width: 24, thickness: 2),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: CareTokens.medium),
                    child: Card(
                      child: ListTile(
                        key: ValueKey('handover-history-${record.id}'),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        title: Text(
                          '${session.caregiverById(record.outgoingCaregiverId).name} to ${session.caregiverById(record.incomingCaregiverId).name}',
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(timestampLabel(record.writtenAt)),
                            const SizedBox(height: CareTokens.small),
                            CareStatusChip(
                              label: record.acknowledgment == null
                                  ? 'Not yet acknowledged'
                                  : 'Acknowledged',
                              tone: record.acknowledgment == null
                                  ? CareTone.warning
                                  : CareTone.success,
                              icon: record.acknowledgment == null
                                  ? Icons.schedule
                                  : Icons.check_circle_outline,
                            ),
                          ],
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _open(context, record),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: CareTokens.section),
        CareHeading(
          'Pending tasks (${pendingTasks.length})',
          subtitle: 'Current tasks shared with Today. This list changes as care is updated.',
        ),
        const SizedBox(height: CareTokens.medium),
        if (pendingTasks.isEmpty)
          CareEmptyState(
            title: 'No pending tasks.',
            message: session.tasks.isEmpty
                ? 'No care tasks have been scheduled yet.'
                : 'All scheduled care tasks are complete.',
          )
        else
          for (final task in pendingTasks) ...[
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: const Icon(Icons.schedule),
                title: Text(task.title),
                subtitle: Text(
                  '${timestampLabel(task.scheduledAt)} · Pending\nAssigned to ${session.caregiverById(task.assignedCaregiverId).name}${task.details.isEmpty ? '' : '\n${task.details}'}',
                ),
              ),
            ),
            const SizedBox(height: CareTokens.medium),
          ],
      ],
    );
  }
}
