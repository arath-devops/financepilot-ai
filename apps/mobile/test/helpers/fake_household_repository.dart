import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/features/household/domain/household.dart';
import 'package:financepilot/features/household/domain/household_repository.dart';

/// In-memory households for widget tests. Starts empty unless [households] is given.
class FakeHouseholdRepository implements HouseholdRepository {
  new({List<Household>? households, List<HouseholdMember>? members})
    : households = [...?households],
      memberList = [...?members];

  static const home = Household(
    id: 'h1',
    name: 'Casa Ana',
    baseCurrency: Currency.mxn,
    ownerId: 'u1',
    myRole: HouseholdRole.owner,
  );

  static const ana = HouseholdMember(
    userId: 'u1',
    role: HouseholdRole.owner,
    relationship: Relationship.self,
    firstName: 'Ana',
    lastName: 'López',
    email: 'ana@test.mx',
  );

  static const beto = HouseholdMember(
    userId: 'u2',
    role: HouseholdRole.member,
    relationship: Relationship.spouse,
    firstName: 'Beto',
    lastName: 'Ruiz',
    email: 'beto@test.mx',
  );

  final List<Household> households;
  final List<HouseholdMember> memberList;
  final invitationList = <HouseholdInvitation>[];
  final calls = <String>[];
  String? defaultId;
  HouseholdFailure? nextFailure;

  void _maybeFail() {
    final failure = nextFailure;
    nextFailure = null;
    if (failure != null) throw failure;
  }

  @override
  Future<List<Household>> myHouseholds() async => [...households];

  @override
  Future<String?> defaultHouseholdId() async => defaultId;

  @override
  Future<void> setDefaultHousehold(String householdId) async {
    calls.add('default:$householdId');
    defaultId = householdId;
  }

  @override
  Future<void> updateHousehold(
    String householdId, {
    String? name,
    Currency? baseCurrency,
  }) async {
    _maybeFail();
    calls.add('update:$householdId:$name:${baseCurrency?.code}');
    final i = households.indexWhere((h) => h.id == householdId);
    final h = households[i];
    households[i] = Household(
      id: h.id,
      name: name ?? h.name,
      baseCurrency: baseCurrency ?? h.baseCurrency,
      ownerId: h.ownerId,
      myRole: h.myRole,
    );
  }

  @override
  Future<List<HouseholdMember>> members(String householdId) async => [
    ...memberList,
  ];

  @override
  Future<void> updateMemberRole(
    String householdId,
    String userId,
    HouseholdRole role,
  ) async {
    _maybeFail();
    calls.add('role:$userId:${role.name}');
  }

  @override
  Future<void> removeMember(String householdId, String userId) async {
    _maybeFail();
    calls.add('remove:$userId');
    memberList.removeWhere((m) => m.userId == userId);
  }

  @override
  Future<List<HouseholdInvitation>> invitations(String householdId) async => [
    ...invitationList,
  ];

  @override
  Future<String> invite(
    String householdId, {
    required String email,
    required HouseholdRole role,
    required Relationship relationship,
  }) async {
    _maybeFail();
    calls.add('invite:$email:${role.name}:${relationship.name}');
    invitationList.add(
      HouseholdInvitation(
        id: 'i${invitationList.length + 1}',
        email: email,
        role: role,
        relationship: relationship,
        expiresAt: DateTime.utc(2026, 12, 16),
      ),
    );
    return 'tok123';
  }

  @override
  Future<void> revokeInvitation(String invitationId) async {
    calls.add('revoke:$invitationId');
    invitationList.removeWhere((i) => i.id == invitationId);
  }

  @override
  Future<String> acceptInvitation(String token) async {
    _maybeFail();
    calls.add('accept:$token');
    households.add(
      const Household(
        id: 'h2',
        name: 'Casa Beto',
        baseCurrency: Currency.usd,
        ownerId: 'u2',
        myRole: HouseholdRole.member,
      ),
    );
    return 'h2';
  }
}
