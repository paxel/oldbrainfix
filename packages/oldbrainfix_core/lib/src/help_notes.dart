import 'dart:typed_data';

import 'app_link.dart';
import 'checklists.dart';
import 'markdown.dart';
import 'notes.dart';
import 'places.dart';
import 'profiles.dart';
import 'routines.dart';
import 'shared_areas.dart';
import 'store.dart';
import 'text_format.dart';

/// What the help Notes say, in the language of the Device that makes
/// them (#180); the app builds it from its strings and the What's new it
/// bundles.
class HelpTexts {
  /// The Area's name, "Old Brain Fix".
  final String areaName;

  /// The title of a What's new Note for a version, "What's new in 0.4.0".
  final String Function(String version) whatsNewTitle;

  /// The heading over a What's new's links to the guide, "In the guide"
  /// (obf-1248).
  final String whatsNewGuide;

  const HelpTexts({
    required this.areaName,
    required this.whatsNewTitle,
    required this.whatsNewGuide,
  });
}

/// The app's own Notes that explain it (#180, ADR 0042): one "What's new
/// in X.Y.Z" per release, filed into their own Area "Old Brain Fix". Each
/// has an id fixed by the person and the version, so a second Device of
/// the same person finds it made and makes none, two Devices that make it
/// apart write the same entities, and a Note the person deleted stays
/// deleted. "Quick start" and "What the icons mean" are made no more
/// (obf-1043, ADR 0055), as Spotlights explain the screens; the ones
/// made up to 0.6.1 stay as the person has them, under the ids below.
class HelpNotes {
  /// The version before the first one that makes help Notes: an update
  /// from a Device that recorded none passed every version after it.
  static const since = '0.3.1';

  /// The local setting holding the version this Device last made the
  /// help Notes for.
  static const versionSetting = 'helpVersion';

  /// The Area's look: the app's teal and a brain, as its icon.
  static const areaColour = '00796B';
  static const areaIcon = 'brain';

  final Store store;

  HelpNotes(this.store);

  /// The Area every help Note of the person [person] is filed into.
  static String areaId(String person) => 'area:help-$person';

  static String quickStartId(String person) => 'note:help-$person-quick-start';

  static String iconsId(String person) => 'note:help-$person-icons';

  static String whatsNewId(String person, String version) =>
      'note:help-$person-whats-new-$version';

  /// The key of a version's links to the guide in [language] beside its
  /// notes in the bundled What's new (obf-1248, ADR 0070): one link a
  /// line, the page and the box's anchor, `calendar-apps#use-it`, a
  /// space, then the box's heading. An app that knows no such key reads
  /// only the notes.
  static String guideKey(String language) => 'guide:$language';

  /// The text and format of a What's new titled [title] with [notes]:
  /// plain, the title, a blank line and the notes, as from #180. With
  /// links to the guide in [guide] ([guideKey]) it is formatted (obf-1248):
  /// the same escaped, so it reads as before, a blank line, [heading]
  /// and a line "• " and a link per box.
  static ({String text, String format}) whatsNewText(
    String title,
    String notes,
    String? guide,
    String heading,
  ) {
    final links = [
      for (final line in (guide ?? '').split('\n')) ?_guideLink(line),
    ];
    final text = '$title\n\n$notes';
    if (links.isEmpty) return (text: text, format: TextFormats.plain);
    return (
      text: [
        Markdown.escape(text),
        '',
        Markdown.escape(heading),
        ...links,
      ].join('\n'),
      format: TextFormats.markdown,
    );
  }

  /// "• " and the link of one line of [guideKey]'s, or null when it is
  /// none.
  static String? _guideLink(String line) {
    final space = line.indexOf(' ');
    if (space <= 0) return null;
    final target = line.substring(0, space);
    final label = line.substring(space + 1);
    final hash = target.indexOf('#');
    if (hash <= 0 || hash == target.length - 1 || label.isEmpty) return null;
    final link = AppLink(
      AppLinkKind.guide,
      target.substring(0, hash),
      target.substring(hash + 1),
    );
    return '• ${Markdown.link('', 0, 0, link.url, label: label).text}';
  }

