import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'l10n.dart';

// The star of a Favourite on the phone (obf-1208): what a card, the Note
// editor and the menus of an Area and a Topic show of it.

/// The star of the Area, Topic or Note [id] as a menu or badge offers it,
/// read as it opens: on while it is starred, whose tap takes the star
/// off, which is never refused; off while it may be starred; null when
/// it is neither, as for a Note in the trash, so it is not offered.
/// [changed] runs after the tap.
({bool on, VoidCallback toggle})? starEntry(
  Store store,
  String id,
  VoidCallback changed,
) {
  final on = store.isStarred(id);
  if (!on && !store.mayStar(id)) return null;
  return (
    on: on,
    // Read again on each tap, as a switch may be tapped twice.
    toggle: () {
      final now = store.isStarred(id);
      // A sync since it was read may have moved it to the trash.
      if (!now && !store.mayStar(id)) return;
      store.setStarred(id, !now);
      changed();
    },
  );
}

/// The words of the menu entry for a star that is [on]: Add to
/// Favourites, or Remove from Favourites.
String starLabel(BuildContext context, bool on) =>
    on ? context.t.removeFromFavourites : context.t.addToFavourites;

/// The small star on the card of a starred Note, its words for a screen
/// reader.
class FavouriteMark extends StatelessWidget {
  final double? size;

  const FavouriteMark({super.key, this.size = 20});

  @override
  Widget build(BuildContext context) => Icon(
    Icons.star,
    size: size,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
    semanticLabel: context.t.favourite,
  );
}
