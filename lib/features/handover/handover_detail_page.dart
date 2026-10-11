import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../shared/widgets/care_components.dart';

import '../../shared/formatters.dart';
import '../../shared/models/care_models.dart';
import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_unavailable_page.dart';
import '../../shared/widgets/session_storage_status.dart';
import 'widgets/handover_record_summary.dart';

class HandoverDetailPage extends StatelessWidget {
  const HandoverDetailPage({
    super.key,
    required this.session,
    required this.handoverId,
  });
  final CareState session;
  final String handoverId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      if (!session.isLoaded) return CareUnavailablePage(session: session);
      final handover = session.handoverById(handoverId);
      final snapshot = handover.pendingTaskSnapshot;
      final currentById = {for (final task in session.tasks) task.id: task};
      return Scaffold(
        appBar: AppBar(title: const Text('Handover details')),
        body: SafeArea(
          child: CarePage(
            children: [
              Text(
                session.isDemo
                    ? 'Fictional demo handover'
                    : 'Care circle handover',
              ),
              SessionStorageStatus(session: session),
              HandoverRecordSummary(session: session, handover: handover),
              const SizedBox(height: 24),
              const CareHeading(
                'Pending tasks when sent',
                icon: Icons.lock_outline,
              ),
              const Text(
                'Original snapshot. Later edits and completions do not change these details.',
              ),
              const SizedBox(height: 8),
              if (snapshot == null)
                const Text(
                  'Snapshot unavailable: this handover was saved before task snapshots were recorded.',
                )
              else if (snapshot.isEmpty)
                const Text('No tasks were pending when this handover was sent.')
              else
                for (final task in snapshot) ...[
                  _TaskDetails(
                    key: ValueKey('snapshot-${task.id}'),
                    task: task,
                    session: session,
                    status: 'Pending when sent',
                    isSnapshot: true,
                  ),
                  const SizedBox(height: CareTokens.medium),
                ],
              const SizedBox(height: 24),
              const CareHeading('Current task status', icon: Icons.sync),
              const Text(
                'Live status of tasks in this snapshot. Open Today for all current tasks, including tasks added later.',
              ),
              const SizedBox(height: 8),
              if (snapshot == null)
                const Text(
                  'Original task membership is unknown. Current pending tasks are listed on the Handover tab.',
                )
              else if (snapshot.isEmpty)
                const Text('There are no tasks in this snapshot to track.')
              else
                for (final original in snapshot) ...[
                  if (currentById[original.id] case final CareTask current)
                    _TaskDetails(
                      key: ValueKey('current-${original.id}'),
                      task: current,
                      session: session,
                      status: current.isComplete ? 'Completed' : 'Pending',
                    )
                  else
                    Text(
                      '${original.title}: no longer available in the current task list.',
                    ),
                  const SizedBox(height: CareTokens.medium),
                ],
            ],
          ),
        ),
      );
    },
  );
}

class _TaskDetails extends StatelessWidget {
  const _TaskDetails({
    super.key,
    required this.task,
    required this.session,
    required this.status,
    this.isSnapshot = false,
  });
  final CareTask task;
  final CareState session;
  final String status;
  final bool isSnapshot;

  @override
  Widget build(BuildContext context) => CarePanel(
    color: isSnapshot ? CareTokens.snapshot : CareTokens.mint,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(task.title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: CareTokens.small),
        Align(
          alignment: Alignment.centerLeft,
          child: CareStatusChip(
            label: status,
            tone: isSnapshot
                ? CareTone.neutral
                : task.isComplete
                ? CareTone.success
                : CareTone.warning,
            icon: isSnapshot
                ? Icons.lock_outline
                : task.isComplete
                ? Icons.check_circle_outline
                : Icons.schedule,
          ),
        ),
        const SizedBox(height: CareTokens.medium),
        Text(timestampLabel(task.scheduledAt)),
        Text(
          'Assigned to ${session.caregiverById(task.assignedCaregiverId).name}',
        ),
        if (task.details.isNotEmpty) Text(task.details),
        if (task.completion case final CareRecord completion)
          Text(
            'Completed by ${session.caregiverById(completion.caregiverId).name}\n${timestampLabel(completion.recordedAt)}',
          ),
      ],
    ),
  );
}
