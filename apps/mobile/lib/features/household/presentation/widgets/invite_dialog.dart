import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/features/auth/domain/validators.dart';
import 'package:financepilot/features/household/domain/household.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/features/household/presentation/widgets/household_labels.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

typedef InviteResult = ({String email, String token});

/// Asks for email, role and relationship, then creates the invitation.
class InviteDialog extends ConsumerStatefulWidget {
  const new({required this.householdId, super.key});

  final String householdId;

  @override
  ConsumerState<InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends ConsumerState<InviteDialog> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  HouseholdRole _role = HouseholdRole.member;
  Relationship _relationship = Relationship.spouse;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    final l = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      final email = _email.text.trim();
      final token = await ref
          .read(householdRepositoryProvider)
          .invite(
            widget.householdId,
            email: email,
            role: _role,
            relationship: _relationship,
          );
      if (mounted) Navigator.pop(context, (email: email, token: token));
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, householdErrorMessage(l, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.inviteTitle),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: InputDecoration(
                  labelText: l.emailLabel,
                  helperText: l.inviteEmailHelp,
                  helperMaxLines: 2,
                ),
                validator: (v) => switch (AuthValidators.email(v)) {
                  null => null,
                  FieldError.required => l.errorRequired,
                  _ => l.errorInvalidEmail,
                },
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<HouseholdRole>(
                isExpanded: true,
                initialValue: _role,
                decoration: InputDecoration(labelText: l.roleLabel),
                items: [
                  for (final r in HouseholdRole.assignable)
                    DropdownMenuItem(value: r, child: Text(r.label(l))),
                ],
                onChanged: (r) => setState(() => _role = r ?? _role),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<Relationship>(
                isExpanded: true,
                initialValue: _relationship,
                decoration: InputDecoration(labelText: l.relationshipLabel),
                items: [
                  for (final r in Relationship.values)
                    if (r != Relationship.self)
                      DropdownMenuItem(value: r, child: Text(r.label(l))),
                ],
                onChanged: (r) =>
                    setState(() => _relationship = r ?? _relationship),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(l.inviteMember),
        ),
      ],
    );
  }
}

/// Shows the one-time invitation link with a copy button.
class InviteLinkDialog extends StatelessWidget {
  const new({required this.email, required this.link, super.key});

  final String email;
  final String link;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.inviteCreated),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.inviteLinkBody(email)),
          const SizedBox(height: 12),
          SelectableText(link, key: const Key('invite-link')),
        ],
      ),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.copy),
          label: Text(l.copy),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: link));
            if (context.mounted) showSnack(context, l.copied);
          },
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.done),
        ),
      ],
    );
  }
}
