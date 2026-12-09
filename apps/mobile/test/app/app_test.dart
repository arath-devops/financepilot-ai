import 'package:financepilot/app/app.dart';
import 'package:financepilot/core/config/app_config.dart';
import 'package:financepilot/core/config/config_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _config = AppConfig(
  flavor: Flavor.dev,
  supabaseUrl: '',
  supabasePublishableKey: '',
);

Future<void> _pump(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appConfigProvider.overrideWithValue(_config)],
      child: const FinancePilotApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('phone layout shows bottom navigation in Spanish', (
    tester,
  ) async {
    await _pump(tester, const Size(400, 800));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Aquí verás tu resumen financiero.'), findsOneWidget);

    await tester.tap(find.text('Copiloto'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Copiloto'), findsOneWidget);
  });

  testWidgets('wide layout shows navigation rail', (tester) async {
    await _pump(tester, const Size(1280, 800));
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });
}
