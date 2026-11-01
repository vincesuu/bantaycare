import 'dart:async';

import 'package:flutter/material.dart';

import '../../shared/data/cloud_repository.dart';
import '../../shared/data/offline_care_cache.dart';
import '../../shared/state/cloud_care_session.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_components.dart';
import '../today/task_detail_page.dart';
import 'reminder_models.dart';

/// A notification payload is an untrusted locator, never proof of authorization.
class ReminderTaskPage extends StatefulWidget {
  const ReminderTaskPage({
    super.key,
    required this.target,
    required this.repository,
    required this.cache,
    required this.isCurrentAccount,
    this.clock,
  });
  final ReminderTarget target;
  final CloudRepository repository;
  final OfflineCareCache cache;
  final bool Function() isCurrentAccount;
  final DateTime Function()? clock;
  @override
  State<ReminderTaskPage> createState() => _ReminderTaskPageState();
}

class _ReminderTaskPageState extends State<ReminderTaskPage> {
  late final CloudCareSession _session = CloudCareSession(
    repository: widget.repository,
    userId: widget.target.userId,
    circleId: widget.target.circleId,
    cache: widget.cache,
    clock: widget.clock,
  );
  bool _verified = false;
  bool _checking = true;
  @override
  void initState() {
    super.initState();
    _session.addListener(_changed);
    unawaited(_check());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _check() async {
    if (!widget.isCurrentAccount()) {
      if (mounted) setState(() => _checking = false);
      return;
    }
    setState(() {
      _checking = true;
      _verified = false;
    });
    await _session.load();
    if (!mounted || !widget.isCurrentAccount()) return;
    setState(() {
      _checking = false;
      _verified =
          _session.isLoaded &&
          !_session.isReadOnly &&
          _session.isCircleMember(widget.target.userId) &&
          _session.activeCaregiver.role == 'caregiver';
    });
  }

  @override
  void dispose() {
    _session.removeListener(_changed);
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_verified && widget.isCurrentAccount()) {
      return TaskDetailPage(session: _session, taskId: widget.target.taskId);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Task reminder')),
      body: SafeArea(
        child: CarePage(
          children: [
            if (_checking)
              const CareLoading('Checking your account and care-circle access…')
            else
              Text(
                !widget.isCurrentAccount()
                    ? 'This reminder is unavailable for the current account.'
                    : _session.isOffline
                    ? 'Internet is required to check this reminder before opening its task. Your other offline care views remain available.'
                    : _session.loadError ?? 'This task reminder is unavailable. Check your care circles.',
              ),
            if (!_checking && widget.isCurrentAccount())
              FilledButton(
                onPressed: _check,
                child: const Text('Retry access check'),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Back to care circles'),
            ),
          ],
        ),
      ),
    );
  }
}
