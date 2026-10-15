import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../shared/formatters.dart';
import '../../../shared/models/care_models.dart';
import '../../../shared/widgets/care_components.dart';

/// A compact activity row. Details remain available after completion.
class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.task,
    required this.assignedTo,
    required this.completedBy,
    required this.now,
    required this.onComplete,
    required this.onEdit,
    required this.onDetails,
  });
  final CareTask task;
  final String? assignedTo;
  final String? completedBy;
  final DateTime now;
  final VoidCallback? onComplete;
  final VoidCallback? onEdit;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final completion = task.completion;
    final overdue = !task.isComplete && task.scheduledAt.isBefore(now);
    final color = overdue ? CareTokens.error : CareTokens.teal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 12, right: 8),
                child: Icon(
                  task.isComplete
                      ? Icons.check_circle_outline
                      : Icons.task_alt_outlined,
                  color: task.isComplete ? CareTokens.success : color,
                  size: 20,
                ),
              ),
              Expanded(
                child: InkWell(
                  key: ValueKey('details-${task.id}'),
                  onTap: onDetails,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              timeLabel(task.scheduledAt.toLocal()),
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(color: color),
                            ),
                            CareStatusChip(
                              label: task.isComplete
                                  ? 'Complete'
                                  : overdue
                                  ? 'Overdue'
                                  : 'Pending',
                              tone: task.isComplete
                                  ? CareTone.success
                                  : overdue
                                  ? CareTone.error
                                  : CareTone.info,
                            ),
                            if (task.isRecurring)
                              const CareStatusChip(
                                label: 'Recurring',
                                tone: CareTone.neutral,
                                icon: Icons.repeat,
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          task.title,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          assignedTo == null
                              ? task.isComplete
                                    ? 'Unassigned when completed'
                                    : 'Needs assignment'
                              : 'Assigned to $assignedTo',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: CareTokens.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (!task.isComplete) ...[
                IconButton(
                  key: ValueKey('edit-${task.id}'),
                  tooltip: 'Edit ${task.title}',
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
                IconButton(
                  key: ValueKey('complete-${task.id}'),
                  tooltip: 'Mark ${task.title} complete',
                  onPressed: onComplete,
                  color: CareTokens.teal,
                  icon: const Icon(Icons.check_circle_outline, size: 22),
                ),
              ] else
                IconButton(
                  tooltip: 'View ${task.title} details',
                  onPressed: onDetails,
                  icon: const Icon(Icons.chevron_right, size: 20),
                ),
            ],
          ),
          if (completion != null)
            Padding(
              padding: const EdgeInsets.only(left: 28, bottom: 4),
              child: Text(
                'Completed by $completedBy\n${timestampLabel(completion.recordedAt)}',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: CareTokens.muted),
              ),
            ),
        ],
      ),
    );
  }
}
