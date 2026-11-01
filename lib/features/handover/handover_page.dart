import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../shared/formatters.dart';
import '../../shared/models/care_models.dart';
import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_page.dart';
import 'handover_detail_page.dart';
import 'handover_editor_page.dart';
import 'widgets/handover_summary_card.dart';
import 'widgets/handover_history_tile.dart';

enum _HistoryFilter { all, received, sent }

class HandoverPage extends StatefulWidget {
  const HandoverPage({super.key, required this.session});
  final CareState session;

  @override
  State<HandoverPage> createState() => _HandoverPageState();
}

class _HandoverPageState extends State<HandoverPage> {
  CareState get session => widget.session;
  final _historySection = GlobalKey();
  _HistoryFilter _historyFilter = _HistoryFilter.all;

  @override
  void didUpdateWidget(covariant HandoverPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      _historyFilter = _HistoryFilter.all;
    }
  }

  void _showHistory() {
    final section = _historySection.currentContext;
    if (section == null) return;
    Scrollable.ensureVisible(
      section,
      duration: CareMotion.duration(context),
      alignment: 0,
    );
  }

  Future<void> _create(BuildContext context) async {
    final savedId = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => HandoverEditorPage(session: session)),
    );
    if (!context.mounted || !session.isLoaded) return;
    if (savedId == null) {
      if (session.handoverDraft?.checkHistoryBeforeRetry == true) {
        _showHistory();
      }
      return;
    }
    final record = session.handovers.where((h) => h.id == savedId).firstOrNull;
    if (record == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not open the saved handover. Refresh care data to check its status before sending again.',
          ),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Handover sent to ${session.caregiverById(record.incomingCaregiverId).name}.',
          ),
        ),
      );
    _open(context, record);
  }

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
    final history = session.handovers.toList()
      ..sort((first, second) {
        final time = second.writtenAt.compareTo(first.writtenAt);
        return time == 0 ? first.id.compareTo(second.id) : time;
      });
    final awaiting = history
        .where(
          (record) =>
              session.handoverNeedsReview(record) &&
              record.incomingCaregiverId == session.activeCaregiver.id,
        )
        .toList();
    final featured = awaiting.isEmpty ? history.firstOrNull : awaiting.first;
    // History is always based on the complete membership-checked circle read.
    // Direction filters never use the awaiting queue or exclude terminal states.
    final received = history
        .where(
          (record) => record.incomingCaregiverId == session.activeCaregiver.id,
        )
        .toList();
    final sent = history
        .where(
          (record) => record.outgoingCaregiverId == session.activeCaregiver.id,
        )
        .toList();
    final visibleHistory = switch (_historyFilter) {
      _HistoryFilter.all => history,
      _HistoryFilter.received => received,
      _HistoryFilter.sent => sent,
    };
    return CarePage(
      key: const PageStorageKey('handover'),
      children: [
        CarePageHeader(
          title: 'Handover',
          subtitle: 'Shared care for ${session.patient.name}',
          action: session.isDemo || session.activeCaregiver.role == 'caregiver'
              ? FilledButton.icon(
                  key: const ValueKey('create-handover'),
                  // Local composition does not need a pending cloud refresh to finish.
                  // The draft permission still enforces caregiver membership/expiry;
                  // review and sending keep their separate online checks.
                  onPressed:
                      !session.canComposeHandover ||
                          session.isSaving ||
                          (session.isLoading && !session.canEditHandoverDraft)
                      ? null
                      : () => _create(context),
                  icon: const Icon(Icons.note_add_outlined),
                  label: Text(
                    session.handoverDraft == null
                        ? session.supportsHandoverDrafts
                              ? 'Write draft'
                              : 'Create handover'
                        : 'Continue draft',
                  ),
                )
              : null,
        ),
        if (session.supportsHandoverDrafts &&
            session.handoverDraft != null) ...[
          const SizedBox(height: CareTokens.medium),
          const CareHeading('Draft — not sent', icon: Icons.edit_note),
          Text(
            session.draftError != null
                ? 'Draft storage needs attention. Open Continue draft to retry.'
                : session.hasUnsavedDraft || session.isDraftSaving
                ? 'Saving draft on this device…'
                : 'Saved on this device. Open Continue draft to edit or review before sending.',
          ),
          if (session.handoverDraft!.checkHistoryBeforeRetry)
            const Text(
              'A previous send may have succeeded. Check history before retrying to avoid sending twice.',
            ),
        ],
        if (!session.canSendHandover && !session.isReadOnly) ...[
          const SizedBox(height: 12),
          Text(
            session.activeCaregiver.role == 'patient'
                ? 'View care notes shared by your caregivers. Acknowledgment is handled by the selected recipient.'
                : 'Invite another caregiver from Care Circle before sending a handover.',
          ),
        ],
        const SizedBox(height: CareTokens.small),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('view-handover-history'),
            onPressed: _showHistory,
            icon: const Icon(Icons.history),
            label: Text('View history (${history.length})'),
          ),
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
        if (awaiting.isEmpty &&
            featured != null &&
            (session.isDemo ||
                session.activeCaregiver.role == 'caregiver')) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.check_circle_outline,
                size: 20,
                color: CareTokens.teal,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  history.every((h) => h.acknowledgment != null)
                      ? 'All handovers acknowledged'
                      : 'No handovers awaiting your review',
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: CareTokens.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: CareTokens.medium),
        ],
        if (featured != null)
          HandoverSummaryCard(
            session: session,
            handover: featured,
            onOpen: () => _open(context, featured),
          ),
        if (awaiting.length > 1) ...[
          const SizedBox(height: CareTokens.large),
          const CareHeading('Also for your review'),
          const SizedBox(height: CareTokens.medium),
          for (final record in awaiting.skip(1)) ...[
            HandoverHistoryTile(
              session: session,
              handover: record,
              keyPrefix: 'awaiting',
              onOpen: () => _open(context, record),
            ),
            const SizedBox(height: CareTokens.medium),
          ],
        ],
        const SizedBox(height: CareTokens.section),
        CareHeading(
          key: _historySection,
          'Handover history',
          subtitle: 'Sent and received · all statuses, newest first.',
        ),
        const SizedBox(height: CareTokens.small),
        Wrap(
          spacing: CareTokens.small,
          runSpacing: CareTokens.small,
          children: [
            for (final filter in _HistoryFilter.values)
              ChoiceChip(
                key: ValueKey('handover-history-filter-${filter.name}'),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                selected: _historyFilter == filter,
                onSelected: (_) => setState(() => _historyFilter = filter),
                label: Text(switch (filter) {
                  _HistoryFilter.all => 'All (${history.length})',
                  _HistoryFilter.received => 'Received (${received.length})',
                  _HistoryFilter.sent => 'Sent (${sent.length})',
                }),
              ),
          ],
        ),
        const SizedBox(height: CareTokens.large),
        if (visibleHistory.isEmpty)
          CareEmptyState(
            title: switch (_historyFilter) {
              _HistoryFilter.all => 'No handover history yet',
              _HistoryFilter.received => 'No received handovers',
              _HistoryFilter.sent => 'No sent handovers',
            },
            message:
                'History for ${session.patient.name} includes awaiting, acknowledged and canceled records. Choose All to see every handover shared with this circle.',
          ),
        for (final record in visibleHistory)
          // Let the tile lay out at its actual text width. IntrinsicHeight
          // underestimated wrapped cancellation metadata beside the chevron,
          // leaving painted text outside the row's visible/tappable bounds.
          Stack(
            children: [
              const PositionedDirectional(
                start: 11,
                top: 34,
                bottom: 0,
                width: 2,
                child: ColoredBox(color: CareTokens.border),
              ),
              PositionedDirectional(
                start: 7,
                top: 24,
                width: 10,
                height: 10,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: record.isCanceled
                        ? CareTokens.muted
                        : record.acknowledgment == null
                        ? CareTokens.warning
                        : CareTokens.success,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: 24,
                  bottom: CareTokens.medium,
                ),
                child: HandoverHistoryTile(
                  session: session,
                  handover: record,
                  onOpen: () => _open(context, record),
                ),
              ),
            ],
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
                  '${timestampLabel(task.scheduledAt)} · Pending\n${session.taskAssignmentLabel(task)}${task.details.isEmpty ? '' : '\n${task.details}'}',
                ),
              ),
            ),
            const SizedBox(height: CareTokens.medium),
          ],
      ],
    );
  }
}
