import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/care_shell.dart';
import '../../shared/data/cloud_repository.dart';
import '../../shared/state/cloud_care_session.dart';
import '../../shared/widgets/care_page.dart';
import '../auth/auth_controller.dart';

class AccountCirclesPage extends StatefulWidget {
  const AccountCirclesPage({
    super.key,
    required this.profileEmail,
    required this.controller,
    required this.repository,
  });
  final String profileEmail;
  final AuthController controller;
  final CloudRepository repository;
  @override
  State<AccountCirclesPage> createState() => _AccountCirclesPageState();
}

class _AccountCirclesPageState extends State<AccountCirclesPage> {
  AccountProfile? _profile;
  List<CircleSummary> _circles = [];
  String? _selected;
  String? _error;
  bool _loading = true;
  bool _busy = false;
  final _form = GlobalKey<FormState>();
  final _about = TextEditingController();
  final _code = TextEditingController();
  CloudCareSession? _session;
  GlobalKey<NavigatorState> _circleNavigationKey = GlobalKey<NavigatorState>();
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({String? select}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await widget.repository.profile();
      final circles = await widget.repository.circles();
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _circles = circles;
      });
      if (select != null && circles.any((c) => c.id == select)) {
        _open(select);
      } else if (_session == null && circles.length == 1) {
        _open(circles.single.id);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not load your account and care circles. Check your connection and that the database migrations have been applied.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _open(String id) {
    _session?.dispose();
    setState(() {
      _selected = id;
      _circleNavigationKey = GlobalKey<NavigatorState>();
      _session = CloudCareSession(
        repository: widget.repository,
        userId: _profile!.id,
        circleId: id,
      );
    });
  }

  void _chooseCircle() {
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
    if (_busy || !_form.currentState!.validate()) return;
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
    _session?.dispose();
    _code.dispose();
    _about.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => _buildAccount(context),
  );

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
                accountError: widget.controller.error,
                session: session,
                accountActions: ListenableBuilder(
                  listenable: widget.controller,
                  builder: (context, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(widget.profileEmail),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: _chooseCircle,
                        icon: const Icon(Icons.groups_outlined),
                        label: const Text('Your care circles'),
                      ),
                      if (_profile!.role == 'patient')
                        _InvitePanel(
                          repository: widget.repository,
                          circleId: _selected!,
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
                    subtitle: const Text('Open care circle'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(circle.id),
                  ),
                ),
              if (_profile != null && (!patient || _circles.isEmpty)) ...[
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
  const _InvitePanel({required this.repository, required this.circleId});
  final CloudRepository repository;
  final String circleId;
  @override
  State<_InvitePanel> createState() => _InvitePanelState();
}

class _InvitePanelState extends State<_InvitePanel> {
  CircleInvite? _invite;
  bool _busy = false;
  String? _error;
  Future<void> _create() async {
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
  Widget build(BuildContext context) => Column(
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
        onPressed: _busy ? null : _create,
        icon: const Icon(Icons.person_add_alt),
        label: Text(_busy ? 'Creating invite…' : 'Create single-use invite'),
      ),
      const Divider(),
    ],
  );
}
