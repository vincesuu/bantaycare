import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/care_shell.dart';
import '../../shared/data/cloud_repository.dart';
import '../../shared/data/offline_care_cache.dart';
import '../../shared/data/connection_failure.dart';
import '../../shared/widgets/offline_notice.dart';
import '../../shared/state/care_state.dart';
import '../../shared/state/cloud_care_session.dart';
import '../../shared/widgets/care_page.dart';
import '../auth/auth_controller.dart';
import '../reminders/reminder_controller.dart';
import '../reminders/reminders_page.dart';
import '../account_deletion/deletion_controller.dart';
import '../account_deletion/deletion_pages.dart';

class AccountCirclesPage extends StatefulWidget {
  const AccountCirclesPage({
    super.key,
    required this.profileEmail,
    required this.controller,
    required this.repository,
    this.cache = const NoOfflineCareCache(),
    this.reminders,
    this.deletion,
    this.clock,
  });
  final String profileEmail;
  final AuthController controller;
  final CloudRepository repository;
  final OfflineCareCache cache;
  final ReminderController? reminders;
  final DeletionController? deletion;
  final DateTime Function()? clock;
  @override
  State<AccountCirclesPage> createState() => _AccountCirclesPageState();
}

class _AccountCirclesPageState extends State<AccountCirclesPage>
    with WidgetsBindingObserver {
  AccountProfile? _profile;
  List<CircleSummary> _circles = [];
  String? _selected;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  bool _offlineAccount = false;
  DateTime? _cachedAt;
  Timer? _offlineExpiryTimer;
  List<CachedCircle> _offlineCircles = [];
  int _loadGeneration = 0;
  final _form = GlobalKey<FormState>();
  final _about = TextEditingController();
  final _code = TextEditingController();
  CloudCareSession? _session;
  GlobalKey<NavigatorState> _circleNavigationKey = GlobalKey<NavigatorState>();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.reminders?.addListener(_checkCircleAccess);
    unawaited(_load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_session != null) {
      _session!.reverify();
    } else {
      unawaited(_load());
    }
  }

  void _checkCircleAccess() {
    final session = _session;
    final reminders = widget.reminders;
    if (_selected == null || session?.isLoaded != true || reminders == null) {
      return;
    }
    final deniedAccount = reminders.userId != widget.controller.identity?.id;
    if (deniedAccount || reminders.circleBlocked(_selected!)) {
      session!.invalidateCircleAccess(authentication: deniedAccount);
    }
  }

  Future<void> _load({String? select}) async {
    _offlineExpiryTimer?.cancel();
    final generation = ++_loadGeneration;
    final userId = widget.controller.identity?.id;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await widget.repository.profile().timeout(
        const Duration(seconds: 15),
      );
      final circles = await widget.repository.circles().timeout(
        const Duration(seconds: 15),
      );
      if (!mounted ||
          generation != _loadGeneration ||
          widget.controller.identity?.id != userId) {
        return;
      }
      if (userId != null) {
        // This list is an online, RLS-filtered membership check. Remove absent
        // circles while preserving this user's other verified circles.
        try {
          for (final saved in await widget.cache.circles(userId)) {
            if (!circles.any((c) => c.id == saved.circleId)) {
              await widget.cache.removeCircle(userId, saved.circleId);
            }
          }
        } catch (_) {
          _error = 'Offline cache cleanup could not be confirmed. Reconnect and refresh before using cached care data.';
        }
      }
      if (!mounted ||
          generation != _loadGeneration ||
          widget.controller.identity?.id != userId) {
        return;
      }
      setState(() {
        _profile = profile;
        _circles = circles;
        _offlineAccount = false;
      });
      if (select != null && circles.any((c) => c.id == select)) {
        _open(select);
      } else if (_session == null && circles.length == 1) {
        _open(circles.single.id);
      }
    } catch (error) {
      if (!mounted ||
          generation != _loadGeneration ||
          widget.controller.identity?.id != userId) {
        return;
      }
      if (isConnectionFailure(error) &&
          userId != null &&
          widget.cache.supported) {
        try {
          final saved = (await widget.cache.circles(userId))
              .where((c) => c.validAt((widget.clock ?? DateTime.now)()))
              .toList();
          if (!mounted ||
              generation != _loadGeneration ||
              widget.controller.identity?.id != userId) {
            return;
          }
          if (saved.isNotEmpty) {
            _showOfflineCircles(saved, userId);
            if (saved.length == 1) _open(saved.single.circleId);
            return;
          }
        } catch (_) {
          _error = 'Encrypted offline storage is unreadable or unavailable. Connect to the internet and retry.';
        }
      }
      if (error is CloudAccessFailure && userId != null) {
        try {
          await widget.cache.clearUser(userId);
        } catch (_) {
          _error = 'Offline storage cleanup failed. Cached access is disabled; reconnect and retry.';
        }
      }
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _profile = null;
          _circles = [];
          _error ??= error is CloudAccessFailure
              ? 'Account access was denied. Sign out and sign in online again.'
              : 'Could not load your account and care circles. Internet is required unless verified offline data is available within 24 hours.';
        });
      }
    } finally {
      if (mounted && generation == _loadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  void _showOfflineCircles(List<CachedCircle> saved, String userId) {
    _offlineExpiryTimer?.cancel();
    final now = (widget.clock ?? DateTime.now)();
    final fresh = saved.where((c) => c.validAt(now)).toList();
    setState(() {
      _offlineAccount = true;
      _offlineCircles = fresh;
      _circles = [
        for (final c in fresh)
          CircleSummary(id: c.circleId, patientName: c.data.patient.name),
      ];
      if (fresh.isEmpty) {
        _profile = null;
        _cachedAt = null;
        _error = 'Offline access expired after 24 hours. Connect to the internet to verify membership and sync again.';
      } else {
        final member = fresh.first.data.members.firstWhere(
          (m) => m.id == userId,
        );
        _profile = AccountProfile(
          id: member.id,
          name: member.name,
          role: member.role,
        );
        _cachedAt = fresh
            .map((c) => c.verifiedAt)
            .reduce((a, b) => a.isBefore(b) ? a : b);
      }
    });
    if (fresh.isNotEmpty) {
      _offlineExpiryTimer = Timer(
        _cachedAt!.toUtc().add(CachedCircle.lifetime).difference(now.toUtc()),
        () {
          if (mounted && _offlineAccount && _session == null) {
            _showOfflineCircles(fresh, userId);
          }
        },
      );
    }
  }

  void _open(String id) {
    if (_offlineAccount &&
        !_offlineCircles.any(
          (c) =>
              c.circleId == id && c.validAt((widget.clock ?? DateTime.now)()),
        )) {
      _showOfflineCircles(_offlineCircles, widget.controller.identity!.id);
      return;
    }
    _offlineExpiryTimer?.cancel();
    _session?.dispose();
    setState(() {
      _selected = id;
      _circleNavigationKey = GlobalKey<NavigatorState>();
      _session = CloudCareSession(
        repository: widget.repository,
        userId: _profile!.id,
        circleId: id,
        cache: widget.cache,
        clock: widget.clock,
      );
    });
  }

  Future<void> _chooseCircle() async {
    if (_session?.isLoaded == true && !await _session!.flushHandoverDraft()) {
      return;
    }
    if (!mounted) return;
    // Drop the previous circle's entire in-memory view before returning to selection.
    _session?.dispose();
    setState(() {
      _session = null;
      _selected = null;
    });
    // Reload membership so a removed circle cannot remain in the selection list.
    unawaited(_load());
  }

  Future<void> _submit() async {
    if (_offlineAccount || _busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = _profile!.role == 'patient'
          ? await widget.repository.createCircle(_about.text.trim())
          : await widget.repository.redeemInvite(_code.text.trim());
      _code.clear();
      if (mounted) await _load(select: id);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is CloudRuleFailure
              ? error.message
              : _profile!.role == 'patient'
              ? 'Circle creation could not be confirmed. Refresh your circles before trying again.'
              : 'Could not join. Check your connection and invite code. Codes expire after 24 hours and can only be used once. Refresh circles if the request may have succeeded.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.reminders?.removeListener(_checkCircleAccess);
    _offlineExpiryTimer?.cancel();
    _session?.dispose();
    _code.dispose();
    _about.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.controller,
      if (widget.reminders != null) widget.reminders!,
    ]),
    builder: (context, _) => _buildAccount(context),
  );

  void _openReminders() {
    final reminders = widget.reminders;
    if (reminders == null) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => RemindersPage(
          reminders: reminders,
          isCaregiver: _profile?.role == 'caregiver',
        ),
      ),
    );
  }

  Widget _buildAccount(BuildContext context) {
    final session = _session;
    if (session != null && _selected != null) {
      return NavigatorPopHandler<Object?>(
        onPopWithResult: (result) =>
            unawaited(_circleNavigationKey.currentState!.maybePop(result)),
        child: Navigator(
          key: _circleNavigationKey,
          pages: [
            MaterialPage<void>(
              key: ValueKey(_selected),
              child: CareShell(
                accountError:
                    widget.controller.error ??
                    widget.controller.cacheWarning ??
                    widget.reminders?.error ??
                    widget.reminders?.navigationMessage,
                session: session,
                accountActions: ListenableBuilder(
                  listenable: Listenable.merge([
                    widget.controller,
                    session,
                    if (widget.reminders != null) widget.reminders!,
                  ]),
                  builder: (context, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(widget.profileEmail),
                      if (widget.reminders != null) ...[
                        TextButton.icon(
                          key: const ValueKey('reminders-setting'),
                          onPressed: _openReminders,
                          icon: const Icon(Icons.notifications_outlined),
                          label: const Text('Reminders'),
                        ),
                        if (widget.reminders!.error != null)
                          Text(widget.reminders!.error!),
                        if (widget.reminders!.navigationMessage != null)
                          Text(widget.reminders!.navigationMessage!),
                      ],
                      const SizedBox(height: 8),
                      if (widget.deletion?.supported == true)
                        TextButton.icon(
                          key: const ValueKey('delete-account-setting'),
                          onPressed: session.isReadOnly || !session.isLoaded
                              ? null
                              : () => Navigator.of(context).push<void>(
                                  MaterialPageRoute(
                                    builder: (_) => DeleteAccountPage(
                                      deletion: widget.deletion!,
                                    ),
                                  ),
                                ),
                          icon: const Icon(Icons.person_off_outlined),
                          label: const Text('Delete account'),
                        ),
                      TextButton.icon(
                        onPressed: _chooseCircle,
                        icon: const Icon(Icons.groups_outlined),
                        label: const Text('Your care circles'),
                      ),
                      if (_profile!.role == 'patient')
                        _InvitePanel(
                          repository: widget.repository,
                          circleId: _selected!,
                          session: session,
                        ),
                      if (widget.controller.error != null)
                        Text(widget.controller.error!),
                      OutlinedButton.icon(
                        onPressed: widget.controller.busy
                            ? null
                            : widget.controller.logout,
                        icon: const Icon(Icons.logout),
                        label: const Text('Sign out'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          onDidRemovePage: (_) {},
        ),
      );
    }
    final patient = _profile?.role == 'patient';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Your care circles'),
        actions: [
          if (widget.reminders != null)
            IconButton(
              tooltip: 'Reminders',
              onPressed: _openReminders,
              icon: const Icon(Icons.notifications_outlined),
            ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: widget.controller.busy ? null : widget.controller.logout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: CarePage(
          children: [
            if (_loading) ...[
              const LinearProgressIndicator(),
              const Text('Loading your account…'),
            ] else ...[
              if (_profile != null) ...[
                if (_offlineAccount) OfflineNotice(lastSyncedAt: _cachedAt),
                Text(
                  'Hello, ${_profile!.name}',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(
                  '${_profile!.role == 'patient' ? 'Patient' : 'Caregiver'} account · ${widget.profileEmail}',
                ),
                const SizedBox(height: 20),
              ],
              if (_error != null) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (widget.controller.error != null)
                Text(widget.controller.error!),
              if (widget.controller.cacheWarning != null)
                Text(widget.controller.cacheWarning!),
              if (widget.deletion?.supported == true)
                TextButton.icon(
                  key: const ValueKey('delete-account-setting'),
                  onPressed: _offlineAccount || _profile == null
                      ? null
                      : () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) =>
                                DeleteAccountPage(deletion: widget.deletion!),
                          ),
                        ),
                  icon: const Icon(Icons.person_off_outlined),
                  label: const Text('Delete account'),
                ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _load(),
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh circles'),
              ),
              for (final circle in _circles)
                Card(
                  child: ListTile(
                    minVerticalPadding: 16,
                    title: Text(circle.patientName),
                    subtitle: Text(
                      _offlineAccount
                          ? 'Open cached care circle'
                          : 'Open care circle',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(circle.id),
                  ),
                ),
              if (!_offlineAccount &&
                  _profile != null &&
                  (!patient || _circles.isEmpty)) ...[
                const SizedBox(height: 20),
                Text(
                  patient
                      ? 'Create your care circle'
                      : 'Join a patient’s care circle',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Text(
                  patient
                      ? 'Create a circle for yourself, then invite your caregivers.'
                      : 'Ask the patient for a single-use invite code. Your role does not grant access to any circle.',
                ),
                const SizedBox(height: 16),
                Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (patient)
                        TextFormField(
                          controller: _about,
                          maxLength: 2000,
                          minLines: 2,
                          maxLines: 4,
                          enabled: !_busy,
                          decoration: const InputDecoration(
                            labelText: 'Patient summary (optional)',
                          ),
                        )
                      else
                        TextFormField(
                          key: const ValueKey('invite-code'),
                          controller: _code,
                          enabled: !_busy,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Invite code',
                          ),
                          validator: (v) =>
                              v == null ||
                                  !RegExp(r'^[a-fA-F0-9]{32}$')
                                      .hasMatch(v.trim())
                              ? 'Enter the 32-character invite code.'
                              : null,
                        ),
                      const SizedBox(height: 16),
                      if (_busy) const LinearProgressIndicator(),
                      FilledButton(
                        key: const ValueKey('circle-submit'),
                        onPressed: _busy ? null : _submit,
                        child: Text(
                          patient ? 'Create my circle' : 'Join circle',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _InvitePanel extends StatefulWidget {
  const _InvitePanel({
    required this.repository,
    required this.circleId,
    required this.session,
  });
  final CloudRepository repository;
  final String circleId;
  final CareState session;
  @override
  State<_InvitePanel> createState() => _InvitePanelState();
}

class _InvitePanelState extends State<_InvitePanel> {
  CircleInvite? _invite;
  bool _busy = false;
  String? _error;
  Future<void> _create() async {
    if (widget.session.isReadOnly || !widget.session.isLoaded) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final invite = await widget.repository.createInvite(widget.circleId);
      if (mounted) setState(() => _invite = invite);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not create an invite. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(),
      const Text('Invite a caregiver'),
      const Text(
        'Each code works once and expires after 24 hours. Share it only with your intended caregiver.',
      ),
      if (_error != null) Text(_error!),
      if (_invite != null) ...[
        const SizedBox(height: 8),
        SelectableText(_invite!.code),
        Text('Expires ${_invite!.expiresAt.toLocal()}'),
        const Text(
          'Select and copy the code. It is only shown here until you leave this screen.',
        ),
      ],
      TextButton.icon(
        onPressed:
            _busy || widget.session.isReadOnly || !widget.session.isLoaded
            ? null
            : _create,
        icon: const Icon(Icons.person_add_alt),
        label: Text(_busy ? 'Creating invite…' : 'Create single-use invite'),
      ),
      const Divider(),
    ],
  );
}
