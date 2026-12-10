import 'dart:typed_data';

import 'package:financepilot/features/imports/domain/import_repository.dart';
import 'package:financepilot/features/imports/domain/statement_parser.dart';

class FakeImportRepository implements ImportRepository {
  new({this.ocrResult, this.ocrError});

  /// What [ocr] returns; `null` throws [ocrError] (or a generic failure).
  final OcrResult? ocrResult;
  final ImportFailure? ocrError;

  final uploads = <String>[];
  final ocrCalls = <String>[];
  final imported = <List<StatementRow>>[];
  final importedPages = <int?>[];
  final jobs = <ImportJob>[];

  @override
  Future<String> upload({
    required String householdId,
    required String fileName,
    required StatementFileType type,
    required Uint8List bytes,
  }) async {
    final path = '$householdId/${uploads.length}-$fileName';
    uploads.add(path);
    return path;
  }

  @override
  Future<OcrResult> ocr(String storagePath) async {
    ocrCalls.add(storagePath);
    if (ocrResult case final r?) return r;
    throw ocrError ?? const ImportFailure('ocr');
  }

  @override
  Future<ImportSummary> import({
    required String householdId,
    required String accountId,
    required String fileName,
    required StatementFileType type,
    required String storagePath,
    required int sizeBytes,
    required List<StatementRow> rows,
    int? pages,
  }) async {
    imported.add(rows);
    importedPages.add(pages);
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
