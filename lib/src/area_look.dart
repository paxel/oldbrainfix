import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'l10n.dart';
import 'look.dart';
import 'page_bar.dart';
import 'place_names.dart';
import 'spotlight.dart';
import 'system_bars.dart';

/// The colours offered for an Area, as stored (`RRGGBB`), in the order of
/// the rainbow, browns and greys last (obf-1425). A colour once offered
/// stays, so every stored look still reads.
const areaPalette = [
  '620E1C',
  'C62828',
  'FF8A65',
  'FF9999',
  '993300',
  'EF6C00',
  'F9A825',
  'D1B275',
  '544B1C',
  '9E9D24',
  'D9D4BF',
  '669900',
  'AED581',
  '1B5E20',
  '2E7D32',
  '33E600',
  '2A4633',
  '8CBAAB',
  '00838F',
  '00EBC4',
  '1565C0',
  '4FC3F7',
  '283593',
  '8C75FF',
  'B2A6F2',
  '6A1B9A',
  'C8BFD9',
  '462A46',
  'FF1AD9',
  'BA68C8',
  'AD1457',
  'F06292',
  'F2A6CC',
  '202020',
  '8D6E63',
  '546E7A',
];

/// How far an Area's colour stands out from the ground, the question
/// marks and the cards it is drawn on, at least (WCAG, as for a graphic
/// or an icon).
const areaContrast = 3.0;

