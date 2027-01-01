import 'package:meta/meta.dart';

import 'area_emoji.dart';
import 'device_settings.dart';
import 'findings.dart';
import 'hidden_from_ai.dart';
import 'notes.dart';
import 'routines.dart';
import 'shared_areas.dart';
import 'store.dart';

/// Field keys of Areas and Topics.
abstract final class PlaceKeys {
  static const type = r'$type';
  static const typeArea = 'area';
  static const typeTopic = 'topic';
  static const name = 'name';

  /// The Starter Set slug a place was planted from; absent on places the
  /// user made.
  static const starter = 'starter';

  /// An Area's colour as `RRGGBB` hex.
  static const colour = 'colour';

  /// An Area's or a Topic's icon, one of [areaIcons] (obf-1156) or one
  /// emoji ([areaEmoji], obf-1426). A
  /// Topic has no colour of its own: its icon shows in its Area's.
  static const icon = 'icon';

  /// The Area a Topic lives in.
  static const area = 'area';
}

/// The icons an Area or a Topic can carry, as keys every front end draws
/// its own way, by the theme the look page heads them with (obf-1156,
/// obf-1424). A key once offered stays, so every stored look still reads;
/// new ones join a theme. Each is told apart from the others of its theme
/// at a small size.
const areaIconGroups = {
  'home': [
    'home',
    'kitchen',
    'cleaning',
    'laundry',
    'bed',
    'repairs',
    'garden',
    'sofa',
    'chair',
    'bath',
    'shower',
    'toilet',
    'door',
    'window',
    'stairs',
    'heating',
    'water',
    'plug',
    'recycling',
    'tools',
    'painting',
    'ironing',
    'tv',
    'flats',
    'lock',
    'boxes',
  ],
  'food': [
    'food',
    'coffee',
    'cake',
    'pizza',
    'burger',
    'icecream',
    'bread',
    'egg',
    'wine',
    'beer',
    'soup',
    'grill',
    'cookie',
  ],
  'health': [
    'health',
    'doctor',
    'medication',
    'relax',
    'sport',
    'running',
    'cycling',
    'heartbeat',
    'vaccine',
    'wheelchair',
    'walking',
    'sleep',
    'eye',
    'ear',
    'plaster',
    'hands',
    'meditation',
  ],
  'money': [
    'money',
    'shopping',
    'bank',
    'receipt',
    'gift',
    'card',
    'cash',
    'wallet',
    'bag',
    'shop',
    'growth',
    'percent',
    'insurance',
    'contract',
    'diamond',
    'clothes',
    'ticket',
  ],
  'people': [
    'family',
    'kids',
    'meetings',
    'party',
    'phone',
    'mail',
    'person',
    'friends',
    'oldpeople',
    'pram',
    'chat',
    'call',
    'smile',
    'help',
    'church',
    'mosque',
    'synagogue',
    'temple',
    'globe',
  ],
  'animals': [
    'pets',
    'plants',
    'sun',
    'beetle',
    'bird',
    'rabbit',
    'fish',
    'tree',
    'grass',
    'leaf',
    'farm',
    'mountain',
    'sea',
    'snow',
    'cloud',
    'storm',
    'volcano',
  ],
  'travel': [
    'car',
    'travel',
    'bus',
    'train',
    'boat',
    'beach',
    'map',
    'hotel',
    'motorbike',
    'scooter',
    'lorry',
    'campervan',
    'rocket',
    'luggage',
    'rucksack',
    'compass',
    'pin',
    'signpost',
    'fuel',
    'parking',
    'anchor',
    'castle',
    'idcard',
    'lights',
  ],
  'work': [
    'work',
    'school',
    'computer',
    'book',
    'science',
    'idea',
    'code',
    'document',
    'event',
    'folder',
    'clip',
    'pencil',
    'calculator',
    'printer',
    'clock',
    'chart',
    'factory',
    'law',
    'microscope',
    'megaphone',
    'languages',
    'maths',
    'robot',
  ],
  'hobby': [
    'music',
    'photo',
    'movie',
    'games',
    'art',
    'crafts',
    'hiking',
    'football',
    'piano',
    'headphones',
    'microphone',
    'radio',
    'theatre',
    'museum',
    'puzzle',
    'dice',
    'scissors',
    'basketball',
    'tennis',
    'volleyball',
    'golf',
    'swimming',
    'sailing',
    'surfing',
    'skiing',
    'martialarts',
    'fishing',
    'nightout',
    'trophy',
    'racing',
  ],
  'signs': [
    'star',
    'flag',
    'bolt',
    'key',
    'brain',
    'bell',
    'warning',
    'question',
    'magic',
    'hourglass',
    'bookmark',
    'fire',
    'heartbroken',
    'award',
    'pushpin',
  ],
};

