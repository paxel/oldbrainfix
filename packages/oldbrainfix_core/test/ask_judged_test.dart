import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'ask_changes_test.dart' show change, ticking;

/// Ask's changes judged one by one in the chat (obf-1418, ADR 0095).
void main() {
  late Store store;
  late Notes notes;
  late Places places;
  setUp(() {
    store = ticking();
    notes = Notes(store);
    places = Places(store);
  });

  List<Set<String>> shown() => [for (final c in store.askChanges()) c.entities];

  /// No draft that waits, and nothing in the log, names an entity that is
  /// in neither.
  void nothingDangles(Iterable<String> ids) {
    final task = store.aiTask;
    final set = task == null ? null : store.pendingSet(task);
    final drafted = {for (final d in set?.drafts ?? <PendingDraft>[]) d.entity};
    for (final id in ids) {
      if (drafted.contains(id) || store.loggedHistory(id).isNotEmpty) continue;
      for (final d in set?.drafts ?? <PendingDraft>[]) {
        expect('${d.entity} ${d.value}', isNot(contains(id)));
      }
      for (final e in store.allEntries()) {
        expect('${e.entity} ${e.value}', isNot(contains(id)));
      }
    }
  }

  test('each tool call is one change, and one is accepted while the other '
      'waits', () {
    final milk = notes.capture('Milk').id;
    final bread = notes.capture('Bread').id;
    change(store, 'edit_note', {'id': milk, 'text': 'Oat milk'});
    change(store, 'edit_note', {'id': bread, 'text': 'Rye bread'});
    final [first, second] = store.askChanges();
    expect(first.entities, {milk});
    expect(second.entities, {bread});
    expect(store.askCallIds(), [...first.calls, ...second.calls]);

    store.acceptAskChanges([second]);
    expect(notes.byId(bread)?.text, 'Rye bread');
    expect(notes.byId(milk)?.text, 'Milk');
    expect(shown(), [
      {milk},
    ]);
    expect(store.askCallIds(), first.calls);

    store.rejectAskChanges(store.askChanges());
    expect(notes.byId(milk)?.text, 'Milk');
    expect(store.aiTask, isNull);
    expect(store.localSetting('askChanges'), isNull);
  });

  test('two calls on the same Note are one change, under the later one', () {
    final milk = notes.capture('Milk').id;
    final bread = notes.capture('Bread').id;
    change(store, 'edit_note', {'id': milk, 'text': 'Oat milk'});
    change(store, 'edit_note', {'id': bread, 'text': 'Rye bread'});
    change(store, 'edit_note', {'id': milk, 'text': 'Soy milk'});
    final ids = store.askCallIds();
    final changes = store.askChanges();
    expect(shown(), [
      {bread},
      {milk},
    ]);
    expect(changes.last.calls, [ids[0], ids[2]]);
    expect(changes.last.items.single.changes.single.before, contains('"Milk"'));
    store.acceptAskChanges([changes.last]);
    expect(notes.byId(milk)?.text, 'Soy milk');
  });

  group('a Note filed into a Topic Ask made', () {
    late String note;
    late String topic;
    setUp(() {
      final area = places.addArea('Home').id;
      note = notes.capture('Milk').id;
      topic = change(store, 'add_topic', {'area': area, 'name': 'Food'});
      change(store, 'file_note', {'id': note, 'place': topic});
      expect(store.askChanges(), hasLength(2));
    });

    test('accepted, takes the Topic along', () {
      final [_, filed] = store.askChanges();
      expect(store.neededBy([filed]), hasLength(2));
      store.acceptAskChanges([filed]);
      expect(places.topicById(topic)?.name, 'Food');
      expect(notes.byId(note)?.place, topic);
      expect(store.aiTask, isNull);
      nothingDangles([topic]);
    });

    test('rejected, leaves the Topic waiting', () {
      final [_, filed] = store.askChanges();
      expect(store.needing([filed]), hasLength(1));
      store.rejectAskChanges([filed]);
      expect(shown(), [
        {topic},
      ]);
      nothingDangles([topic]);
    });

    test('goes with the Topic when that is rejected', () {
      final [made, _] = store.askChanges();
      store.rejectAskChanges([made]);
      expect(store.aiTask, isNull);
      expect(notes.byId(note)?.place, isNull);
      nothingDangles([topic]);
    });

    test('waits when only the Topic is accepted', () {
      final [made, _] = store.askChanges();
      store.acceptAskChanges([made]);
      expect(places.topicById(topic)?.name, 'Food');
      expect(shown(), [
        {note},
      ]);
      store.acceptAskChanges(store.askChanges());
      expect(notes.byId(note)?.place, topic);
    });
  });

  test('a Topic deleted takes along the Note filed out of it before', () {
    final area = places.addArea('Home').id;
    final topic = places.addTopic(area, 'Food').id;
    final note = notes.capture('Milk').id;
    notes.file(note, topic);
    change(store, 'file_note', {'id': note, 'place': area});
    change(store, 'delete_place', {'id': topic, 'notesGo': 'unsorted'});
    final [filed, gone] = store.askChanges();
    expect(store.neededBy([gone]), hasLength(2));
    expect(store.neededBy([filed]), hasLength(1));
    store.acceptAskChanges([gone]);
    expect(places.topicById(topic), isNull);
    expect(notes.byId(note)?.place, area);
    expect(store.aiTask, isNull);
  });

  test('an edit of the user since the change stays when it is accepted', () {
    final milk = notes.capture('Milk').id;
    change(store, 'edit_note', {'id': milk, 'text': 'Oat milk'});
    notes.edit(milk, 'My milk');
    expect(
      store.askChanges().single.items.single.changes.single.mineWins,
      true,
    );
    store.acceptAskChanges(store.askChanges());
    expect(notes.byId(milk)?.text, 'My milk');
    expect(store.aiTask, isNull);
  });

  test('what waits from before the update is one change of its own', () {
    final milk = notes.capture('Milk').id;
    final bread = notes.capture('Bread').id;
    change(store, 'edit_note', {'id': milk, 'text': 'Oat milk'});
    store.removeLocalSetting('askChanges');
    change(store, 'edit_note', {'id': bread, 'text': 'Rye bread'});
    final changes = store.askChanges();
    expect(changes.first.calls, isEmpty);
    expect(changes.first.entities, {milk});
    expect(changes.last.entities, {bread});
  });

  test('a call that fails is none, and a broken setting holds none', () {
    final out = store.askTool(
      'edit_note',
      {'id': 'note:none', 'text': 'x'},
      (t) => t,
      mayChange: true,
    );
    expect(out.isError, isTrue);
    expect(store.askCallIds(), isEmpty);
    store.setLocalSetting('askChanges', '{');
    expect(store.askCallIds(), isEmpty);
    expect(store.askChanges(), isEmpty);
  });

  test('the setting holds ids alone, its keys sorted, as the desktop '
      'writes it', () {
    final milk = notes.capture('Milk').id;
    change(store, 'edit_note', {'id': milk, 'text': 'Oat milk'});
    final id = store.askCallIds().single;
    expect(
      store.localSetting('askChanges'),
      '[{"entities":["$milk"],"id":"$id"}]',
    );
  });

  test('an answer keeps the calls it made; one from before has none', () {
    const answer = AskAnswer(text: 'Done.', notes: [], read: []);
    store.keepAskThread(const [
      AskThreadEntry(
        question: 'Q',
        answer: answer,
        provider: 'p',
        model: 'm',
        changes: ['one', 'two'],
      ),
      AskThreadEntry(question: 'R', answer: answer, provider: 'p', model: 'm'),
    ]);
    expect(
      [for (final e in store.askThread()) e.changes],
      [
        ['one', 'two'],
        <String>[],
      ],
    );
    final raw = jsonDecode(store.localSetting('askThread')!) as List;
    expect((raw.last as Map).containsKey('changes'), isFalse);
  });
}
