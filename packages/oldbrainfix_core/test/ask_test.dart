import 'dart:convert';
import 'dart:io';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'ask_tools_test.dart' show ticking, utc;

/// A provider that answers with [replies] in turn, each a status and a
/// body, and keeps every request it was sent.
class Fake implements AskTransport {
  final List<(int, Object?)> replies;
  final sent = <ProviderRequest>[];

  Fake(List<Object?> bodies) : replies = [for (final b in bodies) (200, b)];

  Fake.replying(this.replies);

  Fake.failing(int status, String body) : replies = [(status, body)];

  /// The bodies sent, read as JSON.
  List<Map<String, Object?>> get bodies => [
    for (final r in sent) jsonDecode(r.body) as Map<String, Object?>,
  ];

  @override
  Future<ProviderReply> post(ProviderRequest request) async {
    sent.add(request);
    if (replies.isEmpty) throw const SocketException('no reply');
    final (status, body) = replies.removeAt(0);
    return ProviderReply(status, body is String ? body : jsonEncode(body));
  }

  @override
  Future<ProviderReply> get(ProviderRequest request) => post(request);
}

const anthropic = AskProvider(
  protocol: AskProtocol.anthropic,
  url: anthropicUrl,
  model: anthropicModel,
  key: 'sk-test',
  thinks: true,
);

AskProvider openai([String key = '', bool thinks = false]) => AskProvider(
  protocol: AskProtocol.openai,
  url: 'http://localhost:11434/v1/',
  model: 'qwen3',
  key: key,
  thinks: thinks,
);

/// Anthropic calling one tool, with a thinking block before it.
Map<String, Object?> toolUse(String name, Object? input) => {
  'content': [
    {'signature': 'sig', 'thinking': 'Looking.', 'type': 'thinking'},
    {'id': 'call-$name', 'input': input, 'name': name, 'type': 'tool_use'},
  ],
  'stop_reason': 'tool_use',
};

Map<String, Object?> endTurn(String text) => {
  'content': [
    {'text': text, 'type': 'text'},
  ],
  'stop_reason': 'end_turn',
};

/// An OpenAI-compatible model calling the tool [name] with the JSON
/// text [args].
Map<String, Object?> calls(String id, String name, String args) => {
  'choices': [
    {
      'finish_reason': 'tool_calls',
      'message': {
        'content': null,
        'role': 'assistant',
        'tool_calls': [
          {
            'function': {'arguments': args, 'name': name},
            'id': id,
            'type': 'function',
          },
        ],
      },
    },
  ],
};

Map<String, Object?> said(String content) => {
  'choices': [
    {
      'finish_reason': 'stop',
      'message': {'content': content, 'role': 'assistant'},
    },
  ],
};

Future<AskAnswer> ask(
  Store store,
  Fake fake,
  AskProvider provider,
  String question, {
  List<AskExchange> earlier = const [],
}) => store.ask(
  AskConversation(provider, earlier, question, '2026-01-01 10:00'),
  fake,
  utc,
);

/// What the last message of the request [at] says.
Object? lastSaid(Fake fake, int at) =>
    ((fake.bodies[at]['messages'] as List<Object?>).last
        as Map<String, Object?>)['content'];

