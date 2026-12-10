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
  const new(this.message, {this.network = false});

  final String message;
  final bool network;

  @override
  String toString() => 'ImportFailure($message)';
}

abstract interface class ImportRepository {
  /// Stores the original file, registers the job and imports [rows].
  Future<ImportSummary> import({
    required String householdId,
    required String accountId,
    required String fileName,
    required StatementFileType type,
    required Uint8List bytes,
    required List<StatementRow> rows,
  });

  Future<List<ImportJob>> history(String householdId);
}
