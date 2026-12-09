import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/features/household/domain/household.dart';

abstract interface class HouseholdRepository {
  /// Households the signed-in user belongs to, with their role in each.
  Future<List<Household>> myHouseholds();

  /// The household the user last chose (stored in the profile).
  Future<String?> defaultHouseholdId();

  Future<void> setDefaultHousehold(String householdId);

  Future<void> updateHousehold(
    String householdId, {
    String? name,
    Currency? baseCurrency,
  });

  Future<List<HouseholdMember>> members(String householdId);

  Future<void> updateMemberRole(
    String householdId,
    String userId,
    HouseholdRole role,
  );

  /// Removes a member. Used for "leave household" with the user's own id.
  Future<void> removeMember(String householdId, String userId);

  /// Pending (not accepted, not expired) invitations.
  Future<List<HouseholdInvitation>> invitations(String householdId);

  /// Returns the one-time token. Only its hash is stored in the database.
  Future<String> invite(
    String householdId, {
    required String email,
    required HouseholdRole role,
    required Relationship relationship,
  });

  Future<void> revokeInvitation(String invitationId);

  /// Returns the id of the household joined.
  Future<String> acceptInvitation(String token);
}
