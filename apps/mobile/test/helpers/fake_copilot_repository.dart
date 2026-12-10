import 'package:financepilot/features/copilot/domain/copilot.dart';

class FakeCopilotRepository implements CopilotRepository {
  /// Questions received, with the conversation they were sent in.
  final calls = <String>[];
  CopilotFailure? failure;

  @override
  Future<CopilotReply> ask(
    String householdId,
    String message, {
    String? conversationId,
  }) async {
    calls.add('${conversationId ?? '-'}:$message');
    if (failure case final f?) throw f;
    return CopilotReply(conversationId: 'c1', answer: 'Respuesta a: $message');
  }
}
