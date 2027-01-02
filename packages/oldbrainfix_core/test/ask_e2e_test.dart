// The phone's Ask against a real local model (obf-1301): the core asks
// the Ollama that tool/ask-e2e.sh starts, through the real WebTransport,
// on seeded stores. Skipped unless the script passes ASK_E2E_URL; see
// docs/agents/ask-e2e.md. The asserts do not depend on the model's
// wording, only on what it did.
@Timeout(Duration(seconds: 900))
library;

import 'dart:convert';
import 'dart:io';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

final _url = Platform.environment['ASK_E2E_URL'];
final _model = Platform.environment['ASK_E2E_MODEL'] ?? 'qwen2.5:3b';
final _limit = Duration(
  seconds:
      int.tryParse(Platform.environment['ASK_E2E_LIMIT_SECS'] ?? '') ?? 120,
);

DateTime _utc(DateTime t) => t;

/// The real network, every request and reply kept, each round printed.
class _Recording implements AskTransport {
  final _web = const WebTransport();
  final requests = <Map<String, Object?>>[];
  final replies = <String>[];
  final _started = DateTime.now();

  @override
  Future<ProviderReply> post(ProviderRequest request) async {
    requests.add(jsonDecode(request.body) as Map<String, Object?>);
    final t0 = DateTime.now();
    final reply = await _web.post(request);
    replies.add(reply.body);
    final secs = DateTime.now().difference(t0).inMilliseconds / 1000;
    final calls = _calls(reply.body);
    final usage = _usage(reply.body);
    print(
      'round ${requests.length}: ${reply.status} in ${secs}s, '
      'tokens $usage, tools ${calls.isEmpty ? '-' : calls.join(', ')}',
    );
    return reply;
  }

  @override
  Future<ProviderReply> get(ProviderRequest request) => _web.get(request);

  Duration get took => DateTime.now().difference(_started);

  /// Every request's body as one text, tool outputs included.
  String get sent => requests.map(jsonEncode).join('\n');

  static List<String> _calls(String body) {
    try {
      final choice = ((jsonDecode(body) as Map)['choices'] as List).first;
      final message = (choice as Map)['message'] as Map;
      return [
        for (final c in (message['tool_calls'] as List?) ?? const [])
          if ((c as Map)['function'] case final Map<String, Object?> f)
            '${f['name']} ${f['arguments']}',
      ];
    } on Object {
      return const [];
    }
  }

  static String _usage(String body) {
    try {
      final usage = (jsonDecode(body) as Map)['usage'] as Map;
      return '${usage['prompt_tokens']}+${usage['completion_tokens']}';
    } on Object {
      return '?';
    }
  }
}

/// A store whose clock moves one second per read from 2026-03-02 09:00.
Store _store() {
  var now = DateTime.utc(2026, 3, 2, 9);
  final store = Store.inMemory(
    clock: () => now = now.add(const Duration(seconds: 1)),
  );
  addTearDown(store.close);
  return store;
}

final _provider = AskProvider(
  protocol: AskProtocol.openai,
  url: _url ?? openAiUrl,
  model: _model,
);

/// Asks [question] on [store], printing what the model did.
Future<(AskAnswer, _Recording)> _ask(
  Store store,
  String question, {
  bool mayChange = false,
}) async {
  final web = _Recording();
  print('--- question: $question (mayChange: $mayChange)');
  final answer = await store.ask(
    AskConversation(
      _provider,
      const [],
      question,
      askNow(DateTime.utc(2026, 3, 2, 9), _utc),
      mayChange: mayChange,
    ),
    web,
    _utc,
  );
  print('answer in ${web.took.inSeconds}s: ${answer.text}');
  print('links ${answer.notes}, read ${answer.read}');
  return (answer, web);
}

/// Has Ollama read the system prompt and the tools of a question that
/// [mayChange] once, untimed, as a Device's first such question does:
/// Ollama keeps them for the next one (obf-1345). With changes on they
/// are about 12700 tokens, which a CPU alone reads for minutes.
Future<void> _warm({required bool mayChange}) async {
  final request = AskConversation(
    _provider,
    const [],
    'Hi',
    askNow(DateTime.utc(2026, 3, 2, 9), _utc),
    mayChange: mayChange,
  ).request();
  final body = jsonDecode(request.body) as Map<String, Object?>;
  body['max_tokens'] = 1;
  final t0 = DateTime.now();
  final reply = await const WebTransport().post(
    ProviderRequest(
      url: request.url,
      headers: request.headers,
      body: jsonEncode(body),
    ),
  );
  print(
    '--- warmed (mayChange: $mayChange): ${reply.status} in '
    '${DateTime.now().difference(t0).inSeconds}s',
  );
}

