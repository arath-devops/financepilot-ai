import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/core/money/currency_labels.dart';
import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/features/household/domain/household.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/features/household/presentation/widgets/household_labels.dart';
import 'package:financepilot/features/household/presentation/widgets/invite_dialog.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Household settings: name, base currency, members and invitations.
class HouseholdPage extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final current = ref.watch(currentHouseholdProvider);
    final household = current.value;
    return Scaffold(
      appBar: AppBar(title: Text(l.householdTitle)),
      floatingActionButton: household != null && household.myRole.canManage
          ? FloatingActionButton.extended(
              onPressed: () => _invite(context, ref, household),
              icon: const Icon(Icons.person_add_alt_1),
              label: Text(l.inviteMember),
            )
          : null,
      body: AsyncBody(
        value: current,
        onRetry: () => ref.invalidate(myHouseholdsProvider),
        data: (household) => household == null
            ? _NoHousehold(onJoin: () => context.push(Routes.invite))
            : _HouseholdBody(household: household),
      ),
    );
  }

  Future<void> _invite(
    BuildContext context,
    WidgetRef ref,
    Household household,
  ) async {
    final result = await showDialog<InviteResult>(
      context: context,
      builder: (_) => InviteDialog(householdId: household.id),
    );
    if (result == null || !context.mounted) return;
    ref.invalidate(householdInvitationsProvider(household.id));
    final link = ref.read(appConfigProvider).inviteLink(result.token);
    await showDialog<void>(
      context: context,
      builder: (_) => InviteLinkDialog(email: result.email, link: link),
    );
  }
}

class _NoHousehold extends StatelessWidget {
  const new({required this.onJoin});

  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l.householdNone),
          const SizedBox(height: 12),
          FilledButton(onPressed: onJoin, child: Text(l.joinWithCode)),
        ],
      ),
    );
  }
}

class _HouseholdBody extends ConsumerWidget {
  const new({required this.household});

  final Household household;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final households = ref.watch(myHouseholdsProvider).value ?? const [];
    final members = ref.watch(householdMembersProvider(household.id));
    final invitations = household.myRole.canManage
        ? ref.watch(householdInvitationsProvider(household.id))
        : null;
    final me = ref.watch(currentUserIdProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref
          ..invalidate(myHouseholdsProvider)
          ..invalidate(householdMembersProvider(household.id))
          ..invalidate(householdInvitationsProvider(household.id));
      },
      child: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          ListTile(
            leading: const Icon(Icons.home_outlined),
            title: Text(household.name),
            subtitle: Text(
              '${l.baseCurrency}: ${household.baseCurrency.label(l)}',
            ),
            trailing: household.myRole.canManage
                ? IconButton(
                    tooltip: l.editHousehold,
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => _edit(context, ref),
                  )
                : null,
          ),
          if (households.length > 1)
            ListTile(
              leading: const Icon(Icons.swap_horiz),
              title: Text(l.switchHousehold),
              onTap: () => _switch(context, ref, households),
            ),
          ListTile(
            leading: const Icon(Icons.vpn_key_outlined),
            title: Text(l.joinWithCode),
            onTap: () => context.push(Routes.invite),
          ),
          const Divider(),
          _SectionHeader(l.members),
          ...members.when(
            data: (list) => [
              for (final m in list)
                _MemberTile(household: household, member: m, me: me),
            ],
            loading: () => const [LinearProgressIndicator()],
            error: (_, _) => [ListTile(title: Text(l.loadError))],
          ),
          if (invitations != null) ...[
            const Divider(),
            _SectionHeader(l.invitations),
            ...invitations.when(
              data: (list) => [
                for (final inv in list)
                  ListTile(
                    leading: const Icon(Icons.mail_outline),
                    title: Text(inv.email),
                    subtitle: Text(
                      '${inv.role.label(l)} · ${l.inviteExpires(DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).format(inv.expiresAt.toLocal()))}',
                    ),
                    trailing: IconButton(
                      tooltip: l.revokeInvitation,
                      icon: const Icon(Icons.close),
                      onPressed: () => _run(
                        context,
                        ref,
                        () => ref
                            .read(householdRepositoryProvider)
                            .revokeInvitation(inv.id),
                      ),
                    ),
                  ),
              ],
              loading: () => const [LinearProgressIndicator()],
              error: (_, _) => [ListTile(title: Text(l.loadError))],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final changed = await showDialog<(String, Currency)>(
      context: context,
      builder: (_) => _EditHouseholdDialog(household: household),
    );
    if (changed == null || !context.mounted) return;
    final (name, currency) = changed;
    await _run(
      context,
      ref,
      () => ref
          .read(householdRepositoryProvider)
          .updateHousehold(
            household.id,
            name: name == household.name ? null : name,
            baseCurrency: currency == household.baseCurrency ? null : currency,
          ),
      success: AppLocalizations.of(context).householdUpdated,
    );
  }

  Future<void> _switch(
    BuildContext context,
    WidgetRef ref,
    List<Household> households,
  ) async {
    final l = AppLocalizations.of(context);
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: RadioGroup<String>(
          groupValue: household.id,
          onChanged: (id) => Navigator.pop(context, id),
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(title: Text(l.switchHousehold)),
              for (final h in households)
                RadioListTile<String>(
                  value: h.id,
                  title: Text(h.name),
                  subtitle: Text(h.myRole.label(l)),
                ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || chosen == household.id || !context.mounted) return;
    await _run(
      context,
      ref,
      () => ref.read(currentHouseholdProvider.notifier).select(chosen),
    );
  }
}

/// Runs a household action, shows the outcome and refreshes household data.
Future<void> _run(
  BuildContext context,
  WidgetRef ref,
  Future<void> Function() action, {
  String? success,
}) async {
  final l = AppLocalizations.of(context);
  try {
    await action();
    if (!context.mounted) return;
    if (success != null) showSnack(context, success);
  } on Object catch (e) {
    if (context.mounted) showSnack(context, householdErrorMessage(l, e));
  } finally {
    ref
      ..invalidate(myHouseholdsProvider)
      ..invalidate(householdMembersProvider)
      ..invalidate(householdInvitationsProvider);
  }
}

class _SectionHeader extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}

class _MemberTile extends ConsumerWidget {
  const new({required this.household, required this.member, required this.me});

