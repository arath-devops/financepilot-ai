import 'dart:typed_data';

import 'package:financepilot/features/imports/domain/import_repository.dart';
import 'package:financepilot/features/imports/domain/statement_parser.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseImportRepository implements ImportRepository {
  const new(this._client);

  final SupabaseClient _client;

  /// Content type for the uploaded original.
  static String mimeFor(String fileName, StatementFileType type) =>
      switch (type) {
        StatementFileType.csv => 'text/csv',
        StatementFileType.xlsx =>
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        StatementFileType.pdf => 'application/pdf',
        StatementFileType.image => switch (fileName
            .split('.')
            .last
            .toLowerCase()) {
          'png' => 'image/png',
          'heic' => 'image/heic',
          _ => 'image/jpeg',
        },
      };

  /// Storage-safe name; the extension is lower-cased so the OCR function
  /// recognises it.
  static String safeFileName(String fileName) {
    final dot = fileName.lastIndexOf('.');
    final base = dot > 0 ? fileName.substring(0, dot) : fileName;
    final ext = dot > 0 ? fileName.substring(dot).toLowerCase() : '';
    return '$base$ext'.replaceAll(RegExp('[^A-Za-z0-9._-]'), '_');
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on ImportFailure {
      rethrow;
    } on PostgrestException catch (e) {
      throw ImportFailure(e.message);
    } on StorageException catch (e) {
      throw ImportFailure(e.message);
    } on Object catch (e) {
      final text = '$e';
      throw ImportFailure(
        text,
        network:
            text.contains('SocketException') ||
            text.contains('ClientException') ||
            text.contains('Failed host lookup'),
      );
    }
  }

  @override
  Future<String> upload({
    required String householdId,
    required String fileName,
    required StatementFileType type,
    required Uint8List bytes,
  }) => _guard(() async {
    final safeName = safeFileName(fileName);
    final path =
        '$householdId/${DateTime.now().millisecondsSinceEpoch}-$safeName';
    await _client.storage
        .from('statements')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeFor(fileName, type)),
        );
    return path;
  });

  @override
  Future<OcrResult> ocr(String storagePath) => _guard(() async {
    try {
      final res = await _client.functions.invoke(
        'ocr-statement',
        body: {'storage_path': storagePath},
      );
      final data = res.data as Map<String, dynamic>;
      return OcrResult(
        rows: [
          for (final row in data['rows'] as List<dynamic>)
            [for (final c in row as List<dynamic>) '$c'],
        ],
        pages: data['pages'] as int? ?? 0,
      );
    } on FunctionException catch (e) {
      throw ImportFailure(
        '${e.status} ${e.details}',
        ocrUnavailable: e.status == 503,
      );
    }
  });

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
  }) => _guard(() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const ImportFailure('not signed in');
    final job = await _client
        .from('import_jobs')
        .insert({
          'household_id': householdId,
          'account_id': accountId,
          'uploaded_by': uid,
          'file_name': fileName,
          'file_type': type.name,
          'storage_path': storagePath,
          'size_bytes': sizeBytes,
          if (type.needsOcr) 'ocr_provider': 'azure_document_intelligence',
          'pages': ?pages,
        })
        .select('id')
        .single();
    final result = await _client.rpc<Map<String, dynamic>>(
      'import_transactions',
      params: {
        'p_job': job['id'],
        'p_rows': [for (final r in rows) r.toJson()],
      },
    );
    return ImportSummary(
      total: result['total'] as int,
      imported: result['imported'] as int,
      duplicates: result['duplicates'] as int,
      invalid: result['invalid'] as int,
    );
  });

  @override
  Future<List<ImportJob>> history(String householdId) => _guard(() async {
    final rows = await _client
        .from('import_jobs')
        .select(
          'id, file_name, status, created_at, rows_imported, duplicates_skipped, accounts(name)',
        )
        .eq('household_id', householdId)
        .order('created_at', ascending: false)
        .limit(20);
    return [
      for (final r in rows)
        ImportJob(
          id: r['id'] as String,
          fileName: r['file_name'] as String,
          status: r['status'] as String,
          createdAt: DateTime.parse(r['created_at'] as String),
          accountName:
              (r['accounts'] as Map<String, dynamic>?)?['name'] as String?,
          rowsImported: r['rows_imported'] as int,
          duplicatesSkipped: r['duplicates_skipped'] as int,
        ),
    ];
  });
}

/// Used when the app runs without a backend.
class UnavailableImportRepository implements ImportRepository {
  const new();

  static const _failure = ImportFailure(
    'backend not configured',
    network: true,
  );

  @override
  Future<String> upload({
    required String householdId,
    required String fileName,
    required StatementFileType type,
    required Uint8List bytes,
  }) async => throw _failure;

  @override
  Future<OcrResult> ocr(String storagePath) async => throw _failure;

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
  }) async => throw _failure;

  @override
  Future<List<ImportJob>> history(String householdId) async => const [];
}
