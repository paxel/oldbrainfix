import 'notes.dart';
import 'person_settings.dart';
import 'places.dart';
import 'profiles.dart';
import 'store.dart';

/// Where the stars lie in the log (obf-1208).
abstract final class StarKeys {
  /// The id prefix, before the id of the starred Area, Topic or Note:
  /// `star:<id>`, outside every Area like an Override, so it is sealed
  /// under the personal key, goes only to the user's own Devices, and
  /// only what they wrote counts.
  static const prefix = 'star:';

  /// The entity holding the star of the Area, Topic or Note [id].
  static String of(String id) => '$prefix$id';

  /// On that entity: [on] while it is starred; absent, null or any other
  /// value for none.
  static const starred = 'starred';

  static const on = 'on';
}

/// What the place Favourites shows (obf-1208): the starred Areas in the
/// person's own order ([PersonSettings.areasInOrder]); the starred Topics
/// in the order of their Areas there, by stored name within one Area and
/// by id within one name; the starred Notes newest capture first, by id
/// within one capture time.
typedef Favourites = ({List<Area> areas, List<Topic> topics, List<Note> notes});

/// The star on an Area, a Topic or a Note (obf-1208): the user's own, on
/// all of their own Devices, kept as an Override is, so in a Shared Area
/// each person stars for themselves. Decided from the log alone, by the
/// stars the user's own Devices wrote, so a pending change stars nothing.
extension Stars on Store {
  /// Whether the Area, Topic or Note [id] is starred.
  bool isStarred(String id) =>
      currentByOwn(StarKeys.of(id), StarKeys.starred) == StarKeys.on;

  /// The ids of everything starred, in id order, whether it still exists
  /// or not: read from the stars alone, never from every Note.
  Set<String> starredIds() {
    final own = <String, bool>{};
    return {
      for (final entity in entitiesWithPrefix(StarKeys.prefix))
        if (currentByOwn(entity, StarKeys.starred, own) == StarKeys.on)
          entity.substring(StarKeys.prefix.length),
    };
  }

  /// Whether a star may be set on [id], as the apps offer it: an Area, a
  /// Topic, or a Note neither in the trash nor merged, whatever the role
  /// in its Area.
  bool mayStar(String id) {
    final places = Places(this);
    if (id.startsWith('area:')) return places.areaById(id) != null;
    if (id.startsWith('topic:')) return places.topicById(id) != null;
    if (!id.startsWith('note:')) return false;
    final note = Notes(this).byId(id);
    return note != null && !note.isTrashed && !note.isMerged;
  }

  /// Stars the Area, Topic or Note [id], or takes the star off, for all
  /// of the user's own Devices; the same again writes nothing. Taking it
  /// off is never refused; setting it throws an [ArgumentError] where
  /// [mayStar] says no.
  void setStarred(String id, bool starred) {
    if (isStarred(id) == starred) return;
    if (starred && !mayStar(id)) {
      throw ArgumentError.value(id, 'id', 'not an Area, Topic or Note');
    }
    append(StarKeys.of(id), StarKeys.starred, starred ? StarKeys.on : null);
  }

  /// What the place Favourites shows ([Favourites]): only what is
  /// starred is read, so many Notes cost nothing. Left out: a Note in the
  /// trash or merged, a place that is gone and what no longer exists;
  /// the Topics and Notes of an Area of [closed], the locked Areas not
  /// open now, as from every list (Area Locks), while such an Area itself
  /// stays, as in the Areas list. [shown] gives each Area the name the
  /// app shows, as for [PersonSettings.areasInOrder].
  Favourites favourites({
    Set<String> closed = const {},
    String Function(Area area)? shown,
  }) {
    final starred = starredIds();
    final places = Places(this);
    final placed = starred.any(
      (id) => id.startsWith('area:') || id.startsWith('topic:'),
    );
    final inOrder = placed ? areasInOrder(shown: shown) : const <Area>[];
    final rank = {for (final (i, area) in inOrder.indexed) area.id: i};
    final topics = [
      for (final id in starred)
        if (id.startsWith('topic:'))
          if (places.topicById(id) case final topic?
              when !closed.contains(topic.areaId))
            topic,
    ];
    topics.sort((a, b) {
      final byArea = (rank[a.areaId] ?? inOrder.length).compareTo(
        rank[b.areaId] ?? inOrder.length,
      );
      if (byArea != 0) return byArea;
      final byName = a.name.compareTo(b.name);
      return byName != 0 ? byName : a.id.compareTo(b.id);
    });
    final noteIds = [
      for (final id in starred)
        if (id.startsWith('note:')) id,
    ];
    final notes = [
      if (noteIds.isNotEmpty)
        for (final note in Notes(this).byIds(noteIds).values)
          if (!note.isTrashed &&
              !note.isMerged &&
              !closed.contains(_areaOf(places, note)))
            note,
    ];
    notes.sort((a, b) {
      final byCapture = b.captured.compareTo(a.captured);
      return byCapture != 0 ? byCapture : a.id.compareTo(b.id);
    });
    return (
      areas: [
        for (final area in inOrder)
          if (starred.contains(area.id)) area,
      ],
      topics: topics,
      notes: notes,
    );
  }

  /// The Area [note] is filed in, directly or through a Topic; null for
  /// one filed nowhere.
  static String? _areaOf(Places places, Note note) {
    final place = note.place;
    if (place == null) return null;
    return places.topicById(place)?.areaId ?? place;
  }
}