/// An Area's stored colour as this app draws it in [brightness], or null
/// when it has none or it cannot be read: darkened on the light look and
/// brightened on the dark one, in twentieths toward black or white, just
/// as far as it takes to stand out [areaContrast] from every surface of
/// that look (obf-1156). The desktop's `area_colour` draws it alike.
Color? areaColour(String? hex, Brightness brightness) {
  if (hex == null) return null;
  final value = int.tryParse(hex, radix: 16);
  if (value == null) return null;
  final dark = brightness == Brightness.dark;
  final tones = LookTones.of(brightness);
  final surfaces = [tones.background, tones.mark, tones.card];
  final toward = dark ? 255 : 0;
  final channels = [(value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF];
  for (var step = 0; step <= 20; step++) {
    final t = step / 20;
    final [r, g, b] = [
      for (final c in channels) (c + (toward - c) * t).round(),
    ];
    final mixed = Color.fromARGB(255, r, g, b);
    if (surfaces.every((s) => _contrast(mixed, s) >= areaContrast)) {
      return mixed;
    }
  }
  return Color.fromARGB(255, toward, toward, toward);
}

/// The WCAG contrast of two opaque colours.
double _contrast(Color a, Color b) {
  final [high, low] = [_luminance(a), _luminance(b)]
    ..sort((x, y) => y.compareTo(x));
  return (high + 0.05) / (low + 0.05);
}

/// The WCAG relative luminance of an opaque colour.
double _luminance(Color colour) {
  double linear(double c) {
    final v = (c * 255).round() / 255;
    return v <= 0.04045
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * linear(colour.r) +
      0.7152 * linear(colour.g) +
      0.0722 * linear(colour.b);
}

/// How this app draws each of the core's [areaIcons]: Material icons
/// Flutter has long had, the desktop drawing the same glyphs.
IconData? areaIconData(String? key) => switch (key) {
  'home' => Icons.home,
  'kitchen' => Icons.kitchen,
  'cleaning' => Icons.cleaning_services,
  'laundry' => Icons.local_laundry_service,
  'bed' => Icons.bed,
  'repairs' => Icons.build,
  'garden' => Icons.yard,
  'sofa' => Icons.weekend,
  'chair' => Icons.chair_alt,
  'bath' => Icons.bathtub,
  'shower' => Icons.shower,
  'toilet' => Icons.wc,
  'door' => Icons.door_front_door,
  'window' => Icons.window,
  'stairs' => Icons.stairs,
  'heating' => Icons.thermostat,
  'water' => Icons.water_drop,
  'plug' => Icons.power,
  'recycling' => Icons.recycling,
  'tools' => Icons.handyman,
  'painting' => Icons.format_paint,
  'ironing' => Icons.iron,
  'tv' => Icons.tv,
  'flats' => Icons.apartment,
  'lock' => Icons.lock,
  'boxes' => Icons.inventory_2,
  'food' => Icons.restaurant,
  'coffee' => Icons.local_cafe,
  'cake' => Icons.cake,
  'pizza' => Icons.local_pizza,
  'burger' => Icons.lunch_dining,
  'icecream' => Icons.icecream,
  'bread' => Icons.bakery_dining,
  'egg' => Icons.egg,
  'wine' => Icons.wine_bar,
  'beer' => Icons.sports_bar,
  'soup' => Icons.soup_kitchen,
  'grill' => Icons.outdoor_grill,
  'cookie' => Icons.cookie,
  'health' => Icons.favorite,
  'doctor' => Icons.local_hospital,
  'medication' => Icons.medication,
  'relax' => Icons.spa,
  'sport' => Icons.fitness_center,
  'running' => Icons.directions_run,
  'cycling' => Icons.directions_bike,
  'heartbeat' => Icons.monitor_heart,
  'vaccine' => Icons.vaccines,
  'wheelchair' => Icons.accessible,
  'walking' => Icons.directions_walk,
  'sleep' => Icons.bedtime,
  'eye' => Icons.visibility,
  'ear' => Icons.hearing,
  'plaster' => Icons.healing,
  'hands' => Icons.wash,
  'meditation' => Icons.self_improvement,
  'money' => Icons.savings,
  'shopping' => Icons.shopping_cart,
  'bank' => Icons.account_balance,
  'receipt' => Icons.receipt,
  'gift' => Icons.card_giftcard,
  'card' => Icons.credit_card,
  'cash' => Icons.payments,
  'wallet' => Icons.account_balance_wallet,
  'bag' => Icons.shopping_bag,
  'shop' => Icons.storefront,
  'growth' => Icons.trending_up,
  'percent' => Icons.percent,
  'insurance' => Icons.shield,
  'contract' => Icons.handshake,
  'diamond' => Icons.diamond,
  'clothes' => Icons.checkroom,
  'ticket' => Icons.confirmation_number,
  'family' => Icons.family_restroom,
  'kids' => Icons.child_care,
  'meetings' => Icons.groups,
  'party' => Icons.celebration,
  'phone' => Icons.smartphone,
  'mail' => Icons.mail,
  'person' => Icons.person,
  'friends' => Icons.people,
  'oldpeople' => Icons.elderly,
  'pram' => Icons.child_friendly,
  'chat' => Icons.chat_bubble,
  'call' => Icons.call,
  'smile' => Icons.sentiment_satisfied,
  'help' => Icons.volunteer_activism,
  'church' => Icons.church,
  'mosque' => Icons.mosque,
  'synagogue' => Icons.synagogue,
  'temple' => Icons.temple_hindu,
  'globe' => Icons.public,
  'pets' => Icons.pets,
  'plants' => Icons.local_florist,
  'sun' => Icons.wb_sunny,
  'beetle' => Icons.bug_report,
  'bird' => Icons.flutter_dash,
  'rabbit' => Icons.cruelty_free,
  'fish' => Icons.set_meal,
  'tree' => Icons.park,
  'grass' => Icons.grass,
  'leaf' => Icons.eco,
  'farm' => Icons.agriculture,
  'mountain' => Icons.landscape,
  'sea' => Icons.water,
  'snow' => Icons.ac_unit,
  'cloud' => Icons.cloud,
  'storm' => Icons.thunderstorm,
  'volcano' => Icons.volcano,
  'car' => Icons.directions_car,
  'travel' => Icons.flight,
  'bus' => Icons.directions_bus,
  'train' => Icons.train,
  'boat' => Icons.directions_boat,
  'beach' => Icons.beach_access,
  'map' => Icons.map,
  'hotel' => Icons.hotel,
  'motorbike' => Icons.two_wheeler,
  'scooter' => Icons.electric_scooter,
  'lorry' => Icons.local_shipping,
  'campervan' => Icons.airport_shuttle,
  'rocket' => Icons.rocket_launch,
  'luggage' => Icons.luggage,
  'rucksack' => Icons.backpack,
  'compass' => Icons.explore,
  'pin' => Icons.place,
  'signpost' => Icons.signpost,
  'fuel' => Icons.local_gas_station,
  'parking' => Icons.local_parking,
  'anchor' => Icons.anchor,
  'castle' => Icons.castle,
  'idcard' => Icons.badge,
  'lights' => Icons.traffic,
  'work' => Icons.work,
  'school' => Icons.school,
  'computer' => Icons.computer,
  'book' => Icons.menu_book,
  'science' => Icons.science,
  'idea' => Icons.lightbulb,
  'code' => Icons.code,
  'document' => Icons.description,
  'event' => Icons.event,
  'folder' => Icons.folder,
  'clip' => Icons.attach_file,
  'pencil' => Icons.edit,
  'calculator' => Icons.calculate,
  'printer' => Icons.print,
  'clock' => Icons.schedule,
  'chart' => Icons.bar_chart,
  'factory' => Icons.factory,
  'law' => Icons.gavel,
  'microscope' => Icons.biotech,
  'megaphone' => Icons.campaign,
  'languages' => Icons.translate,
  'maths' => Icons.functions,
  'robot' => Icons.smart_toy,
  'music' => Icons.music_note,
  'photo' => Icons.photo_camera,
  'movie' => Icons.movie,
  'games' => Icons.sports_esports,
  'art' => Icons.palette,
  'crafts' => Icons.brush,
  'hiking' => Icons.hiking,
  'football' => Icons.sports_soccer,
  'piano' => Icons.piano,
  'headphones' => Icons.headphones,
  'microphone' => Icons.mic,
  'radio' => Icons.radio,
  'theatre' => Icons.theater_comedy,
  'museum' => Icons.museum,
  'puzzle' => Icons.extension,
  'dice' => Icons.casino,
  'scissors' => Icons.content_cut,
  'basketball' => Icons.sports_basketball,
  'tennis' => Icons.sports_tennis,
  'volleyball' => Icons.sports_volleyball,
  'golf' => Icons.golf_course,
  'swimming' => Icons.pool,
  'sailing' => Icons.sailing,
  'surfing' => Icons.surfing,
  'skiing' => Icons.downhill_skiing,
  'martialarts' => Icons.sports_martial_arts,
  'fishing' => Icons.phishing,
  'nightout' => Icons.nightlife,
  'trophy' => Icons.emoji_events,
  'racing' => Icons.sports_score,
  'star' => Icons.star,
  'flag' => Icons.flag,
  'bolt' => Icons.bolt,
  'key' => Icons.vpn_key,
  'brain' => Icons.psychology,
  'bell' => Icons.notifications,
  'warning' => Icons.warning,
  'question' => Icons.help,
  'magic' => Icons.auto_awesome,
  'hourglass' => Icons.hourglass_empty,
  'bookmark' => Icons.bookmark,
  'fire' => Icons.local_fire_department,
  'heartbroken' => Icons.heart_broken,
  'award' => Icons.workspace_premium,
  'pushpin' => Icons.push_pin,
  _ => null,
};

/// The heading over the symbols of [theme], a key of [areaIconGroups].
String areaIconTheme(AppLocalizations t, String theme) => switch (theme) {
  'home' => t.iconThemeHome,
  'food' => t.iconThemeFood,
  'health' => t.iconThemeHealth,
  'money' => t.iconThemeMoney,
  'people' => t.iconThemePeople,
  'animals' => t.iconThemeAnimals,
  'travel' => t.iconThemeTravel,
  'work' => t.iconThemeWork,
  'hobby' => t.iconThemeHobby,
  'signs' => t.iconThemeSigns,
  _ => theme,
};

/// The symbol [icon] of an Area or a Topic as every page draws it: a
/// Material icon in [color], or an emoji in its own colours (obf-1426);
/// null for none, or for one this version does not know.
Widget? placeIcon(String? icon, {double? size, Color? color}) {
  if (areaIconData(icon) case final data?) {
    return Icon(data, size: size, color: color);
  }
  final emoji = icon == null ? null : areaEmoji(icon);
  return emoji == null ? null : _Emoji(emoji, size: size);
}

/// An emoji drawn in the square an [Icon] of [size] takes.
class _Emoji extends StatelessWidget {
  final String emoji;
  final double? size;

  const _Emoji(this.emoji, {this.size});

  @override
  Widget build(BuildContext context) {
    final side = size ?? IconTheme.of(context).size ?? 24;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: side,
        child: FittedBox(
          child: Text(
            emoji,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: side,
              height: 1,
              // By its name as well, where nothing falls back on its own
              // (the screenshots).
              fontFamilyFallback: const ['Noto Color Emoji'],
            ),
          ),
        ),
      ),
    );
  }
}

