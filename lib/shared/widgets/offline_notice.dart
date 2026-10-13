import 'package:flutter/material.dart';

import '../formatters.dart';

class OfflineNotice extends StatelessWidget {
  const OfflineNotice({super.key, required this.lastSyncedAt});
  final DateTime? lastSyncedAt;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Offline — read-only',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        if (lastSyncedAt != null)
          Text(
            'Last successful sync: ${timestampLabel(lastSyncedAt!.toLocal())}',
          ),
        const Text(
          'Updates from others are unavailable offline. Connect to sync and make changes. Offline access lasts up to 24 hours after membership verification; access removal cannot be detected immediately offline.',
        ),
      ],
    ),
  );
}
