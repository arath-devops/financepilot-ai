import 'package:financepilot/core/money/money_format.dart';
import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/core/widgets/motion.dart';
import 'package:financepilot/features/accounts/domain/account.dart';
import 'package:financepilot/features/accounts/presentation/controllers/accounts_providers.dart';
import 'package:financepilot/features/alerts/presentation/controllers/alert_providers.dart';
import 'package:financepilot/features/budgets/presentation/controllers/budget_providers.dart';
import 'package:financepilot/features/categorization/domain/categorization.dart';
import 'package:financepilot/features/categorization/presentation/controllers/categorization_providers.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/features/imports/domain/import_repository.dart';
import 'package:financepilot/features/imports/domain/statement_parser.dart';
import 'package:financepilot/features/imports/presentation/controllers/import_providers.dart';
import 'package:financepilot/features/imports/presentation/widgets/reading_document.dart';
import 'package:financepilot/features/transactions/presentation/controllers/transactions_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Pick a CSV/XLSX (read locally) or a PDF/photo (read by OCR on the
/// server), confirm the columns with a preview, then import.
class ImportPage extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends ConsumerState<ImportPage> {
  String? _accountId;
  PickedFile? _file;
  StatementFileType? _type;
  List<List<String>> _table = const [];
  ColumnMapping _mapping = const ColumnMapping(headerRow: -1);
  bool _chargesPositive = false;
  bool _monthFirst = false;
  String? _error;
  bool _busy = false;
  bool _reading = false;
  String? _storagePath;
  int? _pages;
  ImportSummary? _summary;

  ParseResult get _parsed => applyMapping(
    _table,
    _mapping,
    dayFirst: !_monthFirst,
    chargesArePositive: _chargesPositive,
  );

