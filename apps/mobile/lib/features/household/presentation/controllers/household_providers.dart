import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/auth/presentation/controllers/auth_providers.dart';
import 'package:financepilot/features/household/data/supabase_household_repository.dart';
import 'package:financepilot/features/household/data/unavailable_household_repository.dart';
import 'package:financepilot/features/household/domain/household.dart';
import 'package:financepilot/features/household/domain/household_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'household_providers.g.dart';

@Riverpod(keepAlive: true)
HouseholdRepository householdRepository(Ref ref) {
  if (!ref.watch(appConfigProvider).hasBackend) {
    return const UnavailableHouseholdRepository();
  }
  return SupabaseHouseholdRepository(ref.watch(supabaseClientProvider));
}

/// Id of the signed-in user, or null. Household data reloads when it changes.
@riverpod
String? currentUserId(Ref ref) {
  final status = ref.watch(authStatusProvider).value;
  return status is Authenticated ? status.user.id : null;
}

@riverpod
Future<List<Household>> myHouseholds(Ref ref) async {
  if (ref.watch(currentUserIdProvider) == null) return const [];
  return await ref.watch(householdRepositoryProvider).myHouseholds();
}

/// The household every screen works on: the profile default, else the first one.
@riverpod
class CurrentHousehold extends _$CurrentHousehold {
  @override
  Future<Household?> build() async {
    final households = await ref.watch(myHouseholdsProvider.future);
    if (households.isEmpty) return null;
    final preferred = await ref
        .read(householdRepositoryProvider)
        .defaultHouseholdId();
    return households.firstWhere(
      (h) => h.id == preferred,
      orElse: () => households.first,
    );
  }

  Future<void> select(String householdId) async {
    await ref
        .read(householdRepositoryProvider)
        .setDefaultHousehold(householdId);
    if (!ref.mounted) return;
    ref.invalidate(myHouseholdsProvider);
  }
}

@riverpod
Future<List<HouseholdMember>> householdMembers(Ref ref, String householdId) =>
    ref.watch(householdRepositoryProvider).members(householdId);

@riverpod
Future<List<HouseholdInvitation>> householdInvitations(
  Ref ref,
  String householdId,
) => ref.watch(householdRepositoryProvider).invitations(householdId);