  final Household household;
  final HouseholdMember member;
  final String? me;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final isMe = member.userId == me;
    final isOwner = member.role == HouseholdRole.owner;
    final canManage = household.myRole.canManage && !isOwner && !isMe;
    final canLeave = isMe && !isOwner;
    final name = member.displayName;

    return ListTile(
      leading: CircleAvatar(
        child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase()),
      ),
      title: Text(isMe ? '$name (${l.you})' : name),
      subtitle: Text(
        '${member.role.label(l)} · ${member.relationship.label(l)}',
      ),
      trailing: canManage || canLeave
          ? PopupMenuButton<_MemberAction>(
              onSelected: (action) => _onAction(context, ref, action),
              itemBuilder: (_) => [
                if (canManage)
                  for (final role in HouseholdRole.assignable)
                    if (role != member.role)
                      PopupMenuItem(
                        value: _MemberAction(role: role),
                        child: Text('${l.changeRole}: ${role.label(l)}'),
                      ),
                if (canManage)
                  PopupMenuItem(
                    value: const _MemberAction(remove: true),
                    child: Text(l.removeMember),
                  ),
                if (canLeave)
                  PopupMenuItem(
                    value: const _MemberAction(remove: true),
                    child: Text(l.leaveHousehold),
                  ),
              ],
            )
          : null,
    );
  }

  Future<void> _onAction(
    BuildContext context,
    WidgetRef ref,
    _MemberAction action,
  ) async {
    final l = AppLocalizations.of(context);
    final repo = ref.read(householdRepositoryProvider);
    if (action.role case final role?) {
      return await _run(
        context,
        ref,
        () => repo.updateMemberRole(household.id, member.userId, role),
      );
    }
    final leaving = member.userId == me;
    final ok = await confirmDialog(
      context,
      message: leaving
          ? l.leaveHouseholdConfirm(household.name)
          : l.removeMemberConfirm(member.displayName),
      confirmLabel: leaving ? l.leaveHousehold : l.removeMember,
    );
    if (!ok || !context.mounted) return;
    await _run(
      context,
      ref,
      () => repo.removeMember(household.id, member.userId),
    );
  }
}

class _MemberAction {
  const new({this.role, this.remove = false});

  final HouseholdRole? role;
  final bool remove;
}

class _EditHouseholdDialog extends StatefulWidget {
  const new({required this.household});

  final Household household;

  @override
  State<_EditHouseholdDialog> createState() => _EditHouseholdDialogState();
}

class _EditHouseholdDialogState extends State<_EditHouseholdDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.household.name);
  late Currency _currency = widget.household.baseCurrency;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.editHousehold),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: l.householdName),
              maxLength: 80,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? l.errorRequired : null,
            ),
            DropdownButtonFormField<Currency>(
              isExpanded: true,
              initialValue: _currency,
              decoration: InputDecoration(
                labelText: l.baseCurrency,
                helperText: l.baseCurrencyHelp,
                helperMaxLines: 2,
              ),
              items: [
                for (final c in Currency.values)
                  DropdownMenuItem(value: c, child: Text(c.label(l))),
              ],
              onChanged: (c) => setState(() => _currency = c ?? _currency),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(context, (_name.text.trim(), _currency));
          },
          child: Text(l.save),
        ),
      ],
    );
  }
}
