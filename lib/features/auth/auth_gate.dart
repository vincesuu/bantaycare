import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/supabase_config.dart';
import '../../shared/data/cloud_repository.dart';
import '../../shared/data/offline_care_cache.dart';
import '../../shared/data/encrypted_care_cache.dart';
import '../../shared/data/supabase_care_repository.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_components.dart';
import '../care_circle/account_circles_page.dart';
import 'auth_controller.dart';
import 'auth_page.dart';
import 'auth_repository.dart';
import '../reminders/reminder_aware_cache.dart';
import '../reminders/reminder_controller.dart';
import '../reminders/reminder_repository.dart';
import '../reminders/platform_reminder_repository.dart';
import '../reminders/reminder_task_page.dart';
import '../account_deletion/deletion_repository.dart';
import '../account_deletion/deletion_local_store.dart';
import '../account_deletion/deletion_controller.dart';
import '../account_deletion/deletion_pages.dart';

typedef CloudRepositoryFactory = CloudRepository Function(String userId);

class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.config,
    this.auth,
    this.cloudFactory,
    this.offlineCache,
    this.reminderRepository,
    this.deletionRepository,
    this.deletionLocalStore,
    this.clock,
  });
  final SupabaseConfig config;
  final AuthRepository? auth;
  final CloudRepositoryFactory? cloudFactory;
  final OfflineCareCache? offlineCache;
  final ReminderRepository? reminderRepository;
  final DeletionRepository? deletionRepository;
  final DeletionLocalStore? deletionLocalStore;
  final DateTime Function()? clock;
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final OfflineCareCache _baseCache =
      widget.offlineCache ??
      (widget.auth != null
          ? const NoOfflineCareCache()
          : platformCareCache(project: widget.config.url));
  late final _reminders = ReminderController(
    cache: _baseCache,
    clock: widget.clock,
    repository:
        widget.reminderRepository ??
        (widget.auth == null && _baseCache.supported
            ? platformReminderRepository(widget.config.url)
            : const NoReminderRepository()),
  );
  late final OfflineCareCache _cache = ReminderAwareCache(
    _baseCache,
    _reminders,
  );
  AuthController? _controller;
  DeletionController? _deletion;
  String? _initializationError;
  bool _initializing = false;
  String? _navigationScope;
  GlobalKey<NavigatorState> _navigationKey = GlobalKey<NavigatorState>();
  @override
  void initState() {
    super.initState();
    _reminders.addListener(_scheduleReminderNavigation);
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    if (_initializing || (widget.auth == null && widget.config.issue != null)) {
      return;
    }
    setState(() {
      _initializing = true;
      _initializationError = null;
    });
    try {
      final auth = widget.auth;
      if (auth == null) {
        await Supabase.initialize(
          url: widget.config.url,
          publishableKey: widget.config.publishableKey,
          authOptions: const FlutterAuthClientOptions(
            authFlowType: AuthFlowType.pkce,
          ),
        );
      }
      if (!mounted) return;
      _deletion ??= DeletionController(
        repository:
            widget.deletionRepository ??
            (widget.auth == null
                ? SupabaseDeletionRepository(Supabase.instance.client)
                : const NoDeletionRepository()),
        local:
            widget.deletionLocalStore ??
            (widget.auth == null
                ? platformDeletionLocalStore(widget.config.url)
                : MemoryDeletionLocalStore()),
        cache: _cache,
        clock: widget.clock,
        cleanup: (user) async {
          if (_controller?.identity?.id != user) return;
          await _cache.clearUser(user);
          if (_controller?.identity?.id != user) return;
          await _reminders.bindUser(null);
          if (_reminders.error != null) {
            throw StateError('Reminder cleanup not confirmed');
          }
        },
      )..addListener(_scheduleReminderNavigation);
      final controller = AuthController(
        auth ??
            SupabaseAuthRepository(
              Supabase.instance.client,
              widget.config.redirectUrl,
            ),
        cache: _cache,
        clock: widget.clock,
        locallyRestricted: _deletion!.locallyRestricted,
      );
      setState(() => _controller = controller);
      controller.addListener(_authChanged);
      unawaited(controller.start());
    } catch (_) {
      if (mounted) {
        setState(
          () => _initializationError = 'Could not initialize Supabase. Check your configuration and connection, then retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _initializing = false);
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_authChanged);
    _controller?.dispose();
    _reminders.removeListener(_scheduleReminderNavigation);
    _reminders.dispose();
    _deletion?.removeListener(_scheduleReminderNavigation);
    _deletion?.dispose();
    super.dispose();
  }

  bool _tapScheduled = false;
  void _authChanged() {
    unawaited(_deletion?.bindUser(_controller?.identity?.id));
    _scheduleReminderNavigation();
  }

  bool _openingReminder = false;
  void _scheduleReminderNavigation() {
    if (!mounted || _tapScheduled || _openingReminder) return;
    _tapScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _tapScheduled = false;
      final controller = _controller;
      final identity = controller?.identity;
      if (!mounted ||
          controller == null ||
          controller.restoring ||
          controller.recovery ||
          (_deletion?.restricted ?? true) ||
          identity == null) {
        return;
      }
      final target = _reminders.takeTap();
      final navigator = _navigationKey.currentState;
      if (target == null || target.userId != identity.id || navigator == null) {
        return;
      }
      _openingReminder = true;
      await navigator.push<void>(
        MaterialPageRoute(
          builder: (_) => ReminderTaskPage(
            target: target,
            repository:
                widget.cloudFactory?.call(identity.id) ??
                SupabaseCareRepository(
                  Supabase.instance.client,
                  identity.id,
                  onAccessDenied: _deletion!.refresh,
                ),
            cache: _cache,
            clock: widget.clock,
            isCurrentAccount: () =>
                mounted &&
                _controller?.identity?.id == target.userId &&
                _controller?.recovery == false,
          ),
        ),
      );
      _openingReminder = false;
      _scheduleReminderNavigation();
    });
  }

  @override
  Widget build(BuildContext context) {
    final issue = widget.auth == null ? widget.config.issue : null;
    final controller = _controller;
    if (issue != null || _initializationError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('BantayCare')),
        body: SafeArea(
          child: CarePage(
            children: [
              const Icon(Icons.settings_outlined, size: 48),
              const SizedBox(height: 20),
              Text(
                'Connect BantayCare',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              Text(issue ?? _initializationError!),
              const SizedBox(height: 16),
              const Text(
                'Follow docs/SUPABASE_SETUP.md to configure authentication, apply the database migrations, and start with your public project configuration. Your previous demo data stays on this device and is never uploaded.',
              ),
              if (_initializationError != null)
                FilledButton(
                  onPressed: _initialize,
                  child: const Text('Retry connection'),
                ),
            ],
          ),
        ),
      );
    }
    if (controller == null) {
      return const Scaffold(
        body: SafeArea(
          child: CarePage(children: [CareLoading('Connecting securely…')]),
        ),
      );
    }
    return ListenableBuilder(
      listenable: Listenable.merge([controller, _reminders, ?_deletion]),
      builder: (context, _) {
        Widget page;
        String scope;
        if (controller.restoring) {
          scope = 'restoring';
          page = const Scaffold(
            body: SafeArea(
              child: CarePage(
                children: [CareLoading('Restoring your session…')],
              ),
            ),
          );
        } else if (controller.restorationFailed) {
          scope = 'restore-error';
          page = Scaffold(
            appBar: AppBar(title: const Text('BantayCare')),
            body: SafeArea(
              child: CarePage(
                children: [
                  Text(
                    'Session could not be restored',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text(controller.error ?? 'Check your connection and retry.'),
                  if (controller.cacheWarning != null)
                    Text(controller.cacheWarning!),
                  FilledButton(
                    onPressed: controller.start,
                    child: const Text('Retry session restoration'),
                  ),
                  TextButton(
                    onPressed: controller.busy ? null : controller.logout,
                    child: const Text('Clear session and sign out'),
                  ),
                ],
              ),
            ),
          );
        } else if (controller.identity != null &&
            (_deletion?.restricted ?? true)) {
          scope = 'deletion-${controller.identity!.id}';
          page = DeletionStatusPage(deletion: _deletion!, auth: controller);
        } else if (controller.identity == null || controller.recovery) {
          scope = controller.recovery
              ? 'recovery-${controller.identity?.id}'
              : 'signed-out';
          page = AuthPage(
            controller: controller,
            recovery: controller.recovery,
          );
        } else {
          final user = controller.identity!;
          scope = 'account-${user.id}';
          page = AccountCirclesPage(
            key: ValueKey(user.id),
            profileEmail: user.email,
            controller: controller,
            cache: _cache,
            reminders: _reminders,
            deletion: _deletion,
            clock: widget.clock,
            repository:
                widget.cloudFactory?.call(user.id) ??
                SupabaseCareRepository(
                  Supabase.instance.client,
                  user.id,
                  onAccessDenied: _deletion!.refresh,
                ),
          );
        }
        // Discard all care detail/editor routes as soon as identity/recovery changes.
        if (_navigationScope != scope) {
          _navigationScope = scope;
          _navigationKey = GlobalKey<NavigatorState>();
        }
        final navigation = NavigatorPopHandler<Object?>(
          onPopWithResult: (result) =>
              unawaited(_navigationKey.currentState!.maybePop(result)),
          child: Navigator(
            key: _navigationKey,
            pages: [MaterialPage<void>(key: ValueKey(scope), child: page)],
            onDidRemovePage: (_) {},
          ),
        );
        if (controller.identity != null || _reminders.error == null) {
          return navigation;
        }
        return ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: LayoutBuilder(
            builder: (context, viewport) => Column(
              children: [
                SafeArea(
                  bottom: false,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight:
                          (viewport.maxHeight -
                                  MediaQuery.viewInsetsOf(context).bottom)
                              .clamp(0, double.infinity) *
                          .25,
                    ),
                    child: SingleChildScrollView(
                      child: Material(
                        color: Theme.of(context).colorScheme.errorContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              Semantics(
                                liveRegion: true,
                                child: Text(_reminders.error!),
                              ),
                              TextButton(
                                onPressed: _reminders.retry,
                                child: const Text(
                                  'Retry local reminder cleanup',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(child: navigation),
              ],
            ),
          ),
        );
      },
    );
  }
}
