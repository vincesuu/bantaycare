import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';

import '../../shared/formatters.dart';
import '../../shared/models/circle_tools.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_unavailable_page.dart';
import 'circle_tools_access.dart';

class CareActivityPage extends StatefulWidget {
  const CareActivityPage({super.key, required this.access});
  final CircleToolsAccess access;
  @override
  State<CareActivityPage> createState() => _CareActivityPageState();
}

class _CareActivityPageState extends State<CareActivityPage> {
  final _events = <CareActivity>[];
  bool _loading = false, _hasMore = false;
  String? _error;
  int _epoch = 0, _revision = -1;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    widget.access.session.addListener(_changed);
    _revision = widget.access.session.syncRevision;
    unawaited(_load());
  }

  void _changed() {
    if (!widget.access.online) {
      _epoch++;
      _events.clear();
      _loading = false;
    } else if (_revision != widget.access.session.syncRevision) {
      _revision = widget.access.session.syncRevision;
      _epoch++;
      _timer?.cancel();
      _timer = Timer(
        const Duration(milliseconds: 250),
        () => unawaited(_load()),
      );
    }
    if (mounted) setState(() {});
  }

  Future<void> _load({bool more = false}) async {
    if (!widget.access.online) return;
    final epoch = ++_epoch;
    setState(() {
      _loading = true;
      _error = null;
      if (!more) _events.clear();
    });
    try {
      final result = await widget.access.run(
        () => widget.access.repository.readActivity(
          widget.access.session.circleId,
          before: more && _events.isNotEmpty ? _events.last : null,
        ),
      );
      if (!mounted || epoch != _epoch) return;
      setState(() {
        final ids = _events.map((e) => e.id).toSet();
        _events.addAll(result.events.where((e) => !ids.contains(e.id)));
        _hasMore = result.hasMore;
      });
    } catch (error) {
      if (mounted && epoch == _epoch) {
        setState(() => _error = circleToolsError(error));
      }
    } finally {
      if (mounted && epoch == _epoch) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _epoch++;
    _timer?.cancel();
    widget.access.session.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.access.session;
    if (!session.isLoaded) return CareUnavailablePage(session: session);
    return Scaffold(
      appBar: AppBar(title: const Text('Care activity')),
      body: SafeArea(
        child: CarePage(
          children: [
            const CareHeading('Care timeline', icon: Icons.history),
            const SizedBox(height: 8),
            const Text(
              'This history includes only actions recorded since activity tracking began. Earlier actions have no entries. Times below use this device’s local time zone.',
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _loading
                  ? null
                  : () async {
                      await session.load();
                      if (mounted) await _load();
                    },
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh activity'),
            ),
            if (!widget.access.online)
              const Text(
                'Internet is required to load activity history. Cached care and valid local drafts remain available.',
              ),
            if (_loading) const CareLoading('Loading care activity…'),
            if (_error != null) CareFeedback(_error!),
            if (widget.access.online &&
                !_loading &&
                _events.isEmpty &&
                _error == null)
              const CareEmptyState(
                title: 'No recorded activity yet',
                message: 'New task, handover and caregiver actions will appear here. Open Today, Handover or Care Circle to get started.',
                icon: Icons.history,
              ),
            if (widget.access.online)
              for (final event in _events)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      color: CareTokens.surface,
                      border: BorderDirectional(
                        start: BorderSide(color: CareTokens.border, width: 2),
                      ),
                    ),
                    child: ListTile(
                      key: ValueKey('activity-${event.id}'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: Icon(
                        event.kind.startsWith('handover')
                            ? Icons.swap_horiz
                            : event.kind.startsWith('caregiver')
                            ? Icons.people_outline
                            : Icons.task_alt_outlined,
                      ),
                      title: Text(event.label),
                      subtitle: Text(
                        [
                          if (event.title != null) event.title!,
                          '${event.actorName} · ${timestampLabel(event.recordedAt.toLocal())}',
                          if (event.targetName != null)
                            'Caregiver: ${event.targetName}',
                        ].join('\n'),
                      ),
                    ),
                  ),
                ),
            if (widget.access.online && _hasMore)
              OutlinedButton(
                key: const ValueKey('more-activity'),
                onPressed: _loading ? null : () => _load(more: true),
                child: const Text('Load older activity'),
              ),
          ],
        ),
      ),
    );
  }
}
