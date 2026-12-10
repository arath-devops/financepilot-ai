import 'package:financepilot/features/imports/data/supabase_import_repository.dart';
import 'package:financepilot/features/imports/domain/statement_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('names and content types of uploaded statements', () {
    expect(
      SupabaseImportRepository.safeFileName('Estado Dic 2025.PDF'),
      'Estado_Dic_2025.pdf',
    );
    expect(SupabaseImportRepository.safeFileName('foto.JPG'), 'foto.jpg');
    expect(
      SupabaseImportRepository.mimeFor('a.pdf', StatementFileType.pdf),
      'application/pdf',
    );
    expect(
      SupabaseImportRepository.mimeFor('a.PNG', StatementFileType.image),
      'image/png',
    );
    expect(
      SupabaseImportRepository.mimeFor('a.jpeg', StatementFileType.image),
      'image/jpeg',
    );
  });
}
