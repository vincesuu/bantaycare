import 'package:flutter/material.dart';

import '../../app/app_images.dart';
import '../../app/design_tokens.dart';
import '../../shared/state/care_state.dart';
import '../../shared/models/care_models.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_notebook.dart';
import '../../shared/widgets/care_notebook_palette.dart';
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
  Widget build(BuildContext context) => CareNotebookPage(
    key: const PageStorageKey('care-circle'),
    children: [
      Text('Care Circle', style: Theme.of(context).textTheme.titleLarge),
      if (!session.isDemo) ...[
        const SizedBox(height: 16),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: const SizedBox(
            height: 140,
            child: CarePhoto(image: AppImages.authenticatedCareHero),
          ),
        ),
      ],
      CareNotebookIdentity(
        key: const ValueKey('patient-identity'),
        name: session.patient.name,
        contextLabel: session.isDemo
            ? 'Fictional demo patient'
            : session.isReadOnly
            ? 'Offline · read-only care'
            : session.activeCaregiver.id == session.patient.id
            ? 'Your care circle · You manage access'
            : 'Shared patient care · Caregiver access',
        summary: session.patient.about.isEmpty
            ? 'No patient summary added yet.'
            : session.patient.about,
      ),
      const CareNotebookSection('People'),
      Text(
        '${session.caregivers.length} ${session.caregivers.length == 1 ? 'caregiver' : 'caregivers'} in ${session.patient.name}’s circle',
        style: const TextStyle(color: CareNotebookColors.muted),
      ),
      const SizedBox(height: 12),
      if (session.caregivers.isEmpty) ...[
        Text(
          'No caregivers yet',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        const Text('Create an invite below and share it with your caregiver.'),
      ] else
        CareNotebookSurface(
          padding: 0,
          child: Column(
            key: const ValueKey('caregiver-directory'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < session.caregivers.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                _CaregiverRow(
                  key: ValueKey('caregiver-card-${session.caregivers[i].id}'),
                  caregiver: session.caregivers[i],
                  session: session,
                  removeAction:
                      !session.isDemo &&
                          session.activeCaregiver.id == session.patient.id
                      ? CareNotebookAction(
                          key: ValueKey(
                            'remove-caregiver-${session.caregivers[i].id}',
                          ),
                          label: 'Remove caregiver',
                          destructive: true,
                          onTap:
                              session.canRemoveCaregiver(
                                session.caregivers[i].id,
                              )
                              ? () => _remove(context, session.caregivers[i])
                              : null,
                        )
                      : null,
                ),
              ],
            ],
          ),
        ),
      if (session.isDemo)
        CareNotebookSurface(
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
      if (!session.isDemo) ...[
        if (accountActions != null)
          accountActions!
        else ...[
          const CareNotebookSection('Your account'),
          Text(
            session.activeCaregiver.name,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            session.activeCaregiver.role == 'patient' ? 'Patient' : 'Caregiver',
          ),
        ],
      ],
      if (session.isDemo) ...[
        const CareNotebookSection(
          'Local demo data',
          subtitle: 'Saved on this device. Resetting replaces your tasks and handover history with the fictional starting data.',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: ResetDemoButton(session: session),
        ),
      ],
    ],
  );
}

class _CaregiverRow extends StatelessWidget {
  const _CaregiverRow({
    super.key,
    required this.caregiver,
    required this.session,
    this.removeAction,
  });
  final Caregiver caregiver;
  final CareState session;
  final Widget? removeAction;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: caregiver.id == session.activeCaregiver.id
        ? CareNotebookColors.sage
        : Colors.transparent,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CareNotebookAvatar(name: caregiver.name, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      caregiver.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(caregiver.role == 'patient' ? 'Patient' : 'Caregiver'),
                    Text(
                      caregiver.id == session.patient.id
                          ? 'Circle owner · Manages access'
                          : 'Member · Shared care access',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: CareNotebookColors.muted),
                    ),
                    if (session.isDemo)
                      const Text(
                        'Fictional demo caregiver',
                        style: TextStyle(color: CareNotebookColors.muted),
                      ),
                    if (caregiver.id == session.activeCaregiver.id) ...[
                      const SizedBox(height: 8),
                      Text(
                        session.isDemo
                            ? 'Active demo profile'
                            : 'Your signed-in account',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ],
                    if (!session.isDemo &&
                        session.activeCaregiver.id == session.patient.id) ...[
                      const SizedBox(height: 8),
                      Text(
                        '${session.pendingAssignmentCount(caregiver.id)} pending assignments',
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        ?removeAction,
      ],
    ),
  );
}
