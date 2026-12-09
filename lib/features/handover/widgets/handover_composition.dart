import 'package:flutter/material.dart';

import '../../../app/app_images.dart';
import '../../../shared/formatters.dart';
import '../../../shared/models/care_models.dart';
import '../../../shared/state/care_state.dart';
import '../../../shared/widgets/care_notebook_backdrop.dart';
import '../../../shared/widgets/care_notebook_palette.dart';
import '../../../shared/widgets/care_photo.dart';

/// Page-specific composition. State, routes and mutation actions stay with the page.
class HandoverCanvas extends StatelessWidget {
  const HandoverCanvas({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => CareNotebookTheme(
    child: CareNotebookBackdrop(
      child: Material(
        type: MaterialType.transparency,
        child: FocusTraversalGroup(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    MediaQuery.sizeOf(context).width < 360 ? 16 : 20,
                    20,
                    MediaQuery.sizeOf(context).width < 360 ? 16 : 20,
                    32,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class HandoverShiftHero extends StatelessWidget {
  const HandoverShiftHero({
    super.key,
    required this.patientName,
    required this.caregiverName,
    required this.roleLabel,
    required this.pendingCount,
    required this.reviewCount,
    this.image = AppImages.careHeroAsset,
  });
  final String patientName;
  final String caregiverName;
  final String roleLabel;
  final int pendingCount;
  final int reviewCount;
  final CareHeroAsset image;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CareNotebookAvatar(name: patientName, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CARE FOR',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: CareNotebookColors.muted),
                ),
                Text(
                  patientName,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 3),
                Text(
                  '$roleLabel · $caregiverName',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: CareNotebookColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
      Container(
        key: const ValueKey('handover-shift-hero'),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: CareNotebookColors.forest,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final copy = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SHIFT TRANSFER',
                      style: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(color: const Color(0xFFC9E1D6)),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Shift\nhandover',
                      style: Theme.of(context).textTheme.headlineLarge
                          ?.copyWith(
                            color: Colors.white,
                            fontSize:
                                constraints.maxWidth < 280 ||
                                    MediaQuery.textScalerOf(context).scale(34) >
                                        50
                                ? 24
                                : 34,
                            height: 1.05,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.1,
                          ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'A clear record for the next caregiver.',
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: const Color(0xFFE2EFE7)),
                    ),
                  ],
                );
                final photo = ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(height: 146, child: CarePhoto(image: image)),
                );
                if (constraints.maxWidth >= 300 &&
                    MediaQuery.textScalerOf(context).scale(14) <= 20) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: copy),
                      const SizedBox(width: 14),
                      SizedBox(width: 118, child: photo),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [copy, const SizedBox(height: 16), photo],
                );
              },
            ),
            const SizedBox(height: 20),
            const Divider(height: 1, color: Color(0xFF4D8A79)),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _HeroCount(
                    value: pendingCount,
                    label: 'Pending tasks',
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _HeroCount(
                    value: reviewCount,
                    label: 'For your review',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ],
  );
}

class _HeroCount extends StatelessWidget {
  const _HeroCount({required this.value, required this.label});
  final int value;
  final String label;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        value.toString().padLeft(2, '0'),
        style: Theme.of(context).textTheme.headlineSmall
            ?.copyWith(color: Colors.white),
      ),
      Text(
        label,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: const Color(0xFFE2EFE7)),
      ),
    ],
  );
}

class HandoverPrimaryActions extends StatelessWidget {
  const HandoverPrimaryActions({
    super.key,
    this.compose,
    required this.history,
  });
  final Widget? compose;
  final Widget history;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 18),
    child: LayoutBuilder(
      builder: (context, constraints) {
        if (compose != null &&
            constraints.maxWidth >= 340 &&
            MediaQuery.textScalerOf(context).scale(14) <= 20) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: compose!),
              const SizedBox(width: 10),
              Expanded(child: history),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (compose != null) ...[compose!, const SizedBox(height: 8)],
            history,
          ],
        );
      },
    ),
  );
}

