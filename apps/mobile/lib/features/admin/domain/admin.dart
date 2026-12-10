/// What the platform admin sees: global numbers from `admin_stats()` plus the
/// latest rows of `activity_log` and `audit_log` (RLS lets only admins read).
class AdminOverview {
  const new({
    this.stats = const {},
    this.activity = const [],
    this.audit = const [],
  });

  /// The raw `admin_stats()` JSON (counts, `storage_bytes`, `ai_by_feature`...).
  final Map<String, dynamic> stats;

  /// Newest first.
  final List<LogEntry> activity;

  /// Newest first.
  final List<LogEntry> audit;
}

/// One log line: what happened and when.
class LogEntry {
  const new(this.what, this.at);

  final String what;
  final DateTime at;
}

class AdminFailure implements Exception {
  const new(this.message);

  final String message;

  @override
  String toString() => 'AdminFailure($message)';
}

abstract interface class AdminRepository {
  /// True when the signed-in user has `profiles.role = admin`.
  Future<bool> isAdmin();

  Future<AdminOverview> load();
}
