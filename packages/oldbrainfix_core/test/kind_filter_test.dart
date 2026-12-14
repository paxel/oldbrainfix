import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// The Kind filter of a search (obf-1299); both cores read the same
/// queries alike, `kind_filters.json`.
void main() {
  group('a query read', () {
    (NoteKind?, String) read(String query) {
      final filter = KindFilter.parse(query);
      return (filter.kind, filter.words);
    }

    test('a filter alone keeps its Kind and searches no text', () {
      expect(read('kind:login'), (NoteKind.login, ''));
      expect(read('  kind:tally  '), (NoteKind.tally, ''));
    });

    test('words beside it are what is searched for', () {
      expect(read('kind:login bank'), (NoteKind.login, 'bank'));
      expect(read('bank kind:login'), (NoteKind.login, 'bank'));
      expect(read('my  bank kind:login card'), (
        NoteKind.login,
        'my  bank card',
      ));
    });

    test('every Kind has a word in English and in German', () {
      for (final kind in NoteKind.values) {
        expect(KindFilter.parse(KindFilter.typed(kind, 'en')).kind, kind);
        expect(KindFilter.parse(KindFilter.typed(kind, 'de')).kind, kind);
      }
      expect(KindFilter.typed(NoteKind.login, 'de'), 'art:zugang');
      expect(
        KindFilter.typed(NoteKind.shoppingList, 'en'),
        'kind:shoppinglist',
      );
      expect(KindFilter.typed(NoteKind.login, 'fr'), 'kind:login');
    });

    test('English is understood in German too, case and umlauts folded', () {
      expect(read('art:zugang'), (NoteKind.login, ''));
      expect(read('Kind:Login'), (NoteKind.login, ''));
      expect(read('ART:Einkaufsliste milch'), (NoteKind.shoppingList, 'milch'));
      expect(read('art:login'), (NoteKind.login, ''));
    });

    test('anything else is text', () {
      for (final query in [
        'kind:frog',
        'kind:',
        'kind: login',
        'kind login',
        'kindof:login',
        'xkind:login',
        'kind:login,',
        '#kind:login',
        '',
      ]) {
        expect(read(query), (null, query), reason: query);
      }
    });

    test('the first filter counts, a later one is text', () {
      expect(read('kind:login kind:tally'), (NoteKind.login, 'kind:tally'));
      expect(read('kind:frog kind:tally'), (NoteKind.tally, 'kind:frog'));
    });
  });

  group('a search filtered', () {
    late Store store;
    late Notes notes;
    late Search search;
    var now = DateTime.utc(2026, 12, 1, 8);

    setUp(() {
      now = DateTime.utc(2026, 12, 1, 8);
      store = Store.inMemory(clock: () => now);
      notes = Notes(store);
      search = Search(store);
    });
    tearDown(() => store.close());

    String capture(String text) {
      now = now.add(const Duration(minutes: 1));
      return notes.capture(text).id;
    }

    test('finds the Notes of its Kind alone, with words those holding '
        'them', () {
      final plain = capture('bank opening hours');
      final check = capture('Bank errands\nform');
      Checklists(store).make(check);
      final shop = capture('Shop\nMilk');
      ShoppingLists(store).make(shop);
      final gym = capture('Gym');
      Tallies(store).addField(gym, name: 'Reps', unit: 'reps');
      final login = capture('Bank');
      Logins(store).make(login);
      final mail = capture('Mail');
      Logins(store).make(mail);
      final anna = capture('Anna');
      PersonNotes(store).make(anna);
      final giro = capture('Giro');
      AccountNotes(store).make(giro, 'EUR');
      List<String> ids(String query) => [
        for (final note in search.notes(query)) note.id,
      ];
      expect(ids('kind:login'), [mail, login]);
      expect(ids('kind:login bank'), [login]);
      expect(ids('art:zugang BANK'), [login]);
      expect(ids('kind:checklist'), [check]);
      expect(ids('kind:shoppinglist'), [shop]);
      expect(ids('kind:tally'), [gym]);
      expect(ids('kind:person'), [anna]);
      expect(ids('kind:account'), [giro]);
      expect(ids('kind:plainnote bank'), [plain]);
      expect(ids('bank'), [login, check, plain]);
      // An unknown Kind is text.
      expect(ids('kind:frog'), isEmpty);
      // Without the index alike.
      final scanning = Search.scanning(store);
      for (final query in ['kind:login', 'kind:login bank', 'kind:tally']) {
        expect(
          [for (final n in scanning.notes(query)) n.id],
          ids(query),
          reason: query,
        );
      }
      // Among a list given, in its order.
      final all = notes.all();
      expect(
        [
          for (final n in search.among('kind:login', all.reversed.toList()))
            n.id,
        ],
        [login, mail],
      );
      expect(
        [for (final n in search.among('kind:login bank', all)) n.id],
        [login],
      );
      // As the kind of a Note is read.
      final kinds = NoteKinds(store);
      for (final note in all) {
        expect(kinds.ofNote(note), kinds.of(note.id), reason: note.text);
      }
    });

    test('a Session is its Kind, inside an Area too', () {
      final home = Places(store).addArea('Home');
      final run = capture('Run');
      Tallies(store).addField(run, name: 'km', unit: 'km');
      final workout = capture('Workout');
      Sessions(store)
          .make(workout, pool: [run], count: 1, rule: SessionRule.least);
      notes.file(workout, home.id);
      expect([for (final n in search.notes('kind:session')) n.id], [workout]);
      expect(
        [for (final n in search.notes('art:einheit', within: home.id)) n.id],
        [workout],
      );
      expect(search.notes('kind:tally', within: home.id), isEmpty);
    });
  });
}
