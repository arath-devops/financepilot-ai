import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/copilot/data/supabase_copilot_repository.dart';
import 'package:financepilot/features/copilot/domain/copilot.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'copilot_providers.g.dart';

@Riverpod(keepAlive: true)
CopilotRepository copilotRepository(Ref ref) {
  if (!ref.watch(appConfigProvider).hasBackend) {
    return const UnavailableCopilotRepository();
  }
  return SupabaseCopilotRepository(ref.watch(supabaseClientProvider));
}
