import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../shared/formatters.dart';
import '../../shared/models/care_models.dart';
import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_composition.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_unavailable_page.dart';
import '../../shared/widgets/session_storage_status.dart';
import 'task_editor_page.dart';
import 'task_deleted_page.dart';
import 'recurring_tasks_page.dart';

class TaskDetailPage extends StatelessWidget {
  const TaskDetailPage({
    super.key,
    required this.session,
    required this.taskId,
  });
  final CareState session;
  final String taskId;

  Future<void> _delete(BuildContext context, CareTask task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Delete task?'),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(task.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Text(
              task.isRecurring
                  ? 'Delete only this occurrence? It will not be regenerated. The repeating schedule and other occurrences stay unchanged. Handover snapshots will be kept.'
                  : 'Remove this pending task from the care plan? Handover snapshots will be kept. This cannot be undone.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('confirm-delete-task'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete task'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final deleted = await session.deleteTask(task.id);
    if (!context.mounted) return;
    if (deleted) {
      if (Navigator.of(context).canPop()) Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Task deleted.')));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Deletion was not confirmed. The task may have changed. Check the message and refresh care data.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      if (!session.isLoaded) return CareUnavailablePage(session: session);
      final task = session.tasks.where((task) => task.id == taskId).firstOrNull;
      if (task == null) return TaskDeletedPage(session: session);
      final overdue =
          !task.isComplete && task.scheduledAt.isBefore(session.date);
      final completion = task.completion;
      final recurrence = session.recurrences
          .where((r) => r.id == task.recurrenceId)
          .firstOrNull;
      return Scaffold(
        appBar: AppBar(title: const Text('Task details')),
        body: SafeArea(
          child: CarePage(
            children: [
              SessionStorageStatus(session: session),
              Text(
                '${session.isDemo ? 'Fictional demo - ' : ''}Care for ${session.patient.name}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              CarePanel(
                color: CareTokens.mint,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: CareStatusChip(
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
                    ),
                    const SizedBox(height: 12),
                    Text(
                      task.title,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 12),
                    CareDetailRow(
                      label: 'Schedule',
                      value: timestampLabel(task.scheduledAt),
                      icon: Icons.schedule_outlined,
                    ),
                    CareDetailRow(
                      label: 'Assignment',
                      value: session.taskAssignmentLabel(task),
                      icon: Icons.person_outline_rounded,
                    ),
                    if (task.isRecurring) ...[
                      const SizedBox(height: 8),
                      const Text(
                        'Recurring task · each occurrence is completed separately. Editing or deleting affects only this occurrence.',
                      ),
                      if (recurrence != null)
                        Text(
                          '${recurrence.summary}\nOriginal occurrence date: ${task.occurrenceDate}',
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              CareFormSheet(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const CareHeading('Instructions'),
                    const SizedBox(height: 8),
                    Text(
                      task.details.isEmpty
                          ? 'No additional instructions.'
                          : task.details,
                    ),
                    const SizedBox(height: 20),
                    if (completion != null)
                      Text(
                        'Completed by ${session.caregiverById(completion.caregiverId).name}\n${timestampLabel(completion.recordedAt)}',
                      )
                    else ...[
                      Text(
                        'Recording as ${session.activeCaregiver.name} ${session.isDemo ? '(demo profile)' : ''}',
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        key: ValueKey('detail-complete-${task.id}'),
                        onPressed:
                            (session.isSaving || session.isLoading) ||
                                !session.canCompleteTasks
                            ? null
                            : () => session.recordCompletion(task.id),
                        icon: const Icon(Icons.check),
                        label: const Text('Mark complete'),
                      ),
                      if (!session.canCompleteTasks && !session.isReadOnly)
                        const Text(
                          'A caregiver account must complete this task.',
                        ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: ValueKey('detail-edit-${task.id}'),
                        onPressed: session.isReadOnly
                            ? null
                            : () => Navigator.of(context).push<String>(
                                MaterialPageRoute(
                                  builder: (_) => TaskEditorPage(
                                    session: session,
                                    task: task,
                                  ),
                                ),
                              ),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Edit task'),
                      ),
                      if (!session.isDemo) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          key: ValueKey('detail-delete-${task.id}'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .error,
                          ),
                          onPressed: session.canDeleteTask(task.id)
                              ? () => _delete(context, task)
                              : null,
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Delete task'),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: CareTokens.large),
              if (recurrence != null) ...[
                if (recurrence.stopped != null)
                  const Text('This repeating schedule has been stopped.')
                else
                  OutlinedButton.icon(
                    key: ValueKey('detail-stop-repeating-${recurrence.id}'),
                    onPressed: session.canStopRecurringTask(recurrence.id)
                        ? () =>
                              confirmStopRepeating(context, session, recurrence)
                        : null,
                    icon: const Icon(Icons.event_busy_outlined),
                    label: const Text('Stop repeating'),
                  ),
                const SizedBox(height: 12),
              ],
              const Text(
                'Task completion is separate from acknowledging a handover.',
              ),
            ],
          ),
        ),
      );
    },
  );
}
