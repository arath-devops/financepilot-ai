import 'package:financepilot/features/admin/domain/admin.dart';
import 'package:financepilot/features/admin/presentation/controllers/admin_providers.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_admin_repository.dart';
import '../../helpers/fake_auth_repository.dart';
import '../../helpers/pump_app.dart';

Future<void> _pump(
  WidgetTester tester,
  FakeAdminRepository repo, {
  String location = '/more/admin',
}) => pumpApp(
  tester,
  FakeAuthRepository(const Authenticated(FakeAuthRepository.user)),
  size: const Size(400, 2000),
  location: location,
  extraOverrides: [adminRepositoryProvider.overrideWithValue(repo)],
);

void main() {
  testWidgets('shows global stats, AI usage and recent activity', (
    tester,
  ) async {
    await _pump(
      tester,
      FakeAdminRepository(
        overview: AdminOverview(
          stats: const {
            'users': 42,
            'storage_bytes': 2048,
            'ai_cost_usd_last_30d': 1.5,
            'ai_by_feature': {
              'copilot': {'calls': 7, 'cost_usd': 1.25},
            },
          },
          activity: [LogEntry('user.signup', DateTime(2026, 12, 10))],
        ),
      ),
    );

    expect(find.text('42'), findsOneWidget);
    expect(find.text('2.0 KB'), findsOneWidget);
    expect(find.text(r'US$1.50'), findsOneWidget);
    expect(find.text(r'7 · US$1.25'), findsOneWidget);
    expect(find.text('user.signup'), findsOneWidget);
  });

  testWidgets('the Más entry is hidden for non-admins', (tester) async {
    await _pump(tester, FakeAdminRepository(admin: false), location: '/more');
    expect(find.text('Administración'), findsNothing);
  });

  testWidgets('the Más entry shows for admins', (tester) async {
    await _pump(tester, FakeAdminRepository(), location: '/more');
    expect(find.text('Administración'), findsOneWidget);
  });
}
