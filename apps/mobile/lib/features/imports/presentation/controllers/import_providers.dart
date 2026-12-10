import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:financepilot/core/config/config_provider.dart';
import 'package:financepilot/core/supabase/supabase_provider.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/features/imports/data/supabase_import_repository.dart';
import 'package:financepilot/features/imports/domain/import_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'import_providers.g.dart';

@Riverpod(keepAlive: true)
ImportRepository importRepository(Ref ref) {
  if (!ref.watch(appConfigProvider).hasBackend) {
    return const UnavailableImportRepository();
  }
  return SupabaseImportRepository(ref.watch(supabaseClientProvider));
}

typedef PickedFile = ({String name, Uint8List bytes});

/// Opens the system file picker. Tests override it with a fixed file.
@Riverpod(keepAlive: true)
Future<PickedFile?> Function() statementPicker(Ref ref) => () async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const [
      'csv',
      'xlsx',
      'txt',
      'pdf',
      'png',
      'jpg',
      'jpeg',
      'heic',
    ],
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  return (name: file.name, bytes: bytes);
};

@riverpod
Future<List<ImportJob>> importHistory(Ref ref) async {
  final household = await ref.watch(currentHouseholdProvider.future);
  if (household == null) return const [];
  return await ref.watch(importRepositoryProvider).history(household.id);
}
