import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../shared/state/cloud_care_session.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_field_hints.dart';
import '../../shared/widgets/care_notebook.dart';
import '../../shared/widgets/care_unavailable_page.dart';
import 'circle_tools_access.dart';
import 'circle_tools_repository.dart';

class ProfileEditorPage extends StatefulWidget {
  const ProfileEditorPage({
    super.key,
    required this.repository,
    required this.initialValue,
    required this.onSaved,
    this.session,
    this.summary = false,
    this.role,
  });
  final CircleToolsRepository repository;
  final String initialValue;
  final Future<void> Function() onSaved;
  final CloudCareSession? session;
  final bool summary;
  final String? role;
  @override
  State<ProfileEditorPage> createState() => _ProfileEditorPageState();
}

class _ProfileEditorPageState extends State<ProfileEditorPage> {
  final _form = GlobalKey<FormState>();
  late final _text = TextEditingController(text: widget.initialValue);
  bool _busy = false;
  String? _error;
  Future<void> _save() async {
    if (_busy) return;
    final invalid = _form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      await Scrollable.ensureVisible(
        invalid.first.context,
        alignment: .1,
        duration: CareMotion.duration(context),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final session = widget.session;
      Future<void> write() => widget.summary
          ? widget.repository.savePatientSummary(session!.circleId, _text.text)
          : widget.repository.saveDisplayName(_text.text);
      if (session != null) {
        await CircleToolsAccess(
          session: session,
          repository: widget.repository,
        ).run(write);
      } else {
        await write().timeout(const Duration(seconds: 20));
      }
      if (!mounted) return;
      await widget.onSaved();
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.summary ? 'Patient summary updated.' : 'Profile updated.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = circleToolsError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session ?? const _NeverChanges(),
    builder: (context, _) {
      final session = widget.session;
      if (session != null && !session.isLoaded) {
        return CareUnavailablePage(session: session);
      }
      return Scaffold(
        appBar: AppBar(
          title: Text(widget.summary ? 'Patient summary' : 'Edit profile'),
        ),
        body: SafeArea(
          child: CareNotebookPage(
            sheet: true,
            children: [
              CarePageHeader(
                title: widget.summary ? 'Patient summary' : 'Your profile',
                subtitle: widget.summary
                    ? 'Information shared with your care circle.'
                    : 'How your name appears in BantayCare.',
              ),
              const SizedBox(height: 16),
              CareNotebookFeedback(
                widget.summary
                    ? 'Only the patient owner can edit this shared summary.'
                    : 'Your role (${widget.role ?? 'account'}) cannot be changed. A name change updates your profile; names already kept in circle history stay as recorded.',
                tone: CareTone.info,
              ),
              if (session?.isReadOnly == true)
                const Text('Internet is required to save changes.'),
              const SizedBox(height: 16),
              Form(
                key: _form,
                child: TextFormField(
                  key: const ValueKey('profile-edit-value'),
                  controller: _text,
                  enabled: !_busy && session?.isReadOnly != true,
                  textCapitalization: widget.summary
                      ? TextCapitalization.sentences
                      : TextCapitalization.words,
                  textInputAction: widget.summary
                      ? TextInputAction.newline
                      : TextInputAction.done,
                  onFieldSubmitted: widget.summary ? null : (_) => _save(),
                  maxLength: widget.summary ? 2000 : 100,
                  minLines: widget.summary ? 3 : 1,
                  maxLines: widget.summary ? 6 : 1,
                  decoration: InputDecoration(
                    alignLabelWithHint: widget.summary,
                    hintMaxLines: widget.summary ? 4 : 2,
                    hintText: widget.summary
                        ? CareFieldHints.patientSummary
                        : CareFieldHints.displayName,
                    labelText: widget.summary
                        ? 'Patient summary (optional)'
                        : 'Display name',
                  ),
                  validator: (value) =>
                      !widget.summary && (value == null || value.trim().isEmpty)
                      ? 'Enter your display name.'
                      : null,
                ),
              ),
              if (_error != null) CareNotebookFeedback(_error!),
              if (_busy) const CareLoading('Saving changes…'),
              const SizedBox(height: 16),
              FilledButton(
                key: const ValueKey('save-profile'),
                onPressed: _busy || session?.isReadOnly == true ? null : _save,
                child: const Text('Save changes'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _NeverChanges extends Listenable {
  const _NeverChanges();
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}
