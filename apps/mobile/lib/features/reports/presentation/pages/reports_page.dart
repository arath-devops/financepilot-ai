import 'package:financepilot/core/widgets/motion.dart';
import 'package:financepilot/features/dashboard/presentation/controllers/dashboard_providers.dart';
import 'package:financepilot/features/reports/domain/report.dart';
import 'package:financepilot/features/reports/presentation/controllers/report_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Monthly report download in PDF, Excel or CSV.
class ReportsPage extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  DateTime? _month;
  ReportFormat? _busy;

  Future<void> _download(DateTime month, ReportFormat format) async {
    final l = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = format);
    try {
      final data = await ref.read(reportDataProvider(month).future);
      if (data == null) return;
      final bytes = await buildReport(format, data, l, locale);
      await ref.read(reportSaverProvider)(
        data.fileName(format),
        bytes,
        format.mimeType,
      );
    } on Object {
      messenger.showSnackBar(SnackBar(content: Text(l.reportFailed)));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final today = ref.watch(clockProvider)();
    final months = [
      for (var i = 0; i < 12; i++) DateTime(today.year, today.month - i),
    ];
    final month = _month ?? months.first;
    return Scaffold(
      appBar: AppBar(title: Text(l.reportsTitle)),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: staggerAll([
          Padding(
            padding: const EdgeInsets.all(16),
            child: DropdownButtonFormField<DateTime>(
              key: const Key('report-month'),
              initialValue: month,
              decoration: InputDecoration(labelText: l.reportMonth),
              items: [
                for (final m in months)
                  DropdownMenuItem(
                    value: m,
                    child: Text(DateFormat.yMMMM(locale).format(m)),
                  ),
              ],
              onChanged: (m) => setState(() => _month = m),
            ),
          ),
          for (final (format, icon, label) in [
            (ReportFormat.pdf, Icons.picture_as_pdf_outlined, l.reportPdf),
            (ReportFormat.xlsx, Icons.table_chart_outlined, l.reportExcel),
            (ReportFormat.csv, Icons.description_outlined, l.reportCsv),
          ])
            ListTile(
              key: Key('report-${format.name}'),
              leading: Icon(icon),
              title: Text(label),
              trailing: _busy == format
                  ? const SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_outlined),
              enabled: _busy == null,
              onTap: () => _download(month, format),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              l.reportHint,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ]),
      ),
    );
  }
}
