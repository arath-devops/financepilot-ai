import 'package:financepilot/core/router/routes.dart';
import 'package:financepilot/core/theme/app_tokens.dart';
import 'package:financepilot/core/theme/theme_mode.dart';
import 'package:financepilot/features/admin/presentation/controllers/admin_providers.dart';
import 'package:financepilot/features/auth/domain/auth_status.dart';
import 'package:financepilot/features/auth/presentation/controllers/auth_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Adaptive navigation: sidebar on web/desktop, bottom bar + hamburger
/// drawer on phones.
class AppShell extends StatefulWidget {
  const new({required this.shell, required this.location, super.key});

  final StatefulNavigationShell shell;
  final String location;

  static const wideBreakpoint = 840.0;
  static const _expandedBreakpoint = 1200.0;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _scaffold = GlobalKey<ScaffoldState>();
  bool? _expanded;

  void _go(BuildContext context, _NavItem item) {
    if (item.branch case final b?) {
      widget.shell.goBranch(b, initialLocation: b == widget.shell.currentIndex);
    } else {
      context.go(item.route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final shell = widget.shell;

    if (width >= AppShell.wideBreakpoint) {
      final expanded = _expanded ?? width >= AppShell._expandedBreakpoint;
      return Scaffold(
        body: Row(
          children: [
            _Sidebar(
              key: const Key('app-sidebar'),
              expanded: expanded,
              location: widget.location,
              onSelect: (item) => _go(context, item),
              onToggle: () => setState(() => _expanded = !expanded),
            ),
            Expanded(child: shell),
          ],
        ),
      );
    }

    final items = [
      (Icons.space_dashboard_outlined, Icons.space_dashboard, l.navDashboard),
      (Icons.receipt_long_outlined, Icons.receipt_long, l.navTransactions),
      (Icons.auto_awesome_outlined, Icons.auto_awesome, l.navCopilot),
      (Icons.grid_view_outlined, Icons.grid_view_rounded, l.navMore),
    ];
    return Scaffold(
      key: _scaffold,
      drawer: Drawer(
        child: SafeArea(
          child: _NavPanel(
            expanded: true,
            location: widget.location,
            onSelect: (item) {
              Navigator.pop(context);
              _go(context, item);
            },
          ),
        ),
      ),
      body: ShellScope(
        openMenu: () => _scaffold.currentState?.openDrawer(),
        child: shell,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
        destinations: [
          for (final (icon, selected, label) in items)
            NavigationDestination(
              icon: Icon(icon),
              selectedIcon: Icon(selected),
              label: label,
            ),
        ],
      ),
    );
  }
}

/// Lets top-level pages show a hamburger button that opens the shell drawer.
class ShellScope extends InheritedWidget {
  const new({required this.openMenu, required super.child, super.key});

  final VoidCallback openMenu;

  @override
  bool updateShouldNotify(ShellScope oldWidget) => false;
}

/// Hamburger for the AppBar `leading` of top-level pages. Null on wide
/// layouts, where the sidebar is always visible.
Widget? shellMenuButton(BuildContext context) {
  final scope = context.dependOnInheritedWidgetOfExactType<ShellScope>();
  if (scope == null) return null;
  return IconButton(
    key: const Key('shell-menu'),
    icon: const Icon(Icons.menu_rounded),
    tooltip: MaterialLocalizations.of(context).openAppDrawerTooltip,
    onPressed: scope.openMenu,
  );
}

class _NavItem {
  const new(this.icon, this.label, this.route, {this.branch});

  final IconData icon;
  final String label;
  final String route;
  final int? branch;
}

class _Sidebar extends StatelessWidget {
  const new({
    required this.expanded,
    required this.location,
    required this.onSelect,
    required this.onToggle,
    super.key,
  });

  final bool expanded;
  final String location;
  final ValueChanged<_NavItem> onSelect;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: AppTokens.medium,
      curve: Curves.easeOutCubic,
      width: expanded ? 264 : 80,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(right: BorderSide(color: scheme.outlineVariant)),
      ),
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: expanded ? 264 : 80,
          maxWidth: expanded ? 264 : 80,
          child: SafeArea(
            child: _NavPanel(
              expanded: expanded,
              location: location,
              onSelect: onSelect,
              onToggle: onToggle,
            ),
          ),
        ),
      ),
    );
  }
}

/// Logo, grouped destinations, theme switch and the signed-in user.
/// Shared by the sidebar and the phone drawer.
class _NavPanel extends ConsumerWidget {
  const new({
    required this.expanded,
    required this.location,
    required this.onSelect,
    this.onToggle,
  });

