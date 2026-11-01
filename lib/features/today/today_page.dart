import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../shared/formatters.dart';
import '../../shared/models/care_models.dart';
import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_photo.dart';
import 'task_detail_page.dart';
import 'task_editor_page.dart';
import 'recurring_tasks_page.dart';
import 'widgets/task_card.dart';
import 'widgets/week_strip.dart';

class TodayPage extends StatefulWidget {
  const TodayPage({
    super.key,
    required this.session,
    required this.onOpenHandover,
  });
  final CareState session;
  final VoidCallback onOpenHandover;
  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  CareState get session => widget.session;
  late DateTime _selectedDate;
  final _overduePanel = GlobalKey();
  bool _showAllTasks = false, _showAllOverdue = false;
  static const _taskPreview = 4, _overduePreview = 3;

  static int _byTime(CareTask first, CareTask second) {
    final time = first.scheduledAt.compareTo(second.scheduledAt);
    return time != 0 ? time : first.id.compareTo(second.id);
  }

  @override
  void initState() {
    super.initState();
    _selectedDate = calendarDate(session.date);
  }

  void _selectDate(DateTime date) {
    if (!mounted) return;
    setState(() {
      _selectedDate = calendarDate(date);
      _showAllTasks = false;
    });
  }

  Future<void> _openEditor({CareTask? task}) async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final savedId = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => TaskEditorPage(
          session: session,
          task: task,
          initialDate: _selectedDate,
        ),
      ),
    );
    if (!mounted || savedId == null || !session.isLoaded) return;
    final saved = session.tasks.where((task) => task.id == savedId).firstOrNull;
    if (saved == null) {
      if (session.recurrences.any((r) => r.id == savedId)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Repeating schedule added. Open Repeating tasks to view it.',
            ),
          ),
        );
      }
      return;
    }
    _selectDate(saved.scheduledAt);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(task == null ? 'Task added.' : 'Task updated.')),
      );
  }

  void _openDetails(CareTask task) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => TaskDetailPage(session: session, taskId: task.id),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final pending = session.pendingTasks.toList()..sort(_byTime);
    final now = session.date;
    final overdue = pending
        .where((task) => task.scheduledAt.isBefore(now))
        .toList();
    final upcoming = pending
        .where((task) => !task.scheduledAt.isBefore(now))
        .firstOrNull;
    final next = upcoming ?? pending.firstOrNull;
    final activities =
        session.tasks
            .where((task) => calendarDate(task.scheduledAt) == _selectedDate)
            .toList()
          ..sort(_byTime);
    final isToday = _selectedDate == calendarDate(now);
    final awaiting = session.handovers
        .where(
          (h) =>
              session.handoverNeedsReview(h) &&
              h.incomingCaregiverId == session.activeCaregiver.id,
        )
        .length;
    return CarePage(
      key: const PageStorageKey('today'),
      children: [
        CarePanel(
          glass: true,
          child: Row(
            children: [
              InitialsAvatar(name: session.patient.name, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.patient.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      session.isDemo
                          ? 'Fictional demo patient'
                          : 'Shared patient care',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: CareTokens.muted),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.volunteer_activism_outlined,
                color: CareTokens.teal,
                size: 22,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const CareHeading('Upcoming activity'),
        const SizedBox(height: 4),
        if (next != null)
          InkWell(
            key: const ValueKey('view-next-task'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => _openDetails(next),
            child: Padding(
              key: const ValueKey('next-pending-task'),
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Icon(
                    Icons.task_alt_outlined,
                    size: 22,
                    color: upcoming == null
                        ? CareTokens.error
                        : CareTokens.teal,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          timestampLabel(next.scheduledAt),
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: upcoming == null
                                    ? CareTokens.error
                                    : CareTokens.teal,
                              ),
                        ),
                        Text(
                          next.title,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        if (upcoming == null)
                          const Text(
                            'Overdue · needs attention',
                            style: TextStyle(
                              color: CareTokens.error,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: CareTokens.muted,
                  ),
                ],
              ),
            ),
          )
        else
          CareEmptyState(
            title: session.tasks.isEmpty
                ? 'No tasks yet'
                : 'All scheduled tasks are complete.',
            message: 'Add a task to your shared care plan.',
          ),
        if (overdue.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('view-overdue'),
              style: TextButton.styleFrom(
                foregroundColor: CareTokens.error,
                padding: EdgeInsets.zero,
              ),
              onPressed: () => Scrollable.ensureVisible(
                _overduePanel.currentContext!,
                alignment: .1,
                duration: CareMotion.duration(context),
              ),
              icon: const Icon(Icons.error_outline, size: 18),
              label: Text(
                '${overdue.length} overdue ${overdue.length == 1 ? 'task' : 'tasks'} · View',
              ),
            ),
          ),
        const Divider(),
        const SizedBox(height: 4),
        WeekStrip(
          selectedDate: _selectedDate,
          onToday: () => _selectDate(session.date),
          taskDates: session.tasks
              .map((task) => calendarDate(task.scheduledAt))
              .toSet(),
          onSelected: _selectDate,
        ),
        const SizedBox(height: 16),
        CarePanel(
          key: const ValueKey('task-progress-summary'),
          glass: true,
          color: CareTokens.mint,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CareHeading('Care progress'),
              const SizedBox(height: 8),
              Text(
                '${session.completedTaskCount} of ${session.tasks.length} tasks complete',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Semantics(
                label:
                    '${session.completedTaskCount} of ${session.tasks.length} tasks complete',
                child: ExcludeSemantics(
                  child: LinearProgressIndicator(
                    value: session.tasks.isEmpty
                        ? 0
                        : session.completedTaskCount / session.tasks.length,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        CarePanel(
          padding: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      isToday
                          ? 'Today’s activities'
                          : 'Activities · ${dateLabel(_selectedDate)}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  TextButton.icon(
                    key: const ValueKey('add-task'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ),
                    onPressed:
                        session.isReadOnly ||
                            session.caregivers.isEmpty ||
                            (session.isSaving || session.isLoading)
                        ? null
                        : () => _openEditor(),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add task'),
                  ),
                ],
              ),
              if (session.caregivers.isEmpty)
                const Text(
                  'Invite a caregiver from Care Circle before assigning tasks.',
                ),
              if (activities.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'No activities for ${dateLabel(_selectedDate)}. Add a task or choose another date.',
                    key: const ValueKey('empty-activities'),
                  ),
                )
              else
                for (
                  var index = 0;
                  index <
                      (_showAllTasks
                          ? activities.length
                          : activities.length.clamp(0, _taskPreview));
                  index++
                ) ...[
                  if (index > 0) const Divider(),
                  TaskCard(
                    task: activities[index],
                    now: now,
                    assignedTo: activities[index].assignedCaregiverId == null
                        ? null
                        : session
                              .caregiverById(
                                activities[index].assignedCaregiverId!,
                              )
                              .name,
                    completedBy: activities[index].completion == null
                        ? null
                        : session
                              .caregiverById(
                                activities[index].completion!.caregiverId,
                              )
                              .name,
                    onComplete:
                        (session.isSaving || session.isLoading) ||
                            !session.canCompleteTasks
                        ? null
                        : () => session.recordCompletion(activities[index].id),
                    onEdit: session.isReadOnly
                        ? null
                        : () => _openEditor(task: activities[index]),
                    onDetails: () => _openDetails(activities[index]),
                  ),
                ],
              if (activities.length > _taskPreview)
                TextButton.icon(
                  key: const ValueKey('show-all-tasks'),
                  onPressed: () =>
                      setState(() => _showAllTasks = !_showAllTasks),
                  icon: Icon(
                    _showAllTasks ? Icons.expand_less : Icons.expand_more,
                  ),
                  label: Text(
                    _showAllTasks
                        ? 'Show fewer tasks'
                        : 'Show all ${activities.length} tasks',
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (session.supportsRecurrence)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('view-recurring-tasks'),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => RecurringTasksPage(session: session),
                ),
              ),
              icon: const Icon(Icons.repeat),
              label: const Text('Repeating tasks'),
            ),
          ),
        const SizedBox(height: 4),
        Text(
          'Recording as ${session.activeCaregiver.name}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (session.isDemo)
          Text(
            'Switch demo caregiver in Care Circle.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: CareTokens.muted),
          ),
        const SizedBox(height: 20),
        CarePanel(
          key: _overduePanel,
          padding: 16,
          child: Column(
            key: const ValueKey('overdue-section'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (overdue.isNotEmpty) ...[
                const Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: 36,
                    height: 3,
                    child: ColoredBox(color: CareTokens.error),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              CareHeading(
                'Overdue (${overdue.length})',
                subtitle:
                    'Unfinished tasks scheduled before now, across all dates.',
              ),
              if (overdue.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'No overdue tasks. Your care plan is up to date.',
                  ),
                )
              else
                for (
                  var index = 0;
                  index <
                      (_showAllOverdue
                          ? overdue.length
                          : overdue.length.clamp(0, _overduePreview));
                  index++
                ) ...[
                  if (index > 0) const Divider(),
                  OverdueTaskTile(
                    task: overdue[index],
                    assignment: session.taskAssignmentLabel(overdue[index]),
                    onOpen: () => _openDetails(overdue[index]),
                  ),
                ],
              if (overdue.length > _overduePreview)
                TextButton.icon(
                  key: const ValueKey('show-all-overdue'),
                  onPressed: () =>
                      setState(() => _showAllOverdue = !_showAllOverdue),
                  icon: Icon(
                    _showAllOverdue ? Icons.expand_less : Icons.expand_more,
                  ),
                  label: Text(
                    _showAllOverdue
                        ? 'Show fewer overdue tasks'
                        : 'Show all ${overdue.length} overdue tasks',
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        CarePhotoBanner(
          title: 'Care continues, together.',
          subtitle: awaiting == 0
              ? 'Care notes and handover history, in one place.'
              : '$awaiting ${awaiting == 1 ? 'handover awaits' : 'handovers await'} your acknowledgment.',
          actionLabel: 'Open handover',
          onPressed: widget.onOpenHandover,
        ),
      ],
    );
  }
}