  Future<void> _pick(List<Account> accounts) async {
    final l = AppLocalizations.of(context);
    final file = await ref.read(statementPickerProvider)();
    if (file == null || !mounted) return;
    final type = fileTypeFor(file.name);
    if (type == null) {
      setState(() => _error = l.importUnsupported);
      return;
    }
    final account = accounts.firstWhere(
      (a) => a.id == _accountId,
      orElse: () => accounts.first,
    );
    setState(() {
      _error = null;
      _summary = null;
      _file = null;
      _table = const [];
    });
    String? path;
    int? pages;
    List<List<String>> table;
    try {
      if (type.needsOcr) {
        final household = ref.read(currentHouseholdProvider).value;
        if (household == null) return;
        setState(() => _reading = true);
        final repo = ref.read(importRepositoryProvider);
        path = await repo.upload(
          householdId: household.id,
          fileName: file.name,
          type: type,
          bytes: file.bytes,
        );
        final result = await repo.ocr(path);
        table = result.rows;
        pages = result.pages;
      } else {
        table = readTable(file.bytes, type);
      }
    } on ImportFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _reading = false;
        _error = e.ocrUnavailable
            ? l.ocrUnavailable
            : e.network
            ? l.authErrorNetwork
            : l.ocrFailed;
      });
      return;
    } on Object {
      if (!mounted) return;
      setState(() {
        _reading = false;
        _error = l.importUnreadable;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _reading = false;
      _file = file;
      _type = type;
      _table = table;
      _storagePath = path;
      _pages = pages;
      _mapping = detectMapping(table);
      _chargesPositive = account.type.isLiability;
      if (table.isEmpty) _error = l.ocrNoTable;
    });
  }

  Future<void> _import(String accountId) async {
    final l = AppLocalizations.of(context);
    final household = ref.read(currentHouseholdProvider).value;
    final file = _file;
    if (household == null || file == null || _type == null) return;
    setState(() => _busy = true);
    final repo = ref.read(importRepositoryProvider);
    try {
      final path =
          _storagePath ??
          await repo.upload(
            householdId: household.id,
            fileName: file.name,
            type: _type!,
            bytes: file.bytes,
          );
      final summary = await repo.import(
        householdId: household.id,
        accountId: accountId,
        fileName: file.name,
        type: _type!,
        storagePath: path,
        sizeBytes: file.bytes.length,
        rows: _parsed.rows,
        pages: _pages,
      );
      // Lo que ni reglas ni palabras clave resolvieron se manda a la IA.
      try {
        await ref.read(categorizationRepositoryProvider).runAi(household.id);
      } on CategorizationFailure {
        // Sin IA el import igual vale; se puede reintentar desde Categorización.
      }
      if (!mounted) return;
      ref
        ..invalidate(transactionListProvider)
        ..invalidate(importHistoryProvider)
        ..invalidate(budgetsProvider)
        ..invalidate(alertsProvider);
      setState(() {
        _busy = false;
        _summary = summary;
        _file = null;
        _table = const [];
        _storagePath = null;
        _pages = null;
      });
    } on ImportFailure catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, e.network ? l.authErrorNetwork : l.authErrorUnknown);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final overview = ref.watch(accountsOverviewProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l.importTitle)),
      body: AsyncBody(
        value: overview,
        onRetry: () => ref.invalidate(accountsOverviewProvider),
        data: (overview) {
          final accounts = overview?.accounts ?? const <Account>[];
          if (accounts.isEmpty) {
            return Center(child: Text(l.needAccountFirst));
          }
          final accountId = accounts.any((a) => a.id == _accountId)
              ? _accountId!
              : accounts.first.id;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(l.importIntro),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: accountId,
                    decoration: InputDecoration(labelText: l.importAccount),
                    items: [
                      for (final a in accounts)
                        DropdownMenuItem(
                          value: a.id,
                          child: Text('${a.name} (${a.currency.code})'),
                        ),
                    ],
                    onChanged: _busy || _reading
                        ? null
                        : (id) => setState(() => _accountId = id),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _busy || _reading ? null : () => _pick(accounts),
                    icon: const Icon(Icons.upload_file),
                    label: Text(_file?.name ?? l.chooseFile),
                  ),
                  if (_reading) ...[
                    const SizedBox(height: 12),
                    const ReadingDocument(),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  if (_summary case final s?) _SummaryCard(summary: s),
                  if (_file != null && _table.isNotEmpty)
                    ..._mappingSection(context, accountId),
                  const SizedBox(height: 24),
                  const _History(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _mappingSection(BuildContext context, String accountId) {
    final l = AppLocalizations.of(context);
    final header = _mapping.headerRow >= 0 && _mapping.headerRow < _table.length
        ? _table[_mapping.headerRow]
        : const <String>[];
    final width = _table.fold(0, (w, r) => r.length > w ? r.length : w);
    String colName(int i) =>
        i < header.length && header[i].isNotEmpty ? header[i] : '#${i + 1}';

    Widget column(
      String label,
      int? value,
      ColumnMapping Function(int? v) update,
    ) => DropdownButtonFormField<int?>(
      isExpanded: true,
      initialValue: value,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        DropdownMenuItem(child: Text(l.colNone)),
        for (var i = 0; i < width; i++)
          DropdownMenuItem(value: i, child: Text(colName(i))),
      ],
      onChanged: (v) => setState(() => _mapping = update(v)),
    );

    final parsed = _parsed;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final account = ref
        .read(accountsOverviewProvider)
        .value!
        .accounts
        .firstWhere((a) => a.id == accountId);
    return [
      const SizedBox(height: 16),
      Text(l.columnsTitle, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final field in [
            column(
              l.colDate,
              _mapping.date,
              (v) => _mapping.copyWith(date: () => v),
            ),
            column(
              l.colDescription,
              _mapping.description,
              (v) => _mapping.copyWith(description: () => v),
            ),
            column(
              l.colAmount,
              _mapping.amount,
              (v) => _mapping.copyWith(amount: () => v),
            ),
            column(
              l.colDebit,
              _mapping.debit,
              (v) => _mapping.copyWith(debit: () => v),
            ),
            column(
              l.colCredit,
              _mapping.credit,
              (v) => _mapping.copyWith(credit: () => v),
            ),
          ])
            SizedBox(width: 210, child: field),
        ],
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _chargesPositive,
        onChanged: _mapping.amount == null
            ? null
            : (v) => setState(() => _chargesPositive = v),
        title: Text(l.chargesPositive),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _monthFirst,
        onChanged: (v) => setState(() => _monthFirst = v),
        title: Text(l.monthFirst),
      ),
      const SizedBox(height: 8),
      Text(l.previewTitle, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 4),
      if (!_mapping.isComplete)
        Text(l.mappingIncomplete)
      else ...[
        Text(
          l.previewCounts(parsed.rows.length, parsed.skipped),
          key: const Key('preview-counts'),
        ),
        for (final r in parsed.rows.take(10))
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(
              r.description,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(DateFormat.yMMMd(locale).format(r.postedAt)),
            trailing: Text(
              formatMoney(r.amount, account.currency, locale: locale),
            ),
          ),
      ],
      const SizedBox(height: 16),
      FilledButton(
        key: const Key('import-confirm'),
        onPressed: _busy || parsed.rows.isEmpty
            ? null
            : () => _import(accountId),
        child: _busy
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(l.importRows(parsed.rows.length)),
      ),
    ];
  }
}

class _SummaryCard extends StatelessWidget {
  const new({required this.summary});

  final ImportSummary summary;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Card(
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.importDone, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              l.importResult(
                summary.imported,
                summary.duplicates,
                summary.invalid,
              ),
              key: const Key('import-result'),
            ),
            const SizedBox(height: 8),
            Text(
              l.importBalanceNote,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _History extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final jobs = ref.watch(importHistoryProvider).value ?? const [];
    if (jobs.isEmpty) return const SizedBox.shrink();
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: staggerAll([
        Text(l.importHistory, style: Theme.of(context).textTheme.titleMedium),
        for (final j in jobs)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.description_outlined),
            title: Text(j.fileName),
            subtitle: Text(
              '${j.accountName ?? ''} · ${DateFormat.yMMMd(locale).format(j.createdAt.toLocal())}\n'
              '${l.importJobLine(j.rowsImported, j.duplicatesSkipped)}',
            ),
            isThreeLine: true,
          ),
      ]),
    );
  }
}
