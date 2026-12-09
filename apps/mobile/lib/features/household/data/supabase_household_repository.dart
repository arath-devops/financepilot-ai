import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/features/household/domain/household.dart';
import 'package:financepilot/features/household/domain/household_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseHouseholdRepository implements HouseholdRepository {
  const new(this._client);

  final SupabaseClient _client;

  String get _uid {
    final id = _client.auth.currentUser?.id;
    if (id == null) {
      throw const HouseholdFailure(HouseholdFailureKind.notAllowed);
    }
    return id;
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on HouseholdFailure {
      rethrow;
    } on PostgrestException catch (e) {
      throw mapPostgrestError(e.code, e.message);
    } on Object catch (e) {
      final text = '$e';
      if (text.contains('SocketException') ||
          text.contains('ClientException') ||
          text.contains('Failed host lookup')) {
        throw HouseholdFailure(HouseholdFailureKind.network, text);
      }
      throw HouseholdFailure(HouseholdFailureKind.unknown, text);
    }
  }

  @override
  Future<List<Household>> myHouseholds() => _guard(() async {
    final rows = await _client
        .from('household_members')
        .select('role, households(id, name, base_currency, owner_id)')
        .eq('user_id', _uid)
        .order('joined_at');
    return [
      for (final row in rows)
        if (row['households'] case final Map<String, dynamic> h)
          Household(
            id: h['id'] as String,
            name: h['name'] as String,
            baseCurrency: Currency.parse(h['base_currency'] as String),
            ownerId: h['owner_id'] as String,
            myRole: HouseholdRole.parse(row['role'] as String),
          ),
    ];
  });

  @override
  Future<String?> defaultHouseholdId() => _guard(() async {
    final row = await _client
        .from('profiles')
        .select('default_household_id')
        .eq('id', _uid)
        .maybeSingle();
    return row?['default_household_id'] as String?;
  });

  @override
  Future<void> setDefaultHousehold(String householdId) => _guard(
    () => _client
        .from('profiles')
        .update({'default_household_id': householdId})
        .eq('id', _uid),
  );

  @override
  Future<void> updateHousehold(
    String householdId, {
    String? name,
    Currency? baseCurrency,
  }) => _guard(() async {
    final changes = {'name': ?name, 'base_currency': ?baseCurrency?.code};
    if (changes.isEmpty) return;
    final updated = await _client
        .from('households')
        .update(changes)
        .eq('id', householdId)
        .select('id');
    // RLS filters the row out instead of failing when the user cannot manage it.
    if (updated.isEmpty) {
      throw const HouseholdFailure(HouseholdFailureKind.notAllowed);
    }
  });

  @override
  Future<List<HouseholdMember>> members(String householdId) => _guard(() async {
    final rows = await _client
        .from('household_members')
        .select('user_id, role, relationship')
        .eq('household_id', householdId)
        .order('joined_at');
    final ids = [for (final r in rows) r['user_id'] as String];
    final profiles = ids.isEmpty
        ? const <Map<String, dynamic>>[]
        : await _client
              .from('profiles')
              .select('id, first_name, last_name, email')
              .inFilter('id', ids);
    final byId = {for (final p in profiles) p['id'] as String: p};
    return [
      for (final r in rows)
        HouseholdMember(
          userId: r['user_id'] as String,
          role: HouseholdRole.parse(r['role'] as String),
          relationship: Relationship.parse(r['relationship'] as String),
          firstName: (byId[r['user_id']]?['first_name'] as String?) ?? '',
          lastName: (byId[r['user_id']]?['last_name'] as String?) ?? '',
          email: byId[r['user_id']]?['email'] as String?,
        ),
    ];
  });

  @override
  Future<void> updateMemberRole(
    String householdId,
    String userId,
    HouseholdRole role,
  ) => _guard(() async {
    final updated = await _client
        .from('household_members')
        .update({'role': role.name})
        .eq('household_id', householdId)
        .eq('user_id', userId)
        .select('user_id');
    if (updated.isEmpty) {
      throw const HouseholdFailure(HouseholdFailureKind.notAllowed);
    }
  });

  @override
  Future<void> removeMember(String householdId, String userId) =>
      _guard(() async {
        final deleted = await _client
            .from('household_members')
            .delete()
            .eq('household_id', householdId)
            .eq('user_id', userId)
            .select('user_id');
        if (deleted.isEmpty) {
          throw const HouseholdFailure(HouseholdFailureKind.notAllowed);
        }
      });

  @override
  Future<List<HouseholdInvitation>> invitations(String householdId) =>
      _guard(() async {
        final rows = await _client
            .from('household_invitations')
            .select('id, email, role, relationship, expires_at')
            .eq('household_id', householdId)
            .isFilter('accepted_at', null)
            .gt('expires_at', DateTime.now().toUtc().toIso8601String())
            .order('created_at', ascending: false);
        return [
          for (final r in rows)
            HouseholdInvitation(
              id: r['id'] as String,
              email: r['email'] as String,
              role: HouseholdRole.parse(r['role'] as String),
              relationship: Relationship.parse(r['relationship'] as String),
              expiresAt: DateTime.parse(r['expires_at'] as String),
            ),
        ];
      });

  @override
  Future<String> invite(
    String householdId, {
    required String email,
    required HouseholdRole role,
    required Relationship relationship,
  }) => _guard(() async {
    final token = await _client.rpc<String>(
      'create_household_invitation',
      params: {
        'p_household_id': householdId,
        'p_email': email.trim(),
        'p_role': role.name,
        'p_relationship': relationship.name,
      },
    );
    return token;
  });

  @override
  Future<void> revokeInvitation(String invitationId) => _guard(
    () => _client.from('household_invitations').delete().eq('id', invitationId),
  );

  @override
  Future<String> acceptInvitation(String token) => _guard(
    () => _client.rpc<String>(
      'accept_household_invitation',
      params: {'p_token': token.trim()},
    ),
  );
}

/// Maps Postgres error codes raised by RLS and the invitation RPCs.
HouseholdFailure mapPostgrestError(String? code, String message) =>
    switch (code) {
      '42501' => HouseholdFailure(
        message.contains('another email')
            ? HouseholdFailureKind.wrongEmail
            : HouseholdFailureKind.notAllowed,
        message,
      ),
      'P0002' => HouseholdFailure(
        HouseholdFailureKind.invalidInvitation,
        message,
      ),
      _ => HouseholdFailure(HouseholdFailureKind.unknown, message),
    };
