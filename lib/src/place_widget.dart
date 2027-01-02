import 'dart:math' as math;

import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'l10n.dart';
import 'place_names.dart';

/// One Area, Topic or Note a home-screen place widget can show
/// (obf-1329): its look while its Area is not locked; only its id and
/// kind while it is, the home screen being as public as the lock
/// screen.
class WidgetPlace {
  static const area = 'area';
  static const topic = 'topic';
  static const note = 'note';

  final String id;

  /// [area], [topic] or [note].
  final String kind;

  /// Whether it lies in a locked Area: the tile shows only a lock and
  /// "Locked", and no picker offers it.
  final bool locked;

  /// Its name as the app shows it: the Area's or Topic's, the first
  /// line of the Note's text.
  final String name;

  /// Where it lies, shown under its name in the picker: a Topic's Area,
  /// a Note's Area or "Area / Topic"; empty for an Area and an Unsorted
  /// Note.
  final String within;

  /// Its icon as an emoji ([placeGlyph]), which every home screen draws.
  final String glyph;

  /// Its Area's colour as `RRGGBB`, and the colour of the words on it;
  /// null without one, the tile then in the home screen's own look.
  final String? colour;
  final String? ink;

  const WidgetPlace({
    required this.id,
    required this.kind,
    this.locked = false,
    this.name = '',
    this.within = '',
    this.glyph = '',
    this.colour,
    this.ink,
  });

  /// One in a locked Area: nothing but what it is.
  const WidgetPlace.locked({required this.id, required this.kind})
    : locked = true,
      name = '',
      within = '',
      glyph = '',
      colour = null,
      ink = null;

  Map<String, Object?> toMap() => locked
      ? {'id': id, 'kind': kind, 'locked': true}
      : {
          'id': id,
          'kind': kind,
          'name': name,
          if (within.isNotEmpty) 'within': within,
          'glyph': glyph,
          'colour': ?colour,
          'ink': ?ink,
        };
}

/// What the home-screen place widgets read (obf-1329), handed to the
/// platform as the Agenda widget's snapshot is: every Area in the
/// person's own order, each with its Topics, then the starred Notes; the
/// words a tile shows for a locked place and for one that is gone. The
/// widget's picker offers those not [WidgetPlace.locked]; a tile keeps
/// only its place's id and looks it up here each time it shows, so a
/// rename, a new colour or a lock reaches it, and one no longer listed
/// shows as gone.
class PlaceWidgetList {
  /// The version of its structure (ADR 0034): 1, so `v` is not
  /// written; a later one writes it.
  static const version = 1;

  final List<WidgetPlace> places;

  /// "Locked", under the lock of a place in a locked Area.
  final String locked;

  /// "Not available here", on a tile whose place is gone.
  final String gone;

  const PlaceWidgetList({
    required this.places,
    required this.locked,
    required this.gone,
  });

  /// The list of [store] now, in the words of [t]. A Topic or Note in a
  /// locked Area, and a locked Area itself, keep only their id, whether
  /// the Area is open in the app or not.
  factory PlaceWidgetList.of(Store store, AppLocalizations t) {
    final places = Places(store);
    final areas = store.areasInOrder(shown: (area) => areaName(t, area));
    final byId = {for (final area in areas) area.id: area};
    final locks = AreaLocks(store);
    String? ink(String? colour) => colour == null ? null : inkOn(colour);
    WidgetPlace noteOf(Note note) {
      if (locks.lockedAreaOf(note) != null) {
        return WidgetPlace.locked(id: note.id, kind: WidgetPlace.note);
      }
      final topic = places.topicById(note.place ?? '');
      final area = byId[topic?.areaId ?? note.place];
      final colour = _colour(area?.colour);
      return WidgetPlace(
        id: note.id,
        kind: WidgetPlace.note,
        name: noteText(t, note).trim().split('\n').first.trim(),
        within: [
          if (area != null) areaName(t, area),
          if (topic != null) topicName(t, topic),
        ].join(' / '),
        glyph: noteGlyph,
        colour: colour,
        ink: ink(colour),
      );
    }

    return PlaceWidgetList(
      places: [
        for (final area in areas)
          if (store.isAreaLocked(area.id)) ...[
            WidgetPlace.locked(id: area.id, kind: WidgetPlace.area),
            for (final topic in places.topics(area.id))
              WidgetPlace.locked(id: topic.id, kind: WidgetPlace.topic),
          ] else ...[
            WidgetPlace(
              id: area.id,
              kind: WidgetPlace.area,
              name: areaName(t, area),
              glyph: placeGlyph(area.icon) ?? areaGlyph,
              colour: _colour(area.colour),
              ink: ink(_colour(area.colour)),
            ),
            for (final topic in places.topics(area.id))
              WidgetPlace(
                id: topic.id,
                kind: WidgetPlace.topic,
                name: topicName(t, topic),
                within: areaName(t, area),
                glyph: placeGlyph(topic.icon) ?? topicGlyph,
                colour: _colour(area.colour),
                ink: ink(_colour(area.colour)),
              ),
          ],
        // Every starred Note, those in locked Areas too, so a tile of
        // one shows "Locked" rather than gone.
        for (final note in store.favourites().notes) noteOf(note),
      ],
      locked: t.areaLocked,
      gone: t.linkNotAvailable,
    );
  }

