import 'package:financepilot/features/alerts/domain/alert.dart';

class FakeAlertRepository implements AlertRepository {
  new([List<AppAlert>? alerts]) : items = [...?alerts];

  static AppAlert build({
    String id = 'a1',
    AlertSeverity severity = AlertSeverity.info,
    String title = 'Llevas el 85 % de Supermercado',
    String? body = r'Has gastado $850.00 de $1,000.00 este mes.',
    bool read = false,
  }) => AppAlert(
    id: id,
    type: 'budget_threshold',
    severity: severity,
    title: title,
    body: body,
    createdAt: DateTime(2026, 11, 28, 10),
    readAt: read ? DateTime(2026, 11, 28, 11) : null,
  );

  List<AppAlert> items;
  final calls = <String>[];

  @override
  Future<List<AppAlert>> recent(String householdId, {int limit = 50}) async => [
    ...items,
  ];

  @override
  Future<void> markRead(String householdId, {List<String>? ids}) async {
    calls.add('read:${ids?.join(',') ?? 'all'}');
    items = [
      for (final a in items)
        if (ids == null || ids.contains(a.id))
          AppAlert(
            id: a.id,
            type: a.type,
            severity: a.severity,
            title: a.title,
            body: a.body,
            createdAt: a.createdAt,
            readAt: DateTime(2026, 11, 30),
          )
        else
          a,
    ];
  }
}