/// Every key of [areaIconGroups], theme by theme.
final List<String> areaIcons = List.unmodifiable([
  for (final group in areaIconGroups.values) ...group,
]);

/// The top level Notes are filed under (CONTEXT.md).
class Area {
  /// Entity id, `area:<id>`.
  final String id;

  /// The name as stored: typed by the user, or a starter's English name.
  final String name;

  /// The Starter Set slug, or null when the user made it.
  final String? starter;
  final String? colour;
  final String? icon;

  const Area({
    required this.id,
    required this.name,
    this.starter,
    this.colour,
    this.icon,
  });
}

/// The second and last level, inside an Area (CONTEXT.md).
class Topic {
  /// Entity id, `topic:<id>`.
  final String id;
  final String areaId;

  /// The name as stored: typed by the user, or a starter's English name.
  final String name;

  /// The Starter Set slug, or null when the user made it.
  final String? starter;

  /// One of [areaIcons], drawn in its Area's colour (obf-1156), or one
  /// emoji in its own colours (obf-1426).
  final String? icon;

  const Topic({
    required this.id,
    required this.areaId,
    required this.name,
    this.starter,
    this.icon,
  });
}

/// One Area or Topic of the Starter Set. Names are the canonical English
/// ones; the front ends translate them at display time while the user has
/// not renamed them (Catlog's ADR 0005).
typedef StarterPlace = ({String slug, String name});

/// The Areas and Topics offered on first start.
const starterSet = <({String slug, String name, List<StarterPlace> topics})>[
  (
    slug: 'household',
    name: 'Household',
    topics: [
      (slug: 'kitchen', name: 'Kitchen'),
      (slug: 'garden', name: 'Garden'),
      (slug: 'cleaning', name: 'Cleaning'),
    ],
  ),
  (
    slug: 'work',
    name: 'Work',
    topics: [
      (slug: 'meetings', name: 'Meetings'),
      (slug: 'to-sort-out', name: 'To sort out'),
    ],
  ),
  (
    slug: 'car',
    name: 'Car',
    topics: [
      (slug: 'service', name: 'Service'),
      (slug: 'repairs', name: 'Repairs'),
    ],
  ),
  (
    slug: 'health',
    name: 'Health',
    topics: [
      (slug: 'doctor', name: 'Doctor'),
      (slug: 'medication', name: 'Medication'),
    ],
  ),
];

/// How far deleting an Area is: [moved] of the [of] Notes inside it have
/// gone where they go (obf-1093), told before the first and after each.
typedef MoveProgress = void Function(int moved, int of);

/// Whether a long job beside the window is to stop (obf-1078), asked
/// before each of its steps: deleting an Area before each Note, an Import
/// before each Note it writes. What was done before stays done.
typedef Stopping = bool Function();

/// A name given to Add or Rename that another Area has, or another
/// Topic in the same Area (obf-1220), whatever its case and the spaces at
/// its ends ([Places.nameKey]): nothing was written.
class NameTaken implements Exception {
  /// The id of the Area or Topic that has the name.
  final String placeId;

  const NameTaken(this.placeId);

  @override
  String toString() => 'NameTaken($placeId)';
}

/// Where a deleted place's Notes go.
enum NotesGo {
  /// Back to Unsorted.
  unsorted,

  /// Into the deleted Topic's Area.
  area,

  /// Into the trash.
  trash,
}

/// Areas and Topics: exactly two levels.
class Places {
  final Store store;

  Places(this.store);

