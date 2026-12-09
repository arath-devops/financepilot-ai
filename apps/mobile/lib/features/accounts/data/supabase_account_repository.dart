import 'package:financepilot/features/accounts/domain/account.dart';
import 'package:financepilot/features/accounts/domain/account_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAccountRepository implements AccountRepository {
  const new(this._client);

  final SupabaseClient _client;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on AccountFailure {
      rethrow;
    } on PostgrestException catch (e) {
      throw AccountFailure(e.message);
    } on Object catch (e) {
      final text = '$e';
      throw AccountFailure(
        text,
        network:
            text.contains('SocketException') ||
            text.contains('ClientException') ||
            text.contains('Failed host lookup'),
      );
    }
  }

  @override
  Future<List<Account>> list(String householdId) => _guard(() async {
    final rows = await _client
        .from('v_account_balances')
        .select()
        .eq('household_id', householdId)
        .order('created_at');
    return [for (final r in rows) Account.fromRow(r)];
  });

  @override
  Future<List<Institution>> institutions() => _guard(() async {
    final rows = await _client
        .from('institutions')
        .select('id, name, color')
        .eq('is_active', true)
        .order('name');
    return [
      for (final r in rows)
        Institution(
          id: r['id'] as String,
          name: r['name'] as String,
          color: r['color'] as String?,
        ),
    ];
  });

  @override
  Future<void> create(String householdId, AccountDraft draft) =>
      _guard(() async {
        final uid = _client.auth.currentUser?.id;
        if (uid == null) throw const AccountFailure('not signed in');
        await _client.from('accounts').insert({
          ...draft.toRow(),
          'household_id': householdId,
          'owner_id': uid,
        });
      });

  @override
  Future<void> update(String accountId, AccountDraft draft) => _guard(() async {
    final updated = await _client
        .from('accounts')
        .update(draft.toRow())
        .eq('id', accountId)
        .select('id');
    if (updated.isEmpty) throw const AccountFailure('not allowed');
  });

  @override
  Future<void> delete(String accountId) => _guard(() async {
    final deleted = await _client
        .from('accounts')
        .delete()
        .eq('id', accountId)
        .select('id');
    if (deleted.isEmpty) throw const AccountFailure('not allowed');
  });
}

/// Used when the app runs without a backend (no dart-define config).
class UnavailableAccountRepository implements AccountRepository {
  const new();

  static const _failure = AccountFailure(
    'backend not configured',
    network: true,
  );

  @override
  Future<List<Account>> list(String householdId) async => const [];

  @override
  Future<List<Institution>> institutions() async => const [];

  @override
  Future<void> create(String householdId, AccountDraft draft) async =>
      throw _failure;

  @override
  Future<void> update(String accountId, AccountDraft draft) async =>
      throw _failure;

  @override
  Future<void> delete(String accountId) async => throw _failure;
}
