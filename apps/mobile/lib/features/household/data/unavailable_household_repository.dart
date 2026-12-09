import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/features/household/domain/household.dart';
import 'package:financepilot/features/household/domain/household_repository.dart';

/// Used when the app runs without a backend (no dart-define config).
class UnavailableHouseholdRepository implements HouseholdRepository {
  const new();

  Never _fail() => throw const HouseholdFailure(
    HouseholdFailureKind.network,
    'backend not configured',
  );

  @override
  Future<List<Household>> myHouseholds() async => const [];

  @override
  Future<String?> defaultHouseholdId() async => null;

  @override
  Future<void> setDefaultHousehold(String householdId) async => _fail();

  @override
  Future<void> updateHousehold(
    String householdId, {
    String? name,
    Currency? baseCurrency,
  }) async => _fail();

  @override
  Future<List<HouseholdMember>> members(String householdId) async => const [];

  @override
  Future<void> updateMemberRole(
    String householdId,
    String userId,
    HouseholdRole role,
  ) async => _fail();

  @override
  Future<void> removeMember(String householdId, String userId) async => _fail();

  @override
  Future<List<HouseholdInvitation>> invitations(String householdId) async =>
      const [];

  @override
  Future<String> invite(
    String householdId, {
    required String email,
    required HouseholdRole role,
    required Relationship relationship,
  }) async => _fail();

  @override
  Future<void> revokeInvitation(String invitationId) async => _fail();

  @override
  Future<String> acceptInvitation(String token) async => _fail();
}