  /// Creates an Area named [name]; [NameTaken] when another Area has
  /// that name (obf-1220).
  Area addArea(String name, {String? starter}) {
    final trimmed = _name(name);
    _refuseTaken(trimmed, null, null);
    final id = store.batch(() => _appendArea(trimmed, starter));
    return areaById(id) ??
        (throw StateError('$id does not read back after it was written'));
  }

  /// Creates a Topic named [name] inside the Area [areaId]. Only an Area
  /// holds Topics: there is no third level. [NameTaken] when another
  /// Topic of that Area has that name (obf-1220).
  Topic addTopic(String areaId, String name, {String? starter}) {
    if (areaById(areaId) == null) {
      throw ArgumentError.value(areaId, 'areaId', 'not an Area');
    }
    if (!store.mayManage(areaId)) {
      throw StateError('not a Manager of $areaId');
    }
    final trimmed = _name(name);
    _refuseTaken(trimmed, areaId, null);
    final id = store.batch(() => _appendTopic(areaId, trimmed, starter));
    return topicById(id) ??
        (throw StateError('$id does not read back after it was written'));
  }

  /// Renames the Area or Topic [id]; [NameTaken] when another Area, or
  /// another Topic of its Area, has that name (obf-1220). Its own name,
  /// in any case, is always free: a duplicate that arrived stays as it is.
  void rename(String id, String name) {
    final trimmed = _name(name);
    final ({String? areaId, String name}) held;
    if (areaById(id) case final area?) {
      held = (areaId: null, name: area.name);
    } else if (topicById(id) case final topic?) {
      held = (areaId: topic.areaId, name: topic.name);
    } else {
      throw ArgumentError.value(id, 'id', 'not an Area or Topic');
    }
    if (nameKey(held.name) != nameKey(trimmed)) {
      _refuseTaken(trimmed, held.areaId, id);
    }
    store.append(id, PlaceKeys.name, trimmed);
  }

  /// [name] trimmed, or with " (2)", " (3)" and so on after it when an
  /// Area is called so already ([nameKey]): the name of an Area the app
  /// makes itself on this Device (obf-1220), which is never refused.
  String freeAreaName(String name) {
    final trimmed = _name(name);
    final taken = {for (final area in areas()) nameKey(area.name)};
    if (!taken.contains(nameKey(trimmed))) return trimmed;
    for (var n = 2; ; n++) {
      final candidate = '$trimmed ($n)';
      if (!taken.contains(nameKey(candidate))) return candidate;
    }
  }

  /// [name] as the names of places compare (obf-1220): without the
  /// spaces at its ends, in lower case ([Findings.lowered]), so "Garden"
  /// and "garden " are the same name.
  static String nameKey(String name) => Findings.lowered(name.trim());

  /// Sets or clears the colour of the Area [areaId].
  void setColour(String areaId, String? colour) {
    _requireArea(areaId);
    store.append(areaId, PlaceKeys.colour, colour);
  }

  /// Sets or clears the icon of the Area [areaId].
  void setIcon(String areaId, String? icon) {
    _requireArea(areaId);
    store.append(areaId, PlaceKeys.icon, _icon(icon));
  }

  /// Sets or clears the icon of the Topic [topicId] (obf-1156), stored as
  /// an Area's: an older app keeps it, as it writes only the fields it
  /// changes.
  void setTopicIcon(String topicId, String? icon) {
    if (topicById(topicId) == null) {
      throw ArgumentError.value(topicId, 'topicId', 'not a Topic');
    }
    store.append(topicId, PlaceKeys.icon, _icon(icon));
  }

  /// [icon] as it is stored: one of [areaIcons] or one emoji
  /// ([areaEmoji], obf-1426); anything else is refused.
  static String? _icon(String? icon) => icon == null || areaIcons.contains(icon)
      ? icon
      : areaEmoji(icon) ??
            (throw ArgumentError.value(
              icon,
              'icon',
              'neither one of areaIcons nor one emoji',
            ));

  /// The Area [id], or null when there is none.
  Area? areaById(String id) {
    final fields = store.currentFields(id);
    if (fields[PlaceKeys.type] != PlaceKeys.typeArea) return null;
    return Area(
      id: id,
      name: fields[PlaceKeys.name] ?? '',
      starter: fields[PlaceKeys.starter],
      colour: fields[PlaceKeys.colour],
      icon: fields[PlaceKeys.icon],
    );
  }

