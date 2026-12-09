import 'package:financepilot/core/widgets/placeholder_page.dart';
import 'package:material_ui/material_ui.dart';

/// Full authentication flow arrives in phase 2.
class LoginPage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) =>
      PlaceholderPage(title: (l) => l.loginTitle);
}
