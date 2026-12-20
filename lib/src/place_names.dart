import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';

/// Display-time translation of the Starter Set (Catlog's ADR 0005): a
/// planted Area shows in the device language while its stored name is
/// still the canonical English one. Once the user renamed it, or when the
/// user made it, the typed name shows, untranslated.
String areaName(AppLocalizations t, Area area) =>
    _shown(t, area.starter, area.name);

/// Like [areaName], for a Topic.
String topicName(AppLocalizations t, Topic topic) =>
    _shown(t, topic.starter, topic.name);

/// [areaName] for a slug and name of the Starter Set itself.
String starterName(AppLocalizations t, StarterPlace place) =>
    _shown(t, place.slug, place.name);

/// [areaName] for an Area known only by its Starter Set [slug] and its
/// stored [name], as an Area offered from afar (#108).
String offeredAreaName(AppLocalizations t, String? slug, String name) =>
    _shown(t, slug, name);

/// The names [areaName] and [topicName] show for the Areas and Topics of
/// [places], by id, where they are not the stored ones: what a search's
/// `+area:` and `+topic:` know them by too (obf-1360).
Map<String, String> shownPlaceNames(AppLocalizations t, Places places) => {
  for (final area in places.areas()) ...{
    if (areaName(t, area) case final shown when shown != area.name)
      area.id: shown,
    for (final topic in places.topics(area.id))
      if (topicName(t, topic) case final shown when shown != topic.name)
        topic.id: shown,
  },
};

String _shown(AppLocalizations t, String? slug, String name) {
  if (slug == null || name != _canonical[slug]) return name;
  return _translated(t, slug) ?? name;
}

final _canonical = {
  for (final area in starterSet) ...{
    area.slug: area.name,
    for (final topic in area.topics) topic.slug: topic.name,
  },
};

String? _translated(AppLocalizations t, String slug) => switch (slug) {
  'household' => t.starterHousehold,
  'kitchen' => t.starterKitchen,
  'garden' => t.starterGarden,
  'cleaning' => t.starterCleaning,
  'work' => t.starterWork,
  'meetings' => t.starterMeetings,
  'to-sort-out' => t.starterToSortOut,
  'car' => t.starterCar,
  'service' => t.starterService,
  'repairs' => t.starterRepairs,
  'health' => t.starterHealth,
  'doctor' => t.starterDoctor,
  'medication' => t.starterMedication,
  _ => null,
};

/// The names a new or renamed Area or Topic cannot take (obf-1220): those
/// of the other Areas, or of the other Topics of its Area, as stored and
/// as shown, compared as [Places.nameKey] compares them. A starter's
/// translated name counts, so "Haushalt" is taken beside "Household" on
/// a German phone.
class TakenNames {
  final Set<String> _taken;

  /// The keys that stay free: the renamed place's own names, even where
  /// a duplicate that arrived has them too, as the core leaves them.
  final Set<String> _own;

  /// What the name field says under it when a name is taken.
  final String reason;

  TakenNames._(this._taken, this._own, this.reason);

  /// For a new Area, or a rename of [own].
  factory TakenNames.areas(AppLocalizations t, Places places, {Area? own}) =>
      TakenNames._(
        {
          for (final area in places.areas())
            if (area.id != own?.id) ...[
              Places.nameKey(area.name),
              Places.nameKey(areaName(t, area)),
            ],
        },
        {
          if (own != null) ...[
            Places.nameKey(own.name),
            Places.nameKey(areaName(t, own)),
          ],
        },
        t.areaNameTaken,
      );

  /// For a new Topic in [areaId], or a rename of [own].
  factory TakenNames.topics(
    AppLocalizations t,
    Places places,
    String areaId, {
    Topic? own,
  }) => TakenNames._(
    {
      for (final topic in places.topics(areaId))
        if (topic.id != own?.id) ...[
          Places.nameKey(topic.name),
          Places.nameKey(topicName(t, topic)),
        ],
    },
    {
      if (own != null) ...[
        Places.nameKey(own.name),
        Places.nameKey(topicName(t, own)),
      ],
    },
    t.topicNameTaken,
  );

  /// Whether [name] is taken.
  bool has(String name) {
    final key = Places.nameKey(name);
    return !_own.contains(key) && _taken.contains(key);
  }
}
