import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/features/dashboard/domain/dashboard.dart';
import 'package:financepilot/features/transactions/domain/transaction.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseDashboardRepository implements DashboardRepository {
  const new(this._client);

  final SupabaseClient _client;

  @override
  Future<DashboardData> load(
    String householdId, {
    required DateTime from,
    required DateTime to,
    String? memberId,
    Currency? currency,
  }) async {
    try {
      final data = await _client.rpc<Map<String, dynamic>>(
        'dashboard',
        params: {
          'p_household': householdId,
          'p_from': dateOnly(from),
          'p_to': dateOnly(to),
          'p_member': memberId,
          'p_currency': currency?.code,
        },
      );
      return DashboardData.fromJson(data);
    } on PostgrestException catch (e) {
      throw DashboardFailure(e.message);
    } on Object catch (e) {
      final text = '$e';
      throw DashboardFailure(
        text,
        network:
            text.contains('SocketException') ||
            text.contains('ClientException') ||
            text.contains('Failed host lookup'),
      );
    }
  }
}

/// Used when the app runs without a backend (no dart-define config).
class UnavailableDashboardRepository implements DashboardRepository {
  const new();

  @override
  Future<DashboardData> load(
    String householdId, {
    required DateTime from,
    required DateTime to,
    String? memberId,
    Currency? currency,
  }) async =>
      throw const DashboardFailure('backend not configured', network: true);
}
