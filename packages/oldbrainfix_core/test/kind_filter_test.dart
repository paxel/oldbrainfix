import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// The filters of a search (obf-1299, obf-1360); both cores read the same
/// queries alike, `kind_filters.json`.
void main() {
  group('a query read', () {
    const names = FilterNames(
      areas: {
        'area:car': {'car'},
        'area:work': {'work'},
        'area:old': {'old car'},
        'area:garden': {'garten', 'garden'},
      },
      topics: {
        'topic:people': {'people'},
        'topic:strasse': {'strasse'},
      },
      areaOfTopic: {'topic:people': 'area:work', 'topic:strasse': 'area:car'},
      tags: {'life', 'life/health', 'garten'},
    );

    /// The filters, each as `+field:value,value`, joined by a space, and
    /// the words.
    (String, String) read(String query) {
      final read = SearchFilters.parse(query, names);
      return (
        [
          for (final f in read.filters)
            '${f.include ? '+' : '-'}${f.field.name}:${f.values.join(',')}',
        ].join(' '),
        read.words,
      );
    }

    test('a Kind filter alone keeps its Kind and searches no text', () {
      expect(read('+kind:login'), ('+kind:login', ''));
      expect(read('  -kind:tally  '), ('-kind:tally', ''));
      expect(SearchFilters.parse('+kind:login,tally').filters.single.kinds, [
        NoteKind.login,
        NoteKind.tally,
      ]);
    });

    test('words beside filters are what is searched for', () {
      expect(read('+kind:login bank'), ('+kind:login', 'bank'));
      expect(read('bank +kind:login'), ('+kind:login', 'bank'));
      expect(read('my  bank +kind:login card -area:Car x  y'), (
        '+kind:login -area:Car',
        'my  bank card x  y',
      ));
    });

    test('values are comma separated, names quoted', () {
      expect(read('-area:Car,Work -topic:People'), (
        '-area:Car,Work -topic:People',
        '',
      ));
      expect(read('+area:"Old car",Work milk'), ('+area:Old car,Work', 'milk'));
      expect(read('+area:„Old car“'), ('+area:Old car', ''));
      expect(read('+area:“Old car”'), ('+area:Old car', ''));
      expect(read('+area:"Car"'), ('+area:Car', ''));
    });

    test('names, tags and Kinds are matched folded, in any language', () {
      expect(read('+bereich:CAR'), ('+area:CAR', ''));
      expect(read('+thema:Straße'), ('+topic:Straße', ''));
      expect(read('+area:Garten'), ('+area:Garten', ''));
      expect(read('+tag:#Life/Health'), ('+tag:#Life/Health', ''));
      expect(read('-wort:life'), ('-tag:life', ''));
      expect(read('+Art:Zugang'), ('+kind:Zugang', ''));
      expect(read('+kind:zugang'), ('+kind:zugang', ''));
      expect(read('+ART:Einkaufsliste milch'), (
        '+kind:Einkaufsliste',
        'milch',
      ));
    });

    test('every Kind has a word in English and in German', () {
      for (final kind in NoteKind.values) {
        expect(
          SearchFilters.parse(SearchFilters.typed(kind, 'en'))
              .filters
              .single
              .kinds,
          [kind],
        );
        expect(
          SearchFilters.parse(SearchFilters.typed(kind, 'de'))
              .filters
              .single
              .kinds,
          [kind],
        );
      }
      expect(SearchFilters.typed(NoteKind.login, 'de'), '+art:zugang');
      expect(
        SearchFilters.typed(NoteKind.shoppingList, 'en'),
        '+kind:shoppinglist',
      );
      expect(SearchFilters.typed(NoteKind.login, 'fr'), '+kind:login');
    });

    test('anything else is text', () {
      for (final query in [
        'kind:login',
        'area:Car',
        '+kind:frog',
        '+kind:login,frog',
        '+area:Boat',
        '+topic:Car',
        '+tag:nothing',
        '+tag:#',
        '+kind:',
        '+kind: login',
        '+kind:login,',
        '+kind:,login',
        '+area:"Old car',
        '+area:""',
        '+area:"Old car"x',
        '+colour:red',
        '+kind login',
        '+49 170 1234',
        '-5',
        '+',
        '- milk',
        'x+kind:login',
        '#+kind:login',
        '"Old car"',
        '',
      ]) {
        expect(read(query), ('', query), reason: query);
      }
    });

    test('an unclosed quote leaves its words as text', () {
      expect(read('+area:"Old car +kind:login'), (
        '+kind:login',
        '+area:"Old car',
      ));
    });

    test('the first filter of a field and sign counts, a later one is '
        'text', () {
      expect(read('+kind:login +kind:tally'), ('+kind:login', '+kind:tally'));
      expect(read('+kind:login +art:konto'), ('+kind:login', '+art:konto'));
      expect(read('+kind:frog +kind:tally'), ('+kind:tally', '+kind:frog'));
      expect(read('+kind:login -kind:tally'), ('+kind:login -kind:tally', ''));
    });

    test('a query may hold a filter only with a sign and a colon', () {
      expect(SearchFilters.mayFilter('+kind:login'), isTrue);
      expect(SearchFilters.mayFilter('bank -area:x'), isTrue);
      expect(SearchFilters.mayFilter('kind:login'), isFalse);
      expect(SearchFilters.mayFilter('+49 170'), isFalse);
      expect(SearchFilters.mayFilter('x+kind:login'), isFalse);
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

    List<String> ids(String query) => [
      for (final note in search.notes(query)) note.id,
    ];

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
      expect(ids('+kind:login'), [mail, login]);
      expect(ids('+kind:login bank'), [login]);
      expect(ids('+art:zugang BANK'), [login]);
      expect(ids('+kind:checklist'), [check]);
      expect(ids('+kind:shoppinglist'), [shop]);
      expect(ids('+kind:tally'), [gym]);
      expect(ids('+kind:person'), [anna]);
      expect(ids('+kind:account'), [giro]);
      expect(ids('+kind:plainnote bank'), [plain]);
      expect(ids('+kind:login,checklist bank'), [login, check]);
      expect(ids('-kind:login bank'), [check, plain]);
      expect(ids('-kind:login,checklist bank'), [plain]);
      expect(ids('bank'), [login, check, plain]);
      // Without a sign, or of an unknown Kind, it is text.
      expect(ids('kind:login'), isEmpty);
      expect(ids('+kind:frog'), isEmpty);
      // Without the index alike.
      final scanning = Search.scanning(store);
      for (final query in [
        '+kind:login',
        '+kind:login bank',
        '+kind:tally',
        '-kind:login bank',
      ]) {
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
          for (final n in search.among('+kind:login', all.reversed.toList()))
            n.id,
        ],
        [login, mail],
      );
      expect(
        [for (final n in search.among('+kind:login bank', all)) n.id],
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
      expect([for (final n in search.notes('+kind:session')) n.id], [workout]);
      expect(
        [for (final n in search.notes('+art:einheit', within: home.id)) n.id],
        [workout],
      );
      expect(search.notes('+kind:tally', within: home.id), isEmpty);
    });

    test('keeps or leaves out the Notes of Areas and Topics by name', () {
      final places = Places(store);
      final car = places.addArea('Car');
      final work = places.addArea('Work');
      final old = places.addArea('Old car');
      final people = places.addTopic(work.id, 'People');
      final service = places.addTopic(car.id, 'Service');
      final otherPeople = places.addTopic(old.id, 'people');
      final tyres = capture('tyres');
      notes.file(tyres, service.id);
      final boss = capture('boss');
      notes.file(boss, people.id);
      final report = capture('report');
      notes.file(report, work.id);
      final rust = capture('rust');
      notes.file(rust, otherPeople.id);
      final loose = capture('loose');
      expect(ids('+area:Car'), [tyres]);
      expect(ids('+area:car,WORK'), [report, boss, tyres]);
      expect(ids('+area:"Old car"'), [rust]);
      expect(ids('-area:Car,Work'), [loose, rust]);
      // A Topic in any Area.
      expect(ids('+topic:People'), [rust, boss]);
      expect(ids('-area:Car,Work -topic:People'), [loose]);
      expect(ids('+area:Work -topic:people'), [report]);
      // A name that names nothing is text.
      expect(ids('+area:Boat'), isEmpty);
      expect(search.words('+area:Boat tyres'), '+area:Boat tyres');
      expect(search.words('tyres +area:Car'), 'tyres');
      // The names the app shows count beside the stored ones.
      final shown = Search(store, shownNames: () => {car.id: 'Auto'});
      expect([for (final n in shown.notes('+bereich:auto')) n.id], [tyres]);
      expect([for (final n in shown.notes('+area:Car')) n.id], [tyres]);
    });

    test('keeps or leaves out the Notes with a tag or one below it', () {
      final back = capture('ouch #Life/Health/Back');
      final life = capture('#life');
      final garden = capture('beans #garten');
      final amended = capture('plain');
      notes.amend(amended, 'later #life/work');
      final none = capture('nothing');
      expect(ids('+tag:life'), [amended, life, back]);
      expect(ids('+tag:#life/health'), [back]);
      expect(ids('+wort:Garten'), [garden]);
      expect(ids('-tag:life'), [none, garden]);
      expect(ids('+tag:life,garten -tag:life/work'), [garden, life, back]);
      // A tag nobody writes is text.
      expect(ids('+tag:frog'), isEmpty);
    });
  });

  group('a filter completed (obf-1361)', () {
    const choices = FilterChoices(
      areas: ['Car', 'Old car', 'Work'],
      topics: [('People', 'Old car'), ('People', 'Work'), ('Service', 'Car')],
      tags: ['life', 'life/health', 'garten'],
    );

    FilterCompletion? at(String text, {int? cursor, String language = 'en'}) =>
        FilterCompletion.at(text, cursor ?? text.length, language, choices);

    List<String>? shown(String text, {int? cursor, String language = 'en'}) =>
        at(
          text,
          cursor: cursor,
          language: language,
        )?.candidates.map((c) => c.shown).toList();

    List<String>? insertions(String text) =>
        at(text)?.candidates.map((c) => c.insertion).toList();

    test('a sign offers the filter words in the app\'s language', () {
      expect(shown('+'), ['+kind:', '+area:', '+topic:', '+tag:']);
      expect(shown('+t'), ['+topic:', '+tag:']);
      expect(shown('milk -a'), ['-area:']);
      expect(at('milk -a')!.start, 5);
      expect(at('+')!.candidates.map((c) => (c.step, c.field, c.include)), [
        for (final field in FilterField.values)
          (CompletionStep.filter, field, true),
      ]);
      expect(shown('+', language: 'de'), [
        '+art:',
        '+bereich:',
        '+thema:',
        '+wort:',
      ]);
      // English where the app's language has none that fits.
      expect(shown('+ta', language: 'de'), ['+tag:']);
    });

    test('after the colon and each comma the values that fit', () {
      expect(shown('+area:'), ['Car', 'Old car', 'Work']);
      expect(insertions('+area:'), [
        '+area:Car',
        '+area:"Old car"',
        '+area:Work',
      ]);
      expect(shown('+area:c'), ['Car']);
      expect(insertions('+area:Car,'), [
        '+area:Car,"Old car"',
        '+area:Car,Work',
      ]);
      expect(insertions('+area:"Old'), ['+area:"Old car"']);
      expect(insertions('+area:"old c'), ['+area:"Old car"']);
      expect(insertions('+area:"Old car",'), [
        '+area:"Old car",Car',
        '+area:"Old car",Work',
      ]);
      // The name typed in full is offered no more.
      expect(at('+area:car'), isNull);
    });

    test('a Topic shows its Areas, a tag its #', () {
      final people = at('+topic:p')!.candidates.single;
      expect((people.shown, people.areas), ('People', 'Old car, Work'));
      expect(shown('+tag:#li'), ['#life', '#life/health']);
      expect(insertions('-wort:li'), ['-wort:life', '-wort:life/health']);
    });

    test('the Kinds in their order, those taken left out', () {
      expect(shown('+kind:'), [
        'plainnote',
        'checklist',
        'shoppinglist',
        'tally',
        'session',
        'login',
        'person',
        'account',
      ]);
      expect(shown('+kind:login,s'), ['shoppinglist', 'session']);
      final zugang = at('+art:z', language: 'de')!.candidates.single;
      expect((zugang.shown, zugang.kind), ('zugang', NoteKind.login));
      expect(shown('+art:log', language: 'de'), ['login']);
    });

    test('nothing where the cursor ends no filter', () {
      for (final (text, cursor) in [
        ('+49', null),
        ('kind:', null),
        ('+colour:', null),
        ('+area:Car ', null),
        ('+area:"Old car"', null),
        ('+area:"Old car"x,', null),
        ('+area:Ca', 7),
        ('', null),
      ]) {
        expect(at(text, cursor: cursor), isNull, reason: text);
      }
      expect(shown('+area:Ca rest', cursor: 8), ['Car']);
    });

    test('a row taken replaces the filter typed, the cursor after it', () {
      const text = 'milk +ar more';
      final completion = at(text, cursor: 8)!;
      expect(completion.take(text, completion.candidates.single), (
        'milk +area: more',
        11,
      ));
    });

    test('the choices are those its reader may see, by the names shown', () {
      final store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 1, 8));
      addTearDown(store.close);
      final places = Places(store);
      final notes = Notes(store);
      final car = places.addArea('Car');
      final vault = places.addArea('Vault');
      final work = places.addArea('work');
      places.addTopic(work.id, 'People');
      places.addTopic(car.id, 'Service');
      places.addTopic(vault.id, 'Secrets');
      notes.capture('#open', place: car.id);
      notes.capture('#hidden', place: vault.id);
      final choices = FilterChoices.of(
        store,
        shown: {car.id: 'Auto'},
        closed: {vault.id},
      );
      expect(choices.areas, ['Auto', 'work']);
      expect(choices.topics, [('People', 'work'), ('Service', 'Auto')]);
      expect(choices.tags, ['open']);
    });
  });
}