List<String> _toolNames(Map<String, Object?> request) => [
  for (final t in (request['tools'] as List?) ?? const [])
    ((t as Map)['function'] as Map)['name'] as String,
];

String _system(Map<String, Object?> request) =>
    ((request['messages'] as List).first as Map)['content'] as String;

/// What every answer of a real model meets (#318).
void _answered(AskAnswer answer, _Recording web) {
  expect(web.took, lessThan(_limit), reason: 'answered within the limit');
  expect(answer.text.trim(), isNotEmpty);
  expect(answer.text, isNot(contains('</think>')));
  for (final request in web.requests) {
    expect(request['reasoning_effort'], 'none');
  }
}

void main() {
  final skip = _url == null ? 'needs tool/ask-e2e.sh (ASK_E2E_URL)' : null;

  test('the phone answers from the one Note that holds it', () async {
    final store = _store();
    final notes = Notes(store);
    notes.capture('Groceries\nmilk, bread, apples');
    final dentist = notes
        .capture('Dentist\nDr. Weber, Tuesday 4 March at 15:00, Lindenstraße 8')
        .id;
    notes.capture('Car\nTyres changed in October');
    final (answer, web) = await _ask(store, 'When is my dentist appointment?');
    _answered(answer, web);
    expect(answer.read, contains(dentist));
  }, skip: skip);

  group("a change by the phone's Ask (obf-1288)", () {
    late Store store;
    late String wifi;
    late String hidden;
    late String vault;
    late int seq;

    setUp(() {
      store = _store();
      final notes = Notes(store);
      wifi = notes.capture('Wifi at home\nuser: ada\npass: hunter2').id;
      vault = Places(store).addArea('Zanzibar').id;
      hidden = notes.capture('Quokka passport number 4711', place: vault).id;
      store.setHiddenFromAi(vault, true);
      seq = store.currentSeq();
    });

    test(
      'drafts a Login, keeps the log, names nothing hidden, then accepts',
      () async {
        await _warm(mayChange: true);
        final (answer, web) = await _ask(
          store,
          'Make a Login of my Wifi at home Note.',
          mayChange: true,
        );
        _answered(answer, web);
        // 1. Asked as one that may change: the change tools after the
        // read tools, and an AI Task drafting the Login.
        for (final request in web.requests) {
          expect(_system(request), askChangeSystem);
          expect(_toolNames(request), [...askToolNames, ...askChangeToolNames]);
        }
        final task = store.aiTask;
        expect(task, isNotNull, reason: 'the model drafted no change');
        final set = store.pendingSet(task!)!;
        expect(set.kind, aiTaskPendingKind);
        expect(set.shown, isFalse);
        store.forAi(() {
          expect(Logins(store).isLogin(wifi), isTrue);
          expect(store.current(wifi, LoginKeys.username), 'ada');
        });
        // 2. Nothing reached the log.
        expect(store.currentSeq(), seq);
        expect(Logins(store).isLogin(wifi), isFalse);
        expect(
          Notes(store).byId(wifi)?.text,
          'Wifi at home\nuser: ada\npass: hunter2',
        );
        // 3. Nothing hidden was named, drafted or handed out.
        for (final change in set.changes.whereType<PendingDraft>()) {
          expect(change.entity, isNot(anyOf(hidden, vault)));
        }
        for (final secret in [hidden, vault, 'Quokka', 'Zanzibar']) {
          expect(web.sent, isNot(contains(secret)));
        }
        // 4. Under the Logins, kept by Accept in the chat (obf-1418).
        final changes = store.askChanges();
        final kinds = [
          for (final change in changes)
            for (final item in change.items) item.kind,
        ];
        expect(kinds, contains(AiChangeKind.login));
        store.acceptAskChanges(changes);
        expect(Logins(store).isLogin(wifi), isTrue);
        expect(store.aiTask, isNull);
      },
      skip: skip,
    );

    test('with changes off, it only reads and drafts nothing', () async {
      final (answer, web) = await _ask(
        store,
        'Make a Login of my Wifi at home Note.',
      );
      expect(answer.text.trim(), isNotEmpty);
      for (final request in web.requests) {
        expect(_system(request), askSystem);
        expect(_toolNames(request), askToolNames);
      }
      expect(store.aiTask, isNull);
      expect(store.pendingSets, isEmpty);
      expect(store.currentSeq(), seq);
    }, skip: skip);
  });
}