class HandoverRecordPresentation extends StatelessWidget {
  const HandoverRecordPresentation({
    super.key,
    required this.session,
    required this.handover,
    required this.onOpen,
    this.featured = false,
    this.keyPrefix = 'handover-history',
  });
  final CareState session;
  final Handover handover;
  final VoidCallback onOpen;
  final bool featured;
  final String keyPrefix;
  @override
  Widget build(BuildContext context) {
    final sender = session.caregiverById(handover.outgoingCaregiverId).name;
    final recipient = session.caregiverById(handover.incomingCaregiverId).name;
    final unavailable =
        handover.isAwaiting &&
        !session.isCircleMember(handover.incomingCaregiverId);
    final status = handover.isCanceled
        ? 'Canceled'
        : unavailable
        ? 'Recipient no longer a member'
        : handover.acknowledgment != null
        ? 'Acknowledged'
        : 'Awaiting acknowledgment';
    final color = handover.isCanceled
        ? CareNotebookColors.error
        : unavailable
        ? CareNotebookColors.muted
        : handover.acknowledgment != null
        ? CareNotebookColors.forest
        : CareNotebookColors.warning;
    final icon = handover.isCanceled
        ? Icons.cancel_outlined
        : unavailable
        ? Icons.person_off_outlined
        : handover.acknowledgment != null
        ? Icons.check_circle_outline
        : Icons.schedule_outlined;
    final snapshot = handover.pendingTaskSnapshot;
    if (featured) {
      return Material(
        color: handover.isCanceled
            ? CareNotebookColors.rose
            : const Color(0xFFDCECE2),
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(8),
            topRight: Radius.circular(28),
            bottomLeft: Radius.circular(28),
            bottomRight: Radius.circular(8),
          ),
        ),
        child: ListTile(
          key: ValueKey('featured-transfer-${handover.id}'),
          onTap: onOpen,
          contentPadding: EdgeInsets.zero,
          title: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'CARE TRANSFER RECORD',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(letterSpacing: 1),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(icon, size: 17, color: color),
                    Text(
                      status,
                      style: Theme.of(context).textTheme.labelLarge
                          ?.copyWith(color: color),
                    ),
                  ],
                ),
                const Divider(height: 28),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final from = _TransferIdentity(label: 'From', name: sender);
                    final to = _TransferIdentity(label: 'To', name: recipient);
                    if (MediaQuery.textScalerOf(context).scale(14) <= 20) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: from),
                          const Padding(
                            padding: EdgeInsets.fromLTRB(6, 34, 6, 0),
                            child: Icon(
                              Icons.east_rounded,
                              size: 24,
                              color: CareNotebookColors.forest,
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
                          padding: EdgeInsets.symmetric(vertical: 10),
                          child: Icon(Icons.south_rounded, size: 20),
                        ),
                        to,
                      ],
                    );
                  },
                ),
                const Divider(height: 28),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final sent = _RecordMeta(
                      label: 'Sent',
                      value: timestampLabel(handover.writtenAt),
                    );
                    final tasks = _RecordMeta(
                      label: 'Tasks included',
                      value: snapshot == null
                          ? 'Snapshot unavailable'
                          : '${snapshot.length} pending when sent',
                    );
                    if (MediaQuery.textScalerOf(context).scale(14) <= 20) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: sent),
                          const SizedBox(width: 18),
                          Expanded(child: tasks),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [sent, const SizedBox(height: 14), tasks],
                    );
                  },
                ),
                if (snapshot?.isNotEmpty == true) ...[
                  const SizedBox(height: 10),
                  Text(
                    snapshot!.take(2).map((t) => t.title).join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: CareNotebookColors.muted),
                  ),
                ],
                const Divider(height: 28),
                Text(
                  'Care note',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  handover.note,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(height: 1.5),
                ),
                if (handover.cancellation case final cancellation?) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Reason: ${cancellation.reason}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    'Canceled by ${session.caregiverById(cancellation.caregiverId).name}\n${timestampLabel(cancellation.recordedAt)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton.icon(
                  key: ValueKey('open-handover-${handover.id}'),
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
    return ListTile(
      key: ValueKey('$keyPrefix-${handover.id}'),
      onTap: onOpen,
      tileColor: Colors.transparent,
      contentPadding: const EdgeInsets.fromLTRB(24, 4, 0, 12),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(icon, size: 16, color: color),
              Text(
                status,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: color),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Semantics(
            label: 'From $sender to $recipient',
            child: ExcludeSemantics(
              child: Wrap(
                spacing: 5,
                runSpacing: 3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(sender, style: Theme.of(context).textTheme.titleSmall),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    size: 15,
                    color: CareNotebookColors.emerald,
                  ),
                  Text(
                    recipient,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ],
              ),
            ),
          ),
          Text(
            'Sent ${timestampLabel(handover.writtenAt)}',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: CareNotebookColors.muted),
          ),
          Text(
            handover.outgoingCaregiverId == session.activeCaregiver.id
                ? 'Sent by you'
                : handover.incomingCaregiverId == session.activeCaregiver.id
                ? 'Received by you'
                : 'Care circle handover',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: CareNotebookColors.muted),
          ),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Text(handover.note, maxLines: 2, overflow: TextOverflow.ellipsis),
          Text(
            snapshot == null
                ? 'Task snapshot unavailable'
                : '${snapshot.length} ${snapshot.length == 1 ? 'task' : 'tasks'} pending when sent',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: CareNotebookColors.muted),
          ),
          if (handover.cancellation case final cancellation?) ...[
            const SizedBox(height: 8),
            Text(
              'Reason: ${cancellation.reason}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              'Canceled by ${session.caregiverById(cancellation.caregiverId).name}\n${timestampLabel(cancellation.recordedAt)}',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: CareNotebookColors.muted),
            ),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: onOpen,
              child: const Text('View handover'),
            ),
          ),
        ],
      ),
    );
  }
}

class _TransferIdentity extends StatelessWidget {
  const _TransferIdentity({required this.label, required this.name});
  final String label;
  final String name;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        label,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: CareNotebookColors.muted),
      ),
      const SizedBox(height: 6),
      CareNotebookAvatar(name: name, size: 38),
      const SizedBox(height: 6),
      Text(
        name,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleSmall,
      ),
    ],
  );
}

class _RecordMeta extends StatelessWidget {
  const _RecordMeta({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: CareNotebookColors.muted),
      ),
      const SizedBox(height: 4),
      Text(value, style: Theme.of(context).textTheme.labelLarge),
    ],
  );
}

class HandoverTimeline extends StatelessWidget {
  const HandoverTimeline({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(left: BorderSide(color: CareNotebookColors.emerald)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

class HandoverSectionHeading extends StatelessWidget {
  const HandoverSectionHeading(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 24, 0, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 5),
          Text(
            subtitle!,
            style: const TextStyle(color: CareNotebookColors.muted),
          ),
        ],
      ],
    ),
  );
}
