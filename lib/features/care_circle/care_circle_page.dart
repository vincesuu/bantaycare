import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_photo.dart';
import '../../shared/widgets/reset_demo_button.dart';

class CareCirclePage extends StatelessWidget {
  const CareCirclePage({super.key, required this.session, this.accountActions});
  final CareState session;
  final Widget? accountActions;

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
      const SizedBox(height: 4),
      Text(
        session.isDemo
            ? 'Illustrative stock photo · fictional profiles below'
            : 'Illustrative stock photo',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: CareTokens.muted),
      ),
      const SizedBox(height: CareTokens.medium),
      PatientSummary(patient: session.patient, isDemo: session.isDemo),
      const SizedBox(height: CareTokens.section),
      if (session.isDemo)
        CarePanel(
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
      if (!session.isDemo)
        CarePanel(
          color: CareTokens.mint,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CareHeading(
                'Your account',
                icon: Icons.verified_user_outlined,
              ),
              Text(
                session.activeCaregiver.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                session.activeCaregiver.role == 'patient'
                    ? 'Patient'
                    : 'Caregiver',
              ),
              ?accountActions,
            ],
          ),
        ),
      const SizedBox(height: CareTokens.section),
      if (session.caregivers.isEmpty)
        const CareEmptyState(
          title: 'No caregivers yet',
          message: 'Create an invite above and share it with your caregiver.',
        ),
      CareHeading(
        'Caregivers',
        subtitle:
            '${session.caregivers.length} people in ${session.patient.name}’s care circle',
      ),
      const SizedBox(height: CareTokens.medium),
      for (final caregiver in session.caregivers) ...[
        CarePanel(
          key: ValueKey('caregiver-card-${caregiver.id}'),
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
                        Text(caregiver.role),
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
            ],
          ),
        ),
        const SizedBox(height: CareTokens.medium),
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
