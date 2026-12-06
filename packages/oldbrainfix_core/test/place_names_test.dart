import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// Names of Areas and of the Topics in one Area are unique (obf-1220),
/// as `places/name_tests.rs` checks in the Rust core.
void main() {
  late Store store;
  late Places places;
  var now = DateTime.utc(2026, 12, 5, 8);

  setUp(() {
    now = DateTime.utc(2026, 12, 5, 8);
    // A second further at each reading, so a later write wins.
    store = Store.inMemory(
      clock: () => now = now.add(const Duration(seconds: 1)),
    );
    places = Places(store);
  });
  tearDown(() => store.close());

  /// The NameTaken naming [placeId].
  Matcher takenBy(String placeId) =>
      isA<NameTaken>().having((e) => e.placeId, 'placeId', placeId);

  group('a name taken', () {
    test('by another Area is refused, whatever its case and spaces', () {
      final garden = places.addArea('Garden');
      final written = store.allEntries().length;
      for (final name in ['Garden', 'garden ', '  GARDEN', 'gArDeN']) {
        expect(() => places.addArea(name), throwsA(takenBy(garden.id)));
      }
      expect(store.allEntries().length, written);
      expect(places.areas().map((a) => a.name), ['Garden']);
    });

    test('by another Topic of the same Area is refused', () {
      final home = places.addArea('Home');
      final kitchen = places.addTopic(home.id, 'Kitchen');
      expect(
        () => places.addTopic(home.id, ' kitchen'),
        throwsA(takenBy(kitchen.id)),
      );
      expect(places.topics(home.id).map((t) => t.name), ['Kitchen']);
    });

    test('by a Topic of another Area, or by an Area, is free', () {
      final home = places.addArea('Home');
      final work = places.addArea('Work');
      places.addTopic(home.id, 'Post');
      final post = places.addTopic(work.id, 'post');
      final named = places.addTopic(home.id, 'Work');
      expect(post.name, 'post');
      expect(named.name, 'Work');
      expect(places.addArea('Kitchen').name, 'Kitchen');
    });

    test('is refused on Rename, its own name in another case is not', () {
      final home = places.addArea('Home');
      final work = places.addArea('Work');
      final post = places.addTopic(home.id, 'Post');
      final bills = places.addTopic(home.id, 'Bills');
      expect(() => places.rename(work.id, 'HOME '), throwsA(takenBy(home.id)));
      expect(() => places.rename(bills.id, 'post'), throwsA(takenBy(post.id)));
      expect(places.areaById(work.id)?.name, 'Work');
      expect(places.topicById(bills.id)?.name, 'Bills');
      places.rename(work.id, ' work ');
      places.rename(post.id, 'POST');
      expect(places.areaById(work.id)?.name, 'work');
      expect(places.topicById(post.id)?.name, 'POST');
    });

    test('by a deleted place is free again', () {
      final home = places.addArea('Home');
      final post = places.addTopic(home.id, 'Post');
      places.deleteTopic(post.id, NotesGo.unsorted);
      expect(places.addTopic(home.id, 'Post').name, 'Post');
      places.deleteArea(home.id, NotesGo.unsorted);
      expect(places.addArea('home').name, 'home');
    });

    test('compares by the cores\' own lower case, not the platform\'s', () {
      // Georgian Mtavruli lowers to Mkhedruli in both cores' table.
      final area = places.addArea('\u1C90\u1C91');
      expect(() => places.addArea('\u10D0\u10D1'), throwsA(takenBy(area.id)));
      expect(places.addArea('Bär').name, 'Bär');
      expect(places.addArea('Bar').name, 'Bar');
      expect(Places.nameKey(' Ÿes '), 'ÿes');
    });

    test('that arrived from elsewhere stays as it is', () {
      final home = places.addArea('Home');
      // As sync, a Pack or a Shared Area writes it: past Places.
      store.append('area:arrived', PlaceKeys.type, PlaceKeys.typeArea);
      store.append('area:arrived', PlaceKeys.name, 'home');
      expect(places.areas().map((a) => a.name), ['Home', 'home']);
      expect(() => places.addArea('HOME'), throwsA(isA<NameTaken>()));
      expect(places.freeAreaName('Home'), 'Home (2)');
      // Its own name stays free for it.
      places.rename(home.id, 'HOME');
      expect(places.areaById(home.id)?.name, 'HOME');
    });
  });

  group('an Area the app makes itself', () {
    test('takes the first free name, whatever the case', () {
      places.addArea('Passwords');
      places.addArea('passwords (2)');
      expect(places.freeAreaName(' Passwords '), 'Passwords (3)');
      expect(places.freeAreaName('Keys'), 'Keys');
      expect(() => places.freeAreaName('  '), throwsArgumentError);
    });

    test('for passwords takes a free name', () {
      places.addArea('passwords');
      final logins = Logins(store);
      final (:area, locked: _) = logins.makePasswordsArea('Passwords');
      expect(area.name, 'Passwords (2)');
      expect(logins.makePasswordsArea('Passwords').area.name, 'Passwords (3)');
    });

    test('for an Import takes a free name', () {
      places.addArea('from notes');
      final imports = Imports(store);
      final summary = imports.folder('From Notes', [
        ImportFile('a.txt', null, Uint8List.fromList([0x61])),
      ]);
      expect(places.areaById(summary.areaId!)?.name, 'From Notes (2)');
    });
  });
}
