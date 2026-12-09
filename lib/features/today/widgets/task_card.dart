import 'package:flutter/material.dart';

import '../../../app/design_tokens.dart';
import '../../../shared/formatters.dart';
import '../../../shared/models/care_models.dart';
import '../../../shared/widgets/care_components.dart';

/// A schedule row with a stable time gutter and independently labeled actions.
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
  final String? assignedTo, completedBy;
  final DateTime now;
  final VoidCallback? onComplete, onEdit;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final overdue = !task.isComplete && task.scheduledAt.isBefore(now);
    final actions = <Widget>[
      if (!task.isComplete) ...[
        IconButton(
          key: ValueKey('edit-${task.id}'),
          tooltip: 'Edit ${task.title}',
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined, size: 19),
        ),
        IconButton(
          key: ValueKey('complete-${task.id}'),
          tooltip: 'Mark ${task.title} complete',
          onPressed: onComplete,
          color: CareTokens.teal,
          icon: const Icon(Icons.check_circle_outline, size: 23),
        ),
      ] else
        IconButton(
          tooltip: 'View ${task.title} details',
          onPressed: onDetails,
          icon: const Icon(Icons.chevron_right, size: 20),
        ),
    ];
    return Card(
      key: ValueKey('task-tile-${task.id}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              label: timeLabel(task.scheduledAt.toLocal()),
              child: ExcludeSemantics(
                child: Wrap(
                  spacing: 4,
                  children: [
                    for (final part in timeLabel(
                      task.scheduledAt.toLocal(),
                    ).split(' '))
                      Text(
                        part,
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: overdue
                                  ? CareTokens.error
                                  : CareTokens.teal,
                            ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Semantics(
              button: true,
              hint: 'Open task details',
              child: InkWell(
                key: ValueKey('details-${task.id}'),
                onTap: onDetails,
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        task.title,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontSize: 17, height: 1.25),
                      ),

                      const SizedBox(height: 12),
                      _Assignment(name: assignedTo, completed: task.isComplete),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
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
                              icon: Icons.repeat,
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
            ),
            Wrap(alignment: WrapAlignment.end, children: actions),
            if (task.completion case final completion?) ...[
              const SizedBox(height: 8),
              Text(
                'Completed by $completedBy\n${timestampLabel(completion.recordedAt)}',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: CareTokens.muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Overdue navigation stays separate from the selected-date list and its actions.
class OverdueTaskTile extends StatelessWidget {
  const OverdueTaskTile({
    super.key,
    required this.task,
    required this.assignment,
    required this.onOpen,
  });
  final CareTask task;
  final String assignment;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) => ListTile(
    key: ValueKey('overdue-${task.id}'),
    contentPadding: const EdgeInsets.symmetric(vertical: 10),
    minTileHeight: 48,
    title: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TaskTime(task.scheduledAt, overdue: true, showDate: true),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                task.title,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                assignment,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: CareTokens.muted),
              ),
              if (task.isRecurring)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: CareStatusChip(label: 'Recurring', icon: Icons.repeat),
                ),
            ],
          ),
        ),
      ],
    ),
    trailing: const Icon(Icons.chevron_right, size: 20),
    onTap: onOpen,
  );
}

class _TaskTime extends StatelessWidget {
  const _TaskTime(this.date, {this.overdue = false, this.showDate = false});
  final DateTime date;
  final bool overdue, showDate;
  @override
  Widget build(BuildContext context) {
    final parts = timeLabel(date.toLocal()).split(' ');
    return SizedBox(
      width:
          54 * (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1, 1.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showDate)
            Text(
              dateLabel(date.toLocal()),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: CareTokens.muted),
            ),
          Text(
            parts.first,
            semanticsLabel: timeLabel(date.toLocal()),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: overdue ? CareTokens.error : CareTokens.deepTeal,
            ),
          ),
          if (parts.length > 1)
            ExcludeSemantics(
              child: Text(
                parts.last,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: CareTokens.muted),
              ),
            ),
        ],
      ),
    );
  }
}

class _Assignment extends StatelessWidget {
  const _Assignment({required this.name, required this.completed});
  final String? name;
  final bool completed;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (name != null) ...[
        InitialsAvatar(name: name!, size: 20),
        const SizedBox(width: 6),
      ],
      Expanded(
        child: Text(
          name == null
              ? completed
                    ? 'Unassigned when completed'
                    : 'Needs assignment'
              : name!,
          semanticsLabel: name == null ? null : 'Assigned to $name',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: CareTokens.muted),
        ),
      ),
    ],
  );
}