  /// The Topic [id], or null when there is none or its Area is gone.
  Topic? topicById(String id) {
    final fields = store.currentFields(id);
    if (fields[PlaceKeys.type] != PlaceKeys.typeTopic) return null;
    final areaId = fields[PlaceKeys.area];
    if (areaId == null || areaById(areaId) == null) return null;
    return Topic(
      id: id,
      areaId: areaId,
      name: fields[PlaceKeys.name] ?? '',
      starter: fields[PlaceKeys.starter],
      icon: fields[PlaceKeys.icon],
    );
  }

  /// Every Area, by stored name.
  List<Area> areas() {
    final areas = [
      for (final id in store.entitiesOfType(PlaceKeys.typeArea)) ?areaById(id),
    ];
    areas.sort((a, b) => a.name.compareTo(b.name));
    return areas;
  }

  /// The Topics of the Area [areaId], by stored name.
  List<Topic> topics(String areaId) {
    // None while the Area is gone ([topicById]); every Topic's fields
    // read at once, not one by one (obf-1069), in the order
    // [Store.entitiesOfType] lists them.
    if (areaById(areaId) == null) return [];
    final ever = store.everOfType(PlaceKeys.typeTopic);
    final fields = store.currentFieldsOf(ever);
    final topics = [
      for (final id in ever)
        if (fields[id] case final held?
            when held[PlaceKeys.type] == PlaceKeys.typeTopic &&
                held[PlaceKeys.area] == areaId)
          Topic(
            id: id,
            areaId: areaId,
            name: held[PlaceKeys.name] ?? '',
            starter: held[PlaceKeys.starter],
            icon: held[PlaceKeys.icon],
          ),
    ];
    topics.sort((a, b) => a.name.compareTo(b.name));
    return topics;
  }

  /// How many Notes sit in [id]; for an Area, its Topics' Notes count too.
  /// Told from their fields, without making a Note (obf-1093).
  int notesInside(String id) => Notes(store).countInside(id);

  /// Deletes the Topic [topicId]; its Notes go where [notesGo] says.
  void deleteTopic(String topicId, NotesGo notesGo) {
    final topic = topicById(topicId);
    if (topic == null) {
      throw ArgumentError.value(topicId, 'topicId', 'not a Topic');
    }
    store.batch(() {
      _moveNotes(topicId, notesGo, topic.areaId);
      store.append(topicId, PlaceKeys.type, null);
    });
  }

  /// Deletes the Area [areaId] with its Topics; their Notes go where
  /// [notesGo] says: back to Unsorted or into the trash. Each Note goes
  /// in a transaction of its own, then the Area with its Topics in one
  /// more (obf-1093), so another connection to the database, such as the
  /// app's while this runs beside it, waits at most for one Note;
  /// [progress] hears how many have gone.
  void deleteArea(String areaId, NotesGo notesGo, {MoveProgress? progress}) {
    deleteAreaStopping(areaId, notesGo, progress: progress);
  }

  /// As [deleteArea], asking [stop] before each Note (obf-1078): once it
  /// says so, the Notes gone stay where they went, the others and the
  /// Area with its Topics stay, and it answers false; true once the Area
  /// is deleted.
  bool deleteAreaStopping(
    String areaId,
    NotesGo notesGo, {
    MoveProgress? progress,
    Stopping? stop,
  }) {
    _requireArea(areaId);
    if (notesGo == NotesGo.area) {
      throw ArgumentError.value(notesGo, 'notesGo', 'an Area has no Area');
    }
    if (!_moveNotes(areaId, notesGo, null, progress, stop)) return false;
    store.batch(() {
      for (final topic in topics(areaId)) {
        store.append(topic.id, PlaceKeys.type, null);
      }
      store.append(areaId, PlaceKeys.type, null);
    });
    return true;
  }

