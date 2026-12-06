import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'shared_areas_test.dart' show exchange, ticking;

/// Areas and Topics of one name, found by Grooming and merged
/// (obf-1221), as `places/merge_tests.rs` checks the Rust core.
void main() {
  late Store store;
  late Notes notes;
  late Places places;
  var now = DateTime.utc(2026, 12, 5, 8);

  setUp(() {
    now = DateTime.utc(2026, 12, 5, 8);
    store = Store.inMemory(
      clock: () => now = now.add(const Duration(seconds: 1)),
    );
    notes = Notes(store);
    places = Places(store);
  });
  tearDown(() => store.close());

  /// The places of one name Grooming finds, as plain data.
  List<List<String>> sameNames(
    Store store, {
    Set<String> closed = const {},
    Set<String> locked = const {},
  }) => [
    for (final group
        in Grooming(
              store,
            ).search(wallClock: (utc) => utc, closed: closed, locked: locked) ??
            (throw StateError('stopped')))
      if (group case SameName(
        :final keep,
        :final other,
        :final areaId,
        :final name,
        :final mergeable,
      ))
        [keep, other, areaId ?? '-', name, '$mergeable'],
  ];

  String? placeOf(String note) => store.current(note, NoteKeys.place);

  test('two Areas of one name are found with the first written kept, and '
      'merged with their Topics and Notes', () {
    final garden = places.addArea('Garden').id;
    places.setColour(garden, '336633');
    final beds = places.addTopic(garden, 'Beds').id;
    final roses = notes.capture('Roses', place: garden).id;
    final arrived = arrivedArea(store, 'garden ');
    places.setColour(arrived, 'FF0000');
    final theirBeds = arrivedTopic(store, arrived, ' BEDS');
    final tools = places.addTopic(arrived, 'Tools').id;
    final seeds = notes.capture('Seeds', place: arrived).id;
    final tulips = notes.capture('Tulips', place: theirBeds).id;
    final spade = notes.capture('Spade', place: tools).id;
    final old = notes.capture('Old plan', place: arrived).id;
    notes.trash(old);

    expect(sameNames(store), [
      [garden, arrived, '-', 'Garden', 'true'],
    ]);
    places.mergePlace(arrived, garden);

    expect(places.areaById(arrived), isNull);
    expect(places.topicById(theirBeds), isNull);
    expect(places.topicById(tools)?.areaId, garden);
    expect(placeOf(seeds), garden);
    expect(placeOf(tulips), beds);
    expect(placeOf(spade), tools);
    expect(placeOf(roses), garden);
    // One in the trash comes back into the Area kept.
    expect(placeOf(old), garden);
    expect(places.areaById(garden)?.colour, '336633');
    expect(places.areaById(garden)?.name, 'Garden');
    expect([for (final t in places.topics(garden)) t.id], [beds, tools]);
    expect(sameNames(store), isEmpty);
  });

  test('the offer turns round: the older merges into the newer', () {
    final garden = places.addArea('Garden').id;
    final roses = notes.capture('Roses', place: garden).id;
    final arrived = arrivedArea(store, 'GARDEN');
    places.mergePlace(garden, arrived);
    expect(places.areaById(garden), isNull);
    expect(placeOf(roses), arrived);
    expect(places.areaById(arrived)?.name, 'GARDEN');
  });

  test('two Topics of one Area of one name are merged the same way', () {
    final work = places.addArea('Work').id;
    final calls = places.addTopic(work, 'Calls').id;
    final arrived = arrivedTopic(store, work, 'calls');
    final boss = notes.capture('Call the boss', place: arrived).id;
    final home = places.addArea('Home').id;
    places.addTopic(home, 'Calls');

    expect(sameNames(store), [
      [calls, arrived, work, 'Calls', 'true'],
    ]);
    places.mergePlace(arrived, calls);
    expect(places.topicById(arrived), isNull);
    expect(placeOf(boss), calls);
    expect(sameNames(store), isEmpty);
  });

  test('three of one name are two findings, each with the one kept', () {
    final first = places.addArea('Inbox').id;
    final second = arrivedArea(store, 'inbox');
    final third = arrivedArea(store, 'INBOX');
    expect(sameNames(store), [
      [first, second, '-', 'Inbox', 'true'],
      [first, third, '-', 'Inbox', 'true'],
    ]);
  });

  test('a help Area is the one kept, as its Notes go to it by its id', () {
    final mine = places.addArea('Old Brain Fix').id;
    final help = 'area:help-someone';
    store.append(help, PlaceKeys.type, PlaceKeys.typeArea);
    store.append(help, PlaceKeys.name, 'Old Brain Fix');
    expect(sameNames(store), [
      [help, mine, '-', 'Old Brain Fix', 'true'],
    ]);
  });

  test('Areas shared alike merge, Areas shared differently are only '
      'named', () {
    final club = places.addArea('Club').id;
    final arrived = arrivedArea(store, 'club');
    final third = arrivedArea(store, 'CLUB');
    final sharedClub = store.share(club);
    final sharedArrived = store.share(arrived);
    expect(sameNames(store), [
      [sharedClub, sharedArrived, '-', 'Club', 'true'],
      [sharedClub, third, '-', 'Club', 'false'],
    ]);
    expect(
      () => places.mergePlace(third, sharedClub),
      throwsA(isA<StateError>()),
    );
    expect(places.areaById(third), isNotNull);
    places.mergePlace(sharedArrived, sharedClub);
    expect(places.areaById(sharedArrived), isNull);
  });

  test('Areas shared with another person, or in another role, are only '
      'named', () {
    final club = store.share(places.addArea('Club').id);
    final other = store.share(arrivedArea(store, 'club'));
    store.invite(club, 'ben-phone', role: AreaRole.member, profile: 'ben');
    expect(store.grantsOf(club)?.grantOf('ben-phone'), isNotNull);
    final named = [club, other, '-', 'Club', 'false'];
    expect(sameNames(store), [named]);
    expect(() => places.mergePlace(other, club), throwsA(isA<StateError>()));
    store.invite(other, 'ben-phone', role: AreaRole.manager, profile: 'ben');
    expect(sameNames(store), [named]);
    expect(() => places.mergePlace(other, club), throwsA(isA<StateError>()));
    store.invite(other, 'ben-phone', role: AreaRole.member, profile: 'ben');
    expect(sameNames(store), [
      [club, other, '-', 'Club', 'true'],
    ]);
  });

  test('a locked Area merges with none;the Topics of a closed one are '
      'not looked at', () {
    final vault = places.addArea('Vault').id;
    final arrived = arrivedArea(store, 'vault');
    final calls = places.addTopic(vault, 'Calls').id;
    final again = arrivedTopic(store, vault, 'calls');
    expect(sameNames(store, locked: {vault}), [
      [vault, arrived, '-', 'Vault', 'false'],
      [calls, again, vault, 'Calls', 'true'],
    ]);
    expect(sameNames(store, closed: {vault}, locked: {vault}), [
      [vault, arrived, '-', 'Vault', 'false'],
    ]);
  });

  test('the Area kept is Hidden from AI when the other was', () {
    final diary = places.addArea('Diary').id;
    final arrived = arrivedArea(store, 'diary');
    final entry = notes.capture('Dear diary', place: arrived).id;
    store.setHiddenFromAi(arrived, true);
    expect(store.isHiddenFromAi(entry), isTrue);
    places.mergePlace(arrived, diary);
    expect(store.isMarkedHiddenFromAi(diary), isTrue);
    expect(store.isHiddenFromAi(entry), isTrue);
  });

  test('places of other names, kinds or Areas are not merged', () {
    final garden = places.addArea('Garden').id;
    final house = places.addArea('House').id;
    final beds = places.addTopic(garden, 'Beds').id;
    final houseBeds = places.addTopic(house, 'Beds').id;
    final gardenTopic = places.addTopic(house, 'Garden').id;
    for (final (from, into) in [
      (house, garden),
      (houseBeds, beds),
      (gardenTopic, garden),
      (garden, garden),
    ]) {
      expect(places.mayMerge(from, into), isFalse, reason: '$from $into');
      expect(() => places.mergePlace(from, into), throwsA(isA<StateError>()));
    }
    expect(
      () => places.mergePlace('area:none', garden),
      throwsA(isA<ArgumentError>()),
    );
    expect(places.areas(), hasLength(2));
  });

  test('a Legacy space merges nothing', () {
    final garden = places.addArea('Garden').id;
    final arrived = arrivedArea(store, 'Garden');
    store.setLocalSetting(Store.legacySpaceKey, 'yes');
    expect(sameNames(store), [
      [garden, arrived, '-', 'Garden', 'false'],
    ]);
    expect(
      () => places.mergePlace(arrived, garden),
      throwsA(isA<StateError>()),
    );
  });

  group('shared with a Member', () {
    late Store ann;
    late Store ben;

    setUp(() {
      final clock = ticking();
      ann = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ann');
      ben = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ben');
    });
    tearDown(() {
      ann.close();
      ben.close();
    });

    test('only a Manager merges, and a Member\'s Note moved stays theirs', () {
      final club = ann.share(Places(ann).addArea('Club').id);
      final arrived = ann.share(arrivedArea(ann, 'club'));
      exchange(ben, ann, inviting: Invite(club, role: AreaRole.member));
      exchange(ben, ann, inviting: Invite(arrived, role: AreaRole.member));
      final his = Notes(ben).capture('Bring chairs', place: arrived).id;
      exchange(ben, ann);

      expect(Places(ben).mayMerge(arrived, club), isFalse);
      expect(sameNames(ben), [
        [club, arrived, '-', 'Club', 'false'],
      ]);
      expect(sameNames(ann), [
        [club, arrived, '-', 'Club', 'true'],
      ]);
      Places(ann).mergePlace(arrived, club);
      exchange(ben, ann);
      expect(ben.current(his, NoteKeys.place), club);
      expect(ben.mayChange(his), isTrue);
      Notes(ben).edit(his, 'Bring six chairs');
      exchange(ben, ann);
      expect(Notes(ann).byId(his)?.text, 'Bring six chairs');
    });
  });
}

/// Writes the Area [name] as [Places.addArea] does, past its check, as
/// it may arrive from elsewhere. Its id.
String arrivedArea(Store store, String name) => store.batch(() {
  final id = 'area:${Store.newId()}';
  store.append(id, PlaceKeys.type, PlaceKeys.typeArea);
  store.append(id, PlaceKeys.name, name);
  return id;
});

/// Writes the Topic [name] into [areaId] past its check, as
/// [arrivedArea] writes an Area. Its id.
String arrivedTopic(Store store, String areaId, String name) => store.batch(() {
  final id = 'topic:${Store.newId()}';
  store.append(id, PlaceKeys.type, PlaceKeys.typeTopic);
  store.append(id, PlaceKeys.area, areaId);
  store.append(id, PlaceKeys.name, name);
  return id;
});