  /// The [index]th Line of the Quick start, from 0.
  static String quickStartLineId(String person, int index) =>
      '${ChecklistKeys.linePrefix}help-$person-quick-start-$index';

  /// The making of the Quick start's Checklist.
  static String quickStartMaking(String person) => 'help-$person-quick-start';

  /// Makes the help Notes due on this Device running [version], in
  /// [language] with [texts]; [fresh] when this start began with the
  /// first start (a new person, a Device added or a Backup restored).
  /// [whatsNew] holds each release's Play notes by version and language.
  ///
  /// Each What's new of a version after the one this Device last ran (or
  /// after [since], for a Device that recorded none, unless [fresh]) up
  /// to [version] is made once per person, oldest first; a fresh start
  /// makes none. Nothing is made before the own Profile exists; then the
  /// version is recorded ([stamp]) and the same start again makes nothing,
  /// unless [whatsNew] holds no text for it yet. Returns
  /// the ids of the Notes made.
  List<String> makeDue({
    required String version,
    required bool fresh,
    required String language,
    required HelpTexts texts,
    required Map<String, Map<String, String>> whatsNew,
  }) {
    final last = store.localSetting(versionSetting);
    if (last == version) return const [];
    final profile = store.ownProfile;
    if (profile == null) return const [];
    final person = profile.id;
    final persons = [person, ...store.ownProfileAliases.toList()..sort()];
    final from = last ?? (fresh ? version : since);
    final due = [
      for (final v in whatsNew.keys)
        if (compareVersions(v, from) > 0 && compareVersions(v, version) <= 0) v,
    ]..sort(compareVersions);
    final made = <String>[];
    store.batch(() {
      String? area;
      String areaFor() => area ??= _area(person, persons, texts.areaName);
      for (final v in due) {
        if (_made(persons, (p) => whatsNewId(p, v))) continue;
        final notes = whatsNew[v];
        if (notes == null) continue;
        // The links in the language the notes are taken in.
        final lang = notes.containsKey(language) ? language : 'en';
        final text = notes[lang];
        if (text == null) continue;
        final note = whatsNewText(
          texts.whatsNewTitle(v),
          text,
          notes[guideKey(lang)],
          texts.whatsNewGuide,
        );
        _note(
          whatsNewId(person, v),
          areaFor(),
          note.text,
          const [],
          format: note.format,
        );
        made.add(whatsNewId(person, v));
      }
      store.setLocalSetting(
        versionSetting,
        stamp(version: version, last: last, whatsNew: whatsNew),
      );
    });
    return made;
  }

  /// The version a start of [version] records as made for, after [last]
  /// (obf-1213): [version] itself once [whatsNew] holds its text, else
  /// the newest bundled version up to it, never one before [last], so a
  /// later build of the same version that brings its text still makes
  /// its What's new. [version] when nothing up to it is bundled.
  static String stamp({
    required String version,
    required String? last,
    required Map<String, Map<String, String>> whatsNew,
  }) {
    if (whatsNew.containsKey(version)) return version;
    String? newest = last;
    for (final v in whatsNew.keys) {
      if (compareVersions(v, version) > 0) continue;
      if (newest == null || compareVersions(v, newest) > 0) newest = v;
    }
    return newest ?? version;
  }

