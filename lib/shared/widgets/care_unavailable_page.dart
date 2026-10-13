import 'package:flutter/material.dart';

import '../state/care_state.dart';
import 'care_page.dart';
import 'session_storage_status.dart';

class CareUnavailablePage extends StatelessWidget {
  const CareUnavailablePage({super.key, required this.session});
  final CareState session;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Care data unavailable')),
    body: SafeArea(
      child: CarePage(
        children: [
          Text(session.loadError ?? 'Loading care data…'),
          if (session.saveError != null ||
              session.cacheError != null ||
              session.isOffline)
            SessionStorageStatus(session: session),
          FilledButton(
            onPressed: session.isLoading ? null : session.load,
            child: const Text('Retry loading'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Back to care circle'),
          ),
        ],
      ),
    ),
  );
}
