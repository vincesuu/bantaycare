import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../shared/state/care_state.dart';
import '../../shared/models/care_models.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_photo.dart';
import '../../shared/widgets/reset_demo_button.dart';

class CareCirclePage extends StatelessWidget {
  const CareCirclePage({super.key, required this.session, this.accountActions});
  final CareState session;
  final Widget? accountActions;

  Future<void> _remove(BuildContext context, Caregiver caregiver) async {
    final count = session.pendingAssignmentCount(caregiver.id);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('Remove ${caregiver.name}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$count pending ${count == 1 ? 'assignment' : 'assignments'} will need reassignment.',
            ),
            const SizedBox(height: 12),
            const Text(
              'This caregiver will lose access to this circle. Completed task records and handover history will be kept. Their other circles are unaffected.',
            ),
            if (session.supportsRecurrence)
              const Text(
                'Repeating schedules assigned to them will generate unassigned tasks. Reassign individual occurrences from Today.',
              ),
            const SizedBox(height: 8),
            const Text(
              'The assignment count may change before removal is confirmed.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep caregiver'),
          ),
          FilledButton(
            key: const ValueKey('confirm-remove-caregiver'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove caregiver'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final removed = await session.removeCaregiver(caregiver.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            removed
                ? '${caregiver.name} removed. Pending tasks need assignment.'
                : 'Removal was not confirmed. Check the message and refresh care data before trying again.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => CarePage(
    key: const PageStorageKey('care-circle'),
    children: [
      Semantics(
        header: true,
        child: Text(
          'Care Circle',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
      ),
      const SizedBox(height: 4),
      const Text('A shared plan. A circle of support.'),
      const SizedBox(height: CareTokens.section),
      ClipRRect(
        borderRadius: BorderRadius.circular(CareTokens.radius),
        child: const SizedBox(height: 140, child: CarePhoto()),
      ),
      const SizedBox(height: CareTokens.medium),
      const CareHeading('Patient'),
      const SizedBox(height: 12),
      PatientSummary(patient: session.patient, isDemo: session.isDemo),
      const SizedBox(height: CareTokens.section),
      if (session.isDemo)
        CarePanel(
          glass: true,
          color: CareTokens.mint,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CareHeading('Demo profile', icon: Icons.badge_outlined),
              const SizedBox(height: CareTokens.small),
              const Text(
                'Choose whose name is recorded for new actions in this local demo.',
              ),
              const SizedBox(height: CareTokens.large),
              DropdownButtonFormField<String>(
                key: ValueKey('caregiver-${session.activeCaregiver.id}'),
                initialValue: session.activeCaregiver.id,
                isExpanded: true,
                isDense: false,
                itemHeight: null,
                decoration: const InputDecoration(
                  labelText: 'Acting as (demo)',
                ),
                items: [
                  for (final caregiver in session.caregivers)
                    DropdownMenuItem(
                      value: caregiver.id,
                      child: Text(caregiver.name),
                    ),
                ],
                onChanged: (id) {
                  if (id != null) session.selectCaregiver(id);
                },
              ),
              const SizedBox(height: CareTokens.medium),
              const Text(
                'Profile switching is demo behavior. Both caregivers share the same care records.',
              ),
            ],
          ),
        ),
      const SizedBox(height: CareTokens.section),
      if (session.caregivers.isEmpty)
        const CareEmptyState(
          title: 'No caregivers yet',
          message: 'Create an invite below and share it with your caregiver.',
        ),
      CareHeading(
        'People',
        subtitle:
            '${session.caregivers.length} ${session.caregivers.length == 1 ? 'caregiver' : 'caregivers'} in ${session.patient.name}’s circle',
      ),
      const SizedBox(height: CareTokens.medium),
      for (final caregiver in session.caregivers) ...[
        CarePanel(
          key: ValueKey('caregiver-card-${caregiver.id}'),
          glass: true,
          color: caregiver.id == session.activeCaregiver.id
              ? CareTokens.mint
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InitialsAvatar(name: caregiver.name),
                  const SizedBox(width: CareTokens.medium),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          caregiver.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          caregiver.role == 'patient' ? 'Patient' : 'Caregiver',
                        ),
                        if (session.isDemo)
                          Text(
                            'Fictional demo caregiver',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: CareTokens.muted),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              if (caregiver.id == session.activeCaregiver.id) ...[
                const SizedBox(height: CareTokens.medium),
                Align(
                  alignment: Alignment.centerLeft,
                  child: CareStatusChip(
                    label: session.isDemo
                        ? 'Active demo profile'
                        : 'Your signed-in account',
                    tone: CareTone.info,
                    icon: Icons.check_circle_outline,
                  ),
                ),
              ],
              if (!session.isDemo &&
                  session.activeCaregiver.id == session.patient.id) ...[
                const SizedBox(height: CareTokens.medium),
                Text(
                  '${session.pendingAssignmentCount(caregiver.id)} pending assignments',
                ),
                const SizedBox(height: 8),
                const Divider(),
                CareActionRow(
                  key: ValueKey('remove-caregiver-${caregiver.id}'),
                  label: 'Remove caregiver',
                  icon: Icons.person_remove_outlined,
                  destructive: true,
                  onTap: session.canRemoveCaregiver(caregiver.id)
                      ? () => _remove(context, caregiver)
                      : null,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: CareTokens.medium),
      ],
      const SizedBox(height: CareTokens.section),
      if (!session.isDemo) ...[
        if (accountActions != null)
          accountActions!
        else
          CarePanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const CareHeading('Your account'),
                const SizedBox(height: 8),
                Text(
                  session.activeCaregiver.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  session.activeCaregiver.role == 'patient'
                      ? 'Patient'
                      : 'Caregiver',
                ),
              ],
            ),
          ),
      ],
      const SizedBox(height: CareTokens.medium),
      if (session.isDemo)
        const CareHeading(
          'Local demo data',
          subtitle: 'Saved on this device. Resetting replaces your tasks and handover history with the fictional starting data.',
        ),
      const SizedBox(height: CareTokens.medium),
      if (session.isDemo)
        Align(
          alignment: Alignment.centerLeft,
          child: ResetDemoButton(session: session),
        ),
    ],
  );
}
