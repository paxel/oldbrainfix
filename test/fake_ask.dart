import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:oldbrainfix/src/ask_bot.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_secrets.dart';

/// The phone's provider as the Ask page's tests and frames have it:
/// Anthropic with a key, its default model.
final fakeClaude = AskProvider.entered(AskProtocol.anthropic, key: 'sk-test');

/// An [AskBotStore] that holds [provider], chosen, in a fake secure
/// storage.
AskBotStore fakeBots([AskProvider? provider]) {
  final chosen = provider ?? fakeClaude;
  final secrets = FakeSecrets();
  final bots = AskBotStore(secrets);
  final bot = AskBot(protocol: chosen.protocol).withProvider(chosen);
  secrets.kept['ask-bot'] = jsonEncode(bot.toJson());
  return bots;
}

/// Anthropic calling one tool.
Map<String, Object?> toolUse(String name, Object? input) => {
  'content': [
    {'id': 'call-$name', 'input': input, 'name': name, 'type': 'tool_use'},
  ],
  'stop_reason': 'tool_use',
};

/// Anthropic answering with [text].
Map<String, Object?> endTurn(String text) => {
  'content': [
    {'text': text, 'type': 'text'},
  ],
  'stop_reason': 'end_turn',
};

/// Anthropic's Messages API as the Ask page's tests and frames have it:
/// the replies queued in [replies] in turn, each a status and a body,
/// then [answer] for the question; every request kept.
class FakeProvider implements AskTransport {
  final replies = <(int, Object?)>[];
  String Function(String question) answer;

  /// The requests sent, in order.
  final sent = <ProviderRequest>[];

  /// The requests for the list of models sent, in order (obf-1249).
  final listed = <ProviderRequest>[];

  /// The request with this index waits for its completer before its
  /// reply.
  final holds = <int, Completer<void>>{};

  /// What every request throws while set: no reply came.
  Exception? broken;

  /// The models the provider lists (obf-1249); null for one that lists
  /// none, which answers 404.
  List<String>? models;

  FakeProvider({String Function(String question)? answer, this.models})
    : answer = answer ?? ((_) => 'An answer.');

  /// The model calls the tool [name] next.
  void tool(String name, Object? input) =>
      replies.add((200, toolUse(name, input)));

  /// The provider answers the next request with [status] and [body].
  void fails(int status, Object? body) => replies.add((status, body));

  /// The user's turn of each question asked, in order: the time, the
  /// earlier exchanges and the question.
  List<String> get turns => [
    for (final request in sent)
      if (_messages(request) case [final first] when first is Map)
        '${first['content']}',
  ];

  /// The questions asked, in order.
  List<String> get questions => [for (final turn in turns) _question(turn)];

  /// The messages of [request], an OpenAI-compatible one's system
  /// prompt left out.
  static List<Object?> _messages(ProviderRequest request) => [
    for (final message
        in (jsonDecode(request.body) as Map)['messages'] as List<Object?>)
      if (message is! Map || message['role'] != 'system') message,
  ];

  static String _question(String turn) {
    const now = 'My question now: ';
    final at = turn.indexOf(now);
    if (at >= 0) return turn.substring(at + now.length);
    return turn.substring(turn.indexOf('\n\n') + 2);
  }

  @override
  Future<ProviderReply> post(ProviderRequest request) async {
    final at = sent.length;
    sent.add(request);
    if (holds[at] case final hold?) await hold.future;
    if (broken case final broken?) throw broken;
    final (status, body) = replies.isEmpty
        ? (200, endTurn(answer(_question(_firstTurn(request)))))
        : replies.removeAt(0);
    return ProviderReply(status, body is String ? body : jsonEncode(body));
  }

  @override
  Future<ProviderReply> get(ProviderRequest request) async {
    listed.add(request);
    if (broken case final broken?) throw broken;
    return switch (models) {
      null => const ProviderReply(404, '{"error":{"message":"not found"}}'),
      final models => ProviderReply(
        200,
        jsonEncode({
          'data': [
            for (final id in models) {'id': id},
          ],
        }),
      ),
    };
  }

  static String _firstTurn(ProviderRequest request) {
    final first = _messages(request).first;
    return first is Map ? '${first['content']}' : '';
  }
}

/// No reply came: the network.
const noNetwork = SocketException('Connection refused');
