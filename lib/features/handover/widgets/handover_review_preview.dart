import 'package:flutter/material.dart';

import '../../../shared/widgets/care_notebook_palette.dart';

/// The review queue's document preview. It receives display values and the
/// existing open action; acknowledgment and authorization stay in details.
class HandoverReviewPreview extends StatelessWidget {
  const HandoverReviewPreview({
    super.key,
    required this.sender,
    required this.recipient,
    required this.sentAt,
    required this.note,
    required this.taskCount,
    required this.taskSummary,
    required this.onOpen,
    this.actionKey,
  });

  final String sender;
  final String recipient;
  final String sentAt;
  final String note;
  final int? taskCount;
  final String? taskSummary;
  final VoidCallback onOpen;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) => CareNotebookTheme(
    child: DecoratedBox(
      decoration: const BoxDecoration(
        color: CareNotebookColors.paper,
        border: Border(
          left: BorderSide(color: CareNotebookColors.forest, width: 3),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const CareNotebookStatus(
              label: 'Awaiting acknowledgment',
              icon: Icons.mark_email_unread_outlined,
              background: CareNotebookColors.amber,
              foreground: CareNotebookColors.warning,
            ),
            const Divider(height: 28),
            CareNotebookTint(
              color: CareNotebookColors.transfer,
              padding: 8,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final from = _TransferPerson(
                    key: const ValueKey('handover-transfer-from'),
                    label: 'From',
                    name: sender,
                  );
                  final to = _TransferPerson(
                    key: const ValueKey('handover-transfer-to'),
                    label: 'To',
                    name: recipient,
                  );
                  if (constraints.maxWidth >= 300 &&
                      MediaQuery.textScalerOf(context).scale(14) <= 20) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: from),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            size: 20,
                            color: CareNotebookColors.emerald,
                          ),
                        ),
                        Expanded(child: to),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      from,
                      const Padding(
                        padding: EdgeInsets.fromLTRB(8, 8, 0, 8),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Icon(
                            Icons.arrow_downward_rounded,
                            size: 18,
                            color: CareNotebookColors.emerald,
                          ),
                        ),
                      ),
                      to,
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CareNotebookIcon(
                  Icons.schedule_outlined,
                  color: CareNotebookColors.muted,
                  background: CareNotebookColors.transfer,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _FieldLabel('Sent'),
                      const SizedBox(height: 3),
                      Text(
                        sentAt,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: CareNotebookColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 28),
            const _FieldLabel('Care note'),
            const SizedBox(height: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                color: CareNotebookColors.sage,
                border: Border.all(color: CareNotebookColors.border),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final style = Theme.of(context).textTheme.bodyMedium!
                        .copyWith(height: 1.5);
                    final measurement = TextPainter(
                      text: TextSpan(text: note, style: style),
                      textDirection: Directionality.of(context),
                      textScaler: MediaQuery.textScalerOf(context),
                      locale: Localizations.maybeLocaleOf(context),
                      maxLines: 2,
                    )..layout(maxWidth: constraints.maxWidth);
                    final truncated = measurement.didExceedMaxLines;
                    measurement.dispose();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          note,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: style,
                        ),
                        if (truncated)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                alignment: Alignment.centerLeft,
                              ),
                              onPressed: onOpen,
                              child: const Text('View full handover'),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 18),
            CareNotebookTint(
              color: CareNotebookColors.tasks,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CareNotebookIcon(
                    Icons.checklist_rounded,
                    color: Colors.white,
                    background: CareNotebookColors.forest,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            const _FieldLabel('Tasks included'),
                            if (taskCount != null)
                              Container(
                                key: const ValueKey('handover-task-count'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: CareNotebookColors.paper,
                                  border: Border.all(
                                    color: CareNotebookColors.border,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '$taskCount',
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(
                                        color: CareNotebookColors.forest,
                                      ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          taskCount == null
                              ? 'Task snapshot unavailable'
                              : '$taskCount ${taskCount == 1 ? 'task' : 'tasks'} pending when sent',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        if (taskSummary?.isNotEmpty == true) ...[
                          const SizedBox(height: 4),
                          Text(
                            taskSummary!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: CareNotebookColors.muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 28),
            FilledButton.icon(
              key: actionKey,
              onPressed: onOpen,
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: const Text('View handover'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _TransferPerson extends StatelessWidget {
  const _TransferPerson({super.key, required this.label, required this.name});
  final String label;
  final String name;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _FieldLabel(label),
      const SizedBox(height: 6),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CareNotebookAvatar(name: name, size: 32),
          const SizedBox(width: 8),
          Expanded(
            child: Text(name, style: Theme.of(context).textTheme.titleSmall),
          ),
        ],
      ),
    ],
  );
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Text(
    label,
    style: Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: CareNotebookColors.forest),
  );
}
