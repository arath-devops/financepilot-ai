import 'package:financepilot/core/widgets/placeholder_page.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Real KPIs and charts arrive in phase 8.
class DashboardPage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) => PlaceholderPage(
    title: (l) => l.navDashboard,
    body: AppLocalizations.of(context).dashboardEmpty,
  );
}
