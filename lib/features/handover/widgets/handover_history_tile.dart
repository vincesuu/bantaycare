import 'package:flutter/material.dart';

import '../../../shared/models/care_models.dart';
import '../../../shared/state/care_state.dart';
import 'handover_summary_card.dart';

/// Reading a record is available to circle members independently of acknowledgment.
class HandoverHistoryTile extends StatelessWidget {
  const HandoverHistoryTile({
    super.key,
    required this.session,
    required this.handover,
    required this.onOpen,
    this.keyPrefix = 'handover-history',
    this.primaryAction = false,
    this.alternate = false,
  });

  final CareState session;
  final Handover handover;
  final VoidCallback onOpen;
  final String keyPrefix;
  final bool primaryAction;
  final bool alternate;

  @override
  Widget build(BuildContext context) => HandoverSummaryCard(
    session: session,
    handover: handover,
    onOpen: onOpen,
    history: true,
    keyPrefix: keyPrefix,
    primaryAction: primaryAction,
    alternate: alternate,
  );
}
