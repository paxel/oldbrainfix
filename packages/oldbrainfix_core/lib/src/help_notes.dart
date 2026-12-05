import 'dart:typed_data';

import 'checklists.dart';
import 'notes.dart';
import 'places.dart';
import 'profiles.dart';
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

  const HelpTexts({required this.areaName, required this.whatsNewTitle});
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
        final text = notes[language] ?? notes['en'];
        if (text == null) continue;
        _note(
          whatsNewId(person, v),
          areaFor(),
          '${texts.whatsNewTitle(v)}\n\n$text',
          const [],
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
  /// with no Nudge, plain.
  void _note(String id, String area, String text, List<Uint8List> photos) {
    final now = store.clock().toUtc();
    final hashes = [for (final bytes in photos) store.putPhoto(bytes)];
    store.append(id, NoteKeys.type, NoteKeys.typeNote, date: now);
    store.append(id, NoteKeys.captured, now.toIso8601String(), date: now);
    store.append(
      id,
      NoteKeys.text,
      StoredText.of(TextFormats.plain, text).encode(),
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