  /// Brings the person's help Areas together (obf-1222, ADR 0042): two of
  /// the user's own Devices that each had a Profile made a help Area for
  /// each Profile id, and once paired, both show. The help Area of every
  /// id the own Profile replaced ([Store.ownProfileAliases], ADR 0017) is
  /// merged into the kept Profile's ([Places.joinArea]), whatever either
  /// is called; the kept one is made again, with the other's look when it
  /// never was, when it is gone. Notes still filed in an alias's help
  /// Area that is gone, as when they arrived after it was deleted, are
  /// filed into the kept one. Then of a What's new that exists twice for
  /// one version the kept Profile's copy stays, else the first alias's,
  /// and every other one goes to the trash.
  ///
  /// Only what the user's own Devices wrote counts: an Area or a Note
  /// another person's Device wrote under one of the ids is left as it
  /// is, and so is an alias's Area a Note of theirs is filed in. Nothing
  /// is done in a Legacy space, for an Area of [locked] (the
  /// Area Locks, which only the phone has), or for two Areas shared
  /// otherwise ([Places.mayJoin]). Called at every start, as a pairing
  /// changes no version; without an alias it reads one setting, and a
  /// second call writes nothing. Returns whether it wrote anything.
  bool joinAliases({Set<String> locked = const {}}) {
    final aliases = store.ownProfileAliases.toList()..sort();
    if (aliases.isEmpty) return false;
    final profile = store.ownProfile;
    if (profile == null || store.isLegacySpace) return false;
    final into = areaId(profile.id);
    var wrote = false;
    store.batch(() {
      final places = Places(store);
      for (final alias in aliases) {
        if (_joinArea(places, areaId(alias), into, locked)) wrote = true;
      }
      if (_trashTwins(places, [profile.id, ...aliases], locked)) {
        wrote = true;
      }
    });
    return wrote;
  }

  /// Merges the alias's help Area [from] into [into], or files the Notes
  /// still filed in it into [into] when it is gone ([joinAliases]);
  /// whether it wrote anything.
  bool _joinArea(Places places, String from, String into, Set<String> locked) {
    if (locked.contains(from) || locked.contains(into)) return false;
    final there = places.areaById(from) != null;
    final filed = _filedIn(from);
    if (there ? !_ownMade(from) : filed.isEmpty) return false;
    // A Note another person's Device wrote, moved, would count as made by
    // the user's own (`_made`).
    if (!filed.every(_ownMade)) return false;
    if (places.areaById(into) == null) {
      // Made again in no Shared Area: what lies in one stays there.
      if (store.isShared(from)) return false;
      _remake(into, from);
    } else if (!_ownMade(into) || !places.mayJoin(from, into)) {
      return false;
    }
    if (there) {
      places.joinArea(from, into);
    } else {
      places.refile(from, into);
    }
    return true;
  }

  /// The Notes filed in [place] now, by id.
  List<String> _filedIn(String place) {
    final ever = store.everWith(NoteKeys.place, place);
    if (ever.isEmpty) return const [];
    final fields = store.currentFieldsOf(ever);
    return [
      for (final id in ever)
        if (fields[id]?[NoteKeys.type] == NoteKeys.typeNote &&
            fields[id]?[NoteKeys.place] == place)
          id,
    ]..sort();
  }

  /// Makes the help Area [id] again, as [_area] does; when it never was,
  /// with the name, colour and icon of the Area [look].
  void _remake(String id, String look) {
    final never = store.loggedHistory(id).isEmpty;
    final now = store.clock().toUtc();
    store.append(id, PlaceKeys.type, PlaceKeys.typeArea, date: now);
    if (!never) return;
    final fields = store.currentFields(look);
    for (final key in [PlaceKeys.name, PlaceKeys.colour, PlaceKeys.icon]) {
      if (fields[key] case final value?) {
        store.append(id, key, value, date: now);
      }
    }
  }

  /// Sends every What's new of one of [persons] that another one's copy
  /// of the same version stands for to the trash, those of the earlier
  /// person in [persons] kept ([joinAliases]); whether it sent any. Each
  /// was made into a help Area of one of them, so their ids are found
  /// there, by id; only those not in the trash, merged or another
  /// person's count, and a version with one in an Area of [locked] is
  /// left as it is.
  bool _trashTwins(Places places, List<String> persons, Set<String> locked) {
    final ever = [
      ...{
        for (final p in persons) ...store.everWith(NoteKeys.place, areaId(p)),
      },
    ]..sort();
    final copies = <String, List<String>>{};
    for (final p in persons) {
      final prefix = whatsNewId(p, '');
      for (final id in ever) {
        if (!id.startsWith(prefix)) continue;
        copies.putIfAbsent(id.substring(prefix.length), () => []).add(id);
      }
    }
    final versions =
        [
          for (final MapEntry(:key, :value) in copies.entries)
            if (value.length > 1) key,
        ]..sort((a, b) {
          final by = compareVersions(a, b);
          return by != 0 ? by : a.compareTo(b);
        });
    final notes = Notes(store);
    final routines = Routines(store);
    var trashed = false;
    for (final v in versions) {
      final live = [
        for (final id in copies[v] ?? const <String>[])
          if (notes.byId(id) case final note?
              when !note.isTrashed && !note.isMerged && _ownMade(id))
            note,
      ];
      if (live.any((n) => locked.contains(_areaOf(places, n.place)))) {
        continue;
      }
      for (final id in live.skip(1).map((n) => n.id)) {
        routines.trashNote(id);
        trashed = true;
      }
    }
    return trashed;
  }

