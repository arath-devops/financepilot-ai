/// One bubble in the copilot chat.
class ChatMessage {
  const new({required this.fromUser, required this.text});

  final bool fromUser;
  final String text;
}

class CopilotReply {
  const new({required this.conversationId, required this.answer});

  final String conversationId;
  final String answer;
}

class CopilotFailure implements Exception {
  const new(this.message, {this.network = false, this.aiUnavailable = false});

  final String message;
  final bool network;

  /// The server has no AI provider key configured.
  final bool aiUnavailable;

  @override
  String toString() => 'CopilotFailure($message)';
}

abstract interface class CopilotRepository {
  /// Asks a question about the household's finances. Without [conversationId]
  /// the server starts a new conversation.
  Future<CopilotReply> ask(
    String householdId,
    String message, {
    String? conversationId,
  });
}
