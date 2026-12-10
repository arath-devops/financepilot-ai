import 'package:financepilot/features/admin/domain/admin.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAdminRepository implements AdminRepository {
  const new(this._client);

  final SupabaseClient _client;

  @override
  Future<bool> isAdmin() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return false;
    try {
      final row = await _client
          .from('profiles')
          .select('role')
          .eq('id', uid)
          .maybeSingle();
      return row?['role'] == 'admin';
    } on PostgrestException {
      return false;
    }
  }

  @override
  Future<AdminOverview> load() async {
    try {
      final stats = await _client.rpc<Map<String, dynamic>>('admin_stats');
      final activity = await _client
          .from('activity_log')
          .select('action, created_at')
          .order('created_at', ascending: false)
          .limit(20);
      final audit = await _client
          .from('audit_log')
          .select('table_name, operation, created_at')
          .order('created_at', ascending: false)
          .limit(20);
      DateTime at(Map<String, dynamic> r) =>
          DateTime.parse(r['created_at'] as String);
      return AdminOverview(
        stats: stats,
        activity: [
          for (final r in activity) LogEntry(r['action'] as String, at(r)),
        ],
        audit: [
          for (final r in audit)
            LogEntry('${r['table_name']} · ${r['operation']}', at(r)),
        ],
      );
    } on PostgrestException catch (e) {
      throw AdminFailure(e.message);
    }
  }
}

/// Used when the app runs without a backend (no dart-define config).
class UnavailableAdminRepository implements AdminRepository {
  const new();

  @override
  Future<bool> isAdmin() async => false;

  @override
  Future<AdminOverview> load() async => const AdminOverview();
}
