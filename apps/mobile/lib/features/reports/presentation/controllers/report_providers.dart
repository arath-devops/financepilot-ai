import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:financepilot/features/dashboard/presentation/controllers/dashboard_providers.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/features/reports/domain/report.dart';
import 'package:financepilot/features/transactions/domain/transaction.dart';
import 'package:financepilot/features/transactions/presentation/controllers/transactions_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'report_providers.g.dart';

typedef SaveReport = Future<void> Function(
  String name,
  Uint8List bytes,
  String mimeType,
);

/// Downloads (web) or asks where to save (mobile). Tests override it.
@Riverpod(keepAlive: true)
SaveReport reportSaver(Ref ref) =>
    (name, bytes, mimeType) =>
        FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: mimeType);

/// Dashboard and every movement of [month] (first day) for the report.
@riverpod
Future<ReportData?> reportData(Ref ref, DateTime month) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return null;
  final to = DateTime(month.year, month.month + 1, 0);
  final transactions = ref.watch(transactionRepositoryProvider);
  Future<List<Transaction>> movements() async {
    const size = 500;
    final filter = TransactionFilter(from: month, to: to);
    final all = <Transaction>[];
    while (true) {
      final page = await transactions.page(
        household.id,
        filter,
        offset: all.length,
        limit: size,
      );
      all.addAll(page);
      if (page.length < size) return all;
    }
  }

  final (dashboard, moves) = await (
    ref
        .watch(dashboardRepositoryProvider)
        .load(household.id, from: month, to: to),
    movements(),
  ).wait;
  return ReportData(
    householdName: household.name,
    month: month,
    dashboard: dashboard,
    transactions: moves,
  );
}