  /// Whether the Area or Topic [from] may be merged into [into]
  /// ([mergePlace], obf-1221): two Areas, or two Topics of one Area, of
  /// one name ([nameKey]); this Device a Manager of their Areas
  /// ([SharedAreas.mayManage]); two Areas shared alike ([sameSharing]);
  /// and no Legacy space. An Area Lock is the apps' to ask, as Grooming's
  /// `locked` says.
  bool mayMerge(String from, String into) {
    if (from == into || store.isLegacySpace) return false;
    if ((areaById(from), areaById(into)) case (final a?, final b?)) {
      return nameKey(a.name) == nameKey(b.name) && mayJoin(a.id, b.id);
    }
    if ((topicById(from), topicById(into)) case (final a?, final b?)) {
      return a.areaId == b.areaId &&
          nameKey(a.name) == nameKey(b.name) &&
          store.mayManage(a.areaId);
    }
    return false;
  }

  /// Whether the Areas [a] and [b] may become one, whatever their names
  /// (obf-1221, obf-1222): this Device a Manager of both and both shared
  /// alike ([sameSharing]).
  @internal
  bool mayJoin(String a, String b) =>
      store.mayManage(a) && store.mayManage(b) && sameSharing(a, b);

  /// Whether the Areas [a] and [b] are shared alike (obf-1221): both
  /// with nobody, or both with the same Devices, each holding the same
  /// grant, the person and the role, and none of them a grant that needs
  /// a newer version of the app ([Grant.newer]). What a Note moved from
  /// one to the other allows anyone then stays as it was.
  bool sameSharing(String a, String b) {
    final shared = store.isShared(a);
    if (shared != store.isShared(b)) return false;
    if (!shared) return true;
    Map<String, String>? held(String area) {
      final grants = store.grantsOf(area);
      if (grants == null) return null;
      final out = <String, String>{};
      for (final device in grants.devices) {
        final grant = grants.grantOf(device);
        if (grant == null) continue;
        if (grant.newer) return null;
        out[device] = grant.encode();
      }
      return out;
    }

    final (x, y) = (held(a), held(b));
    if (x == null || y == null || x.length != y.length) return false;
    return x.entries.every((e) => y[e.key] == e.value);
  }

  /// Merges the Area or Topic [from] into [into] (obf-1221), in one
  /// batch, where [mayMerge] allows it ([StateError] where not,
  /// [ArgumentError] for what is no place). Every Note filed in [from],
  /// those in the trash and merged ones too, is filed into [into]. Of two
  /// Areas, each Topic of [from] goes into [into], the first written
  /// first, or merges into a Topic of [into] of its name ([nameKey]), the
  /// first written of them, as a Topic merges; and [into] is Hidden from
  /// AI afterwards when [from] was. Last, [from] is deleted, as Delete
  /// does. [into] keeps its name, colour and icon; a star or a place in
  /// the person's order of what is gone reads as nothing, as after
  /// Delete.
  void mergePlace(String from, String into) {
    for (final (id, name) in [(from, 'from'), (into, 'into')]) {
      if (!isPlace(id)) {
        throw ArgumentError.value(id, name, 'not an Area or Topic');
      }
    }
    if (!mayMerge(from, into)) {
      throw StateError('$from may not be merged into $into');
    }
    store.batch(() {
      if (areaById(from) == null) {
        _mergeTopic(from, into);
        return;
      }
      joinArea(from, into);
    });
  }

  /// The writes of [mergePlace] for the Area [from] merged into the Area
  /// [into], in one batch and without its checks: also for the help
  /// Areas of one person (obf-1222, `HelpNotes.joinAliases`), which may
  /// carry two names.
  @internal
  void joinArea(String from, String into) {
    store.batch(() {
      final kept = {for (final topic in topics(into)) topic.id: topic.name};
      final named = <String, String>{};
      for (final id in byAge(kept.keys)) {
        named.putIfAbsent(nameKey(kept[id] ?? ''), () => id);
      }
      final moving = {for (final topic in topics(from)) topic.id: topic.name};
      for (final id in byAge(moving.keys)) {
        final key = nameKey(moving[id] ?? '');
        if (named[key] case final same?) {
          _mergeTopic(id, same);
        } else {
          store.append(id, PlaceKeys.area, into);
          named[key] = id;
        }
      }
      refile(from, into);
      if (store.isMarkedHiddenFromAi(from) &&
          !store.isMarkedHiddenFromAi(into) &&
          store.mayHideFromAi(into)) {
        store.setHiddenFromAi(into, true);
      }
      store.append(from, PlaceKeys.type, null);
    });
  }