/// A Topic's icon in its Area's colour (obf-1156), or null while it has
/// none: a Topic without one draws as before.
Widget? topicMark(
  BuildContext context,
  Area area,
  Topic topic, {
  double? size,
}) {
  final colour =
      areaColour(area.colour, Theme.of(context).brightness) ??
      Theme.of(context).colorScheme.outline;
  return placeIcon(topic.icon, size: size, color: colour);
}

/// Picks an Area's colour and icon, or a Topic's icon, shown in its
/// Area's colour (obf-1156); every tap applies at once.
class AreaLookScreen extends StatefulWidget {
  final Places places;

  /// The Area or the Topic.
  final String placeId;

  const AreaLookScreen({
    super.key,
    required this.places,
    required this.placeId,
  });

  @override
  State<AreaLookScreen> createState() => _AreaLookScreenState();
}

class _AreaLookScreenState extends State<AreaLookScreen> {
  late Topic? _topic = widget.places.topicById(widget.placeId);

  /// The Area, or the Topic's Area.
  late Area? _area = widget.places.areaById(_topic?.areaId ?? widget.placeId);

  void _reload() => setState(() {
    final topic = _topic = widget.places.topicById(widget.placeId);
    _area = widget.places.areaById(topic?.areaId ?? widget.placeId);
  });

