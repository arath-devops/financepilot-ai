import 'package:financepilot/features/alerts/domain/alert.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAlertRepository implements AlertRepository {
  const new(this._client);

  final SupabaseClient _client;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on PostgrestException catch (e) {
      throw AlertFailure(e.message);
    } on Object catch (e) {
      final text = '$e';
      throw AlertFailure(
        text,
        network:
            text.contains('SocketException') ||
            text.contains('ClientException') ||
            text.contains('Failed host lookup'),
      );
    }
  }

  @override
  Future<List<AppAlert>> recent(String householdId, {int limit = 50}) =>
      _guard(() async {
        final rows = await _client
            .from('alerts')
            .select('id, type, severity, title, body, created_at, read_at')
            .eq('household_id', householdId)
            .order('created_at', ascending: false)
            .limit(limit);
        return [for (final r in rows) AppAlert.fromRow(r)];
      });

  @override
  Future<void> markRead(String householdId, {List<String>? ids}) =>
      _guard(() async {
        var query = _client
            .from('alerts')
            .update({'read_at': DateTime.now().toUtc().toIso8601String()})
            .eq('household_id', householdId)
            .isFilter('read_at', null);
        if (ids != null) query = query.inFilter('id', ids);
        await query;
      });
}

/// Used when the app runs without a backend (no dart-define config).
class UnavailableAlertRepository implements AlertRepository {
  const new();

  @override
  Future<List<AppAlert>> recent(String householdId, {int limit = 50}) async =>
      const [];

  @override
  Future<void> markRead(String householdId, {List<String>? ids}) async {}
}
