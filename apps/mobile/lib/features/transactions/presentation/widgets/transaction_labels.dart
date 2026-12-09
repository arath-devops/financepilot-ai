import 'package:financepilot/features/transactions/domain/transaction.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

extension TxDirectionLabel on TxDirection {
  String label(AppLocalizations l) => switch (this) {
    TxDirection.income => l.directionIncome,
    TxDirection.expense => l.directionExpense,
    TxDirection.transfer => l.directionTransfer,
  };
}

/// Material icon for the category `icon` names stored in the database.
IconData categoryIcon(String? name) => switch (name) {
  'restaurant' => Icons.restaurant,
  'shopping_cart' => Icons.shopping_cart_outlined,
  'home' => Icons.home_outlined,
  'bolt' => Icons.bolt,
  'directions_car' => Icons.directions_car_outlined,
  'favorite' => Icons.favorite_outline,
  'school' => Icons.school_outlined,
  'movie' => Icons.movie_outlined,
  'shopping_bag' => Icons.shopping_bag_outlined,
  'flight' => Icons.flight,
  'autorenew' => Icons.autorenew,
  'payments' => Icons.payments_outlined,
  'swap_horiz' => Icons.swap_horiz,
  _ => Icons.more_horiz,
};
