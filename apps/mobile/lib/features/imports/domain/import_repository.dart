import 'dart:typed_data';

import 'package:financepilot/features/imports/domain/statement_parser.dart';

class ImportJob {
  const new({
    required this.id,
    required this.fileName,
    required this.status,
    required this.createdAt,
    this.accountName,
    this.rowsImported = 0,
    this.duplicatesSkipped = 0,
  });

  final String id;
  final String fileName;
  final String status;
  final DateTime createdAt;
  final String? accountName;
  final int rowsImported;
  final int duplicatesSkipped;
}

class ImportSummary {
  const new({
    required this.total,
    required this.imported,
    required this.duplicates,
    required this.invalid,
  });

  final int total;
  final int imported;
  final int duplicates;
  final int invalid;
}

class ImportFailure implements Exception {
  const new(this.message, {this.network = false, this.ocrUnavailable = false});

  final String message;
  final bool network;

  /// The server has no OCR credentials (Azure) configured.
  final bool ocrUnavailable;

  @override
  String toString() => 'ImportFailure($message)';
}

/// Table read from a PDF or photo by the OCR service.
class OcrResult {
  const new({required this.rows, required this.pages});

  final List<List<String>> rows;
  final int pages;
}

abstract interface class ImportRepository {
  /// Stores the original file in `statements/<household>/...` and returns its path.
  Future<String> upload({
    required String householdId,
    required String fileName,
    required StatementFileType type,
    required Uint8List bytes,
  });

  /// Reads the movements table of an uploaded PDF or image.
  Future<OcrResult> ocr(String storagePath);

  /// Registers the job for the uploaded file and imports [rows].
  Future<ImportSummary> import({
    required String householdId,
    required String accountId,
    required String fileName,
    required StatementFileType type,
    required String storagePath,
    required int sizeBytes,
    required List<StatementRow> rows,
    int? pages,
  });

  Future<List<ImportJob>> history(String householdId);
}
