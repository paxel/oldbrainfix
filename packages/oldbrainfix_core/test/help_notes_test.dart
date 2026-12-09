import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show exchange, ticking;

/// The texts as an English Device writes them.
final english = HelpTexts(
  areaName: 'Old Brain Fix',
  whatsNewTitle: (v) => "What's new in $v",
  whatsNewGuide: 'In the guide',
);

/// The same as a German one writes them.
final german = HelpTexts(
  areaName: 'Old Brain Fix',
  whatsNewTitle: (v) => 'Neu in $v',
  whatsNewGuide: 'In der Anleitung',
);

/// Out of order, as a map may hold them.
const bundle = {
  '0.5.0': {'en': 'Added\n• More.', 'de': 'Neu\n• Mehr.'},
  '0.4.0': {'en': 'Added\n• Help Notes.', 'de': 'Neu\n• Hilfe-Notizen.'},
  '0.4.1': {'en': 'Fixed\n• A thing.'},
};

void main() {
  late DateTime Function() clock;
  late Store ann;

  setUp(() {
    clock = ticking();
    ann = device(clock, 'Ann');
  });

  List<String> make(
    Store store, {
    String version = '0.4.0',
    bool fresh = true,
    String language = 'en',
    Map<String, Map<String, String>> whatsNew = bundle,
  }) => HelpNotes(store).makeDue(
    version: version,
    fresh: fresh,
    language: language,
    texts: language == 'de' ? german : english,
    whatsNew: whatsNew,
  );

  String person(Store store) => store.ownProfile!.id;

  /// A Device of Ann's that holds what [from] holds, her Profile included.
  Store ownDevice(Store from) {
    final desk = Store.inMemory(clock: clock);
    addTearDown(desk.close);
    takeFrom(desk, from);
    desk.takeOwnProfile(from.ownProfileJson, from: from.signingKey.publicKey);
    return desk;
  }

  group('a fresh install', () {
    test('makes nothing and records the version', () {
      final written = ann.allEntries().length;
      expect(make(ann), isEmpty);
      expect(ann.allEntries().length, written);
      expect(ann.localSetting(HelpNotes.versionSetting), '0.4.0');
      // No Area without a Note to go into it.
      expect(Places(ann).areaById(HelpNotes.areaId(person(ann))), isNull);
    });

    test('the same start again writes nothing', () {
      make(ann);
      final written = ann.allEntries().length;
      expect(make(ann), isEmpty);
      expect(ann.allEntries().length, written);
    });

    test('nothing is made before the own Profile exists', () {
      final bare = Store.inMemory(clock: clock);
      addTearDown(bare.close);
      expect(make(bare, fresh: false), isEmpty);
      expect(bare.allEntries(), isEmpty);
      expect(bare.localSetting(HelpNotes.versionSetting), isNull);
    });
  });

  group('Quick start and What the icons mean', () {
    // Spotlights explain the screens instead (obf-1043, ADR 0055).
    test('are made by no start: neither a fresh one, an update nor one '
        'that recorded no version', () {
      final p = person(ann);
      final made = [...make(ann), ...make(ann, version: '0.4.1', fresh: false)];
      ann.removeLocalSetting(HelpNotes.versionSetting);
      made.addAll(make(ann, version: '0.5.0', fresh: false));
      expect(made, [
        HelpNotes.whatsNewId(p, '0.4.1'),
        HelpNotes.whatsNewId(p, '0.4.0'),
        HelpNotes.whatsNewId(p, '0.5.0'),
      ]);
      for (final id in [HelpNotes.quickStartId(p), HelpNotes.iconsId(p)]) {
        expect(ann.loggedHistory(id), isEmpty, reason: id);
      }
      expect(Checklists(ann).agendaRows(), isEmpty);
    });

    test('made before, stay as they are', () {
      final p = person(ann);
      // As 0.6.1 made them, in short.
      for (final id in [HelpNotes.quickStartId(p), HelpNotes.iconsId(p)]) {
        ann.append(id, NoteKeys.type, NoteKeys.typeNote);
        ann.append(id, NoteKeys.place, HelpNotes.areaId(p));
      }
      final before = [
        for (final id in [HelpNotes.quickStartId(p), HelpNotes.iconsId(p)])
          ann.loggedHistory(id).length,
      ];
      expect(make(ann, version: '0.4.0', fresh: false), [
        HelpNotes.whatsNewId(p, '0.4.0'),
      ]);
      expect([
        for (final id in [HelpNotes.quickStartId(p), HelpNotes.iconsId(p)])
          ann.loggedHistory(id).length,
      ], before);
    });
  });

  group('an update', () {
    test('from a Device that recorded nothing makes every What\'s new after '
        '0.3.1, oldest first, into their own Area', () {
      final p = person(ann);
      final made = make(ann, version: '0.4.1', fresh: false);
      expect(made, [
        HelpNotes.whatsNewId(p, '0.4.0'),
        HelpNotes.whatsNewId(p, '0.4.1'),
      ]);
      final note = Notes(ann).byId(HelpNotes.whatsNewId(p, '0.4.0'))!;
      expect(note.text, "What's new in 0.4.0\n\nAdded\n• Help Notes.");
      expect(note.textFormat, TextFormats.plain);
      final at = [for (final id in made) Notes(ann).byId(id)!.captured];
      expect(at, [...at]..sort());
      final area = Places(ann).areaById(HelpNotes.areaId(p))!;
      expect(area.name, 'Old Brain Fix');
      expect(area.colour, HelpNotes.areaColour);
      expect(area.icon, 'brain');
      expect(areaIcons, contains(area.icon));
      final notes = Notes(ann).inside(area.id);
      expect(notes, hasLength(2));
      for (final note in notes) {
        expect(note.nudge, isNull);
        expect(note.place, area.id);
      }
      expect(Notes(ann).unsorted(), isEmpty);
    });

    test('makes the What\'s new of the versions passed since the last one '
        'only', () {
      final p = person(ann);
      make(ann);
      expect(make(ann, version: '0.5.0', fresh: false), [
        HelpNotes.whatsNewId(p, '0.4.1'),
        HelpNotes.whatsNewId(p, '0.5.0'),
      ]);
      expect(ann.localSetting(HelpNotes.versionSetting), '0.5.0');
    });

    test('a version without Play notes makes no What\'s new', () {
      make(ann);
      expect(make(ann, version: '0.4.2', fresh: false), [
        HelpNotes.whatsNewId(person(ann), '0.4.1'),
      ]);
    });

    test('a build without its What\'s new records the newest bundled '
        'version, so a later build of it makes its What\'s new '
        '(obf-1213)', () {
      final p = person(ann);
      make(ann);
      final early = {...bundle}..remove('0.5.0');
      expect(make(ann, version: '0.5.0', fresh: false, whatsNew: early), [
        HelpNotes.whatsNewId(p, '0.4.1'),
      ]);
      expect(ann.localSetting(HelpNotes.versionSetting), '0.4.1');
      expect(make(ann, version: '0.5.0', fresh: false), [
        HelpNotes.whatsNewId(p, '0.5.0'),
      ]);
      expect(ann.localSetting(HelpNotes.versionSetting), '0.5.0');
    });

    test('a fresh install of a build without its What\'s new makes none of '
        'the older ones on its next start (obf-1213)', () {
      final early = {...bundle}..remove('0.5.0');
      expect(make(ann, version: '0.5.0', whatsNew: early), isEmpty);
      expect(ann.localSetting(HelpNotes.versionSetting), '0.4.1');
      expect(
        make(ann, version: '0.5.0', fresh: false, whatsNew: early),
        isEmpty,
      );
      expect(make(ann, version: '0.5.0', fresh: false), [
        HelpNotes.whatsNewId(person(ann), '0.5.0'),
      ]);
    });

    test('a What\'s new without the language is made in English', () {
      make(ann, language: 'de');
      final p = person(ann);
      make(ann, version: '0.4.1', fresh: false, language: 'de');
      expect(
        Notes(ann).byId(HelpNotes.whatsNewId(p, '0.4.1'))!.text,
        'Neu in 0.4.1\n\nFixed\n• A thing.',
      );
      make(ann, version: '0.5.0', fresh: false, language: 'de');
      expect(
        Notes(ann).byId(HelpNotes.whatsNewId(p, '0.5.0'))!.text,
        'Neu in 0.5.0\n\nNeu\n• Mehr.',
      );
    });
  });

  group('links to the guide (obf-1248)', () {
    const linked = {
      '0.4.0': {
        'en': 'Added\n• Help Notes.\n1. Not a list.',
        'de': 'Neu\n• Hilfe-Notizen.',
        'guide:en':
            'calendar-apps#see-your-calendar See your [calendar]\n'
            'routines-and-agenda#use-it Use it',
        'guide:de': 'calendar-apps#kalender-sehen Kalender sehen',
      },
      '0.4.1': {
        'en': 'Fixed\n• A thing.',
        'guide:en': 'calendar-apps#see-your-calendar See your calendar',
      },
    };

    test('a version with links makes a formatted What\'s new that reads as '
        'its notes, then each link under the heading', () {
      final p = person(ann);
      make(ann, version: '0.4.0', fresh: false, whatsNew: linked);
      final note = Notes(ann).byId(HelpNotes.whatsNewId(p, '0.4.0'))!;
      expect(note.textFormat, TextFormats.markdown);
      expect(
        note.text,
        "What's new in 0.4.0\n\nAdded\n• Help Notes.\n1\\. Not a list.\n\n"
        'In the guide\n'
        '• [See your \\[calendar\\]](oldbrainfix://guide/calendar-apps#see-your-calendar)\n'
        '• [Use it](oldbrainfix://guide/routines-and-agenda#use-it)',
      );
      // Each link opens its box of the guide.
      final urls = [
        for (final block in Markdown.parse(note.text))
          for (final span in block.spans)
            if (span.kind == MarkdownSpanKind.link) span.url,
      ];
      expect(urls.map(AppLink.parse), [
        const AppLink(AppLinkKind.guide, 'calendar-apps', 'see-your-calendar'),
        const AppLink(AppLinkKind.guide, 'routines-and-agenda', 'use-it'),
      ]);
    });

    test('the links are those of the language the notes are taken in', () {
      final p = person(ann);
      make(
        ann,
        version: '0.4.1',
        fresh: false,
        language: 'de',
        whatsNew: linked,
      );
      expect(
        Notes(ann).byId(HelpNotes.whatsNewId(p, '0.4.0'))!.text,
        'Neu in 0.4.0\n\nNeu\n• Hilfe-Notizen.\n\nIn der Anleitung\n'
        '• [Kalender sehen](oldbrainfix://guide/calendar-apps#kalender-sehen)',
      );
      // 0.4.1 has no German notes: English ones, with English links.
      expect(
        Notes(ann).byId(HelpNotes.whatsNewId(p, '0.4.1'))!.text,
        'Neu in 0.4.1\n\nFixed\n• A thing.\n\nIn der Anleitung\n'
        '• [See your calendar](oldbrainfix://guide/calendar-apps#see-your-calendar)',
      );
    });

    test('a line that is no link is left out, and none leaves it plain', () {
      expect(
        HelpNotes.whatsNewText('T', 'Added', 'no-link\n#x y\npage# y', 'H'),
        (text: 'T\n\nAdded', format: TextFormats.plain),
      );
    });
  });

  group('once per person', () {
    test('a second Device of the same person makes nothing, in no other '
        'language', () {
      make(ann, version: '0.4.1', fresh: false);
      final desk = ownDevice(ann);
      final written = desk.allEntries().length;
      expect(make(desk, version: '0.4.1', language: 'de'), isEmpty);
      expect(desk.allEntries().length, written);
      desk.removeLocalSetting(HelpNotes.versionSetting);
      expect(make(desk, version: '0.4.1', fresh: false), isEmpty);
      expect(desk.allEntries().length, written);
    });

    test('a deleted help Note never returns', () {
      final p = person(ann);
      make(ann, version: '0.4.1', fresh: false);
      Notes(ann).trash(HelpNotes.whatsNewId(p, '0.4.0'));
      // Purged, as 30 days in the trash do.
      ann.append(HelpNotes.whatsNewId(p, '0.4.1'), NoteKeys.type, null);
      final desk = ownDevice(ann);
      expect(make(desk, version: '0.5.0', fresh: false), [
        HelpNotes.whatsNewId(p, '0.5.0'),
      ]);
      ann.removeLocalSetting(HelpNotes.versionSetting);
      expect(make(ann, version: '0.4.1', fresh: false), isEmpty);
    });

    test('two Devices that make one apart hold one after a sync', () {
      final desk = ownDevice(ann);
      make(ann, version: '0.4.0', fresh: false);
      make(desk, version: '0.4.0', fresh: false, language: 'de');
      takeFrom(ann, desk);
      takeFrom(desk, ann);
      final p = person(ann);
      for (final store in [ann, desk]) {
        expect(Places(store).areas(), hasLength(1));
        final inside = Notes(store).inside(HelpNotes.areaId(p));
        // The later Device's words win: one Note in one language, no
        // copy.
        expect(
          [for (final n in inside) n.text],
          [
            anyOf(
              "What's new in 0.4.0\n\nAdded\n• Help Notes.",
              'Neu in 0.4.0\n\nNeu\n• Hilfe-Notizen.',
            ),
          ],
        );
      }
    });

    test('a Note another person wrote under the id counts for nothing', () {
      final ben = device(clock, 'Ben');
      final p = person(ann);
      final id = HelpNotes.whatsNewId(p, '0.4.0');
      // Ben writes under Ann's id; his Device is no Device of hers.
      ben.append(id, NoteKeys.type, NoteKeys.typeNote);
      ann.applyEntries(ben.entriesSince(const {}), keys: [ben.ownKeyRecord]);
      expect(make(ann, fresh: false), contains(id));
    });
  });

  group('the Area', () {
    test('a renamed one stays as it is', () {
      make(ann, fresh: false);
      final p = person(ann);
      Places(ann).rename(HelpNotes.areaId(p), 'Help');
      make(ann, version: '0.4.1', fresh: false);
      expect(Places(ann).areaById(HelpNotes.areaId(p))!.name, 'Help');
      expect(
        Notes(ann).byId(HelpNotes.whatsNewId(p, '0.4.1'))!.place,
        HelpNotes.areaId(p),
      );
    });

    test('a deleted one is made again with its look for a new What\'s new, '
        'so it is not Unsorted', () {
      make(ann, fresh: false);
      final p = person(ann);
      Places(ann).setColour(HelpNotes.areaId(p), 'FF0000');
      Places(ann).deleteArea(HelpNotes.areaId(p), NotesGo.trash);
      expect(make(ann, version: '0.4.1', fresh: false), [
        HelpNotes.whatsNewId(p, '0.4.1'),
      ]);
      final area = Places(ann).areaById(HelpNotes.areaId(p))!;
      expect(area.colour, 'FF0000');
      expect(Notes(ann).unsorted(), isEmpty);
    });

    test('takes a free name beside an Area of the user so called', () {
      Places(ann).addArea('old brain fix');
      make(ann, fresh: false);
      final area = Places(ann).areaById(HelpNotes.areaId(person(ann)));
      expect(area?.name, 'Old Brain Fix (2)');
    });

    test('is made only when a Note goes into it', () {
      make(ann, fresh: false);
      final p = person(ann);
      Places(ann).deleteArea(HelpNotes.areaId(p), NotesGo.trash);
      expect(make(ann, version: '0.4.2', fresh: false), [
        HelpNotes.whatsNewId(p, '0.4.1'),
      ]);
      Places(ann).deleteArea(HelpNotes.areaId(p), NotesGo.trash);
      ann.setLocalSetting(HelpNotes.versionSetting, '0.4.1');
      expect(make(ann, version: '0.4.2', fresh: false), isEmpty);
      expect(Places(ann).areaById(HelpNotes.areaId(p)), isNull);
    });
  });

  group('two Profiles of one person (obf-1222)', () {
    /// Ann's computer, with a Profile of its own, paired with her phone
    /// [ann]; the help Notes of [phone] and [desk] made apart before, each
    /// under its own id. Both with the defaults, the lower id stays and
    /// the other becomes its alias (ADR 0017).
    ({Store desk, String kept, String alias, String deskId}) paired({
      String? phone = '0.4.1',
      String? desk = '0.5.0',
    }) {
      final computer = device(clock, 'Desk');
      final deskId = person(computer);
      if (phone != null) make(ann, version: phone, fresh: false);
      if (desk != null) make(computer, version: desk, fresh: false);
      exchange(ann, computer);
      exchange(ann, computer);
      return (
        desk: computer,
        kept: person(ann),
        alias: ann.ownProfileAliases.single,
        deskId: deskId,
      );
    }

    /// The ids of the What's new in [store] that are not in the trash.
    List<String> whatsNew(Store store) => [
      for (final n in Notes(store).inside(HelpNotes.areaId(person(store))))
        if (n.id.contains('-whats-new-')) n.id,
    ]..sort();

    test('without an alias nothing is read or written', () {
      make(ann, version: '0.4.1', fresh: false);
      final written = ann.allEntries().length;
      expect(HelpNotes(ann).joinAliases(), isFalse);
      expect(ann.allEntries().length, written);
    });

    test('the alias\'s help Area goes into the kept Profile\'s, whatever it '
        'is called, and a What\'s new twice keeps the kept Profile\'s', () {
      final (:desk, :kept, :alias, :deskId) = paired();
      final from = HelpNotes.areaId(alias), into = HelpNotes.areaId(kept);
      expect(Places(ann).areas(), hasLength(2));
      Places(ann).rename(from, 'Help');
      final tips = Places(ann).addTopic(from, 'Tips');
      final mine = Notes(ann).capture('Ask about backups', place: tips.id);

      expect(HelpNotes(ann).joinAliases(), isTrue);
      expect([for (final a in Places(ann).areas()) a.id], [into]);
      expect(Places(ann).areaById(into)!.name, 'Old Brain Fix');
      expect(Places(ann).topicById(tips.id)!.areaId, into);
      expect(Notes(ann).byId(mine.id)!.place, tips.id);
      expect(
        whatsNew(ann),
        [
          HelpNotes.whatsNewId(kept, '0.4.0'),
          HelpNotes.whatsNewId(kept, '0.4.1'),
          HelpNotes.whatsNewId(deskId, '0.5.0'),
        ]..sort(),
      );
      for (final v in ['0.4.0', '0.4.1']) {
        final twin = Notes(ann).byId(HelpNotes.whatsNewId(alias, v))!;
        expect(twin.isTrashed, isTrue, reason: v);
        expect(twin.place, into, reason: v);
      }

      // Done: the next start writes nothing.
      final written = ann.allEntries().length;
      expect(HelpNotes(ann).joinAliases(), isFalse);
      expect(ann.allEntries().length, written);
      expect(desk.ownProfileAliases, {alias});
    });

    test('two Devices that join them apart end the same after a sync, and '
        'write nothing more', () {
      final (:desk, :kept, :alias, deskId: _) = paired();
      expect(HelpNotes(ann).joinAliases(), isTrue);
      expect(HelpNotes(desk).joinAliases(), isTrue);
      exchange(ann, desk);
      for (final store in [ann, desk]) {
        expect(
          [for (final a in Places(store).areas()) a.id],
          [HelpNotes.areaId(kept)],
        );
        expect(whatsNew(store), whatsNew(ann));
        final written = store.allEntries().length;
        expect(HelpNotes(store).joinAliases(), isFalse);
        expect(store.allEntries().length, written);
      }
      expect(whatsNew(ann), hasLength(3));
      expect(
        Notes(ann).byId(HelpNotes.whatsNewId(alias, '0.4.0'))!.isTrashed,
        isTrue,
      );
    });

    test('a Note that arrives in the alias\'s help Area once it is gone is '
        'filed into the kept one', () {
      final (:desk, :kept, :alias, deskId: _) = paired();
      expect(HelpNotes(ann).joinAliases(), isTrue);
      // The computer files a Note into the Area it still holds.
      final late = Notes(desk)
          .capture('Read the guide', place: HelpNotes.areaId(alias));
      exchange(ann, desk);
      expect(Places(ann).areaById(HelpNotes.areaId(alias)), isNull);
      expect(HelpNotes(ann).joinAliases(), isTrue);
      expect(Notes(ann).byId(late.id)!.place, HelpNotes.areaId(kept));
    });

    test('the kept Profile\'s gone, it is made again; never made, it takes '
        'the alias\'s look', () {
      // Deleted by the user.
      var (desk: _, :kept, :alias, deskId: _) = paired();
      Places(ann).deleteArea(HelpNotes.areaId(kept), NotesGo.trash);
      expect(HelpNotes(ann).joinAliases(), isTrue);
      expect(
        [for (final a in Places(ann).areas()) a.id],
        [HelpNotes.areaId(kept)],
      );

      // Never made: only the Device that gives its id up made one.
      clock = ticking();
      ann = device(clock, 'Ann');
      final computer = device(clock, 'Desk');
      final ids = [person(ann), person(computer)]..sort();
      final later = person(ann) == ids.last ? ann : computer;
      make(later, version: '0.4.1', fresh: false);
      Places(later).setColour(HelpNotes.areaId(ids.last), 'FF0000');
      exchange(ann, computer);
      exchange(ann, computer);
      (kept, alias) = (person(ann), ann.ownProfileAliases.single);
      expect((kept, alias), (ids.first, ids.last));
      expect(HelpNotes(ann).joinAliases(), isTrue);
      final area = Places(ann).areaById(HelpNotes.areaId(kept))!;
      expect(
        (area.name, area.colour, area.icon),
        ('Old Brain Fix', 'FF0000', HelpNotes.areaIcon),
      );
      expect(Places(ann).areas(), hasLength(1));
      expect(
        Notes(ann).byId(HelpNotes.whatsNewId(alias, '0.4.0'))!.place,
        HelpNotes.areaId(kept),
      );
    });

    test('an Area of the Area Locks is left as it is, with its What\'s '
        'new', () {
      final (desk: _, :kept, :alias, deskId: _) = paired();
      for (final id in [alias, kept]) {
        final locked = {HelpNotes.areaId(id)};
        final written = ann.allEntries().length;
        expect(HelpNotes(ann).joinAliases(locked: locked), isFalse);
        expect(ann.allEntries().length, written);
        expect(Places(ann).areas(), hasLength(2));
      }
    });

    /// Ben, another person, writes what [notes] holds into [ann] as a
    /// sync of a Shared Area may bring it: each entity's fields.
    void benWrites(Map<String, Map<String, String>> notes) {
      final ben = device(clock, 'Ben');
      for (final MapEntry(key: id, value: fields) in notes.entries) {
        fields.forEach((field, value) => ben.append(id, field, value));
      }
      ann.applyEntries(ben.entriesSince(const {}), keys: [ben.ownKeyRecord]);
    }

    Map<String, String> area() => {
      PlaceKeys.type: PlaceKeys.typeArea,
      PlaceKeys.name: 'Old Brain Fix',
    };

    Map<String, String> note(String place) => {
      NoteKeys.type: NoteKeys.typeNote,
      NoteKeys.captured: '2026-03-01T09:00:00.000Z',
      NoteKeys.place: place,
    };

    test('an Area or a What\'s new another person wrote under the alias\'s '
        'or the kept id counts for nothing', () {
      // Under the alias's id once with an empty Area, as a Note of his
      // filed in it keeps it apart on its own.
      for (final (under, filed) in [
        ('alias', false),
        ('alias', true),
        ('kept', true),
      ]) {
        clock = ticking();
        ann = device(clock, 'Ann');
        final computer = device(clock, 'Desk');
        final ids = [person(ann), person(computer)]..sort();
        // The user's own help Notes under one id, Ben's under the other.
        final (mine, his) = under == 'alias'
            ? (ids.first, ids.last)
            : (ids.last, ids.first);
        make(person(ann) == mine ? ann : computer, fresh: false);
        exchange(ann, computer);
        exchange(ann, computer);
        expect(person(ann), ids.first);
        final twin = HelpNotes.whatsNewId(his, '0.4.0');
        benWrites({
          HelpNotes.areaId(his): area(),
          if (filed) twin: note(HelpNotes.areaId(his)),
        });
        expect(Places(ann).areas(), hasLength(2), reason: under);

        expect(HelpNotes(ann).joinAliases(), isFalse, reason: under);
        expect(Places(ann).areas(), hasLength(2), reason: under);
        for (final id in [
          if (filed) twin,
          HelpNotes.whatsNewId(mine, '0.4.0'),
        ]) {
          expect(Notes(ann).byId(id)!.isTrashed, isFalse, reason: id);
        }
      }
    });

    test('an alias\'s Area holding a Note another person wrote stays as it '
        'is, and the Note counts for nothing', () {
      final (desk: _, :kept, :alias, deskId: _) = paired(desk: '0.4.1');
      // A What's new nobody made, under the kept id.
      final his = HelpNotes.whatsNewId(kept, '0.5.0');
      benWrites({his: note(HelpNotes.areaId(alias))});
      HelpNotes(ann).joinAliases();
      expect(Places(ann).areas(), hasLength(2));
      expect(Notes(ann).byId(his)!.place, HelpNotes.areaId(alias));
      expect(make(ann, version: '0.5.0', fresh: false), [his]);
    });

    test('an alias\'s Area shared otherwise than the kept one stays as it '
        'is, also when the kept one is gone', () {
      final (desk: _, :kept, :alias, deskId: _) = paired();
      final from = HelpNotes.areaId(alias);
      expect(ann.share(from), from);
      final inside = [for (final n in Notes(ann).inside(from)) n.id];
      HelpNotes(ann).joinAliases();
      Places(ann).deleteArea(HelpNotes.areaId(kept), NotesGo.trash);
      HelpNotes(ann).joinAliases();
      expect([for (final a in Places(ann).areas()) a.id], [from]);
      for (final id in inside) {
        expect(Notes(ann).byId(id)!.place, from, reason: id);
      }
    });
  });

  test('versions compare by their numbers', () {
    expect(compareVersions('0.4.0', '0.3.1'), 1);
    expect(compareVersions('0.10.0', '0.9.9'), 1);
    expect(compareVersions('0.4.0', '0.4.0'), 0);
    expect(compareVersions('0.4', '0.4.0'), 0);
    expect(compareVersions('1.0.0', '1.0.1'), -1);
  });
}

/// [into] takes in everything [from] holds, as a sync brings it.
void takeFrom(Store into, Store from) =>
    into.applyEntries(from.entriesSince(const {}), keys: [from.ownKeyRecord]);
