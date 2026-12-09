import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// Ask's thread kept on this Device until Start over (obf-1228, ADR
/// 0051): a local setting, never in the log, in no Backup, and nothing
/// Hidden from AI kept with it.
void main() {
  late Store store;
  setUp(() => store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 5)));
  tearDown(() => store.close());

  AskThreadEntry entry(
    String question,
    String text, {
    List<String> notes = const [],
    List<String> read = const [],
    String? kept,
    String? added,
  }) => AskThreadEntry(
    question: question,
    answer: AskAnswer(text: text, notes: notes, read: read, cut: true),
    provider: 'Anthropic',
    model: 'claude-opus-5-5',
    kept: kept,
    added: added,
  );

  test('is kept as a local setting, never in the log, and Start over '
      'drops it', () {
    expect(store.askThread(), isEmpty);
    final passport = Notes(store).capture('Passport');
    final entries = store.allEntries().length;
    final link = 'In the [folder](oldbrainfix://note/${passport.id}).';
    store.keepAskThread([
      entry(
        'Where is my passport?',
        link,
        notes: [passport.id],
        read: [passport.id],
        kept: passport.id,
      ),
      entry('And the key?', 'Not in your Notes.'),
    ]);
    expect(store.allEntries(), hasLength(entries), reason: 'not in the log');
    final thread = store.askThread();
    expect(
      [for (final e in thread) e.question],
      ['Where is my passport?', 'And the key?'],
    );
    final first = thread.first;
    expect(first.answer.text, link);
    expect(first.answer.notes, [passport.id]);
    expect(first.answer.read, [passport.id]);
    expect(first.answer.cut, isTrue);
    expect(first.answer.unchecked, isFalse);
    expect(first.provider, 'Anthropic');
    expect(first.model, 'claude-opus-5-5');
    expect(first.kept, passport.id);
    expect(first.added, isNull);
    final raw = jsonDecode(store.localSetting(AskThread.askThreadKey)!);
    expect((raw as List).first, {
      'question': 'Where is my passport?',
      'answer': link,
      'notes': [passport.id],
      'read': [passport.id],
      'cut': true,
      'unchecked': false,
      'provider': 'Anthropic',
      'model': 'claude-opus-5-5',
      'kept': passport.id,
    });
    for (final app in SettingsApp.values) {
      final settings = localRecord(store, app)?['settings'] as Map?;
      expect(settings?.containsKey(AskThread.askThreadKey) ?? false, isFalse);
    }

    store.dropAskThread();
    expect(store.askThread(), isEmpty);
    expect(store.localSetting(AskThread.askThreadKey), isNull);
    store.keepAskThread([entry('Q', 'A')]);
    store.keepAskThread(const []);
    expect(store.localSetting(AskThread.askThreadKey), isNull);
  });

  test('leaves out the Notes now Hidden from AI or gone, their links '
      'made words, and keeps it so', () {
    final passport = Notes(store).capture('Passport');
    final diary = Notes(store).capture('Diary');
    const gone = 'note:gone';
    store.keepAskThread([
      entry(
        'Where?',
        'In the [folder](oldbrainfix://note/${passport.id}), see '
            '[diary](oldbrainfix://note/${diary.id}) and '
            '[old](oldbrainfix://note/$gone).',
        notes: [passport.id, diary.id, gone],
        read: [diary.id, passport.id, gone],
        kept: diary.id,
        added: passport.id,
      ),
    ]);
    store.setHiddenFromAi(diary.id, true);
    final kept = store.askThread().single;
    expect(
      kept.answer.text,
      'In the [folder](oldbrainfix://note/${passport.id}), see diary and old.',
    );
    expect(kept.answer.notes, [passport.id]);
    expect(kept.answer.read, [passport.id]);
    expect(kept.kept, isNull);
    expect(kept.added, passport.id);
    final raw = store.localSetting(AskThread.askThreadKey)!;
    expect(raw, isNot(contains(diary.id)), reason: 'kept so');
    expect(raw, isNot(contains(gone)));
  });

  test('a broken setting holds no thread', () {
    store.setLocalSetting(AskThread.askThreadKey, '{not json');
    expect(store.askThread(), isEmpty);
    store.setLocalSetting(
      AskThread.askThreadKey,
      jsonEncode([
        {'question': 'Q'},
        'odd',
        {'question': 'Kept?', 'answer': 'Yes.', 'notes': 'odd'},
      ]),
    );
    final kept = store.askThread().single;
    expect(kept.question, 'Kept?');
    expect(kept.answer.notes, isEmpty);
    expect(kept.provider, '');
  });

  test('the questions asked are kept, the last 100, the oldest first, an '
      'immediate repeat once; Start over leaves them (obf-1231)', () {
    expect(store.askHistory(), isEmpty);
    final entries = store.allEntries().length;
    store
      ..noteAskQuestion(' Where is my passport? ')
      ..noteAskQuestion('Where is my passport?')
      ..noteAskQuestion('   ')
      ..noteAskQuestion('And the key?')
      ..noteAskQuestion('Where is my passport?');
    expect(store.askHistory(), [
      'Where is my passport?',
      'And the key?',
      'Where is my passport?',
    ]);
    expect(store.allEntries(), hasLength(entries), reason: 'not in the log');
    store.keepAskThread([entry('Q', 'A')]);
    store.dropAskThread();
    expect(store.askHistory(), hasLength(3), reason: 'Start over leaves it');
    for (final app in SettingsApp.values) {
      final settings = localRecord(store, app)?['settings'] as Map?;
      expect(settings?.containsKey(AskThread.askHistoryKey) ?? false, isFalse);
    }

    for (var i = 0; i < 120; i++) {
      store.noteAskQuestion('Question $i');
    }
    final kept = store.askHistory();
    expect(kept, hasLength(AskThread.askHistoryKept));
    expect(kept.first, 'Question 20');
    expect(kept.last, 'Question 119');
    expect(
      jsonDecode(store.localSetting(AskThread.askHistoryKey)!),
      kept,
      reason: 'a JSON list of strings',
    );

    store.setLocalSetting(AskThread.askHistoryKey, '{not json');
    expect(store.askHistory(), isEmpty);
    store.noteAskQuestion('Anew?');
    expect(store.askHistory(), ['Anew?']);
  });

  List<List<String>> questions(List<List<AskThreadEntry>> chats) => [
    for (final chat in chats) [for (final e in chat) e.question],
  ];

  group('earlier chats (obf-1232)', () {
    /// The earlier chats as both cores write them: the same literal is in
    /// the desktop core's test.
    const oneChat =
        '[[{"answer":"In the folder.","cut":true,"model":"claude-opus-5-5",'
        '"notes":[],"provider":"Anthropic","question":"Where is my passport?",'
        '"read":[],"unchecked":false}]]';

    test('New chat moves the thread to the front of the chats and empties '
        'it', () {
      expect(store.askChats(), isEmpty);
      final entries = store.allEntries().length;
      store.keepAskThread([entry('Where is my passport?', 'In the folder.')]);
      store.newAskChat();
      expect(store.askThread(), isEmpty);
      expect(store.localSetting(AskThread.askThreadKey), isNull);
      expect(questions(store.askChats()), [
        ['Where is my passport?'],
      ]);
      expect(
        store.localSetting(AskThread.askChatsKey),
        oneChat,
        reason: 'the same bytes as the desktop core',
      );
      expect(store.allEntries(), hasLength(entries), reason: 'not in the log');
      for (final app in SettingsApp.values) {
        final settings = localRecord(store, app)?['settings'] as Map?;
        expect(settings?.containsKey(AskThread.askChatsKey) ?? false, isFalse);
      }

      store.keepAskThread([
        entry('And the key?', 'Not in your Notes.'),
        entry('And the car?', 'Not in your Notes.'),
      ]);
      store.newAskChat();
      expect(questions(store.askChats()), [
        ['And the key?', 'And the car?'],
        ['Where is my passport?'],
      ]);
      expect(store.askThread(), isEmpty);
    });

    test('New chat with nothing open keeps the chats as they are', () {
      store.newAskChat();
      expect(store.localSetting(AskThread.askChatsKey), isNull);
      store.setLocalSetting(AskThread.askChatsKey, oneChat);
      store.newAskChat();
      expect(store.localSetting(AskThread.askChatsKey), oneChat);
      expect(store.askChats(), hasLength(1));
    });

    test('opening a chat swaps it with the open one', () {
      for (final question in ['A?', 'B?']) {
        store
          ..keepAskThread([entry(question, 'Yes.')])
          ..newAskChat();
      }
      store.keepAskThread([entry('C?', 'Yes.')]);
      final open = store.openAskChat(1);
      expect(questions([open]), [
        ['A?'],
      ]);
      expect(questions([store.askThread()]), [
        ['A?'],
      ]);
      expect(questions(store.askChats()), [
        ['C?'],
        ['B?'],
      ]);

      store.dropAskThread();
      expect(questions([store.openAskChat(0)]), [
        ['C?'],
      ]);
      expect(questions(store.askChats()), [
        ['B?'],
      ], reason: 'nothing open to keep');
      store
        ..dropAskThread()
        ..openAskChat(0);
      expect(store.askChats(), isEmpty);
      expect(store.localSetting(AskThread.askChatsKey), isNull);
      expect(questions([store.askThread()]), [
        ['B?'],
      ]);
    });

    test('opening a chat beyond the list changes nothing', () {
      store.setLocalSetting(AskThread.askChatsKey, oneChat);
      store.keepAskThread([entry('Open?', 'Yes.')]);
      final threadRaw = store.localSetting(AskThread.askThreadKey);
      expect(questions([store.openAskChat(1)]), [
        ['Open?'],
      ]);
      expect(questions([store.openAskChat(-1)]), [
        ['Open?'],
      ]);
      expect(store.localSetting(AskThread.askThreadKey), threadRaw);
      expect(store.localSetting(AskThread.askChatsKey), oneChat);
    });

    test('the chats kept are the last 50, the oldest going', () {
      for (var i = 0; i < 52; i++) {
        store
          ..keepAskThread([entry('Chat $i', 'Yes.')])
          ..newAskChat();
      }
      var kept = store.askChats();
      expect(kept, hasLength(AskThread.askChatsKept));
      expect(kept.first.first.question, 'Chat 51');
      expect(kept.last.first.question, 'Chat 2');
      store
        ..keepAskThread([entry('Open?', 'Yes.')])
        ..openAskChat(AskThread.askChatsKept - 1);
      kept = store.askChats();
      expect(kept, hasLength(AskThread.askChatsKept));
      expect(kept.first.first.question, 'Open?');
      expect(kept.last.first.question, 'Chat 3');
    });

    test('a broken setting holds no chats', () {
      store.setLocalSetting(AskThread.askChatsKey, '{not json');
      expect(store.askChats(), isEmpty);
      store.setLocalSetting(AskThread.askChatsKey, '{"question": "Q"}');
      expect(store.askChats(), isEmpty);
      store.setLocalSetting(
        AskThread.askChatsKey,
        jsonEncode([
          'odd',
          <Object>[],
          [
            {'question': 'Q'},
          ],
          {'question': 'Q', 'answer': 'A'},
          [
            'odd',
            {'question': 'Kept?', 'answer': 'Yes.', 'notes': 'odd'},
          ],
        ]),
      );
      final kept = store.askChats();
      expect(questions(kept), [
        ['Kept?'],
      ]);
      expect(kept.single.single.answer.notes, isEmpty);
      expect(kept.single.single.provider, '');
    });

    test('leaves out of the chats the Notes now Hidden from AI or gone, '
        'and keeps it so', () {
      final passport = Notes(store).capture('Passport');
      final diary = Notes(store).capture('Diary');
      const gone = 'note:gone';
      store
        ..keepAskThread([
          entry(
            'Where?',
            'In the [folder](oldbrainfix://note/${passport.id}), see '
                '[diary](oldbrainfix://note/${diary.id}) and '
                '[old](oldbrainfix://note/$gone).',
            notes: [passport.id, diary.id, gone],
            read: [diary.id, passport.id, gone],
            kept: diary.id,
            added: passport.id,
          ),
        ])
        ..newAskChat()
        ..keepAskThread([entry('And?', 'Nothing.')])
        ..newAskChat()
        ..setHiddenFromAi(diary.id, true);
      final kept = store.askChats();
      expect(questions(kept), [
        ['And?'],
        ['Where?'],
      ]);
      final left = kept[1].single;
      expect(
        left.answer.text,
        'In the [folder](oldbrainfix://note/${passport.id}), see diary and '
        'old.',
      );
      expect(left.answer.notes, [passport.id]);
      expect(left.answer.read, [passport.id]);
      expect(left.kept, isNull);
      expect(left.added, passport.id);
      final raw = store.localSetting(AskThread.askChatsKey)!;
      expect(raw, isNot(contains(diary.id)), reason: 'kept so');
      expect(raw, isNot(contains(gone)));
    });

    test('a chat opened leaves out the Notes now Hidden from AI', () {
      final passport = Notes(store).capture('Passport');
      final diary = Notes(store).capture('Diary');
      String link(String id) => 'See [it](oldbrainfix://note/$id).';
      store
        ..keepAskThread([
          entry('Diary?', link(diary.id), notes: [diary.id]),
        ])
        ..newAskChat()
        ..keepAskThread([
          entry('Both?', link(passport.id), notes: [passport.id, diary.id]),
        ])
        ..setHiddenFromAi(diary.id, true);
      final open = store.openAskChat(0).single;
      expect(open.answer.text, 'See it.');
      expect(open.answer.notes, isEmpty);
      expect(
        store.localSetting(AskThread.askThreadKey),
        isNot(contains(diary.id)),
        reason: 'kept so',
      );
      final raw = store.localSetting(AskThread.askChatsKey)!;
      expect(
        raw,
        isNot(contains(diary.id)),
        reason: 'the one open before, too',
      );
      expect(raw, contains(passport.id));
    });

    test('Start over leaves the earlier chats', () {
      store
        ..keepAskThread([entry('Where is my passport?', 'In the folder.')])
        ..newAskChat()
        ..keepAskThread([entry('And the key?', 'Not in your Notes.')])
        ..dropAskThread();
      expect(store.askThread(), isEmpty);
      expect(store.localSetting(AskThread.askChatsKey), oneChat);
    });
  });
}
