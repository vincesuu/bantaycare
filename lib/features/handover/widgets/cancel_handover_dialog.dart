import 'package:flutter/material.dart';

import '../../../shared/formatters.dart';
import '../../../shared/models/care_models.dart';
import '../../../shared/widgets/care_field_hints.dart';
import '../../../shared/widgets/care_notebook_palette.dart';

class CancelHandoverDialog extends StatefulWidget {
  const CancelHandoverDialog({
    super.key,
    required this.handover,
    required this.recipientName,
  });
  final Handover handover;
  final String recipientName;

  @override
  State<CancelHandoverDialog> createState() => _CancelHandoverDialogState();
}

class _CancelHandoverDialogState extends State<CancelHandoverDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CareNotebookTheme(
    child: AlertDialog(
      scrollable: true,
      title: const Text('Cancel handover?'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'To ${widget.recipientName}\nSent ${timestampLabel(widget.handover.writtenAt)}',
            ),
            const SizedBox(height: 12),
            Text(
              widget.handover.note,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
            const Text(
              'Cancellation keeps the original note and task snapshot. It cannot be undone and does not complete tasks.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const ValueKey('cancellation-reason'),
              controller: _reason,
              maxLength: 2000,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Cancellation reason',
                hintText: CareFieldHints.cancellationReason,
                hintMaxLines: 4,
                alignLabelWithHint: true,
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter a cancellation reason.'
                  : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Keep handover'),
        ),
        FilledButton(
          key: const ValueKey('confirm-cancel-handover'),
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: () {
            if (_form.currentState!.validate()) {
              Navigator.of(context).pop(_reason.text.trim());
            }
          },
          child: const Text('Cancel handover'),
        ),
      ],
    ),
  );
}