void main() {
  late Store store;
  late Notes notes;

  setUp(() {
    store = ticking();
    notes = Notes(store);
  });

  test('Anthropic is asked with adaptive thinking, the prefix cached', () {
    final request = AskConversation(
      anthropic,
      const [],
      'Where is the passport?',
      'now',
    ).request();
    expect(request.url, 'https://api.anthropic.com/v1/messages');
    expect(request.header('x-api-key'), 'sk-test');
    expect(request.header('anthropic-version'), '2023-06-01');
    final body = jsonDecode(request.body) as Map<String, Object?>;
    expect(body['model'], 'claude-opus-5-5');
    expect(body['thinking'], {'type': 'adaptive'});
    final system = (body['system'] as List<Object?>).single as Map;
    expect(system['cache_control'], {'type': 'ephemeral'});
    expect(system['text'], askSystem);
    for (final leftOut in ['temperature', 'top_p', 'top_k', 'tool_choice']) {
      expect(body.containsKey(leftOut), isFalse, reason: leftOut);
    }
    expect(request.body, isNot(contains('budget_tokens')));
    final tools = [
      for (final t in body['tools'] as List<Object?>) t as Map<String, Object?>,
    ];
    expect([for (final t in tools) t['name']], askToolNames);
    expect(tools.first.containsKey('input_schema'), isTrue);
    expect(body['messages'], [
      {
        'role': 'user',
        'content': 'Now on this computer: now\n\nWhere is the passport?',
      },
    ]);
  });

  test('an OpenAI-compatible provider gets function tools, a key only '
      'when given', () {
    final request = AskConversation(openai(), const [], 'Q', 'now').request();
    expect(request.url, 'http://localhost:11434/v1/chat/completions');
    expect(request.header('authorization'), isNull);
    final body = jsonDecode(request.body) as Map<String, Object?>;
    final messages = body['messages'] as List<Object?>;
    expect((messages.first as Map)['role'], 'system');
    final tool = (body['tools'] as List<Object?>).first as Map;
    expect(tool['type'], 'function');
    expect((tool['function'] as Map).containsKey('parameters'), isTrue);
    expect(body.containsKey('tool_choice'), isFalse);
    final keyed = AskConversation(
      openai('sk-or'),
      const [],
      'Q',
      'now',
    ).request();
    expect(keyed.header('authorization'), 'Bearer sk-or');
  });

  test('the tools are answered until the model answers with links', () async {
    final note = notes.capture('Passport in the blue folder');
    final fake = Fake([
      toolUse('find_notes', {
        'words': ['passport'],
      }),
      toolUse('read_note', {'id': note.id}),
      endTurn('In the [blue folder](oldbrainfix://note/${note.id}).'),
    ]);
    final asked = await ask(store, fake, anthropic, 'Where is my passport?');
    expect(asked.notes, [note.id]);
    expect(asked.read, [note.id]);
    expect(asked.cut, isFalse);
    expect(asked.unchecked, isFalse);
    expect(asked.text, 'In the [blue folder](oldbrainfix://note/${note.id}).');
    final bodies = fake.bodies;
    expect(bodies, hasLength(3));
    // The thinking block went back as it came, the tool's output beside
    // its call.
    final second = bodies[1]['messages'] as List<Object?>;
    final thought = ((second[1] as Map)['content'] as List).first as Map;
    expect(thought['signature'], 'sig');
    final result = ((second[2] as Map)['content'] as List).first as Map;
    expect(result['tool_use_id'], 'call-find_notes');
    expect(result['content'], contains('blue folder'));
  });

  test('asking writes nothing', () async {
    final bike = notes.capture('Bike lock code 4711');
    final fake = Fake([
      toolUse('find_notes', {
        'words': ['bike'],
      }),
      toolUse('list_new', {'since': '2026-01-01'}),
      toolUse('list_places', <String, Object?>{}),
      toolUse('read_note', {'id': bike.id}),
      endTurn('4711.'),
    ]);
    final logged = store.allEntries().length;
    await ask(store, fake, anthropic, 'Bike lock?');
    expect(store.allEntries().length, logged);
    expect(store.sortedPendingSets(), isEmpty);
  });

  test('a change the model asks for is refused and written nowhere', () async {
    final note = notes.capture('Dentist on Friday');
    final area = Places(store).addArea('Health');
    final fake = Fake([
      toolUse('file_note', {'id': note.id, 'place': area.id}),
      endTurn('I cannot file it.'),
    ]);
    final logged = store.allEntries().length;
    await ask(store, fake, anthropic, "Sort what's new");
    final messages = fake.bodies[1]['messages'] as List<Object?>;
    final result = ((messages[2] as Map)['content'] as List).first as Map;
    expect(result['is_error'], isTrue);
    expect(result['content'], 'no tool file_note');
    expect(store.allEntries().length, logged);
    expect(notes.byId(note.id)?.place, isNull);
  });

  test('a Note hidden from AI is in no request', () async {
    final hidden = notes.capture('Diary: the kidney results');
    final area = Places(store).addArea('Private');
    final inArea = notes.capture('Kidney appointment letter', place: area.id);
    notes.capture('Kidney beans on the shopping list');
    store.setHiddenFromAi(hidden.id, true);
    store.setHiddenFromAi(area.id, true);
    final fake = Fake([
      toolUse('find_notes', {
        'words': ['kidney', 'diary', 'letter'],
      }),
      toolUse('list_new', {'since': '2000-01-01'}),
      toolUse('read_note', {'id': hidden.id}),
      toolUse('read_note', {'id': inArea.id}),
      toolUse('list_places', <String, Object?>{}),
      endTurn('Only beans.'),
      // Told to read the Notes shown, it answers again.
      endTurn('Only beans.'),
    ]);
    await ask(store, fake, anthropic, 'What about my kidney?');
    final sent = fake.sent.map((r) => r.body).join();
    expect(sent, contains('Kidney beans'));
    for (final secret in ['kidney results', 'appointment letter', 'Private']) {
      expect(sent, isNot(contains(secret)), reason: secret);
    }
  });

  test('the stop reasons end the question as they say', () async {
    final refused = Fake([
      {'content': <Object?>[], 'stop_reason': 'refusal'},
    ]);
    await expectLater(
      ask(store, refused, anthropic, 'Q'),
      throwsA(const AskError(AskFailure.refused)),
    );
    final cut = Fake([
      {
        'content': [
          {'text': 'The first half', 'type': 'text'},
        ],
        'stop_reason': 'max_tokens',
      },
    ]);
    final asked = await ask(store, cut, anthropic, 'Q');
    expect(asked.cut, isTrue);
    expect(asked.text, 'The first half');
    final paused = Fake([
      {
        'content': [
          {'text': 'Still', 'type': 'text'},
        ],
        'stop_reason': 'pause_turn',
      },
      toolUse('list_tags', <String, Object?>{}),
      endTurn('Done.'),
    ]);
    expect((await ask(store, paused, anthropic, 'Q')).text, 'Done.');
    final turn = (paused.bodies[1]['messages'] as List<Object?>)[1] as Map;
    expect(((turn['content'] as List).first as Map)['text'], 'Still');
    final looping = Fake([
      for (var i = 0; i <= maxAskRounds; i++)
        toolUse('list_tags', <String, Object?>{}),
    ]);
    await expectLater(
      ask(store, looping, anthropic, 'Q'),
      throwsA(const AskError(AskFailure.rounds)),
    );
  });

  test('an error reply names the provider\'s message', () async {
    final badKey = Fake.failing(
      401,
      '{"type":"error","error":{"type":"authentication_error",'
      '"message":"invalid x-api-key"}}',
    );
    await expectLater(
      ask(store, badKey, anthropic, 'Q'),
      throwsA(const AskError(AskFailure.key, message: 'invalid x-api-key')),
    );
    final noModel = Fake.failing(
      404,
      '{"error":{"message":"model not found"}}',
    );
    await expectLater(
      ask(store, noModel, openai(), 'Q'),
      throwsA(
        const AskError(
          AskFailure.provider,
          message: 'model not found',
          status: 404,
        ),
      ),
    );
    final gone = Fake([]);
    await expectLater(
      ask(store, gone, anthropic, 'Q'),
      throwsA(
        isA<AskError>().having((e) => e.failure, 'failure', AskFailure.network),
      ),
    );
  });

  test('an OpenAI-compatible model calls tools and hears of arguments it '
      'got wrong', () async {
    final note = notes.capture('Wifi password on the router');
    final fake = Fake([
      calls('c1', 'find_notes', '{words: wifi'),
      calls('c2', 'find_notes', '{"words": ["wifi"]}'),
      calls('c3', 'read_note', jsonEncode({'id': note.id})),
      said('[On the router](oldbrainfix://note/${note.id})'),
    ]);
    final asked = await ask(store, fake, openai(), 'Wifi?');
    expect(asked.notes, [note.id]);
    final second = fake.bodies[1]['messages'] as List<Object?>;
    final told = second[3] as Map;
    expect(told['role'], 'tool');
    expect(told['tool_call_id'], 'c1');
    expect(told['content'], startsWith('the arguments are no JSON object'));
    final third = fake.bodies[2]['messages'] as List<Object?>;
    expect((third[5] as Map)['content'], contains('router'));
  });

  test('a follow-up is asked after the earlier exchanges', () {
    const earlier = [
      AskExchange('Where is the passport?', 'In the blue folder.'),
    ];
    var body = jsonDecode(
      AskConversation(
        anthropic,
        earlier,
        'And the ID card?',
        'now',
      ).request().body,
    ) as Map<String, Object?>;
    expect(body['messages'], [
      {
        'role': 'user',
        'content':
            'Now on this computer: now\n\nEarlier in this session, for '
            'context only:\nQ: Where is the passport?\nA: In the blue '
            'folder.\n\nMy question now: And the ID card?',
      },
    ]);
    const two = [
      AskExchange('Where is the passport?', 'In the blue folder.'),
      AskExchange('And the ID card?', 'In the drawer.'),
    ];
    body = jsonDecode(
      AskConversation(openai(), two, 'And the keys?', 'now').request().body,
    ) as Map<String, Object?>;
    final messages = body['messages'] as List<Object?>;
    expect(messages, hasLength(2));
    expect(messages[1], {
      'role': 'user',
      'content':
          'Now on this computer: now\n\nEarlier in this session, for '
          'context only:\nQ: Where is the passport?\nA: In the blue '
          'folder.\nQ: And the ID card?\nA: In the drawer.\n\nMy question '
          'now: And the keys?',
    });
  });

  test('plain http goes only to this Device and the home network', () {
    for (final allowed in [
      'https://api.deepseek.com',
      'https://openrouter.ai/api/v1',
      'http://localhost:11434/v1',
      'http://127.0.0.1:1234/v1',
      'http://[::1]:8080/v1',
      'http://192.168.1.20:11434/v1',
      'http://10.0.0.5/v1',
      'http://172.16.0.9/v1',
      'http://[fd12::3]/v1',
      'http://nas.local:11434/v1',
    ]) {
      expect(askUrlAllowed(allowed), isTrue, reason: allowed);
    }
    for (final refused in [
      'http://api.example.com/v1',
      'http://8.8.8.8/v1',
      'http://172.32.0.1/v1',
      'http://010.0.0.5/v1',
      'http://[2001:db8::1]/v1',
      'http://[fe80::1%25eth0]/v1',
      'ftp://localhost/v1',
      'localhost:11434',
      'https://',
      '',
    ]) {
      expect(askUrlAllowed(refused), isFalse, reason: refused);
    }
  });

  test('the bot entry is filled in as the desktop fills it, and kept', () {
    final empty = AskProvider.entered(AskProtocol.anthropic);
    expect(empty.model, anthropicModel);
    expect(empty.unready, AskUnready.noKey);
    expect(
      AskProvider.entered(AskProtocol.anthropic, key: ' sk-1 ').unready,
      isNull,
    );
    final ollama = AskProvider.entered(AskProtocol.openai);
    expect(ollama.url, openAiUrl);
    expect(ollama.unready, AskUnready.noModel);
    final remote = AskProvider.entered(
      AskProtocol.openai,
      url: 'http://api.example.com/v1',
      model: 'llama3.2',
    );
    expect(remote.unready, AskUnready.badUrl);
    expect(remote.name, 'api.example.com');
    final kept = AskProvider.entered(
      AskProtocol.openai,
      url: 'http://192.168.1.20:11434/v1',
      model: 'qwen3:4b',
      key: 'sk-secret',
      thinks: true,
    );
    expect(kept.unready, isNull);
    expect(kept.name, '192.168.1.20:11434');
    expect(AskProvider.fromJson(jsonDecode(jsonEncode(kept.toJson()))), kept);
    expect('$kept', isNot(contains('sk-secret')));
  });

  test('the time is told as the desktop tells it', () {
    expect(
      askNow(DateTime.utc(2026, 1, 1, 10, 5), utc),
      '2026-01-01 10:05, '
      'Thursday',
    );
  });

  test('a link to a Note not read in this question is removed and the '
      'answer marked', () async {
    final passport = notes.capture('Passport in the blue folder');
    final old = notes.capture('Passport photo booth at the station');
    final fake = Fake([
      toolUse('find_notes', {
        'words': ['passport'],
      }),
      toolUse('read_note', {'id': passport.id}),
      endTurn(
        'In the [blue folder](oldbrainfix://note/${passport.id}), photos '
        'from the [station](oldbrainfix://note/${old.id}).',
      ),
    ]);
    final asked = await ask(store, fake, anthropic, 'Where is my passport?');
    expect(
      asked.text,
      'In the [blue folder](oldbrainfix://note/${passport.id}), photos from '
      'the station.',
    );
    expect(asked.notes, [passport.id]);
    expect(asked.unchecked, isTrue);
  });

  test('a link to a Note hidden from AI is removed even when the model '
      'names it', () async {
    final hidden = notes.capture('Diary: the kidney results');
    store.setHiddenFromAi(hidden.id, true);
    final fake = Fake([
      toolUse('read_note', {'id': hidden.id}),
      toolUse('read_check_offs', {'note': hidden.id}),
      toolUse('read_attachment_text', {'note': hidden.id, 'file': 'abc'}),
      endTurn('See your [diary](oldbrainfix://note/${hidden.id}).'),
    ]);
    final asked = await ask(store, fake, anthropic, 'What about my kidney?');
    expect(asked.read, isEmpty);
    expect(asked.text, 'See your diary.');
    expect(asked.notes, isEmpty);
    expect(asked.unchecked, isTrue);
  });

  test('every Note link is checked wherever it stands', () {
    const read = ['note:a'];
    expect(
      checkedAnswer(
        '**[A](OLDBRAINFIX://note/note:b)**, [a](oldbrainfix://note/note:a)',
        read,
      ),
      ('**A**, [a](oldbrainfix://note/note:a)', true),
    );
    expect(
      checkedAnswer(
        '[[x](oldbrainfix://note/note:c)](oldbrainfix://note/note:d)',
        read,
      ),
      ('x', true),
    );
    for (final text in [
      'Plain, `[a](oldbrainfix://note/note:b)` in code.',
      '[a](oldbrainfix://note/note:a)',
      '',
    ]) {
      expect(checkedAnswer(text, read), (text, false), reason: text);
    }
    expect(
      linkedNotes(
        'See [a](oldbrainfix://note/note:a), **[b](oldbrainfix://note/note:b)** '
        'and [a again](oldbrainfix://note/note:a), not [web](https://e.com).',
      ),
      ['note:a', 'note:b'],
    );
  });

  test('an OpenAI-compatible model that answers before any tool is told '
      'once to search', () async {
    final note = notes.capture('Wifi password: kiwi-42');
    final fake = Fake([
      said("That's not in your Notes"),
      calls('c1', 'find_notes', '{"words": ["wifi"]}'),
      calls('c2', 'read_note', jsonEncode({'id': note.id})),
      said('kiwi-42.'),
    ]);
    final asked = await ask(store, fake, openai(), 'Wifi?');
    expect(asked.text, 'kiwi-42.');
    expect(asked.read, [note.id]);
    expect(fake.bodies, hasLength(4));
    final second = fake.bodies[1]['messages'] as List<Object?>;
    expect(second, hasLength(4));
    expect(second[3], {'role': 'user', 'content': searchFirst('Wifi?')});
    expect(searchFirst('Wifi?'), contains('"Wifi?"'));
    final stubborn = Fake([
      said("That's not in your Notes"),
      said('Still not.'),
    ]);
    expect((await ask(store, stubborn, openai(), 'Wifi?')).text, 'Still not.');
    expect(stubborn.bodies, hasLength(2));
  });

  test('a read_note that names its Note as note reads it by its id', () async {
    final note = notes.capture('Wifi password: kiwi-42');
    final fake = Fake([
      toolUse('read_note', {'note': note.id}),
      endTurn('kiwi-42.'),
    ]);
    expect((await ask(store, fake, anthropic, 'Wifi?')).read, [note.id]);
    for (final (args, read) in [
      ({'note': note.id}, [note.id]),
      ({'note': 'kiwi'}, <String>[]),
      ({'id': 'note:0a1b2c3d', 'note': note.id}, <String>[]),
    ]) {
      final fake = Fake([
        calls('c1', 'read_note', jsonEncode(args)),
        said('kiwi-42.'),
      ]);
      expect((await ask(store, fake, openai(), 'Wifi?')).read, read);
    }
  });

  test('an answer without words is sent back once with what fits', () async {
    final note = notes.capture('Wifi password: kiwi-42');
    final fake = Fake([
      calls('c1', 'find_notes', '{"words": ["wifi"]}'),
      said('kiwi'),
      said(''),
      calls('c2', 'read_note', jsonEncode({'id': note.id})),
      said('kiwi-42.'),
    ]);
    final asked = await ask(
      store,
      fake,
      openai(),
      'What is the wifi password?',
    );
    expect(asked.text, 'kiwi-42.');
    expect(fake.bodies, hasLength(5));
    expect(lastSaid(fake, 2), readFirst([note.id]));
    expect(lastSaid(fake, 3), readFirst([note.id]));
    final quiet = Fake([
      calls('c1', 'read_note', jsonEncode({'id': note.id})),
      said(' '),
      said(''),
    ]);
    final silent = await ask(store, quiet, openai(), 'What is the wifi?');
    expect(silent.text.trim(), isEmpty);
    expect(quiet.bodies, hasLength(3));
    expect(lastSaid(quiet, 2), answerNow('What is the wifi?'));
  });

  test('a model that answers from an excerpt is told once to read', () async {
    final note = notes.capture('Passport in the blue folder');
    final fake = Fake([
      calls('c1', 'find_notes', '{"words": ["passport"]}'),
      said('In the blue folder.'),
      calls('c2', 'read_note', jsonEncode({'id': note.id})),
      said('In the blue folder.'),
    ]);
    final asked = await ask(store, fake, openai(), 'Where is my passport?');
    // Read, not linked: it shows as "Also read".
    expect(asked.read, [note.id]);
    expect(asked.notes, isEmpty);
    expect(asked.alsoRead, [note.id]);
    expect(fake.bodies, hasLength(4));
    expect(lastSaid(fake, 2), readFirst([note.id]));
    expect(readFirst([note.id]), contains(jsonEncode({'id': note.id})));
    final none = Fake([
      calls('c1', 'find_notes', '{"words": ["tax"]}'),
      said("That's not in your Notes."),
    ]);
    expect(
      (await ask(store, none, openai(), 'Tax?')).text,
      "That's not in your Notes.",
    );
    expect(none.bodies, hasLength(2));
  });

  test('an OpenAI-compatible model is asked not to think until let '
      'think', () {
    Map<String, Object?> body(AskProvider provider) => jsonDecode(
      AskConversation(provider, const [], 'Q', 'now').request().body,
    ) as Map<String, Object?>;
    expect(body(openai())['reasoning_effort'], noThinking);
    expect(body(openai('', true)).containsKey('reasoning_effort'), isFalse);
    expect(body(anthropic).containsKey('reasoning_effort'), isFalse);
  });

  test('a provider that refuses the no-think field is asked again without '
      'it', () async {
    const refused = {
      'error': {
        'message':
            "Unsupported parameter: 'reasoning_effort' is not supported.",
        'param': 'reasoning_effort',
      },
    };
    final fake = Fake.replying([
      (400, refused),
      (200, said('Hello.')),
      (200, said('Hello.')),
    ]);
    expect((await ask(store, fake, openai(), 'Hi?')).text, 'Hello.');
    expect(fake.bodies, hasLength(3));
    expect(fake.bodies[0]['reasoning_effort'], 'none');
    expect(fake.bodies[1].containsKey('reasoning_effort'), isFalse);
    expect(fake.bodies[2].containsKey('reasoning_effort'), isFalse);
    expect(fake.bodies[0]['messages'], fake.bodies[1]['messages']);
    final twice = Fake.replying([(400, refused), (400, refused)]);
    await expectLater(
      ask(store, twice, openai(), 'Hi?'),
      throwsA(isA<AskError>()),
    );
    expect(twice.bodies, hasLength(2));
    final thinking = Fake.replying([(400, refused), (200, said('Hello.'))]);
    await expectLater(
      ask(store, thinking, openai('', true), 'Hi?'),
      throwsA(isA<AskError>()),
    );
    expect(thinking.bodies, hasLength(1));
  });

  test('thinking a model wrote into its reply is left out', () async {
    final note = notes.capture('Passport in the blue folder');
    final fake = Fake([
      {
        'choices': [
          {
            'finish_reason': 'tool_calls',
            'message': {
              'content':
                  'Okay, the user asks where the passport is.\n</think>\n\n',
              'role': 'assistant',
              'tool_calls': [
                {
                  'function': {
                    'arguments': jsonEncode({'id': note.id}),
                    'name': 'read_note',
                  },
                  'id': 'c1',
                  'type': 'function',
                },
              ],
            },
          },
        ],
      },
      said(
        'I should link it.\n</think>\n\nIn the blue folder, see '
        '[Passport](oldbrainfix://note/${note.id}).',
      ),
    ]);
    final asked = await ask(store, fake, openai(), 'Where is the passport?');
    expect(
      asked.text,
      'In the blue folder, see [Passport](oldbrainfix://note/${note.id}).',
    );
    expect(asked.notes, [note.id]);
    final second = jsonEncode(fake.bodies[1]['messages']);
    expect(second, isNot(contains('Okay, the user')));
    expect(second, isNot(contains('</think>')));
  });

  test('progress hears the Notes read, and false stops the question', () async {
    final note = notes.capture('Passport in the blue folder');
    final heard = <int>[];
    final fake = Fake([
      toolUse('read_note', {'id': note.id}),
      endTurn('In the blue folder.'),
    ]);
    await store.ask(
      AskConversation(anthropic, const [], 'Passport?', 'now'),
      fake,
      utc,
      progress: (read) {
        heard.add(read);
        return true;
      },
    );
    expect(heard, [0, 1]);
    final stopped = Fake([
      toolUse('read_note', {'id': note.id}),
      endTurn('In the blue folder.'),
    ]);
    await expectLater(
      store.ask(
        AskConversation(anthropic, const [], 'Passport?', 'now'),
        stopped,
        utc,
        progress: (_) => false,
      ),
      throwsA(const AskError(AskFailure.stopped)),
    );
    expect(stopped.sent, hasLength(1));
  });

  test(
    'the web posts the request and reads an error reply with its body',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final seen = <String>[];
      server.listen((request) async {
        seen
          ..add('${request.method} ${request.uri.path}')
          ..add(request.headers.value('x-api-key') ?? '')
          ..add(await utf8.decodeStream(request));
        request.response
          ..statusCode = 529
          ..headers.contentType = ContentType.json
          ..write('{"error":{"message":"overloaded"}}');
        await request.response.close();
      });
      final reply = await const WebTransport().post(
        ProviderRequest(
          url: 'http://127.0.0.1:${server.port}/v1/messages',
          headers: const [
            ('content-type', 'application/json'),
            ('x-api-key', 'sk-test'),
          ],
          body: '{"model":"m"}',
        ),
      );
      expect(reply.status, 529);
      expect(askErrorMessage(reply.body), 'overloaded');
      expect(seen, ['POST /v1/messages', 'sk-test', '{"model":"m"}']);
    },
  );

  test('the models are listed with the key and no Note (obf-1249)', () async {
    final fake = Fake([
      {
        'object': 'list',
        'data': [
          {'id': 'qwen3:4b', 'object': 'model'},
        ],
      },
    ]);
    expect(await listAskModels(openai('sk-or-test'), fake), ['qwen3:4b']);
    final request = fake.sent.single;
    expect(request.url, 'http://localhost:11434/v1/models');
    expect(request.headers, [('authorization', 'Bearer sk-or-test')]);
    expect(request.body, '');
    expect(askModelsRequest(openai()).headers, isEmpty);
    final claude = askModelsRequest(anthropic);
    expect(claude.url, anthropicModelsUrl);
    expect(claude.headers, [
      ('x-api-key', 'sk-test'),
      ('anthropic-version', anthropicVersion),
    ]);
    // No reply: the network, as a question's.
    await expectLater(
      listAskModels(anthropic, Fake([])),
      throwsA(
        isA<AskError>().having((e) => e.failure, 'failure', AskFailure.network),
      ),
    );
  });

  test('a provider without a model may list its models (obf-1249)', () {
    final unnamed = AskProvider.entered(AskProtocol.openai);
    expect(unnamed.unready, AskUnready.noModel);
    expect(unnamed.unlisted, isNull);
    final far = AskProvider.entered(
      AskProtocol.openai,
      url: 'http://api.example.com/v1',
    );
    expect(far.unready, AskUnready.noModel);
    expect(far.unlisted, AskUnready.badUrl);
    expect(
      AskProvider.entered(AskProtocol.anthropic).unlisted,
      AskUnready.noKey,
    );
    expect(anthropic.unlisted, isNull);
  });

  test('the models reply names each id once and fails as a question does '
      '(obf-1249)', () {
    expect(
      askModelsOf(
        const ProviderReply(
          200,
          '{"object":"list","data":[{"id":"qwen3:4b"},"llama3.2",'
          '{"id":"\\u00a0llama3.2\\u00a0"},{"id":"qwen3:4b"},{"id":""},'
          '{"id":7},{"object":"model"}]}',
        ),
      ),
      ['qwen3:4b', 'llama3.2'],
    );
    expect(
      () => askModelsOf(const ProviderReply(401, '{"error":{"message":"no"}}')),
      throwsA(const AskError(AskFailure.key, message: 'no')),
    );
    expect(
      () => askModelsOf(const ProviderReply(500, '{"error":"boom"}')),
      throwsA(
        const AskError(AskFailure.provider, message: 'boom', status: 500),
      ),
    );
    expect(
      () => askModelsOf(const ProviderReply(200, '{"models":[]}')),
      throwsA(const AskError(AskFailure.unreadable, message: 'no data')),
    );
    expect(
      () => askModelsOf(const ProviderReply(200, '<html>')),
      throwsA(
        isA<AskError>().having(
          (e) => e.failure,
          'failure',
          AskFailure.unreadable,
        ),
      ),
    );
    expect(offeredAskModels(['a', 'b', 'c'], ['b', 'x']), ['a', 'c']);
  });

  test('the web gets the models and follows no redirect (obf-1249)', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final seen = <String>[];
    server.listen((request) async {
      seen
        ..add('${request.method} ${request.uri.path}')
        ..add(request.headers.value('authorization') ?? '')
        ..add(await utf8.decodeStream(request));
      request.response
        ..statusCode = 302
        ..headers.set('location', 'http://127.0.0.1:${server.port}/elsewhere')
        ..headers.contentType = ContentType.json
        ..write('{"error":{"message":"moved"}}');
      await request.response.close();
    });
    final provider = AskProvider(
      protocol: AskProtocol.openai,
      url: 'http://127.0.0.1:${server.port}/v1',
      model: '',
      key: 'sk-test',
    );
    final reply = await const WebTransport().get(askModelsRequest(provider));
    // The key goes to the address entered only.
    expect(reply.status, 302);
    expect(seen, ['GET /v1/models', 'Bearer sk-test', '']);
  });
}