  /// [ids] of Areas and Topics in the order a merge keeps them (obf-1221):
  /// a help Area first ([HelpNotes], whose Notes go to it by its id),
  /// then by when each was first written ([firstWritten]), those the log
  /// does not date last, by id among equals.
  List<String> byAge(Iterable<String> ids) {
    final dated = [for (final id in ids) (id, firstWritten(id))];
    dated.sort((a, b) {
      final help = (a.$1.startsWith(_helpArea) ? 0 : 1).compareTo(
        b.$1.startsWith(_helpArea) ? 0 : 1,
      );
      if (help != 0) return help;
      final byDate = switch ((a.$2, b.$2)) {
        (final x?, final y?) => x.compareTo(y),
        (null, null) => 0,
        (null, _) => 1,
        (_, null) => -1,
      };
      return byDate != 0 ? byDate : a.$1.compareTo(b.$1);
    });
    return [for (final (id, _) in dated) id];
  }

  /// When the Area or Topic [id] was first written: the earliest date of
  /// its `$type` as an Area or a Topic in the log; null when the log has
  /// none, as for one that only waits as a Pending Change.
  DateTime? firstWritten(String id) {
    DateTime? since;
    for (final e in store.loggedHistory(id)) {
      if (e.field != PlaceKeys.type ||
          (e.value != PlaceKeys.typeArea && e.value != PlaceKeys.typeTopic)) {
        continue;
      }
      if (since == null || e.date.isBefore(since)) since = e.date;
    }
    return since;
  }

  /// The start of the id of a help Area (`HelpNotes.areaId`).
  static const _helpArea = 'area:help-';

  /// Whether [id] is a help Area's (obf-1250): one person's or one of its
  /// aliases (`HelpNotes.areaId`).
  static bool isHelpArea(String id) => id.startsWith(_helpArea);

  /// Merges the Topic [from] into the Topic [into], inside a batch: its
  /// Notes are filed into [into], then it is deleted.
  void _mergeTopic(String from, String into) {
    refile(from, into);
    store.append(from, PlaceKeys.type, null);
  }

  /// Files every Note whose place is [place] now into [to], those in the
  /// trash and merged ones too, so none comes back into a place that is
  /// gone; by id. Also for Notes still filed in a help Area that is gone
  /// (obf-1222, `HelpNotes.joinAliases`).
  @internal
  void refile(String place, String to) {
    final ever = store.everWith(NoteKeys.place, place).toList()..sort();
    final fields = store.currentFieldsOf(ever);
    for (final id in ever) {
      final held = fields[id];
      if (held == null ||
          held[NoteKeys.type] != NoteKeys.typeNote ||
          held[NoteKeys.place] != place) {
        continue;
      }
      store.append(id, NoteKeys.place, to);
    }
  }

  /// Plants the Starter Set entries whose slugs are in [picked]. A Topic
  /// is planted only together with its Area.
  ///
  /// Every Device plants a starter Area or Topic under the same id
  /// ([starterId]) and dated [starterDate]: two Devices that both planted
  /// it hold one place after a sync, not two, and whatever the user did
  /// to it on any Device (a rename, a colour, deleting it) is dated later
  /// and wins over any planting.
  void plantStarterSet(Set<String> picked) {
    store.batch(() {
      for (final area in starterSet) {
        if (!picked.contains(area.slug)) continue;
        final areaId = starterId(PlaceKeys.typeArea, area.slug);
        _plant(areaId, PlaceKeys.typeArea, area.name, area.slug);
        for (final topic in area.topics) {
          if (!picked.contains(topic.slug)) continue;
          final topicId = starterId(PlaceKeys.typeTopic, topic.slug);
          if (_plant(topicId, PlaceKeys.typeTopic, topic.name, topic.slug)) {
            store.append(topicId, PlaceKeys.area, areaId, date: starterDate);
          }
        }
      }
    });
  }

  /// Whether the Starter Set is still to be offered: this Device never
  /// offered it, and no Areas arrived from another Device meanwhile.
  bool get starterSetDue => !store.starterSetOffered && areas().isEmpty;

  /// The id every Device plants the starter place [slug] of [type] under.
  static String starterId(String type, String slug) => '$type:starter-$slug';

