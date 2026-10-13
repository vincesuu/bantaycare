import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';

import '../../shared/state/care_state.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_unavailable_page.dart';
import '../../shared/widgets/session_storage_status.dart';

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

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.session.isReadOnly ||
        _submitted ||
        _formKey.currentState == null) {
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
    final savedId = await widget.session.sendHandover(
      note: _noteController.text,
      receivingCaregiverId: _recipientId!,
    );
    if (!mounted) return;
    if (savedId == null) {
      setState(() => _submitted = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Handover was not confirmed sent. Check the message above and refresh care data before trying again.',
          ),
        ),
      );
      return;
    }
    Navigator.of(context).pop(savedId);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) => widget.session.isLoaded
        ? _buildForm(context)
        : CareUnavailablePage(session: widget.session),
  );

  Widget _buildForm(BuildContext context) {
    if (!widget.session.caregivers.any((c) => c.id == _recipientId)) {
      _recipientId = null;
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Create handover')),
      body: SafeArea(
        child: CarePage(
          children: [
            SessionStorageStatus(session: widget.session),
            Text(
              'Sending as ${widget.session.activeCaregiver.name}${widget.session.isDemo ? ' (demo profile)' : ''}',
            ),
            const SizedBox(height: 8),
            Text(
              '${widget.session.isDemo ? 'Fictional demo. ' : ''} A note and a different receiving caregiver are required. Submitted notes and task snapshots cannot be edited.',
            ),
            const SizedBox(height: 8),
            Text(
              '${widget.session.pendingTasks.length} pending tasks will be captured when you submit.',
            ),
            const SizedBox(height: 24),
            Form(
              key: _formKey,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    enabled: !_submitted && !widget.session.isReadOnly,
                    key: const ValueKey('handover-note'),
                    maxLength: 10000,
                    controller: _noteController,
                    decoration: const InputDecoration(
                      labelText: 'Handover note',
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
                      widget.session.caregivers.map((c) => c.id).join(','),
                    ),
                    child: DropdownButtonFormField<String>(
                      initialValue: _recipientId,
                      key: const ValueKey('handover-recipient'),
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Receiving caregiver',
                      ),
                      hint: const Text('Choose a different caregiver'),
                      items: [
                        for (final caregiver in widget.session.caregivers)
                          if (caregiver.id != widget.session.activeCaregiver.id)
                            DropdownMenuItem(
                              value: caregiver.id,
                              child: Text(caregiver.name),
                            ),
                      ],
                      onChanged: widget.session.isReadOnly || _submitted
                          ? null
                          : (id) => setState(() => _recipientId = id),
                      validator: (value) =>
                          value == null ||
                              value == widget.session.activeCaregiver.id ||
                              !widget.session.caregivers.any(
                                (c) => c.id == value,
                              )
                          ? 'Choose a different receiving caregiver.'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        key: const ValueKey('submit-handover'),
                        onPressed: widget.session.isReadOnly || _submitted
                            ? null
                            : _submit,
                        child: const Text('Submit handover'),
                      ),
                      TextButton(
                        onPressed: _submitted
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('Cancel'),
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