  void _colour(String? hex) {
    widget.places.setColour(widget.placeId, hex);
    _reload();
  }

  /// The emoji typed as the symbol (obf-1426), and whether what stands
  /// there is none.
  late final _own = TextEditingController(text: _emoji);
  bool _refused = false;

  /// The symbol now, where it is an emoji.
  String? get _emoji {
    final icon = _topic == null ? _area?.icon : _topic?.icon;
    return icon == null || areaIcons.contains(icon) ? null : areaEmoji(icon);
  }

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  /// Takes [text] as the symbol when it is one emoji; an emptied field
  /// takes the emoji away again, anything else is refused and changes
  /// nothing.
  void _typed(String text) {
    final emoji = areaEmoji(text);
    final blank = text.trim().isEmpty;
    setState(() => _refused = emoji == null && !blank);
    if (emoji != null) {
      _icon(emoji);
    } else if (blank && _emoji != null) {
      _icon(null);
    }
  }

  /// A symbol picked below, or none: the field is empty again.
  void _pick(String? key) {
    _own.clear();
    _refused = false;
    _icon(key);
  }

  void _icon(String? key) {
    if (_topic != null) {
      widget.places.setTopicIcon(widget.placeId, key);
    } else {
      widget.places.setIcon(widget.placeId, key);
    }
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final area = _area;
    if (area == null) return Scaffold(appBar: AppBar());
    final topic = _topic;
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final heading = Theme.of(context).textTheme.titleMedium;
    final shown = areaColour(area.colour, brightness);
    final picked = topic == null ? area.icon : topic.icon;
    Widget choices(List<Widget> children) =>
        Wrap(spacing: 8, runSpacing: 8, children: children);
    return Scaffold(
      appBar: pageBar(
        context,
        title: topic == null ? areaName(t, area) : topicName(t, topic),
      ),
      body: ListView(
        padding: clearOfSystemBars(context, const EdgeInsets.all(16)),
        children: [
          // A Topic shows in its Area's colour: it has none of its own.
          if (topic == null) ...[
            Text(t.colourHeading, style: heading),
            const SizedBox(height: 8),
            choices([
              _Choice(
                selected: area.colour == null,
                label: t.noColour,
                onTap: () => _colour(null),
                child: const Icon(Icons.format_color_reset),
              ),
              for (final hex in areaPalette)
                _Choice(
                  selected: area.colour == hex,
                  label: t.areaColourName('c$hex'),
                  onTap: () => _colour(hex),
                  child: CircleAvatar(
                    backgroundColor: areaColour(hex, brightness),
                  ),
                ),
            ]),
            const SizedBox(height: 24),
          ],
          Text(t.iconHeading, style: heading),
          const SizedBox(height: 8),
          choices([
            _Choice(
              selected: picked == null,
              label: t.noIcon,
              onTap: () => _pick(null),
              child: const Icon(Icons.hide_source),
            ),
          ]),
          const SizedBox(height: 16),
          // One emoji of the person's own (obf-1426).
          Spotlight(
            id: 'own-emoji',
            child: TextField(
              key: const ValueKey('own-emoji'),
              controller: _own,
              onChanged: _typed,
              // As high as the emoji, which a line of text would cut off.
              strutStyle: StrutStyle.disabled,
              style: const TextStyle(
                fontSize: 24,
                fontFamilyFallback: ['Noto Color Emoji'],
              ),
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                labelText: t.ownEmoji,
                hintText: t.ownEmojiHint,
                errorText: _refused ? t.ownEmojiRefused : null,
              ),
            ),
          ),
          // The core's by theme, each under its name (obf-1424).
          for (final MapEntry(key: theme, value: group)
              in areaIconGroups.entries) ...[
            const SizedBox(height: 16),
            Text(
              areaIconTheme(t, theme),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            choices([
              for (final key in group)
                _Choice(
                  selected: picked == key,
                  label: t.iconName(key),
                  onTap: () => _pick(key),
                  child: Icon(
                    areaIconData(key),
                    color: shown ?? scheme.onSurface,
                  ),
                ),
            ]),
          ],
        ],
      ),
    );
  }
}

/// One tappable choice, ringed in the accent while selected.
class _Choice extends StatelessWidget {
  final bool selected;
  final String? label;
  final VoidCallback onTap;
  final Widget child;

  const _Choice({
    required this.selected,
    required this.onTap,
    required this.child,
    this.label,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final choice = Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 52,
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: scheme.surface,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 3 : 1,
            ),
          ),
          child: child,
        ),
      ),
    );
    final name = label;
    if (name == null) return choice;
    return Tooltip(message: name, excludeFromSemantics: true, child: choice);
  }
}
