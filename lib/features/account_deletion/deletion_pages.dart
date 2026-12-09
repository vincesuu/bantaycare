import 'package:flutter/material.dart';

import '../../app/design_tokens.dart';
import '../../shared/formatters.dart';
import '../../shared/widgets/care_components.dart';
import '../../shared/widgets/care_field_hints.dart';
import '../../shared/widgets/care_page.dart';
import '../auth/auth_controller.dart';
import 'deletion_controller.dart';

String deletionImpact(String? role) => role == 'patient'
    ? 'Your owned circle is suspended immediately and caregivers lose access. Cancel within seven days to restore access for existing authorized members. After the deadline, permanent cleanup deletes your account and all owned-circle tasks, repeating schedules, handovers, snapshots, invitations, emergency contacts, care activity and circle identities.'
    : 'You immediately leave all care circles. Your unfinished tasks and repeating assignments become Needs assignment. Cancellation restores your account only; memberships and assignments are never restored automatically, so you need new invitations. Shared completed-task attribution, handover sender/recipient/action IDs, original task snapshots, care activity, notes and cancellation reasons remain. On final deletion, retained structured identity labels become Deleted caregiver. Free-text task titles, instructions, care notes and cancellation reasons are NOT anonymized automatically and may still identify you.';

class DeleteAccountPage extends StatefulWidget {
  const DeleteAccountPage({super.key, required this.deletion});
  final DeletionController deletion;
  @override
  State<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<DeleteAccountPage> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController(),
      _confirmation = TextEditingController();
  bool _hidden = true, _accepted = false;
  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.deletion,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Delete account')),
      body: SafeArea(
        child: CarePage(
          sheet: true,
          children: [
            Text(
              'Seven-day cancellation period',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 12),
            Text(deletionImpact(widget.deletion.status?.role)),
            const SizedBox(height: 16),
            const Text(
              'Local care records, drafts and reminders are cleared on this device when you request deletion. Exported PDFs and copies in other apps are not cleared or recalled. Other disconnected devices cannot be cleared immediately; verified offline access can last until its existing 24-hour expiry.',
            ),
            const SizedBox(height: 12),
            const Text(
              'Internet and your current password are required. The server records the request and seven-day deadline. Permanent deletion is reported complete only after both account and database cleanup succeed.',
            ),
            const SizedBox(height: 20),
            Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: const ValueKey('deletion-password'),
                    controller: _password,
                    enabled: !widget.deletion.busy,
                    obscureText: _hidden,
                    keyboardType: TextInputType.visiblePassword,
                    autofillHints: const [AutofillHints.password],
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: 'Current password',
                      hintText: CareFieldHints.currentPassword,
                      suffixIcon: IconButton(
                        tooltip: _hidden ? 'Show password' : 'Hide password',
                        onPressed: widget.deletion.busy
                            ? null
                            : () => setState(() => _hidden = !_hidden),
                        icon: Icon(
                          _hidden
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                    ),
                    validator: (value) => value == null || value.isEmpty
                        ? 'Enter your current password.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const ValueKey('deletion-confirmation'),
                    controller: _confirmation,
                    textInputAction: TextInputAction.done,
                    enableSuggestions: false,
                    enabled: !widget.deletion.busy,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Type DELETE to confirm',
                      hintText: 'DELETE',
                    ),
                    validator: (value) =>
                        value != 'DELETE' ? 'Type DELETE exactly.' : null,
                  ),
                  CheckboxListTile(
                    key: const ValueKey('deletion-impact-confirmation'),
                    contentPadding: EdgeInsets.zero,
                    value: _accepted,
                    onChanged: widget.deletion.busy
                        ? null
                        : (value) => setState(() => _accepted = value == true),
                    title: const Text(
                      'I understand the impact on my account and shared care history.',
                    ),
                  ),
                  if (widget.deletion.busy)
                    const CareLoading('Requesting account deletion…'),
                  if (widget.deletion.error != null)
                    CareFeedback(widget.deletion.error!),
                  const SizedBox(height: 12),
                  FilledButton(
                    key: const ValueKey('request-account-deletion'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.error,
                      foregroundColor: Theme.of(context).colorScheme.onError,
                    ),
                    onPressed: widget.deletion.busy || !_accepted
                        ? null
                        : () async {
                            final invalid = _form.currentState!
                                .validateGranularly();
                            if (invalid.isNotEmpty) {
                              await Scrollable.ensureVisible(
                                invalid.first.context,
                                alignment: 0.1,
                                duration: CareMotion.duration(context),
                              );
                              return;
                            }
                            FocusScope.of(context).unfocus();
                            final password = _password.text;
                            _password.clear();
                            await widget.deletion.request(
                              password,
                              _confirmation.text,
                            );
                          },
                    child: const Text('Request account deletion'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class DeletionStatusPage extends StatelessWidget {
  const DeletionStatusPage({
    super.key,
    required this.deletion,
    required this.auth,
  });
  final DeletionController deletion;
  final AuthController auth;
  Future<void> _cancel(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Cancel account deletion?'),
        content: Text(
          deletion.status?.role == 'patient'
              ? 'Restore your account and access for existing authorized circle members?'
              : 'Keep your account? Your former circle memberships and assignments will not be restored. Ask patients for new invitations.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep deletion request'),
          ),
          FilledButton(
            key: const ValueKey('confirm-cancel-account-deletion'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel deletion'),
          ),
        ],
      ),
    );
    if (confirmed == true) await deletion.cancel();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Account deletion')),
    body: SafeArea(
      child: CarePage(
        children: [
          Text(switch (deletion.status?.state) {
            'completed' => 'Account deletion completed',
            'finalizing' => 'Final deletion in progress',
            'pending' => 'Deletion requested',
            _ => 'Verify deletion status',
          }, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          if (deletion.status?.requestedAt case final date?)
            Text('Requested ${timestampLabel(date.toLocal())}'),
          if (deletion.status?.deadline case final date?)
            Text('Cancellation deadline ${timestampLabel(date.toLocal())}'),
          const SizedBox(height: 12),
          const Text(
            'Care access is restricted. Dates are server-recorded and displayed in this device’s time zone. Cancellation requires internet and must reach the server before the deadline. Cleanup can take longer; the account stays restricted until completion is confirmed.',
          ),
          if (deletion.status?.role != null) ...[
            const SizedBox(height: 12),
            Text(deletionImpact(deletion.status!.role)),
          ],
          if (deletion.status?.retryPending == true)
            const Text(
              'Server cleanup has not succeeded yet and needs another finalization attempt. Deletion is not completed.',
            ),
          if (deletion.error != null) ...[
            const SizedBox(height: 12),
            CareFeedback(deletion.error!),
          ],
          if (deletion.cleanupError != null) ...[
            const SizedBox(height: 12),
            CareFeedback(deletion.cleanupError!),
          ],
          if (auth.error != null) Text(auth.error!),
          const SizedBox(height: 16),
          if (deletion.busy || deletion.checking)
            const CareLoading('Checking deletion status and local cleanup…'),
          OutlinedButton.icon(
            key: const ValueKey('refresh-deletion-status'),
            onPressed: deletion.busy ? null : deletion.refresh,
            icon: const Icon(Icons.refresh),
            label: const Text('Refresh status and retry local cleanup'),
          ),
          if (deletion.status?.canCancel == true)
            FilledButton(
              key: const ValueKey('cancel-account-deletion'),
              onPressed: deletion.busy ? null : () => _cancel(context),
              child: const Text('Cancel deletion'),
            ),
          TextButton.icon(
            onPressed: auth.busy ? null : auth.logout,
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
        ],
      ),
    ),
  );
}
