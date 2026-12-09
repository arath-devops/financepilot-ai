import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/auth/data/remember_me_store.dart';
import 'package:financepilot/features/auth/data/supabase_auth_repository.dart';
import 'package:financepilot/features/auth/data/unavailable_auth_repository.dart';
import 'package:financepilot/features/auth/domain/auth_failure.dart';
import 'package:financepilot/features/auth/domain/auth_repository.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'auth_providers.g.dart';

@Riverpod(keepAlive: true)
AuthRepository authRepository(Ref ref) {
  final config = ref.watch(appConfigProvider);
  if (!config.hasBackend) return const UnavailableAuthRepository();
  return SupabaseAuthRepository(
    auth: ref.watch(supabaseClientProvider).auth,
    rememberMe: RememberMeStore(SharedPreferencesAsync()),
    redirectUrl: config.authRedirectUrl,
  );
}

/// Current session state; starts from the cached session so the first frame is correct.
@Riverpod(keepAlive: true)
Stream<AuthStatus> authStatus(Ref ref) async* {
  final repo = ref.watch(authRepositoryProvider);
  yield repo.currentStatus;
  yield* repo.watchStatus();
}

/// Runs one auth action at a time and exposes loading / error to the form that started it.
@riverpod
class AuthAction extends _$AuthAction {
  @override
  FutureOr<void> build() {}

  /// Returns true on success. Errors are kept in [state] as [AuthFailure].
  Future<bool> run(Future<void> Function(AuthRepository repo) action) async {
    if (state.isLoading) return false;
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () => action(ref.read(authRepositoryProvider)),
    );
    if (!ref.mounted) return false;
    state = result.hasError && result.error is! AuthFailure
        ? AsyncError(
            AuthFailure(AuthFailureKind.unknown, '${result.error}'),
            result.stackTrace ?? StackTrace.current,
          )
        : result;
    return !result.hasError;
  }

  void clear() => state = const AsyncData(null);
}
