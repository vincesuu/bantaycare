import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../shared/formatters.dart';
import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_unavailable_page.dart';
import '../../shared/widgets/session_storage_status.dart';
import 'task_editor_page.dart';

class TaskDetailPage extends StatelessWidget {
  const TaskDetailPage({
    super.key,
    required this.session,
    required this.taskId,
  });
  final CareState session;
  final String taskId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      if (!session.isLoaded) return CareUnavailablePage(session: session);
      final task = session.tasks.firstWhere((task) => task.id == taskId);
      final overdue =
          !task.isComplete && task.scheduledAt.isBefore(session.date);
      final completion = task.completion;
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
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 12),
                    Text(timestampLabel(task.scheduledAt)),
                    Text(
                      'Assigned to ${session.caregiverById(task.assignedCaregiverId).name}',
                    ),
                    const Divider(height: 24),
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
                      if (!session.canCompleteTasks)
                        const Text(
                          'A caregiver account must complete this task.',
                        ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: ValueKey('detail-edit-${task.id}'),
                        onPressed: () => Navigator.of(context).push<String>(
                          MaterialPageRoute(
                            builder: (_) =>
                                TaskEditorPage(session: session, task: task),
                          ),
                        ),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Edit task'),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: CareTokens.large),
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