  Map<String, Object?> toMap() => {
    'locked': locked,
    'gone': gone,
    'places': [for (final place in places) place.toMap()],
  };

  /// [hex] when it reads as `RRGGBB`, upper case; else null.
  static String? _colour(String? hex) {
    if (hex == null || hex.length != 6) return null;
    if (int.tryParse(hex, radix: 16) == null) return null;
    return hex.toUpperCase();
  }
}

/// The glyph of an Area without an icon, of a Topic without one, and of
/// every Note.
const areaGlyph = '🗂️';
const topicGlyph = '📁';
const noteGlyph = '📝';

/// The words' colour on the tile coloured [colour], `RRGGBB`: white on a
/// dark one, the app's near black on a light one.
String inkOn(String colour) {
  final value = int.parse(colour, radix: 16);
  double linear(int channel) {
    final c = channel / 255;
    return c <= 0.04045
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  final luminance =
      0.2126 * linear((value >> 16) & 0xFF) +
      0.7152 * linear((value >> 8) & 0xFF) +
      0.0722 * linear(value & 0xFF);
  // Where white and near black stand out alike.
  return luminance > 0.179 ? '1B1F1E' : 'FFFFFF';
}

/// How a home screen draws each of the core's [areaIcons]: an emoji
/// near the Material icon the app draws (`areaIconData`), as no home
/// screen has the app's icons; null for no icon or an unknown key.
String? placeGlyph(String? key) => switch (key) {
  'home' => '🏠',
  'kitchen' => '🍳',
  'cleaning' => '🧹',
  'laundry' => '🧺',
  'bed' => '🛏️',
  'repairs' => '🔧',
  'garden' => '🌳',
  'sofa' => '🛋️',
  'chair' => '🪑',
  'bath' => '🛁',
  'shower' => '🚿',
  'toilet' => '🚻',
  'door' => '🚪',
  'window' => '🪟',
  'stairs' => '🪜',
  'heating' => '🌡️',
  'water' => '💧',
  'plug' => '🔌',
  'recycling' => '♻️',
  'tools' => '🛠️',
  'painting' => '🖍️',
  'ironing' => '👔',
  'tv' => '📺',
  'flats' => '🏢',
  'lock' => '🔒',
  'boxes' => '📦',
  'food' => '🍽️',
  'coffee' => '☕',
  'cake' => '🎂',
  'pizza' => '🍕',
  'burger' => '🍔',
  'icecream' => '🍨',
  'bread' => '🥐',
  'egg' => '🥚',
  'wine' => '🍷',
  'beer' => '🍺',
  'soup' => '🍲',
  'grill' => '🍖',
  'cookie' => '🍪',
  'health' => '❤️',
  'doctor' => '🏥',
  'medication' => '💊',
  'relax' => '🧘',
  'sport' => '🏋️',
  'running' => '🏃',
  'cycling' => '🚲',
  'heartbeat' => '💓',
  'vaccine' => '💉',
  'wheelchair' => '♿',
  'walking' => '🚶',
  'sleep' => '🌙',
  'eye' => '👁️',
  'ear' => '👂',
  'plaster' => '🩹',
  'hands' => '🧼',
  'meditation' => '🪷',
  'money' => '💰',
  'shopping' => '🛒',
  'bank' => '🏦',
  'receipt' => '🧾',
  'gift' => '🎁',
  'card' => '💳',
  'cash' => '💵',
  'wallet' => '👛',
  'bag' => '🛍️',
  'shop' => '🏪',
  'growth' => '📈',
  'percent' => '💯',
  'insurance' => '🛡️',
  'contract' => '🤝',
  'diamond' => '💎',
  'clothes' => '👗',
  'ticket' => '🎫',
  'family' => '👪',
  'kids' => '👶',
  'meetings' => '👥',
  'party' => '🎉',
  'phone' => '📱',
  'mail' => '✉️',
  'person' => '👤',
  'friends' => '👫',
  'oldpeople' => '🧓',
  'pram' => '🍼',
  'chat' => '💬',
  'call' => '📞',
  'smile' => '🙂',
  'help' => '🤲',
  'church' => '⛪',
  'mosque' => '🕌',
  'synagogue' => '🕍',
  'temple' => '🛕',
  'globe' => '🌍',
  'pets' => '🐾',
  'plants' => '🌸',
  'sun' => '☀️',
  'beetle' => '🐞',
  'bird' => '🐦',
  'rabbit' => '🐰',
  'fish' => '🐟',
  'tree' => '🌲',
  'grass' => '🌱',
  'leaf' => '🍃',
  'farm' => '🚜',
  'mountain' => '🏔️',
  'sea' => '🌊',
  'snow' => '❄️',
  'cloud' => '☁️',
  'storm' => '⛈️',
  'volcano' => '🌋',
  'car' => '🚗',
  'travel' => '✈️',
  'bus' => '🚌',
  'train' => '🚆',
  'boat' => '⛵',
  'beach' => '🏖️',
  'map' => '🗺️',
  'hotel' => '🏨',
  'motorbike' => '🏍️',
  'scooter' => '🛴',
  'lorry' => '🚚',
  'campervan' => '🚐',
  'rocket' => '🚀',
  'luggage' => '🧳',
  'rucksack' => '🎒',
  'compass' => '🧭',
  'pin' => '📍',
  'signpost' => '🪧',
  'fuel' => '⛽',
  'parking' => '🅿️',
  'anchor' => '⚓',
  'castle' => '🏰',
  'idcard' => '🪪',
  'lights' => '🚦',
  'work' => '💼',
  'school' => '🎓',
  'computer' => '💻',
  'book' => '📖',
  'science' => '🧪',
  'idea' => '💡',
  'code' => '⌨️',
  'document' => '📄',
  'event' => '📅',
  'folder' => '📁',
  'clip' => '📎',
  'pencil' => '✏️',
  'calculator' => '🧮',
  'printer' => '🖨️',
  'clock' => '🕐',
  'chart' => '📊',
  'factory' => '🏭',
  'law' => '⚖️',
  'microscope' => '🔬',
  'megaphone' => '📣',
  'languages' => '🈯',
  'maths' => '➗',
  'robot' => '🤖',
  'music' => '🎵',
  'photo' => '📷',
  'movie' => '🎬',
  'games' => '🎮',
  'art' => '🎨',
  'crafts' => '🖌️',
  'hiking' => '🥾',
  'football' => '⚽',
  'piano' => '🎹',
  'headphones' => '🎧',
  'microphone' => '🎤',
  'radio' => '📻',
  'theatre' => '🎭',
  'museum' => '🏛️',
  'puzzle' => '🧩',
  'dice' => '🎲',
  'scissors' => '✂️',
  'basketball' => '🏀',
  'tennis' => '🎾',
  'volleyball' => '🏐',
  'golf' => '⛳',
  'swimming' => '🏊',
  'sailing' => '🚤',
  'surfing' => '🏄',
  'skiing' => '⛷️',
  'martialarts' => '🥋',
  'fishing' => '🎣',
  'nightout' => '🪩',
  'trophy' => '🏆',
  'racing' => '🏁',
  'star' => '⭐',
  'flag' => '🚩',
  'bolt' => '⚡',
  'key' => '🔑',
  'brain' => '🧠',
  'bell' => '🔔',
  'warning' => '⚠️',
  'question' => '❓',
  'magic' => '✨',
  'hourglass' => '⏳',
  'bookmark' => '🔖',
  'fire' => '🔥',
  'heartbroken' => '💔',
  'award' => '🏅',
  'pushpin' => '📌',
  // An emoji of the person's own (obf-1426).
  final own? => areaEmoji(own),
  null => null,
};
