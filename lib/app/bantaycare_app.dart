import 'package:flutter/material.dart';

import '../shared/data/care_repository.dart';
import '../shared/data/offline_care_cache.dart';
import 'app_theme.dart';
import 'care_shell.dart';
import 'design_tokens.dart';
import 'supabase_config.dart';
import '../shared/widgets/care_transparency.dart';
import '../features/auth/auth_gate.dart';
import '../features/auth/auth_repository.dart';
import '../features/reminders/reminder_repository.dart';
import '../features/account_deletion/deletion_repository.dart';
import '../features/account_deletion/deletion_local_store.dart';

class BantayCareApp extends StatelessWidget {
  const BantayCareApp({
    super.key,
    this.clock,
    this.repository,
    this.auth,
    this.cloudFactory,
    this.offlineCache,
    this.reminderRepository,
    this.deletionRepository,
    this.deletionLocalStore,
    this.config = const SupabaseConfig.environment(),
  });

  final DateTime Function()? clock;
  final CareRepository? repository;
  final AuthRepository? auth;
  final CloudRepositoryFactory? cloudFactory;
  final OfflineCareCache? offlineCache;
  final ReminderRepository? reminderRepository;
  final DeletionRepository? deletionRepository;
  final DeletionLocalStore? deletionLocalStore;
  final SupabaseConfig config;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BantayCare',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      builder: (context, child) => CareTransparencyObserver(
        child: CareMotion.reduced(context)
            ? Theme(data: AppTheme.light(reducedMotion: true), child: child!)
            : child!,
      ),
      home: repository != null
          ? CareShell(clock: clock, repository: repository)
          : AuthGate(
              config: config,
              auth: auth,
              cloudFactory: cloudFactory,
              offlineCache: offlineCache,
              reminderRepository: reminderRepository,
              deletionRepository: deletionRepository,
              deletionLocalStore: deletionLocalStore,
              clock: clock,
            ),
    );
  }
}