  /// The Area [place] is or lies in; null for none.
  static String? _areaOf(Places places, String? place) {
    if (place == null || places.areaById(place) != null) return place;
    return places.topicById(place)?.areaId;
  }

  /// Whether the user's own Devices wrote every `$type` of [id] there is
  /// in the log, and there is one.
  bool _ownMade(String id) {
    final own = <String, bool>{};
    var any = false;
    for (final e in store.loggedHistory(id)) {
      if (e.field != NoteKeys.type) continue;
      if (!own.putIfAbsent(e.device, () => store.writtenByOwn(e.device))) {
        return false;
      }
      any = true;
    }
    return any;
  }

  /// Whether one of the user's own Devices ever wrote the Note [id] makes
  /// for one of [persons]: in the trash or purged, it counts as made.
  bool _made(List<String> persons, String Function(String person) id) {
    final own = <String, bool>{};
    for (final person in persons) {
      for (final e in store.loggedHistory(id(person))) {
        if (own.putIfAbsent(e.device, () => store.writtenByOwn(e.device))) {
          return true;
        }
      }
    }
    return false;
  }

  /// The Area the help Notes go into: the person's own, made now when
  /// it never was, under the first free name after [name]
  /// ([Places.freeAreaName], obf-1220), and made again with the look it
  /// had when the user deleted it, so no help Note is ever Unsorted.
  String _area(String person, List<String> persons, String name) {
    final places = Places(store);
    for (final p in persons) {
      if (places.areaById(areaId(p)) != null) return areaId(p);
    }
    final id = areaId(person);
    final never = store.loggedHistory(id).isEmpty;
    final now = store.clock().toUtc();
    store.append(id, PlaceKeys.type, PlaceKeys.typeArea, date: now);
    if (never) {
      final free = places.freeAreaName(name);
      store.append(id, PlaceKeys.name, free, date: now);
      store.append(id, PlaceKeys.colour, areaColour, date: now);
      store.append(id, PlaceKeys.icon, areaIcon, date: now);
    }
    return id;
  }

  /// Writes the Note [id] with [text] and [photos], filed into [area],
  /// with no Nudge, plain unless [format] says otherwise.
  void _note(
    String id,
    String area,
    String text,
    List<Uint8List> photos, {
    String format = TextFormats.plain,
  }) {
    final now = store.clock().toUtc();
    final hashes = [for (final bytes in photos) store.putPhoto(bytes)];
    store.append(id, NoteKeys.type, NoteKeys.typeNote, date: now);
    store.append(id, NoteKeys.captured, now.toIso8601String(), date: now);
    store.append(
      id,
      NoteKeys.text,
      StoredText.of(format, text).encode(),
      date: now,
    );
    store.append(id, NoteKeys.place, area, date: now);
    for (final hash in hashes) {
      store.append(id, NoteKeys.photo(hash), NoteKeys.photoAdded, date: now);
    }
  }
}

/// Orders the versions [a] and [b], `X.Y.Z` each, by their numbers; a
/// part that is no number counts as 0.
int compareVersions(String a, String b) {
  List<int> parts(String v) => [
    for (final p in v.split('.')) int.tryParse(p) ?? 0,
  ];
  final x = parts(a);
  final y = parts(b);
  for (var i = 0; i < x.length || i < y.length; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d.sign;
  }
  return 0;
}
