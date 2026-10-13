import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/supabase_config.dart';
import '../../shared/data/cloud_repository.dart';
import '../../shared/data/offline_care_cache.dart';
import '../../shared/data/encrypted_care_cache.dart';
import '../../shared/data/supabase_care_repository.dart';
import '../../shared/widgets/care_page.dart';
import '../care_circle/account_circles_page.dart';
import 'auth_controller.dart';
import 'auth_page.dart';
import 'auth_repository.dart';

typedef CloudRepositoryFactory = CloudRepository Function(String userId);

class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.config,
    this.auth,
    this.cloudFactory,
    this.offlineCache,
    this.clock,
  });
  final SupabaseConfig config;
  final AuthRepository? auth;
  final CloudRepositoryFactory? cloudFactory;
  final OfflineCareCache? offlineCache;
  final DateTime Function()? clock;
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final OfflineCareCache _cache =
      widget.offlineCache ??
      (widget.auth != null
          ? const NoOfflineCareCache()
          : platformCareCache(project: widget.config.url));
  AuthController? _controller;
  String? _initializationError;
  bool _initializing = false;
  String? _navigationScope;
  GlobalKey<NavigatorState> _navigationKey = GlobalKey<NavigatorState>();
  @override
  void initState() {
    super.initState();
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
      final controller = AuthController(
        auth ??
            SupabaseAuthRepository(
              Supabase.instance.client,
              widget.config.redirectUrl,
            ),
        cache: _cache,
        clock: widget.clock,
      );
      setState(() => _controller = controller);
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
    _controller?.dispose();
    super.dispose();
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
        body: SafeArea(child: Center(child: Text('Connecting securely…'))),
      );
    }
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        Widget page;
        String scope;
        if (controller.restoring) {
          scope = 'restoring';
          page = const Scaffold(
            body: SafeArea(
              child: Center(child: Text('Restoring your session…')),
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
            clock: widget.clock,
            repository:
                widget.cloudFactory?.call(user.id) ??
                SupabaseCareRepository(Supabase.instance.client, user.id),
          );
        }
        // Discard all care detail/editor routes as soon as identity/recovery changes.
        if (_navigationScope != scope) {
          _navigationScope = scope;
          _navigationKey = GlobalKey<NavigatorState>();
        }
        return NavigatorPopHandler<Object?>(
          onPopWithResult: (result) =>
              unawaited(_navigationKey.currentState!.maybePop(result)),
          child: Navigator(
            key: _navigationKey,
            pages: [MaterialPage<void>(key: ValueKey(scope), child: page)],
            onDidRemovePage: (_) {},
          ),
        );
      },
    );
  }
}
