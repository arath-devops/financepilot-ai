import 'package:financepilot/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Temporary screen for modules that arrive in later phases.
class PlaceholderPage extends StatelessWidget {
  const new({required this.title, this.body, super.key});

  final String Function(AppLocalizations l) title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title(l))),
      body: Center(child: Text(body ?? title(l), textAlign: TextAlign.center)),
    );
  }
}
