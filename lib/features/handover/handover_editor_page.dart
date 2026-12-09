import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../shared/formatters.dart';
import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_field_hints.dart';
import '../../shared/widgets/care_notebook.dart';
import '../../shared/widgets/care_notebook_palette.dart';
import '../../shared/widgets/care_unavailable_page.dart';
import '../../shared/widgets/session_storage_status.dart';
import 'handover_review_page.dart';

class HandoverEditorPage extends StatefulWidget {
  const HandoverEditorPage({super.key, required this.session});
  final CareState session;
  @override
  State<HandoverEditorPage> createState() => _HandoverEditorPageState();
}

class _HandoverEditorPageState extends State<HandoverEditorPage> {
  final _formKey = GlobalKey<FormState>();
  final _noteController = TextEditingController();
  String? _recipientId;
  bool _submitted = false;
  bool _hydrated = false;
  bool _restoringText = false;
  bool _allowPop = false;
  bool _closing = false;
  CareState get session => widget.session;

  @override
  void initState() {
    super.initState();
    _hydrate();
    _noteController.addListener(_changed);
    session.addListener(_hydrate);
    if (session.supportsHandoverDrafts) unawaited(session.loadHandoverDraft());
  }

  void _hydrate() {
    if (_hydrated || !session.handoverDraftLoaded) return;
    _hydrated = true;
    _restoringText = true;
    _noteController.text = session.handoverDraft?.note ?? '';
    _recipientId = session.handoverDraft?.recipientId;
    _restoringText = false;
  }

  void _changed() {
    if (!_restoringText && _hydrated && session.supportsHandoverDrafts) {
      session.updateHandoverDraft(_noteController.text, _recipientId);
    }
  }

