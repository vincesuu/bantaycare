import 'package:flutter/material.dart';

import '../../shared/formatters.dart';
import '../../shared/models/task_recurrence.dart';
import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_unavailable_page.dart';
import '../../shared/widgets/session_storage_status.dart';

Future<void> confirmStopRepeating(
  BuildContext context,
  CareState session,
  TaskRecurrence recurrence,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Stop repeating?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            recurrence.title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          const Text(
            'Stop future generation and remove only unfinished occurrences scheduled after the server processes this request. Completed records, earlier tasks, and handover snapshots will be kept. This cannot be undone.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Keep repeating'),
        ),
        FilledButton(
          key: const ValueKey('confirm-stop-repeating'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Stop repeating'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final stopped = await session.stopRecurringTask(recurrence.id);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        stopped
            ? 'Repeating stopped. Completed records and handover snapshots were kept.'
            : 'Stopping was not confirmed. Check the message and refresh care data before retrying.',
      ),
    ),
  );
}

class RecurringTasksPage extends StatelessWidget {
  const RecurringTasksPage({super.key, required this.session});
  final CareState session;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      if (!session.isLoaded) return CareUnavailablePage(session: session);
      return Scaffold(
        appBar: AppBar(title: const Text('Repeating tasks')),
        body: SafeArea(
          child: CarePage(
            children: [
              SessionStorageStatus(session: session),
              const CareHeading('Repeating care', icon: Icons.repeat_rounded),
              const SizedBox(height: 12),
              const Text(
                'Each occurrence is a separate task. Edit or delete it from Today to change only that occurrence. Use Stop repeating to end a schedule. Changes require internet.',
              ),
              const SizedBox(height: 16),
              if (session.recurrences.isEmpty)
                const CareEmptyState(
                  title: 'No repeating tasks',
                  message:
                      'Choose Daily or Selected weekdays when adding a task.',
                ),
              for (final r in session.recurrences) ...[
                CarePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: CareStatusChip(
                          label: r.stopped == null ? 'Repeating' : 'Stopped',
                          icon: r.stopped == null
                              ? Icons.repeat
                              : Icons.event_busy_outlined,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        r.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(r.summary),
                      Text(
                        'Starts ${r.startDate}${r.endDate == null ? ' · No end date' : ' · Ends ${r.endDate} (inclusive)'}',
                      ),
                      Text(
                        r.assignedCaregiverId == null
                            ? 'Needs assignment'
                            : 'Assigned to ${session.caregiverById(r.assignedCaregiverId!).name}',
                      ),
                      if (r.generatedThrough != null)
                        Text('Generated through ${r.generatedThrough}'),
                      if (r.stopped case final stopped?)
                        Text(
                          'Stopped by ${session.caregiverById(stopped.caregiverId).name}\n${timestampLabel(stopped.recordedAt)}',
                        )
                      else
                        OutlinedButton.icon(
                          key: ValueKey('stop-recurrence-${r.id}'),
                          onPressed: session.canStopRecurringTask(r.id)
                              ? () => confirmStopRepeating(context, session, r)
                              : null,
                          icon: const Icon(Icons.event_busy_outlined),
                          label: const Text('Stop repeating'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      );
    },
  );
}
