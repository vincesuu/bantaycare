import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/data/cloud_repository.dart';
import '../../shared/models/circle_tools.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_field_hints.dart';
import '../../shared/widgets/care_page.dart';
import '../../shared/widgets/care_unavailable_page.dart';
import '../../shared/widgets/session_storage_status.dart';
import 'circle_tools_access.dart';

typedef ContactDialer = Future<bool> Function(Uri uri);
Future<bool> openContactDialer(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

class EmergencyContactsPage extends StatefulWidget {
  const EmergencyContactsPage({
    super.key,
    required this.access,
    this.dialer = openContactDialer,
  });
  final CircleToolsAccess access;
  final ContactDialer dialer;
  @override
  State<EmergencyContactsPage> createState() => _EmergencyContactsPageState();
}

class _EmergencyContactsPageState extends State<EmergencyContactsPage> {
  String? _error;
  bool _busy = false;
  Future<void> _edit([EmergencyContact? contact]) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _ContactEditor(access: widget.access, contact: contact),
      ),
    );
  }

  Future<void> _delete(EmergencyContact contact) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Remove contact?'),
        content: Text('Remove ${contact.name} from this care circle?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep contact'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove contact'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.access.run(
        () => widget.access.repository.deleteEmergencyContact(
          widget.access.session.circleId,
          contact.id,
        ),
      );
      await widget.access.session.load();
    } catch (error) {
      if (mounted) setState(() => _error = circleToolsError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _dial(EmergencyContact contact) async {
    if (!widget.access.session.isLoaded) return;
    try {
      if (!await widget.dialer(Uri(scheme: 'tel', path: contact.dialNumber))) {
        throw StateError('No dialer');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not open a phone app. You can copy the displayed phone number and dial it yourself. No alert was sent.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.access.session,
    builder: (context, _) {
      final session = widget.access.session;
      if (!session.isLoaded) return CareUnavailablePage(session: session);
      return Scaffold(
        appBar: AppBar(title: const Text('Emergency contacts')),
        body: SafeArea(
          child: CarePage(
            children: [
              SessionStorageStatus(session: session),
              const CareHeading(
                'Trusted contacts',
                icon: Icons.contact_phone_outlined,
              ),
              const SizedBox(height: 12),
              const Text(
                'Opening the phone dialer does not send an emergency alert. BantayCare does not dispatch emergency help. You decide whether to place a call.',
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _busy || session.isLoading ? null : session.load,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh contacts'),
              ),
              if (_error != null) CareFeedback(_error!),
              if (_busy) const CareLoading('Saving contact changes…'),
              const SizedBox(height: 12),
              if (widget.access.isOwner)
                FilledButton.icon(
                  key: const ValueKey('add-contact'),
                  onPressed: !widget.access.online || _busy
                      ? null
                      : () => _edit(),
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('Add contact'),
                ),
              if (session.emergencyContacts.isEmpty)
                CareEmptyState(
                  title: 'No emergency contacts yet',
                  message: widget.access.isOwner
                      ? 'Use Add contact to share a trusted contact with your circle.'
                      : 'Ask the patient owner to add a trusted contact.',
                  icon: Icons.contact_phone_outlined,
                ),
              for (final contact in session.emergencyContacts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            contact.name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(contact.relationship),
                          const SizedBox(height: 4),
                          SelectableText(contact.phone),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            key: ValueKey('dial-contact-${contact.id}'),
                            onPressed: () => _dial(contact),
                            icon: const Icon(Icons.phone_outlined),
                            label: const Text('Open dialer'),
                          ),
                          if (widget.access.isOwner)
                            Wrap(
                              spacing: 8,
                              children: [
                                TextButton(
                                  onPressed: widget.access.online && !_busy
                                      ? () => _edit(contact)
                                      : null,
                                  child: const Text('Edit contact'),
                                ),
                                TextButton(
                                  onPressed: widget.access.online && !_busy
                                      ? () => _delete(contact)
                                      : null,
                                  style: TextButton.styleFrom(
                                    foregroundColor: Theme.of(context)
                                        .colorScheme
                                        .error,
                                  ),
                                  child: const Text('Remove contact'),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _ContactEditor extends StatefulWidget {
  const _ContactEditor({required this.access, this.contact});
  final CircleToolsAccess access;
  final EmergencyContact? contact;
  @override
  State<_ContactEditor> createState() => _ContactEditorState();
}

class _ContactEditorState extends State<_ContactEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.contact?.name);
  late final _relationship = TextEditingController(
    text: widget.contact?.relationship,
  );
  late final _phone = TextEditingController(text: widget.contact?.phone);
  bool _busy = false;
  bool _reviewBeforeRetry = false;
  String? _error;
  Future<void> _save() async {
    if (_busy || _reviewBeforeRetry) return;
    final invalid = _form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      await Scrollable.ensureVisible(invalid.first.context, alignment: .1);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.access.run(
        () => widget.access.repository.saveEmergencyContact(
          widget.access.session.circleId,
          id: widget.contact?.id,
          name: _name.text,
          relationship: _relationship.text,
          phone: _phone.text,
        ),
      );
      await widget.access.session.load();
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = circleToolsError(error);
          _reviewBeforeRetry =
              widget.contact == null && error is! CloudRuleFailure;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _relationship.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.access.session,
    builder: (context, _) {
      if (!widget.access.session.isLoaded) {
        return CareUnavailablePage(session: widget.access.session);
      }
      return Scaffold(
        appBar: AppBar(
          title: Text(widget.contact == null ? 'Add contact' : 'Edit contact'),
        ),
        body: SafeArea(
          child: CarePage(
            children: [
              SessionStorageStatus(session: widget.access.session),
              Form(
                key: _form,
                child: Column(
                  children: [
                    TextFormField(
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      key: const ValueKey('contact-name'),
                      controller: _name,
                      enabled: !_busy && widget.access.online,
                      maxLength: 100,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Name',
                        hintText: CareFieldHints.contactName,
                      ),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Enter a contact name.'
                          : null,
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      key: const ValueKey('contact-relationship'),
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      controller: _relationship,
                      enabled: !_busy && widget.access.online,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'Relationship',
                        hintText: CareFieldHints.relationship,
                      ),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Enter the relationship.'
                          : null,
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      key: const ValueKey('contact-phone'),
                      controller: _phone,
                      enabled: !_busy && widget.access.online,
                      maxLength: 40,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _save(),
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Phone number',
                        hintText: CareFieldHints.phone,
                      ),
                      validator: (v) => EmergencyContact.validPhone(v ?? '')
                          ? null
                          : 'Enter a phone number with 3-15 digits.',
                    ),
                  ],
                ),
              ),
              if (_error != null) CareFeedback(_error!),
              if (_busy) const CareLoading('Saving contact changes…'),
              const SizedBox(height: 12),
              FilledButton(
                key: const ValueKey('save-contact'),
                onPressed: _busy || !widget.access.online || _reviewBeforeRetry
                    ? null
                    : _save,
                child: const Text('Save contact'),
              ),
              if (_reviewBeforeRetry) ...[
                const Text(
                  'This contact may already have been added. Return to the list and refresh before adding it again.',
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Return to contacts and review'),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
