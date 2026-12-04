import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show exchange, ticking;

void main() {
  late DateTime Function() clock;
  late Store ann;
  late Store annDesk;
  late Store ben;
  late Places places;
  late Notes notes;

  setUp(() {
    clock = ticking();
    ann = device(clock, 'Ann');
    annDesk = device(clock, 'Ann at the desk');
    ben = device(clock, 'Ben');
    places = Places(ann);
    notes = Notes(ann);
  });

  /// What the place Favourites of [store] shows, as ids by group.
  Map<String, List<String>> shown(
    Store store, {
    Set<String> closed = const {},
  }) {
    final (:areas, :topics, :notes) = store.favourites(closed: closed);
    return {
      'areas': [for (final a in areas) a.id],
      'topics': [for (final t in topics) t.id],
      'notes': [for (final n in notes) n.id],
    };
  }

  List<Entry> stars(Store store) => [
    for (final e in store.allEntries())
      if (e.entity.startsWith(StarKeys.prefix)) e,
  ];

  group('the star', () {
    test('set and taken off; the same again writes nothing', () {
      final note = notes.capture('Passport number').id;
      expect(ann.isStarred(note), isFalse);
      ann.setStarred(note, true);
      expect(ann.isStarred(note), isTrue);
      expect(ann.starredIds(), {note});
      final written = ann.allEntries().length;
      ann.setStarred(note, true);
      expect(ann.allEntries(), hasLength(written));
      ann.setStarred(note, false);
      expect(ann.isStarred(note), isFalse);
      expect(ann.current(StarKeys.of(note), StarKeys.starred), isNull);
      ann.setStarred(note, false);
      expect(ann.allEntries(), hasLength(written + 1));
    });

    test('a value no app writes is no star', () {
      final note = notes.capture('Passport number').id;
      ann.append(StarKeys.of(note), StarKeys.starred, 'yes');
      expect(ann.isStarred(note), isFalse);
      expect(ann.starredIds(), isEmpty);
    });

    test('on an Area, a Topic or a Note in the lists; taken off always', () {
      final home = places.addArea('Home').id;
      final kitchen = places.addTopic(home, 'Kitchen').id;
      final old = notes.capture('Old').id;
      for (final id in [home, kitchen, old]) {
        expect(ann.mayStar(id), isTrue, reason: id);
        ann.setStarred(id, true);
      }
      notes.trash(old);
      expect(ann.mayStar(old), isFalse);
      expect(ann.isStarred(old), isTrue);
      ann.setStarred(old, false);
      expect(ann.isStarred(old), isFalse);
      expect(() => ann.setStarred(old, true), throwsArgumentError);
      final kept = notes.capture('Kept').id;
      final merged = notes.capture('Merged').id;
      notes.merge(merged, kept);
      expect(() => ann.setStarred(merged, true), throwsArgumentError);
      for (final id in ['note:gone', 'area:gone', 'section:x', 'x']) {
        expect(ann.mayStar(id), isFalse, reason: id);
        expect(() => ann.setStarred(id, true), throwsArgumentError);
      }
    });

    test("it travels between one's own Devices", () {
      exchange(annDesk, ann);
      final note = notes.capture('Passport number').id;
      ann.setStarred(note, true);
      exchange(annDesk, ann);
      expect(annDesk.isStarred(note), isTrue);
      annDesk.setStarred(note, false);
      exchange(annDesk, ann);
      expect(ann.isStarred(note), isFalse);
      expect(shown(ann)['notes'], isEmpty);
    });

    test('it is hidden from the AI with what it stars', () {
      final health = places.addArea('Health').id;
      final back = places.addTopic(health, 'Back').id;
      final diary = notes.capture('Diary').id;
      for (final id in [health, back, diary]) {
        ann.setStarred(id, true);
      }
      ann.setHiddenFromAi(health, true);
      ann.setHiddenFromAi(diary, true);
      expect(ann.hiddenFromAiBy(StarKeys.of(health)), [health]);
      expect(ann.hiddenFromAiBy(StarKeys.of(back)), [health]);
      expect(ann.hiddenFromAiBy(StarKeys.of(diary)), [diary]);
      expect(ann.forAi(() => ann.entitiesWithPrefix(StarKeys.prefix)), isEmpty);
    });
  });

  group('the place Favourites', () {
    test('shows only what is starred, each group in its order', () {
      final work = places.addArea('Work').id;
      final home = places.addArea('Home').id;
      final car = places.addArea('Car').id;
      final kitchen = places.addTopic(home, 'Kitchen').id;
      final attic = places.addTopic(home, 'Attic').id;
      final desk = places.addTopic(work, 'Desk').id;
      places.addTopic(work, 'Archive');
      final first = notes.capture('First', place: kitchen).id;
      notes.capture('Not starred');
      final second = notes.capture('Second').id;
      final third = notes.capture('Third', place: work).id;
      for (final id in [
        car,
        home,
        kitchen,
        attic,
        desk,
        first,
        second,
        third,
      ]) {
        ann.setStarred(id, true);
      }
      expect(shown(ann)['areas'], [car, home]);
      // By the name the app shows while the person set no order.
      expect(
        ann
            .favourites(shown: (a) => a.id == car ? 'Zebra' : a.name)
            .areas
            .map((a) => a.id),
        [home, car],
      );
      ann.moveArea(home, 0);
      expect(shown(ann), {
        // The person's own order: Home first, then Car and Work.
        'areas': [home, car],
        // By their Areas' order, then by name.
        'topics': [attic, kitchen, desk],
        // Newest capture first.
        'notes': [third, second, first],
      });
    });

    test('leaves out what is in the trash, merged or gone', () {
      final home = places.addArea('Home').id;
      final kitchen = places.addTopic(home, 'Kitchen').id;
      final garden = places.addArea('Garden').id;
      final shed = places.addTopic(garden, 'Shed').id;
      final trashed = notes.capture('Trashed').id;
      final merged = notes.capture('Merged').id;
      final kept = notes.capture('Kept', place: kitchen).id;
      final inShed = notes.capture('In the shed', place: shed).id;
      for (final id in [home, kitchen, garden, shed, trashed, merged, kept]) {
        ann.setStarred(id, true);
      }
      ann.setStarred(inShed, true);
      notes.trash(trashed);
      notes.merge(merged, kept);
      places.deleteArea(garden, NotesGo.unsorted);
      places.deleteTopic(kitchen, NotesGo.area);
      expect(shown(ann), {
        'areas': [home],
        'topics': <String>[],
        'notes': [inShed, kept],
      });
      // Back from the trash, it shows again.
      notes.restore(trashed);
      expect(shown(ann)['notes'], [inShed, kept, trashed]);
    });

    test("a closed Area keeps its star, its Topics and Notes do not show", () {
      final health = places.addArea('Health').id;
      final back = places.addTopic(health, 'Back').id;
      final home = places.addArea('Home').id;
      final physio = notes.capture('Physio', place: back).id;
      final doctor = notes.capture('Doctor', place: health).id;
      final recipe = notes.capture('Recipe', place: home).id;
      final loose = notes.capture('Loose').id;
      for (final id in [health, back, home, physio, doctor, recipe, loose]) {
        ann.setStarred(id, true);
      }
      expect(shown(ann, closed: {health}), {
        'areas': [health, home],
        'topics': <String>[],
        'notes': [loose, recipe],
      });
      expect(shown(ann)['notes'], [loose, recipe, doctor, physio]);
    });

    test('reads only the stars, however many Notes there are', () {
      final home = places.addArea('Home').id;
      for (final id in [
        home,
        notes.capture('One', place: home).id,
        notes.capture('Two').id,
      ]) {
        ann.setStarred(id, true);
      }
      int reads() {
        final before = ann.historyReads + ann.loggedReads;
        ann.favourites();
        return ann.historyReads + ann.loggedReads - before;
      }

      final few = reads();
      for (var i = 0; i < 40; i++) {
        notes.capture('More $i', place: i.isEven ? home : null);
      }
      expect(reads(), few);
    });

    test('reading writes nothing', () {
      ann.setStarred(notes.capture('One').id, true);
      final count = ann.allEntries().length;
      ann.favourites();
      expect(ann.allEntries(), hasLength(count));
    });

    test('a starter Area shared under a new id keeps its stars', () {
      places.plantStarterSet({'household', 'kitchen', 'garden'});
      final household = Places.starterId(PlaceKeys.typeArea, 'household');
      final kitchen = Places.starterId(PlaceKeys.typeTopic, 'kitchen');
      ann.setStarred(household, true);
      ann.setStarred(kitchen, true);
      final shared = ann.share(household);
      expect(shared, isNot(household));
      final topics = places.topics(shared);
      final moved = topics.firstWhere((t) => t.starter == 'kitchen').id;
      final unstarred = topics.firstWhere((t) => t.starter == 'garden').id;
      expect(shown(ann), {
        'areas': [shared],
        'topics': [moved],
        'notes': <String>[],
      });
      expect(ann.isStarred(unstarred), isFalse);
    });
  });

  group('in a Shared Area', () {
    late String area;

    setUp(() {
      exchange(annDesk, ann);
      area = ann.share(places.addArea('Household').id);
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
      exchange(annDesk, ann);
    });

    test(
      'each person stars for themselves, and it never reaches the other',
      () {
        final milk = notes.capture('Milk', place: area).id;
        final eggs = notes.capture('Eggs', place: area).id;
        exchange(ben, ann);
        // Ben, a Member, may star what he did not write.
        ben.setStarred(milk, true);
        ben.setStarred(area, true);
        ann.setStarred(eggs, true);
        final joined = exchange(ben, ann);
        final hosted = exchange(ann, ben);
        for (final wire in [
          joined.request,
          joined.answer,
          hosted.request,
          hosted.answer,
        ]) {
          expect(jsonEncode(wire), isNot(contains(StarKeys.prefix)));
        }
        expect(shown(ann), {
          'areas': <String>[],
          'topics': <String>[],
          'notes': [eggs],
        });
        expect(shown(ben), {
          'areas': [area],
          'topics': <String>[],
          'notes': [milk],
        });
        expect(stars(ann).map((e) => e.device).toSet(), {ann.deviceId});
        expect(stars(ben).map((e) => e.device).toSet(), {ben.deviceId});
        exchange(annDesk, ann);
        expect(shown(annDesk)['notes'], [eggs]);
      },
    );

    test("a star another person's Device wrote counts for nothing", () {
      final milk = notes.capture('Milk', place: area).id;
      final eggs = notes.capture('Eggs', place: area).id;
      final bread = notes.capture('Bread', place: area).id;
      ann.setStarred(eggs, true);
      // Her own other Device's star counts.
      exchange(annDesk, ann);
      annDesk.setStarred(bread, true);
      exchange(annDesk, ann);
      exchange(ben, ann);
      // As a modified app would: Ben stars one of Ann's Notes and takes
      // her star off another, both later than anything she wrote.
      final forged = [
        ben.append(StarKeys.of(milk), StarKeys.starred, StarKeys.on),
        ben.append(StarKeys.of(eggs), StarKeys.starred, null),
      ];
      ann.applyEntries(forged, verifiedDevice: ben.deviceId);
      expect(
        ann.allEntries().map((e) => e.id),
        containsAll(forged.map((e) => e.id)),
      );
      expect(ann.logged(StarKeys.of(eggs), StarKeys.starred), isNull);
      expect(ann.isStarred(milk), isFalse);
      expect(ann.isStarred(eggs), isTrue);
      expect(ann.starredIds(), {bread, eggs});
      expect(shown(ann)['notes'], [bread, eggs]);
    });
  });
}
