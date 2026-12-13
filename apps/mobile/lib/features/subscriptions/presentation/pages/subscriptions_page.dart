import 'package:financepilot/core/money/currency.dart';
import 'package:financepilot/core/money/money_format.dart';
import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/core/widgets/motion.dart';
import 'package:financepilot/features/subscriptions/domain/subscription.dart';
import 'package:financepilot/features/subscriptions/presentation/controllers/subscription_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Recurring charges the server found, with what they cost per year.
class SubscriptionsPage extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Scaffold(
      appBar: AppBar(title: Text(l.subscriptionsTitle)),
      body: AsyncBody(
        value: ref.watch(subscriptionsProvider),
        onRetry: () => ref.invalidate(subscriptionsProvider),
        data: (subs) {
          if (subs.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(l.subscriptionsEmpty, textAlign: TextAlign.center),
              ),
            );
          }
          final yearly = <Currency, double>{};
          for (final s in subs) {
            if (s.status != SubscriptionStatus.active) continue;
            yearly.update(
              s.currency,
              (v) => v + s.annualCost,
              ifAbsent: () => s.annualCost,
            );
          }
          return RefreshIndicator(
            onRefresh: () => ref.refresh(subscriptionsProvider.future),
            child: ListView(
              children: staggerAll([
                if (yearly.isNotEmpty) ...[
                  ListTile(
                    key: const Key('subscriptions-total'),
                    title: Text(l.subscriptionsYearlyTotal),
                    subtitle: Text(
                      [
                        for (final MapEntry(:key, :value) in yearly.entries)
                          formatMoney(value, key, locale: locale),
                      ].join(' · '),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const Divider(),
                ],
                for (final s in subs) _SubscriptionTile(s),
              ]),
            ),
          );
        },
      ),
    );
  }
}

class _SubscriptionTile extends ConsumerWidget {
  const new(this.sub);

  final Subscription sub;

  Future<void> _setStatus(WidgetRef ref, SubscriptionStatus status) async {
    try {
      await ref.read(subscriptionRepositoryProvider).setStatus(sub.id, status);
    } on SubscriptionFailure {
      return;
    }
    ref.invalidate(subscriptionsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final active = sub.status == SubscriptionStatus.active;
    final frequency = switch (sub.frequency) {
      SubscriptionFrequency.weekly => l.subscriptionWeekly,
      SubscriptionFrequency.biweekly => l.subscriptionBiweekly,
      SubscriptionFrequency.monthly => l.subscriptionMonthly,
      SubscriptionFrequency.quarterly => l.subscriptionQuarterly,
      SubscriptionFrequency.yearly => l.subscriptionYearly,
    };
    String status(SubscriptionStatus s) => switch (s) {
      SubscriptionStatus.active => l.subscriptionActive,
      SubscriptionStatus.paused => l.subscriptionPaused,
      SubscriptionStatus.cancelled => l.subscriptionCancelled,
      SubscriptionStatus.ignored => l.subscriptionIgnored,
    };
    final next = sub.nextChargeDate;
    return ListTile(
      key: Key('subscription-${sub.id}'),
      enabled: active,
      leading: const Icon(Icons.autorenew),
      title: Text(sub.name),
      subtitle: Text(
        [
          '${formatMoney(sub.amount, sub.currency, locale: locale)} · $frequency',
          if (!active)
            status(sub.status)
          else if (next != null)
            l.subscriptionNext(DateFormat.MMMd(locale).format(next)),
        ].join('\n'),
      ),
      isThreeLine: true,
      trailing: PopupMenuButton<SubscriptionStatus>(
        key: Key('subscription-menu-${sub.id}'),
        onSelected: (s) => _setStatus(ref, s),
        itemBuilder: (_) => [
          for (final s in SubscriptionStatus.values)
            if (s != sub.status)
              PopupMenuItem(value: s, child: Text(status(s))),
        ],
      ),
    );
  }
}
