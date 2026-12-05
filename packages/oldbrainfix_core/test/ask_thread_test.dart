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
}
