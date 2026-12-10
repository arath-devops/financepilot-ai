enum AlertSeverity { info, warning, critical }

/// A notice the app left for the household or for one person.
class AppAlert {
  const new({
    required this.id,
    required this.type,
    required this.severity,
    required this.title,
    required this.createdAt,
    this.body,
    this.readAt,
  });

  factory fromRow(Map<String, dynamic> row) => AppAlert(
    id: row['id'] as String,
    type: row['type'] as String,
    severity: AlertSeverity.values.byName(row['severity'] as String),
    title: row['title'] as String,
    body: row['body'] as String?,
    createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
    readAt: row['read_at'] == null
        ? null
        : DateTime.parse(row['read_at'] as String).toLocal(),
  );

  final String id;

  /// Matches the `alert_type` enum, e.g. `budget_threshold`.
  final String type;
  final AlertSeverity severity;
  final String title;
  final String? body;
  final DateTime createdAt;
  final DateTime? readAt;

  bool get unread => readAt == null;
}

class AlertFailure implements Exception {
  const new(this.message, {this.network = false});

  final String message;
  final bool network;

  @override
  String toString() => 'AlertFailure($message)';
}

abstract interface class AlertRepository {
  /// Latest alerts the user can see, newest first.
  Future<List<AppAlert>> recent(String householdId, {int limit = 50});

  /// Marks [ids] as read, or every unread alert when [ids] is null.
  Future<void> markRead(String householdId, {List<String>? ids});
}
