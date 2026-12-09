import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/features/household/presentation/widgets/household_labels.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Opened from an invitation link (`/invite?token=...`) or from "Join with an invitation".
/// Signed-out users are sent to login first and come back here afterwards.
class AcceptInvitePage extends ConsumerStatefulWidget {
  const new({this.token, super.key});

  final String? token;

  @override
  ConsumerState<AcceptInvitePage> createState() => _AcceptInvitePageState();
}

class _AcceptInvitePageState extends ConsumerState<AcceptInvitePage> {
  late final _code = TextEditingController(text: widget.token ?? '');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _accept() async {
    final l = AppLocalizations.of(context);
    final token = _code.text.trim();
    if (token.isEmpty) {
      setState(() => _error = l.errorRequired);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(householdRepositoryProvider);
      final householdId = await repo.acceptInvitation(token);
      await repo.setDefaultHousehold(householdId);
      if (!mounted) return;
      ref.invalidate(myHouseholdsProvider);
      showSnack(context, l.joinedHousehold);
      context.go(Routes.household);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = householdErrorMessage(l, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.acceptInviteTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(24),
            children: [
              Text(l.acceptInviteBody),
              const SizedBox(height: 16),
              TextField(
                controller: _code,
                decoration: InputDecoration(
                  labelText: l.inviteCodeLabel,
                  errorText: _error,
                  errorMaxLines: 2,
                ),
                onSubmitted: (_) => _accept(),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _accept,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l.acceptInvite),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