  final bool expanded;
  final String location;
  final ValueChanged<_NavItem> onSelect;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isAdmin = ref.watch(isAdminProvider).value ?? false;
    final sections = [
      (
        l.navSectionMain,
        [
          _NavItem(
            Icons.space_dashboard_rounded,
            l.navDashboard,
            Routes.dashboard,
            branch: 0,
          ),
          _NavItem(
            Icons.receipt_long_rounded,
            l.navTransactions,
            Routes.transactions,
            branch: 1,
          ),
          _NavItem(
            Icons.auto_awesome_rounded,
            l.navCopilot,
            Routes.copilot,
            branch: 2,
          ),
        ],
      ),
      (
        l.navSectionFinance,
        [
          _NavItem(
            Icons.account_balance_rounded,
            l.accountsTitle,
            Routes.accounts,
          ),
          _NavItem(Icons.upload_file_rounded, l.importTitle, Routes.import),
          _NavItem(Icons.savings_rounded, l.budgetsTitle, Routes.budgets),
          _NavItem(
            Icons.autorenew_rounded,
            l.subscriptionsTitle,
            Routes.subscriptions,
          ),
          _NavItem(Icons.credit_card_rounded, l.debtsTitle, Routes.debts),
          _NavItem(Icons.flag_rounded, l.goalsTitle, Routes.goals),
          _NavItem(Icons.insights_rounded, l.forecastTitle, Routes.forecast),
          _NavItem(Icons.summarize_rounded, l.reportsTitle, Routes.reports),
        ],
      ),
      (
        l.navSectionSettings,
        [
          _NavItem(Icons.home_rounded, l.householdTitle, Routes.household),
          _NavItem(
            Icons.category_rounded,
            l.categorizationTitle,
            Routes.categorization,
          ),
          _NavItem(Icons.rule_rounded, l.rulesTitle, Routes.rules),
          if (isAdmin)
            _NavItem(
              Icons.admin_panel_settings_rounded,
              l.adminTitle,
              Routes.admin,
            ),
        ],
      ),
    ];
    final all = [for (final s in sections) ...s.$2];
    // Most specific match wins, so /more/budgets lights up "Presupuestos".
    final selected = all
        .where((i) => location.startsWith(i.route))
        .fold<_NavItem?>(
          null,
          (best, i) =>
              best == null || i.route.length > best.route.length ? i : best,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(expanded ? 20 : 16, 20, 12, 12),
          child: Row(
            children: [
              const _Logo(),
              if (expanded) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l.appTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final (title, items) in sections) ...[
                if (expanded)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 6),
                    child: Text(
                      title.toUpperCase(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else
                  const Divider(height: 24, indent: 12, endIndent: 12),
                for (final item in items)
                  _NavTile(
                    item: item,
                    expanded: expanded,
                    selected: identical(item, selected),
                    onTap: () => onSelect(item),
                  ),
              ],
            ],
          ),
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.all(12),
          child: _Footer(expanded: expanded, onToggle: onToggle),
        ),
      ],
    );
  }
}

class _NavTile extends StatefulWidget {
  const new({
    required this.item,
    required this.expanded,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool expanded;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavTile> createState() => _NavTileState();
}

class _NavTileState extends State<_NavTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = widget.selected;
    final color = selected ? scheme.primary : scheme.onSurfaceVariant;
    final tile = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppTokens.fast,
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: EdgeInsets.symmetric(
            horizontal: widget.expanded ? 12 : 0,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary.withValues(alpha: 0.12)
                : _hover
                ? scheme.onSurface.withValues(alpha: 0.05)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
          child: Row(
            mainAxisAlignment: widget.expanded
                ? MainAxisAlignment.start
                : MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: _hover || selected ? 1.12 : 1,
                duration: AppTokens.fast,
                child: Icon(widget.item.icon, size: 22, color: color),
              ),
              if (widget.expanded) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.item.label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? scheme.primary : scheme.onSurface,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: widget.expanded ? null : widget.item.label,
      child: widget.expanded
          ? tile
          : Tooltip(message: widget.item.label, child: tile),
    );
  }
}

class _Footer extends ConsumerWidget {
  const new({required this.expanded, this.onToggle});

  final bool expanded;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final status = ref.watch(authStatusProvider).value;
    final user = status is Authenticated ? status.user : null;
    final dark = theme.brightness == Brightness.dark;
    final name = user?.firstName ?? user?.email ?? '';
    final buttons = [
      IconButton(
        key: const Key('theme-toggle'),
        tooltip: l.toggleTheme,
        icon: Icon(dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
        onPressed: () =>
            ref.read(themeModeProvider.notifier).toggle(theme.brightness),
      ),
      if (onToggle != null)
        IconButton(
          tooltip: l.toggleSidebar,
          icon: Icon(
            expanded
                ? Icons.keyboard_double_arrow_left_rounded
                : Icons.keyboard_double_arrow_right_rounded,
          ),
          onPressed: onToggle,
        ),
    ];
    final avatar = CircleAvatar(
      radius: 18,
      backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.15),
      child: Text(
        name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        style: TextStyle(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    final signOut = IconButton(
      tooltip: l.signOut,
      icon: const Icon(Icons.logout_rounded),
      onPressed: () =>
          ref.read(authActionProvider.notifier).run((repo) => repo.signOut()),
    );
    if (!expanded) {
      return Column(children: [...buttons, signOut, avatar]);
    }
    return Column(
      children: [
        Row(mainAxisAlignment: MainAxisAlignment.end, children: buttons),
        const SizedBox(height: 8),
        Row(
          children: [
            avatar,
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge,
                  ),
                  if (user != null)
                    Text(
                      user.email,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            signOut,
          ],
        ),
      ],
    );
  }
}

class _Logo extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      gradient: AppTokens.brandGradient,
      borderRadius: BorderRadius.circular(12),
      boxShadow: [
        BoxShadow(
          color: AppTokens.brandSeed.withValues(alpha: 0.35),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: const Icon(Icons.auto_graph_rounded, color: Colors.white, size: 22),
  );
}
