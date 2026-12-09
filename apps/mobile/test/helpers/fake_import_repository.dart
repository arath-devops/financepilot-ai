import 'dart:typed_data';

import 'package:financepilot/features/imports/domain/import_repository.dart';
import 'package:financepilot/features/imports/domain/statement_parser.dart';

class FakeImportRepository implements ImportRepository {
  final imported = <List<StatementRow>>[];
  final jobs = <ImportJob>[];

  @override
  Future<ImportSummary> import({
    required String householdId,
    required String accountId,
    required String fileName,
    required StatementFileType type,
    required Uint8List bytes,
    required List<StatementRow> rows,
  }) async {
    imported.add(rows);
    jobs.insert(
      0,
      ImportJob(
        id: 'j${jobs.length + 1}',
        fileName: fileName,
        status: 'completed',
        createdAt: DateTime(2026, 12, 9),
        accountName: 'Nómina',
        rowsImported: rows.length - 1,
        duplicatesSkipped: 1,
      ),
    );
    return ImportSummary(
      total: rows.length,
      imported: rows.length - 1,
      duplicates: 1,
      invalid: 0,
    );
  }

  @override
  Future<List<ImportJob>> history(String householdId) async => [...jobs];
}
