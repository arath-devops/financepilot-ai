import 'package:financepilot/core/theme/app_tokens.dart';
import 'package:financepilot/core/widgets/app_shell.dart';
import 'package:financepilot/core/widgets/async_body.dart';
import 'package:financepilot/core/widgets/motion.dart';
import 'package:financepilot/features/copilot/domain/copilot.dart';
import 'package:financepilot/features/copilot/presentation/controllers/copilot_providers.dart';
import 'package:financepilot/features/household/presentation/controllers/household_providers.dart';
import 'package:financepilot/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// "Pregúntale a tus finanzas": a chat that answers with the household's data.
class CopilotPage extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<CopilotPage> createState() => _CopilotPageState();
}

class _CopilotPageState extends ConsumerState<CopilotPage> {
  final _input = TextEditingController();
  final _messages = <ChatMessage>[];
  String? _conversationId;
  bool _sending = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _newChat() => setState(() {
    _messages.clear();
    _conversationId = null;
  });

  Future<void> _send([String? suggestion]) async {
    final l = AppLocalizations.of(context);
    final text = (suggestion ?? _input.text).trim();
    final household = ref.read(currentHouseholdProvider).value;
    if (text.isEmpty || _sending || household == null) return;
    setState(() {
      _sending = true;
      _messages.add(ChatMessage(fromUser: true, text: text));
      _input.clear();
    });
    try {
      final reply = await ref
          .read(copilotRepositoryProvider)
          .ask(household.id, text, conversationId: _conversationId);
      if (!mounted) return;
      setState(() {
        _conversationId = reply.conversationId;
        _messages.add(ChatMessage(fromUser: false, text: reply.answer));
      });
    } on CopilotFailure catch (e) {
      if (!mounted) return;
      // Give the question back so it can be sent again.
      setState(() {
        _messages.removeLast();
        _input.text = text;
      });
      showSnack(
        context,
        e.aiUnavailable
            ? l.copilotUnavailable
            : e.network
            ? l.authErrorNetwork
            : l.aiFailed,
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final suggestions = [
      l.copilotSuggestionSpending,
      l.copilotSuggestionSubscriptions,
      l.copilotSuggestionBudget,
    ];
    return Scaffold(
      appBar: AppBar(
        leading: shellMenuButton(context),
        title: Text(l.navCopilot),
        actions: [
          if (_messages.isNotEmpty)
            IconButton(
              tooltip: l.copilotNewChat,
              icon: const Icon(Icons.add_comment_outlined),
              onPressed: _sending ? null : _newChat,
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              Expanded(
                child: _messages.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(AppTokens.space16),
                        children: [
                          FadeSlideIn(
                            child: Row(
                              children: [
                                const _AiAvatar(size: 44),
                                const SizedBox(width: AppTokens.space12),
                                Expanded(
                                  child: Text(
                                    l.copilotTitle,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppTokens.space8),
                          Text(l.copilotIntro),
                          const SizedBox(height: AppTokens.space16),
                          Wrap(
                            spacing: AppTokens.space8,
                            runSpacing: AppTokens.space8,
                            children: [
                              for (final (i, s) in suggestions.indexed)
                                staggered(
                                  i + 1,
                                  ActionChip(
                                    avatar: const Icon(
                                      Icons.auto_awesome_rounded,
                                      size: 16,
                                    ),
                                    label: Text(s),
                                    onPressed: () => _send(s),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      )
                    : ListView(
                        reverse: true,
                        padding: const EdgeInsets.all(AppTokens.space16),
                        children: [
                          if (_sending)
                            const Align(
                              alignment: Alignment.centerLeft,
                              child: Padding(
                                padding: EdgeInsets.all(AppTokens.space8),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _AiAvatar(),
                                    SizedBox(width: AppTokens.space8),
                                    TypingDots(),
                                  ],
                                ),
                              ),
                            ),
                          for (final m in _messages.reversed)
                            FadeSlideIn(
                              key: ObjectKey(m),
                              offset: 10,
                              child: _Bubble(m),
                            ),
                        ],
                      ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(AppTokens.space8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('copilot-input'),
                          controller: _input,
                          minLines: 1,
                          maxLines: 4,
                          maxLength: 2000,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: InputDecoration(
                            hintText: l.copilotHint,
                            counterText: '',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppTokens.space8),
                      IconButton.filled(
                        key: const Key('copilot-send'),
                        tooltip: l.copilotSend,
                        icon: const Icon(Icons.send),
                        onPressed: _sending ? null : _send,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const new(this.message);

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final mine = message.fromUser;
    const r = Radius.circular(AppTokens.radiusLg);
    final bubble = Container(
      constraints: const BoxConstraints(maxWidth: 560),
      margin: const EdgeInsets.symmetric(vertical: AppTokens.space4),
      padding: const EdgeInsets.all(AppTokens.space12),
      decoration: BoxDecoration(
        gradient: mine ? AppTokens.brandGradient : null,
        color: mine ? null : colors.surfaceContainerHigh,
        // The corner next to the speaker stays square, like a chat tail.
        borderRadius: BorderRadius.only(
          topLeft: r,
          topRight: r,
          bottomLeft: mine ? r : const Radius.circular(4),
          bottomRight: mine ? const Radius.circular(4) : r,
        ),
      ),
      child: Text(
        message.text,
        style: TextStyle(color: mine ? Colors.white : colors.onSurface),
      ),
    );
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: mine
          ? bubble
          : Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const _AiAvatar(),
                const SizedBox(width: AppTokens.space8),
                Flexible(child: bubble),
              ],
            ),
    );
  }
}

/// Round brand-gradient badge with a sparkle: the assistant's face.
class _AiAvatar extends StatelessWidget {
  const new({this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: const BoxDecoration(
      gradient: AppTokens.brandGradient,
      shape: BoxShape.circle,
    ),
    child: Icon(
      Icons.auto_awesome_rounded,
      size: size * 0.55,
      color: Colors.white,
    ),
  );
}
