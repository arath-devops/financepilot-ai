import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/admin/data/supabase_admin_repository.dart';
import 'package:financepilot/features/admin/domain/admin.dart';
import 'package:financepilot/features/auth/presentation/controllers/auth_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'admin_providers.g.dart';

@Riverpod(keepAlive: true)
AdminRepository adminRepository(Ref ref) {
  if (!ref.watch(appConfigProvider).hasBackend) {
    return const UnavailableAdminRepository();
  }
  return SupabaseAdminRepository(ref.watch(supabaseClientProvider));
}

/// Shows the admin entry in Más. The server still checks on every read.
@riverpod
Future<bool> isAdmin(Ref ref) {
  ref.watch(authStatusProvider); // re-check after sign in or out
  return ref.watch(adminRepositoryProvider).isAdmin();
}

@riverpod
Future<AdminOverview> adminOverview(Ref ref) =>
    ref.watch(adminRepositoryProvider).load();
