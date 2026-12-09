import 'package:flutter/material.dart';

import '../../app/app_images.dart';
import '../../app/design_tokens.dart';
import '../../shared/formatters.dart';
import '../../shared/models/care_models.dart';
import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_notebook_palette.dart';
import 'handover_detail_page.dart';
import 'handover_editor_page.dart';
import 'widgets/handover_composition.dart';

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
    return HandoverCanvas(
      key: const PageStorageKey('handover'),
      children: [
        HandoverShiftHero(
          image: session.isDemo
              ? AppImages.careHeroAsset
              : AppImages.authenticatedCareHero,
          patientName: session.patient.name,
          caregiverName: session.activeCaregiver.name,
          roleLabel: session.isDemo
              ? 'Demo caregiver'
              : session.activeCaregiver.role == 'patient'
              ? 'Patient'
              : 'Caregiver',
          pendingCount: pendingTasks.length,
          reviewCount: awaiting.length,
        ),
        HandoverPrimaryActions(
          key: const ValueKey('handover-primary-actions'),
          compose: session.isDemo || session.activeCaregiver.role == 'caregiver'
              ? FilledButton.icon(
                  key: const ValueKey('create-handover'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                  ),
                  onPressed:
                      !session.canComposeHandover ||
                          session.isSaving ||
                          (session.isLoading && !session.canEditHandoverDraft)
                      ? null
                      : () => _create(context),
                  icon: const Icon(Icons.edit_note_outlined, size: 18),
                  label: Text(
                    session.handoverDraft == null
                        ? session.supportsHandoverDrafts
                              ? 'Write draft'
                              : 'Create handover'
                        : 'Continue draft',
                  ),
                )
              : null,
          history: OutlinedButton.icon(
            key: const ValueKey('view-handover-history'),
            onPressed: _showHistory,
            icon: const Icon(Icons.history, size: 18),
            label: Text('View history (${history.length})'),
          ),
        ),
        if (session.supportsHandoverDrafts && session.handoverDraft != null)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: CareNotebookColors.tasks,
              border: Border(
                left: BorderSide(color: CareNotebookColors.forest, width: 3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Draft — not sent',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  session.draftError != null
                      ? 'Draft storage needs attention. Open Continue draft to retry.'
                      : session.hasUnsavedDraft || session.isDraftSaving
                      ? 'Saving draft on this device…'
                      : 'Saved on this device. Open Continue draft to edit or review before sending.',
                ),
                if (session.handoverDraft!.checkHistoryBeforeRetry) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'A previous send may have succeeded. Check history before retrying to avoid sending twice.',
                  ),
                ],
              ],
            ),
          ),
        if (!session.canSendHandover && !session.isReadOnly) ...[
          const SizedBox(height: 12),
          Text(
            session.activeCaregiver.role == 'patient'
                ? 'View care notes shared by your caregivers. Acknowledgment is handled by the selected recipient.'
                : 'Invite another caregiver from Care Circle before sending a handover.',
          ),
        ],
        HandoverSectionHeading(
          awaiting.isEmpty
              ? 'Latest handover'
              : 'Needs your review (${awaiting.length})',
        ),
        if (featured == null) ...[
          Text(
            'No handovers yet',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            'Handovers need two caregivers in the circle. A caregiver can send a note and pending-task snapshot to another caregiver.',
          ),
        ] else
          HandoverRecordPresentation(
            session: session,
            handover: featured,
            featured: true,
            onOpen: () => _open(context, featured),
          ),
        if (awaiting.isEmpty &&
            featured != null &&
            (session.isDemo ||
                session.activeCaregiver.role == 'caregiver')) ...[
          const SizedBox(height: 12),
          Text(
            history.every((h) => h.acknowledgment != null)
                ? 'All handovers acknowledged'
                : 'No handovers awaiting your review',
            style: const TextStyle(color: CareNotebookColors.muted),
          ),
        ],
        if (awaiting.isEmpty &&
            featured != null &&
            !session.isDemo &&
            session.activeCaregiver.role == 'patient') ...[
          const SizedBox(height: 12),
          const Text(
            'Caregivers review and acknowledge the notes addressed to them.',
          ),
        ],
        if (awaiting.length > 1) ...[
          const HandoverSectionHeading('Also for your review'),
          HandoverTimeline(
            children: [
              for (final record in awaiting.skip(1))
                HandoverRecordPresentation(
                  session: session,
                  handover: record,
                  keyPrefix: 'awaiting',
                  onOpen: () => _open(context, record),
                ),
            ],
          ),
        ],
        HandoverSectionHeading(
          'Handover history',
          key: _historySection,
          subtitle: 'Sent and received · all statuses, newest first.',
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final filter in _HistoryFilter.values)
              ChoiceChip(
                key: ValueKey('handover-history-filter-${filter.name}'),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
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
        const SizedBox(height: 18),
        if (visibleHistory.isEmpty) ...[
          Text(switch (_historyFilter) {
            _HistoryFilter.all => 'No handover history yet',
            _HistoryFilter.received => 'No received handovers',
            _HistoryFilter.sent => 'No sent handovers',
          }, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            'History for ${session.patient.name} includes awaiting, acknowledged and canceled records. Choose All to see every handover shared with this circle.',
          ),
        ] else
          HandoverTimeline(
            key: const ValueKey('handover-history-track'),
            children: [
              for (final record in visibleHistory)
                HandoverRecordPresentation(
                  session: session,
                  handover: record,
                  onOpen: () => _open(context, record),
                ),
            ],
          ),
        HandoverSectionHeading(
          'Pending tasks (${pendingTasks.length})',
          subtitle: 'Current tasks shared with Today. This list changes as care is updated.',
        ),
        if (pendingTasks.isEmpty)
          Text(
            session.tasks.isEmpty
                ? 'No care tasks have been scheduled yet.'
                : 'All scheduled care tasks are complete.',
          )
        else
          Column(
            children: [
              for (var i = 0; i < pendingTasks.length; i++) ...[
                const Divider(height: 1),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  title: Text(pendingTasks[i].title),
                  subtitle: Text(
                    '${timestampLabel(pendingTasks[i].scheduledAt)} · Pending\n${session.taskAssignmentLabel(pendingTasks[i])}${pendingTasks[i].details.isEmpty ? '' : '\n${pendingTasks[i].details}'}',
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }
}
