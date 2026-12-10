import 'package:financepilot/features/transactions/domain/transaction.dart';
import 'package:financepilot/features/transactions/domain/transaction_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseTransactionRepository implements TransactionRepository {
  const new(this._client);

  final SupabaseClient _client;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on TransactionFailure {
      rethrow;
    } on PostgrestException catch (e) {
      throw TransactionFailure(e.message);
    } on Object catch (e) {
      final text = '$e';
      throw TransactionFailure(
        text,
        network:
            text.contains('SocketException') ||
            text.contains('ClientException') ||
            text.contains('Failed host lookup'),
      );
    }
  }

  @override
  Future<List<Transaction>> page(
    String householdId,
    TransactionFilter filter, {
    required int offset,
    required int limit,
  }) => _guard(() async {
    var q = _client
        .from('v_transactions')
        .select()
        .eq('household_id', householdId);
    if (filter.accountId case final id?) q = q.eq('account_id', id);
    if (filter.categoryId case final id?) q = q.eq('category_id', id);
    if (filter.uncategorized) {
      q = q.isFilter('category_id', null).isFilter('transfer_group', null);
    }
    if (filter.direction case final d?) q = q.eq('direction', d.name);
    if (filter.from case final d?) q = q.gte('posted_at', dateOnly(d));
    if (filter.to case final d?) q = q.lte('posted_at', dateOnly(d));
    final text = filter.query.trim();
    if (text.isNotEmpty) {
      // Escape the LIKE wildcards the user may type.
      final safe = text.replaceAll(RegExp(r'([%_\\])'), r'\$1');
      q = q.ilike('description_raw', '%$safe%');
    }
    final rows = await q
        .order('posted_at', ascending: false)
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);
    return [for (final r in rows) Transaction.fromRow(r)];
  });

  @override
  Future<Transaction?> byId(String id) => _guard(() async {
    final row = await _client
        .from('v_transactions')
        .select()
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : Transaction.fromRow(row);
  });

  @override
  Future<List<Category>> categories(String householdId) => _guard(() async {
    final rows = await _client
        .from('categories')
        .select('id, name, slug, kind, icon, color')
        .or('household_id.is.null,household_id.eq.$householdId')
        .order('sort_order');
    return [
      for (final r in rows)
        Category(
          id: r['id'] as String,
          name: r['name'] as String,
          slug: r['slug'] as String,
          kind: TxDirection.parse(r['kind'] as String),
          icon: r['icon'] as String?,
          color: r['color'] as String?,
        ),
    ];
  });

  @override
  Future<void> create(String householdId, TransactionDraft draft) =>
      _guard(() async {
        final uid = _client.auth.currentUser?.id;
        if (uid == null) throw const TransactionFailure('not signed in');
        final account = await _client
            .from('accounts')
            .select('currency')
            .eq('id', draft.accountId)
            .single();
        await _client.from('transactions').insert({
          ...draft.toRow(),
          'household_id': householdId,
          'created_by': uid,
          'currency': account['currency'],
          'reviewed': true,
        });
      });

  @override
  Future<void> update(String id, TransactionDraft draft) => _guard(() async {
    final updated = await _client
        .from('transactions')
        .update(draft.toRow())
        .eq('id', id)
        .select('id');
    if (updated.isEmpty) throw const TransactionFailure('not allowed');
  });

  @override
  Future<void> delete(String id) => _guard(() async {
    final deleted = await _client
        .from('transactions')
        .delete()
        .eq('id', id)
        .select('id');
    if (deleted.isEmpty) throw const TransactionFailure('not allowed');
  });

  @override
  Future<void> transfer(TransferDraft draft) => _guard(
    () => _client.rpc<void>(
      'create_transfer',
      params: {
        'p_from': draft.fromAccountId,
        'p_to': draft.toAccountId,
        'p_amount': draft.amount,
        'p_posted_at': dateOnly(draft.postedAt),
        'p_description': draft.description.trim(),
        'p_to_amount': draft.toAmount,
      },
    ),
  );
}

/// Used when the app runs without a backend (no dart-define config).
class UnavailableTransactionRepository implements TransactionRepository {
  const new();

  static const _failure = TransactionFailure(
    'backend not configured',
    network: true,
  );

  @override
  Future<List<Transaction>> page(
    String householdId,
    TransactionFilter filter, {
    required int offset,
    required int limit,
  }) async => const [];

  @override
  Future<Transaction?> byId(String id) async => null;

  @override
  Future<List<Category>> categories(String householdId) async => const [];

  @override
  Future<void> create(String householdId, TransactionDraft draft) async =>
      throw _failure;

  @override
  Future<void> update(String id, TransactionDraft draft) async =>
      throw _failure;

  @override
  Future<void> delete(String id) async => throw _failure;

  @override
  Future<void> transfer(TransferDraft draft) async => throw _failure;
}
