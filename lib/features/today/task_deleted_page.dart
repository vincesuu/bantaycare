import 'package:flutter/material.dart';

import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/session_storage_status.dart';

/// Also used when another session deletes a task while its editor is open.
class TaskDeletedPage extends StatelessWidget {
  const TaskDeletedPage({super.key, required this.session});
  final CareState session;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Task details')),
    body: SafeArea(
      child: CarePage(
        children: [
          SessionStorageStatus(session: session),
          const CareEmptyState(
            title: 'Task deleted',
            message: 'This task is no longer in the care plan. Its original handover snapshots are kept in history.',
            icon: Icons.delete_outline,
          ),
          const SizedBox(height: 16),
          if (Navigator.of(context).canPop())
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Back to care plan'),
            ),
        ],
      ),
    ),
  );
}
