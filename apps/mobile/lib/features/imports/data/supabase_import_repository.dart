import 'dart:typed_data';

import 'package:financepilot/features/imports/domain/import_repository.dart';
import 'package:financepilot/features/imports/domain/statement_parser.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseImportRepository implements ImportRepository {
  const new(this._client);

  final SupabaseClient _client;

  static const Map<StatementFileType, String> _mime = {
    StatementFileType.csv: 'text/csv',
    StatementFileType.xlsx:
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  };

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
  Future<ImportSummary> import({
    required String householdId,
    required String accountId,
    required String fileName,
    required StatementFileType type,
    required Uint8List bytes,
    required List<StatementRow> rows,
  }) => _guard(() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw const ImportFailure('not signed in');
    final safeName = fileName.replaceAll(RegExp('[^A-Za-z0-9._-]'), '_');
    final path =
        '$householdId/${DateTime.now().millisecondsSinceEpoch}-$safeName';
    await _client.storage
        .from('statements')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: _mime[type]),
        );
    final job = await _client
        .from('import_jobs')
        .insert({
          'household_id': householdId,
          'account_id': accountId,
          'uploaded_by': uid,
          'file_name': fileName,
          'file_type': type.name,
          'storage_path': path,
          'size_bytes': bytes.length,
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

  @override
  Future<ImportSummary> import({
    required String householdId,
    required String accountId,
    required String fileName,
    required StatementFileType type,
    required Uint8List bytes,
    required List<StatementRow> rows,
  }) async =>
      throw const ImportFailure('backend not configured', network: true);

  @override
  Future<List<ImportJob>> history(String householdId) async => const [];
}