  @override
  void dispose() {
    session.removeListener(_hydrate);
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _close([String? savedId]) async {
    if (_closing || (_submitted && savedId == null)) return;
    _closing = true;
    if (savedId == null && !await session.flushHandoverDraft()) {
      _closing = false;
      return;
    }
    if (!mounted) return;
    setState(() => _allowPop = true);
    Navigator.of(context).pop(savedId);
  }

  Future<void> _discard() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard local draft?'),
        content: const SingleChildScrollView(
          child: Text(
            'Remove this draft note and recipient from this device? This does not cancel a sent handover. If you attempted to send, check history first.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep draft'),
          ),
          FilledButton(
            key: const ValueKey('confirm-discard-draft'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard draft'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (await session.discardHandoverDraft() && mounted) await _close();
  }

  Future<void> _submit() async {
    if (session.isReadOnly || _submitted || _formKey.currentState == null) {
      return;
    }
    final invalid = _formKey.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      await Scrollable.ensureVisible(
        invalid.first.context,
        alignment: 0.1,
        duration: CareMotion.duration(context),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _submitted = true);
    String? savedId;
    if (session.isDemo) {
      savedId = await session.sendHandover(
        note: _noteController.text,
        receivingCaregiverId: _recipientId!,
      );
    } else {
      if (!await session.flushHandoverDraft()) {
        if (mounted) setState(() => _submitted = false);
        return;
      }
      final review = await session.reviewHandover(
        note: _noteController.text,
        recipientId: _recipientId!,
      );
      if (!mounted) return;
      if (review != null) {
        final send = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) =>
                HandoverReviewPage(session: session, review: review),
          ),
        );
        if (!mounted) return;
        if (send != true) {
          setState(() => _submitted = false);
          return;
        }
        savedId = await session.sendReviewedHandover(review);
      }
    }
    if (!mounted) return;
    if (savedId == null) {
      setState(() => _submitted = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Handover was not confirmed sent. Your local draft is kept when available. Check handover history before retrying, then reconnect and review current tasks.',
          ),
        ),
      );
      return;
    }
    await _close(savedId);
  }

  @override
  Widget build(BuildContext context) => PopScope<String>(
    canPop: _allowPop || (!session.supportsHandoverDrafts && !_submitted),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_close());
    },
    child: ListenableBuilder(
      listenable: session,
      builder: (context, _) => session.isLoaded
          ? _buildForm(context)
          : CareUnavailablePage(session: session),
    ),
  );

  Widget _buildForm(BuildContext context) {
    final validRecipient =
        _recipientId != session.activeCaregiver.id &&
        session.caregivers.any((c) => c.id == _recipientId);
    final editing =
        !_submitted &&
        session.canComposeHandover &&
        session.handoverDraftLoaded;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create handover'),
        leading: BackButton(onPressed: _submitted ? null : _close),
      ),
      body: SafeArea(
        child: CareNotebookPage(
          sheet: true,
          children: [
            SessionStorageStatus(session: session),
            const CareHeading('Draft — not sent', icon: Icons.edit_note),
            if (session.supportsHandoverDrafts) ...[
              if (!session.canEditHandoverDraft) ...[
                const Text(
                  'Local draft access needs a fresh membership check. Refresh care data before editing.',
                ),
                TextButton(
                  onPressed: session.isLoading ? null : session.load,
                  child: const Text('Refresh draft access'),
                ),
              ],
              Semantics(
                liveRegion: true,
                child: Text(
                  !session.handoverDraftLoaded
                      ? 'Loading your local draft…'
                      : session.draftError != null
                      ? 'Draft storage needs attention. Retry below.'
                      : session.isDraftSaving || session.hasUnsavedDraft
                      ? 'Saving draft on this device…'
                      : session.handoverDraft == null
                      ? 'Your note and optional recipient will autosave on this device.'
                      : 'Draft saved on this device · ${timestampLabel(session.handoverDraft!.updatedAt.toLocal())}',
                ),
              ),
              if (session.draftError != null)
                TextButton(
                  key: const ValueKey('retry-draft-save'),
                  onPressed: _submitted
                      ? null
                      : () async {
                          if (session.handoverDraftLoaded) {
                            await session.flushHandoverDraft();
                          } else {
                            await session.loadHandoverDraft();
                          }
                        },
                  child: const Text('Retry local draft storage'),
                ),
              if (session.handoverDraft?.checkHistoryBeforeRetry == true) ...[
                const Text(
                  'A previous send may have succeeded. Check handover history before retrying to avoid sending twice.',
                ),
                TextButton(
                  onPressed: _submitted ? null : _close,
                  child: const Text('Check handover history'),
                ),
              ],
            ] else if (!session.isDemo)
              const Text(
                'This form is not saved locally on this platform. Internet is required.',
              ),
            const SizedBox(height: 12),
            Text(
              'Sending as ${session.activeCaregiver.name}${session.isDemo ? ' (demo profile)' : ''}',
            ),
            const SizedBox(height: 8),
            Text(
              '${session.isDemo ? 'Fictional demo. ' : ''}A note and a different receiving caregiver are required to send. Submitted notes and snapshots cannot be edited.',
            ),
            if (session.isReadOnly)
              const Text(
                'Offline: you can edit this local draft only. Shared care records remain read-only. Reconnect to review and send.',
              ),
            const SizedBox(height: 24),
            Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CareHeading('Care notes', icon: Icons.notes_rounded),
                  const SizedBox(height: 20),
                  TextFormField(
                    enabled: editing,
                    key: const ValueKey('handover-note'),
                    maxLength: 10000,
                    controller: _noteController,
                    decoration: const InputDecoration(
                      labelText: 'Handover note',
                      hintMaxLines: 4,
                      hintText: CareFieldHints.handoverNote,
                      alignLabelWithHint: true,
                    ),
                    textCapitalization: TextCapitalization.sentences,
                    minLines: 3,
                    maxLines: 6,
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a handover note.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  KeyedSubtree(
                    key: ValueKey(
                      '${session.caregivers.map((c) => c.id).join(',')}:$validRecipient:$_recipientId',
                    ),
                    child: DropdownButtonFormField<String>(
                      initialValue: validRecipient ? _recipientId : null,
                      key: const ValueKey('handover-recipient'),
                      isExpanded: true,
                      isDense: false,
                      itemHeight: null,
                      decoration: InputDecoration(
                        labelText: 'Receiving caregiver',
                        helperText: _recipientId != null && !validRecipient
                            ? 'Saved recipient is unavailable. Choose another caregiver in this circle.'
                            : session.supportsHandoverDrafts
                            ? 'Optional for a draft. Required before sending.'
                            : null,
                      ),
                      hint: Text(
                        'Choose a different caregiver',
                        style: TextStyle(
                          color: editing
                              ? CareNotebookColors.helper
                              : CareNotebookColors.disabled,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      items: [
                        for (final caregiver in session.caregivers)
                          if (caregiver.id != session.activeCaregiver.id)
                            DropdownMenuItem(
                              value: caregiver.id,
                              child: Text(caregiver.name),
                            ),
                      ],
                      onChanged: !editing
                          ? null
                          : (id) {
                              setState(() => _recipientId = id);
                              _changed();
                            },
                      validator: (_) => !validRecipient
                          ? 'Choose a different receiving caregiver.'
                          : null,
                    ),
                  ),
                  if (session.supportsHandoverDrafts && _recipientId != null)
                    TextButton(
                      onPressed: editing
                          ? () {
                              setState(() => _recipientId = null);
                              _changed();
                            }
                          : null,
                      child: const Text('Clear draft recipient'),
                    ),
                  const SizedBox(height: 24),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        key: const ValueKey('submit-handover'),
                        onPressed:
                            !editing ||
                                session.isReadOnly ||
                                session.isLoading ||
                                session.isSaving
                            ? null
                            : _submit,
                        child: Text(
                          session.isDemo
                              ? 'Submit handover'
                              : 'Review handover',
                        ),
                      ),
                      TextButton(
                        onPressed: _submitted ? null : _close,
                        child: Text(
                          session.supportsHandoverDrafts
                              ? 'Save and close'
                              : 'Cancel',
                        ),
                      ),
                      if (session.supportsHandoverDrafts &&
                          (session.handoverDraft != null ||
                              session.draftError != null))
                        TextButton(
                          key: const ValueKey('discard-handover-draft'),
                          onPressed: editing && !session.isDraftSaving
                              ? _discard
                              : null,
                          child: const Text('Discard draft'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