  /// The date of every planting: before anything a user does.
  static final starterDate = DateTime.utc(2000);

  /// Writes the starter place [id] unless this Device holds it already,
  /// planted here or arrived by sync; returns whether it wrote it.
  bool _plant(String id, String type, String name, String slug) {
    if (store.history(id).isNotEmpty) return false;
    store.append(id, PlaceKeys.type, type, date: starterDate);
    store.append(id, PlaceKeys.name, name, date: starterDate);
    store.append(id, PlaceKeys.starter, slug, date: starterDate);
    return true;
  }

  /// Whether [id] is an Area or a Topic that exists.
  bool isPlace(String id) => areaById(id) != null || topicById(id) != null;

  /// Every Area and Topic that exists, by id: those [isPlace] holds for,
  /// read at once for a list of many Notes (obf-1069).
  Set<String> ids() {
    final areas = store.currentFieldsOfType(PlaceKeys.typeArea).keys.toSet();
    return {
      ...areas,
      for (final MapEntry(key: id, value: fields)
          in store.currentFieldsOfType(PlaceKeys.typeTopic).entries)
        if (areas.contains(fields[PlaceKeys.area])) id,
    };
  }

  List<Note> _notesInside(String id) => Notes(store).inside(id);

  /// Sends the Notes inside [id] where [notesGo] says, each Note in a
  /// transaction of its own unless a batch holds them all; [areaId] is
  /// where [NotesGo.area] leads. [progress] hears how many have gone;
  /// [stop] is asked before each, and false is answered once it said so.
  bool _moveNotes(
    String id,
    NotesGo notesGo,
    String? areaId, [
    MoveProgress? progress,
    Stopping? stop,
  ]) {
    final notes = _notesInside(id);
    if (notesGo == NotesGo.trash) {
      // With their Routines and Reminders, as every deletion (#262), those
      // read once for all of them (obf-1093).
      return Routines(store)
          .trashNotesStopping(notes, progress: progress, stop: stop);
    }
    progress?.call(0, notes.length);
    for (final (i, note) in notes.indexed) {
      if (stop?.call() ?? false) return false;
      store.batch(() {
        if (notesGo == NotesGo.area) {
          store.append(note.id, NoteKeys.place, areaId);
          return;
        }
        // Back to Unsorted, even when it spawned a Routine (CONTEXT.md).
        store.append(note.id, NoteKeys.place, null);
        if (note.spawned) store.append(note.id, NoteKeys.spawned, null);
      });
      progress?.call(i + 1, notes.length);
    }
    return true;
  }

  // The writes behind addArea and addTopic, for use inside one batch.
  String _appendArea(String name, String? starter) {
    final id = 'area:${Store.newId()}';
    store.append(id, PlaceKeys.type, PlaceKeys.typeArea);
    store.append(id, PlaceKeys.name, name);
    if (starter != null) store.append(id, PlaceKeys.starter, starter);
    return id;
  }

  String _appendTopic(String areaId, String name, String? starter) {
    final id = 'topic:${Store.newId()}';
    store.append(id, PlaceKeys.type, PlaceKeys.typeTopic);
    store.append(id, PlaceKeys.area, areaId);
    store.append(id, PlaceKeys.name, name);
    if (starter != null) store.append(id, PlaceKeys.starter, starter);
    return id;
  }

  /// Throws [NameTaken] when an Area other than [except] has [name], or,
  /// given [areaId], a Topic of that Area other than [except]. Only
  /// places that exist count; what arrived from elsewhere is never
  /// checked here.
  void _refuseTaken(String name, String? areaId, String? except) {
    final key = nameKey(name);
    final held = areaId == null
        ? [for (final area in areas()) (id: area.id, name: area.name)]
        : [
            for (final topic in topics(areaId))
              (id: topic.id, name: topic.name),
          ];
    for (final place in held) {
      if (place.id != except && nameKey(place.name) == key) {
        throw NameTaken(place.id);
      }
    }
  }

  void _requireArea(String id) {
    if (areaById(id) == null) {
      throw ArgumentError.value(id, 'id', 'not an Area');
    }
  }

  static String _name(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(name, 'name', 'must not be empty');
    }
    return trimmed;
  }
}
