import 'dart:convert';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show exchange, ticking;

void main() {
  late DateTime Function() clock;
  late Store ann;

  setUp(() {
    clock = ticking();
    ann = device(clock, 'Ann');
  });

  group('"Move a Note to the Trash when its one-time Reminder is done"', () {
    test('off until switched on; the same again writes nothing', () {
      expect(ann.trashesDoneReminder, isFalse);
      ann.trashesDoneReminder = true;
      expect(ann.trashesDoneReminder, isTrue);
      final written = ann.allEntries().length;
      ann.trashesDoneReminder = true;
      expect(ann.allEntries().length, written);
      ann.trashesDoneReminder = false;
      expect(ann.trashesDoneReminder, isFalse);
      expect(
        ann.current(
          PersonSettingKeys.entity,
          PersonSettingKeys.trashDoneReminder,
        ),
        isNull,
      );
    });

    test('a value no app writes reads as off', () {
      ann.append(
        PersonSettingKeys.entity,
        PersonSettingKeys.trashDoneReminder,
        'yes',
      );
      expect(ann.trashesDoneReminder, isFalse);
    });

    test("it travels between one's own Devices", () {
      final desk = device(clock, 'Ann at the desk');
      exchange(desk, ann);
      ann.trashesDoneReminder = true;
      exchange(desk, ann);
      expect(desk.trashesDoneReminder, isTrue);
      desk.trashesDoneReminder = false;
      exchange(desk, ann);
      expect(ann.trashesDoneReminder, isFalse);
    });
  });

  group('how dates are written (obf-1328)', () {
    test('as the region until chosen; the same again writes nothing', () {
      expect(ann.dateStyle, DateStyle.region);
      ann.dateStyle = DateStyle.yearMonthDay;
      expect(ann.dateStyle, DateStyle.yearMonthDay);
      expect(
        ann.current(PersonSettingKeys.entity, PersonSettingKeys.dateStyle),
        'ymd',
      );
      final written = ann.allEntries().length;
      ann.dateStyle = DateStyle.yearMonthDay;
      expect(ann.allEntries().length, written);
      ann.dateStyle = DateStyle.region;
      expect(
        ann.current(PersonSettingKeys.entity, PersonSettingKeys.dateStyle),
        isNull,
      );
    });

    test('a value no app writes reads as the region', () {
      ann.append(PersonSettingKeys.entity, PersonSettingKeys.dateStyle, 'dym');
      expect(ann.dateStyle, DateStyle.region);
    });

    test('the day first with slashes is kept apart from the one with dots', () {
      // 15/12/2026 (obf-1377) is a value of its own; "dmy" stays the dots.
      ann.dateStyle = DateStyle.dayMonthYearSlashed;
      expect(ann.dateStyle, DateStyle.dayMonthYearSlashed);
      expect(
        ann.current(PersonSettingKeys.entity, PersonSettingKeys.dateStyle),
        'd/m/y',
      );
      final written = ann.allEntries().length;
      ann.dateStyle = DateStyle.dayMonthYearSlashed;
      expect(ann.allEntries().length, written);
      ann.dateStyle = DateStyle.dayMonthYear;
      expect(
        ann.current(PersonSettingKeys.entity, PersonSettingKeys.dateStyle),
        'dmy',
      );
      for (final odd in ['dmy/', 'D/M/Y', 'd/m/y ', 'd.m.y']) {
        ann.append(PersonSettingKeys.entity, PersonSettingKeys.dateStyle, odd);
        expect(ann.dateStyle, DateStyle.region, reason: odd);
      }
      expect(DateStyle.values, hasLength(5));
    });

    test('"As the language" written before reads as the region', () {
      // It was written as null, the default then; a choice made before
      // stays (obf-1377).
      ann.append(PersonSettingKeys.entity, PersonSettingKeys.dateStyle, 'mdy');
      expect(ann.dateStyle, DateStyle.monthDayYear);
      ann.append(PersonSettingKeys.entity, PersonSettingKeys.dateStyle, null);
      expect(ann.dateStyle, DateStyle.region);
      ann.append(
        PersonSettingKeys.entity,
        PersonSettingKeys.dateStyle,
        'language',
      );
      expect(ann.dateStyle, DateStyle.region);
    });

    test("each region's date style, as CLDR has it", () {
      for (final region in ['US', 'PH', 'PR', 'GU', 'PA']) {
        expect(
          dateStyleOfRegion(region),
          DateStyle.monthDayYear,
          reason: region,
        );
      }
      for (final region in [
        'CA',
        'CN',
        'JP',
        'KR',
        'TW',
        'HU',
        'LT',
        'SE',
        'ZA',
      ]) {
        expect(
          dateStyleOfRegion(region),
          DateStyle.yearMonthDay,
          reason: region,
        );
      }
      for (final region in [
        'DE',
        'AT',
        'CH',
        'NO',
        'DK',
        'FI',
        'PL',
        'RU',
        'UA',
        'TR',
      ]) {
        expect(
          dateStyleOfRegion(region),
          DateStyle.dayMonthYear,
          reason: region,
        );
      }
      // Day first with slashes (obf-1377), Arabic's too.
      for (final region in [
        'GB',
        'FR',
        'IN',
        'AU',
        'BR',
        'IE',
        'ES',
        'IT',
        'PT',
        'MX',
        'AR',
        'NZ',
        'BE',
        'LU',
        'GR',
        'CY',
        'SG',
        'HK',
        'TH',
        'VN',
        'EG',
        'SA',
        'AE',
        'BZ',
        'FM',
        'HT',
        'PY',
      ]) {
        expect(
          dateStyleOfRegion(region),
          DateStyle.dayMonthYearSlashed,
          reason: region,
        );
      }
      // Day first with dashes, CLDR at odds there, or a code of no country
      // today: the language decides.
      for (final region in [
        'NL',
        'CL',
        'LK',
        'MT',
        'ET',
        'BI',
        'IQ',
        'MA',
        'DZ',
        'ML',
        'BF',
        'UK',
        'ZR',
        'ZZ',
      ]) {
        expect(dateStyleOfRegion(region), isNull, reason: region);
      }
      // In any case; no region, or none of two letters, leaves it open.
      expect(dateStyleOfRegion('de'), DateStyle.dayMonthYear);
      expect(dateStyleOfRegion('Us'), DateStyle.monthDayYear);
      expect(dateStyleOfRegion('gB'), DateStyle.dayMonthYearSlashed);
      for (final region in [null, '', 'D', 'DEU', '419', 'D1', 'ÜS']) {
        expect(dateStyleOfRegion(region), isNull, reason: region);
      }
    });

    test("it travels between one's own Devices", () {
      final desk = device(clock, 'Ann at the desk');
      exchange(desk, ann);
      ann.dateStyle = DateStyle.dayMonthYear;
      exchange(desk, ann);
      expect(desk.dateStyle, DateStyle.dayMonthYear);
    });
  });

  group('the first day of the week (obf-1376)', () {
    test('as the region until chosen; the same again writes nothing', () {
      expect(ann.firstDay, FirstDay.region);
      ann.firstDay = FirstDay.saturday;
      expect(ann.firstDay, FirstDay.saturday);
      expect(
        ann.current(PersonSettingKeys.entity, PersonSettingKeys.firstDay),
        'saturday',
      );
      final written = ann.allEntries().length;
      ann.firstDay = FirstDay.saturday;
      expect(ann.allEntries().length, written);
      ann.firstDay = FirstDay.region;
      expect(
        ann.current(PersonSettingKeys.entity, PersonSettingKeys.firstDay),
        isNull,
      );
    });

    test('a value no app writes reads as the region', () {
      ann.append(PersonSettingKeys.entity, PersonSettingKeys.firstDay, 'Mon');
      expect(ann.firstDay, FirstDay.region);
    });

    test("it travels between one's own Devices", () {
      final desk = device(clock, 'Ann at the desk');
      exchange(desk, ann);
      ann.firstDay = FirstDay.sunday;
      exchange(desk, ann);
      expect(desk.firstDay, FirstDay.sunday);
    });

    test('the week starts as chosen, else as the region, else unknown', () {
      expect(ann.weekStart('DE'), DateTime.monday);
      expect(ann.weekStart('us'), DateTime.sunday);
      expect(ann.weekStart(null), isNull);
      ann.firstDay = FirstDay.saturday;
      expect(ann.weekStart('DE'), DateTime.saturday);
      expect(ann.weekStart(null), DateTime.saturday);
      ann.firstDay = FirstDay.monday;
      expect(ann.weekStart('US'), DateTime.monday);
    });

    test("each region's first day, as CLDR's week data has it", () {
      for (final region in ['US', 'CA', 'JP', 'BR', 'MX', 'IL', 'IN', 'ZA']) {
        expect(firstDayOfRegion(region), DateTime.sunday, reason: region);
      }
      for (final region in ['AE', 'EG', 'IR', 'QA']) {
        expect(firstDayOfRegion(region), DateTime.saturday, reason: region);
      }
      for (final region in ['DE', 'GB', 'AU', 'FR', 'NZ', 'CH', 'ZZ']) {
        expect(firstDayOfRegion(region), DateTime.monday, reason: region);
      }
      // In any case; no region, or none of two letters, leaves it open.
      expect(firstDayOfRegion('us'), DateTime.sunday);
      expect(firstDayOfRegion('Eg'), DateTime.saturday);
      for (final region in [null, '', 'U', 'USA', '419', 'U1', 'ÜS']) {
        expect(firstDayOfRegion(region), isNull, reason: region);
      }
    });
  });

  group('Simple or Advanced', () {
    test('Advanced until Simple is chosen; the same again writes nothing', () {
      expect(ann.advanced, isTrue);
      ann.advanced = false;
      expect(ann.advanced, isFalse);
      expect(
        ann.current(PersonSettingKeys.entity, PersonSettingKeys.features),
        PersonSettingKeys.simple,
      );
      final written = ann.allEntries().length;
      ann.advanced = false;
      expect(ann.allEntries().length, written);
      ann.advanced = true;
      expect(ann.advanced, isTrue);
      expect(
        ann.current(PersonSettingKeys.entity, PersonSettingKeys.features),
        PersonSettingKeys.advanced,
      );
    });

    test('Advanced chosen while none was stored is written', () {
      final written = ann.allEntries().length;
      ann.advanced = true;
      expect(ann.allEntries().length, written + 1);
      ann.advanced = true;
      expect(ann.allEntries().length, written + 1);
    });

    test('a value no app writes reads as Advanced', () {
      ann.append(PersonSettingKeys.entity, PersonSettingKeys.features, 'easy');
      expect(ann.advanced, isTrue);
    });

    test("it travels between one's own Devices", () {
      final desk = device(clock, 'Ann at the desk');
      exchange(desk, ann);
      ann.advanced = false;
      exchange(desk, ann);
      expect(desk.advanced, isFalse);
      desk.advanced = true;
      exchange(desk, ann);
      expect(ann.advanced, isTrue);
    });
  });

  group("the person's own order of the Areas", () {
    late Places places;
    List<String> names(Store store) => [
      for (final area in store.areasInOrder()) area.name,
    ];
    String id(String name) =>
        places.areas().firstWhere((a) => a.name == name).id;
    void order(Store store, Object? value, {DateTime? date}) => store.append(
      PersonSettingKeys.entity,
      PersonSettingKeys.areaOrder,
      value is String ? value : jsonEncode(value),
      date: date,
    );

    setUp(() {
      places = Places(ann);
      for (final name in ['Work', 'Home', 'Car']) {
        places.addArea(name);
      }
    });

    test('by name until moved; the same place again writes nothing', () {
      expect(names(ann), ['Car', 'Home', 'Work']);
      ann.moveArea(id('Work'), 0);
      expect(names(ann), ['Work', 'Car', 'Home']);
      expect(
        jsonDecode(
          ann.current(PersonSettingKeys.entity, PersonSettingKeys.areaOrder) ??
              'null',
        ),
        [id('Work'), id('Car'), id('Home')],
      );
      final written = ann.allEntries().length;
      ann.moveArea(id('Work'), 0);
      ann.setAreaOrder([id('Work'), id('Car')]);
      expect(ann.allEntries().length, written);
      ann.moveArea(id('Car'), 99);
      expect(names(ann), ['Work', 'Home', 'Car']);
      ann.moveArea(id('Car'), -1);
      expect(names(ann), ['Car', 'Work', 'Home']);
      expect(places.areas().map((a) => a.name), ['Car', 'Home', 'Work']);
    });

    test('nothing is stored while the order stays by name', () {
      ann.moveArea(id('Car'), 0);
      ann.setAreaOrder([id('Car'), id('Home')]);
      expect(ann.loggedHistory(PersonSettingKeys.entity), isEmpty);
    });

    test('new Areas go to the end, those missing from the order by name', () {
      ann.moveArea(id('Work'), 0);
      places.addArea('Garden');
      expect(names(ann), ['Work', 'Car', 'Home', 'Garden']);
      places.addArea('Attic');
      expect(names(ann), ['Work', 'Car', 'Home', 'Attic', 'Garden']);
      ann.moveArea(id('Attic'), 1);
      places.deleteArea(id('Car'), NotesGo.unsorted);
      expect(names(ann), ['Work', 'Attic', 'Home', 'Garden']);
    });

    test('the Areas left out of a new order keep the order they had', () {
      ann.moveArea(id('Work'), 0);
      ann.setAreaOrder([id('Home'), 'area:gone', id('Home')]);
      expect(names(ann), ['Home', 'Work', 'Car']);
    });

    test('moving what is no Area is refused', () {
      expect(() => ann.moveArea('area:gone', 0), throwsArgumentError);
      final topic = places.addTopic(id('Home'), 'Garden');
      expect(() => ann.moveArea(topic.id, 0), throwsArgumentError);
      expect(ann.loggedHistory(PersonSettingKeys.entity), isEmpty);
    });

    test('ids that are no Area, repeats and other values are skipped', () {
      final topic = places.addTopic(id('Home'), 'Garden').id;
      order(ann, [id('Work'), 'area:gone', topic, 7, null, id('Work')]);
      expect(names(ann), ['Work', 'Car', 'Home']);
      for (final value in ['not json', '{"a":1}', '"area:x"', '', 'null']) {
        order(ann, value);
        expect(names(ann), ['Car', 'Home', 'Work'], reason: value);
      }
    });

    test('an order dated back loses to the newer one', () {
      ann.moveArea(id('Work'), 0);
      order(ann, [id('Home')], date: DateTime.utc(2020));
      expect(names(ann), ['Work', 'Car', 'Home']);
    });

    test("it travels between one's own Devices", () {
      final desk = device(clock, 'Ann at the desk');
      exchange(desk, ann);
      ann.moveArea(id('Work'), 0);
      exchange(desk, ann);
      expect(names(desk), ['Work', 'Car', 'Home']);
      desk.moveArea(id('Home'), 0);
      exchange(desk, ann);
      expect(names(ann), ['Home', 'Work', 'Car']);
    });

    test('a starter Area keeps its place when it is shared', () {
      places.plantStarterSet({'household'});
      final car = places.areas().firstWhere((a) => a.starter == 'household');
      ann.moveArea(car.id, 0);
      final before = names(ann);
      final shared = ann.share(car.id);
      expect(shared, isNot(car.id));
      expect(names(ann), before);
      expect(ann.areasInOrder().first.id, shared);
    });
  });

  group('the order of the Areas by the name the app shows', () {
    // The starter Areas as a German phone shows them.
    const german = {
      'household': 'Haushalt',
      'work': 'Arbeit',
      'car': 'Auto',
      'health': 'Gesundheit',
    };
    String de(Area area) => german[area.starter] ?? area.name;
    late Places places;
    List<String> shown(Store store) => [
      for (final area in store.areasInOrder(shown: de)) de(area),
    ];
    String id(String slug) => Places.starterId(PlaceKeys.typeArea, slug);

    setUp(() {
      places = Places(ann)..plantStarterSet(german.keys.toSet());
    });

    test('until moved, by the name shown, in lower case', () {
      expect(shown(ann), ['Arbeit', 'Auto', 'Gesundheit', 'Haushalt']);
      expect(
        [for (final a in ann.areasInOrder()) a.name],
        ['Car', 'Health', 'Household', 'Work'],
      );
      places.addArea('bike');
      places.addArea('Zoo');
      expect(shown(ann), [
        'Arbeit',
        'Auto',
        'bike',
        'Gesundheit',
        'Haushalt',
        'Zoo',
      ]);
      expect(
        [for (final a in ann.areasInOrder()) a.name],
        ['bike', 'Car', 'Health', 'Household', 'Work', 'Zoo'],
      );
    });

    test('a move counts its place in the order shown', () {
      final written = ann.allEntries().length;
      ann.moveArea(id('work'), 0, shown: de);
      ann.setAreaOrder([id('work'), id('car')], shown: de);
      expect(ann.allEntries().length, written);
      ann.moveArea(id('household'), 1, shown: de);
      expect(shown(ann), ['Arbeit', 'Haushalt', 'Auto', 'Gesundheit']);
      expect(
        jsonDecode(
          ann.current(PersonSettingKeys.entity, PersonSettingKeys.areaOrder) ??
              'null',
        ),
        [id('work'), id('household'), id('car'), id('health')],
      );
    });

    test('the Areas left out of a new order keep the order shown', () {
      ann.setAreaOrder([id('health')], shown: de);
      expect(shown(ann), ['Gesundheit', 'Arbeit', 'Auto', 'Haushalt']);
    });

    test('those missing from the order by the name shown', () {
      ann.moveArea(id('health'), 0, shown: de);
      places.addArea('Zoo');
      places.addArea('Bike');
      places.addArea('apple');
      expect(shown(ann).skip(4), ['apple', 'Bike', 'Zoo']);
    });

    test('sharing a starter Area leaves those missing from the order '
        'by name', () {
      ann.moveArea(id('health'), 0, shown: de);
      places.addArea('Banana');
      places.addArea('apple');
      final shared = ann.share(id('car'));
      expect(shared, isNot(id('car')));
      expect(ann.areasInOrder(shown: de)[2].id, shared);
      places.addArea('avocado');
      expect(shown(ann), [
        'Gesundheit',
        'Arbeit',
        'Auto',
        'Haushalt',
        'apple',
        'avocado',
        'Banana',
      ]);
    });
  });

  group('in a Shared Area', () {
    late Store ben;
    late String area;

    setUp(() {
      ben = device(clock, 'Ben');
      area = ann.share(Places(ann).addArea('Household').id);
      exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
    });

    test('it never reaches another person', () {
      ann.trashesDoneReminder = true;
      Notes(ann).capture('Milk', place: area);
      exchange(ben, ann);
      expect(ben.loggedHistory(PersonSettingKeys.entity), isEmpty);
      expect(ben.trashesDoneReminder, isFalse);
    });

    test('Simple never reaches another person', () {
      ann.advanced = false;
      Notes(ann).capture('Milk', place: area);
      exchange(ben, ann);
      expect(ben.loggedHistory(PersonSettingKeys.entity), isEmpty);
      expect(ben.advanced, isTrue);
    });

    test("Simple another person's Device wrote counts for nothing", () {
      exchange(ben, ann);
      final forged = ben.append(
        PersonSettingKeys.entity,
        PersonSettingKeys.features,
        PersonSettingKeys.simple,
      );
      ann.applyEntries([forged], verifiedDevice: ben.deviceId);
      expect(ann.advanced, isTrue);
    });

    test("a first day another person's Device wrote counts for nothing", () {
      exchange(ben, ann);
      final forged = ben.append(
        PersonSettingKeys.entity,
        PersonSettingKeys.firstDay,
        FirstDay.saturday.wire,
      );
      ann.applyEntries([forged], verifiedDevice: ben.deviceId);
      expect(ann.allEntries().map((e) => e.id), contains(forged.id));
      expect(ann.firstDay, FirstDay.region);
      expect(ann.weekStart('DE'), DateTime.monday);
    });

    test("what another person's Device wrote counts for nothing", () {
      exchange(ben, ann);
      // As a modified app would: Ben slips the setting into Ann's log.
      final forged = ben.append(
        PersonSettingKeys.entity,
        PersonSettingKeys.trashDoneReminder,
        PersonSettingKeys.on,
      );
      ann.applyEntries([forged], verifiedDevice: ben.deviceId);
      expect(ann.allEntries().map((e) => e.id), contains(forged.id));
      expect(ann.trashesDoneReminder, isFalse);
    });

    test("the order of the Areas never reaches another person", () {
      final attic = Places(ann).addArea('Attic').id;
      ann.moveArea(attic, 99);
      exchange(ben, ann);
      expect(ben.loggedHistory(PersonSettingKeys.entity), isEmpty);
      final bens = Places(ben).addArea('Bike').id;
      expect([for (final a in ben.areasInOrder()) a.id], [bens, area]);
      ben.moveArea(bens, 99);
      exchange(ben, ann);
      expect([for (final a in ben.areasInOrder()) a.id], [area, bens]);
      expect([for (final a in ann.areasInOrder()) a.id], [area, attic]);
    });

    test("an order another person's Device wrote counts for nothing", () {
      final attic = Places(ann).addArea('Attic').id;
      exchange(ben, ann);
      final forged = ben.append(
        PersonSettingKeys.entity,
        PersonSettingKeys.areaOrder,
        jsonEncode([area, attic]),
      );
      ann.applyEntries([forged], verifiedDevice: ben.deviceId);
      expect(ann.allEntries().map((e) => e.id), contains(forged.id));
      expect([for (final a in ann.areasInOrder()) a.id], [attic, area]);
    });

    test("a Member's Done moves nothing of another person's Note", () {
      final dentist = Notes(ann).capture('Dentist', place: area);
      final reminder = Routines(ann)
          .spawn(dentist.id, Schedule(start: Day.today(clock(), (utc) => utc)));
      exchange(ben, ann);
      ben.trashesDoneReminder = true;
      final occurrence = reminder.schedule.on(reminder.schedule.start).single;
      expect(Routines(ben).checkOff(reminder.id, occurrence), isFalse);
      expect(Notes(ben).byId(dentist.id)?.isTrashed, isFalse);
      expect(Routines(ben).byId(reminder.id)?.doneAt(occurrence), isNotNull);
    });
  });
}
