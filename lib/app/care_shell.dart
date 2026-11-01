import 'dart:async';

import 'package:flutter/material.dart';

import 'design_tokens.dart';

import '../features/care_circle/care_circle_page.dart';
import '../features/handover/handover_page.dart';
import '../features/today/today_page.dart';
import '../features/welcome/welcome_page.dart';
import '../shared/data/care_repository.dart';
import '../shared/state/care_state.dart';
import '../shared/state/care_session.dart';
import '../shared/widgets/care_page.dart';
import '../shared/widgets/care_glass.dart';
import '../shared/widgets/reset_demo_button.dart';
import '../shared/widgets/session_storage_status.dart';

class CareShell extends StatefulWidget {
  const CareShell({
    super.key,
    this.clock,
    this.repository,
    this.session,
    this.accountActions,
    this.accountError,
  });

  final DateTime Function()? clock;
  final CareRepository? repository;
  final CareState? session;
  final Widget? accountActions;
  final String? accountError;

  @override
  State<CareShell> createState() => _CareShellState();
}

class _CareShellState extends State<CareShell> with WidgetsBindingObserver {
  late final CareState _session;
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _session =
        widget.session ??
        CareSession(repository: widget.repository!, clock: widget.clock);
    unawaited(_session.load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.session == null) _session.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_session.flushHandoverDraft());
    }
    if (state == AppLifecycleState.resumed &&
        !_session.isDemo &&
        !_session.isSaving) {
      unawaited(_session.load());
    }
  }

  @override
  Widget build(BuildContext context) {
    final brand = Row(
      children: [
        const Icon(Icons.health_and_safety_outlined),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'BantayCare',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      ],
    );
    return ListenableBuilder(
      listenable: _session,
      builder: (context, child) {
        if (!_session.isLoaded) {
          return Scaffold(
            appBar: AppBar(title: brand),
            body: SafeArea(
              child: CarePage(
                children: [
                  if (widget.accountError != null)
                    Text(
                      widget.accountError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  if (_session.isLoading || _session.isResetting) ...[
                    Center(
                      child: CareMotion.reduced(context)
                          ? const Icon(Icons.hourglass_top, size: 40)
                          : const CircularProgressIndicator(),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _session.isResetting
                          ? 'Resetting demo data…'
                          : (_session.isDemo
                                ? 'Loading local demo data…'
                                : 'Loading your care circle…'),
                      textAlign: TextAlign.center,
                    ),
                  ] else ...[
                    Text(
                      _session.isDemo
                          ? 'Local data could not be loaded'
                          : 'Care data could not be loaded',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 12),
                    Text(_session.loadError ?? 'Please retry loading.'),
                    const SizedBox(height: 12),
                    if (_session.isDemo)
                      const Text(
                        'Saved data has not been replaced. Retry loading, or '
                        'confirm a reset to replace it with fictional demo data.',
                      ),
                    const SizedBox(height: 16),
                    SessionStorageStatus(session: _session),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _session.load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry loading'),
                    ),
                    if (!_session.isDemo && widget.accountActions != null)
                      widget.accountActions!,
                    const SizedBox(height: 12),
                    if (_session.isDemo) ResetDemoButton(session: _session),
                  ],
                ],
              ),
            ),
          );
        }
        if (!_session.onboardingCompleted || _session.isCompletingOnboarding) {
          return WelcomePage(session: _session);
        }
        return CareBackdrop(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, viewport) => Column(
                  children: [
                    if (widget.accountError != null)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: viewport.maxHeight * .20,
                        ),
                        child: SingleChildScrollView(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                widget.accountError!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Container(
                      width: double.infinity,
                      color: Colors.transparent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 688),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'BantayCare',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge
                                          ?.copyWith(color: CareTokens.teal),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _session.isDemo
                                          ? 'Fictional demo data'
                                          : 'Your shared care circle',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              if (!_session.isDemo)
                                IconButton(
                                  tooltip: 'Refresh care data',
                                  onPressed:
                                      _session.isLoading || _session.isSaving
                                      ? null
                                      : _session.load,
                                  icon: const Icon(Icons.refresh, size: 20),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_session.isLoading ||
                        _session.isOffline ||
                        _session.cacheError != null ||
                        _session.draftError != null ||
                        _session.isSaving ||
                        _session.isResetting ||
                        _session.saveError != null ||
                        _session.realtimeError != null ||
                        _session.resetError != null)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: viewport.maxHeight * .25,
                        ),
                        child: SingleChildScrollView(
                          child: SessionStorageStatus(session: _session),
                        ),
                      ),
                    Expanded(
                      child: AbsorbPointer(
                        absorbing: _session.isResetting,
                        child: IndexedStack(
                          index: _selectedTab,
                          children: [
                            TodayPage(
                              session: _session,
                              onOpenHandover: () =>
                                  setState(() => _selectedTab = 1),
                            ),
                            HandoverPage(session: _session),
                            CareCirclePage(
                              session: _session,
                              accountActions: widget.accountActions,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            bottomNavigationBar: SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: CareGlassPanel(
                padding: 0,
                radius: 28,
                child: NavigationBar(
                  animationDuration: CareMotion.duration(context),
                  height:
                      68 +
                      32 *
                          (MediaQuery.textScalerOf(context).scale(12) / 12 - 1)
                              .clamp(0, 2),
                  selectedIndex: _selectedTab,
                  onDestinationSelected: (index) {
                    if (!_session.isResetting) {
                      setState(() => _selectedTab = index);
                    }
                  },
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.today_outlined),
                      selectedIcon: Icon(Icons.today),
                      label: 'Today',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.swap_horiz_outlined),
                      selectedIcon: Icon(Icons.swap_horiz),
                      label: 'Handover',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.people_outline),
                      selectedIcon: Icon(Icons.people),
                      label: 'Care Circle',
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
