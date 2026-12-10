import 'package:financepilot/features/copilot/domain/copilot.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseCopilotRepository implements CopilotRepository {
  const new(this._client);

  final SupabaseClient _client;

  @override
  Future<CopilotReply> ask(
    String householdId,
    String message, {
    String? conversationId,
  }) async {
    try {
      final res = await _client.functions.invoke(
        'copilot',
        body: {
          'household_id': householdId,
          'message': message,
          'conversation_id': ?conversationId,
        },
      );
      final data = res.data as Map<String, dynamic>;
      return CopilotReply(
        conversationId: data['conversation_id'] as String,
        answer: data['answer'] as String,
      );
    } on FunctionException catch (e) {
      throw CopilotFailure(
        '${e.status} ${e.details}',
        aiUnavailable: e.status == 503,
      );
    } on Object catch (e) {
      final text = '$e';
      throw CopilotFailure(
        text,
        network:
            text.contains('SocketException') ||
            text.contains('ClientException') ||
            text.contains('Failed host lookup'),
      );
    }
  }
}

/// Used when the app runs without a backend (no dart-define config).
class UnavailableCopilotRepository implements CopilotRepository {
  const new();

  @override
  Future<CopilotReply> ask(
    String householdId,
    String message, {
    String? conversationId,
  }) async =>
      throw const CopilotFailure('backend not configured', network: true);
}
