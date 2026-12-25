import 'dart:convert';

import 'alarms.dart';
import 'entry.dart';
import 'highlight.dart';
import 'places.dart';
import 'routines.dart';
import 'schedule.dart';
import 'profiles.dart';
import 'store.dart';

/// Where the person's own settings lie in the log (#211).
abstract final class PersonSettingKeys {
  /// The entity holding them, outside every Area like an Override: sealed
  /// under the personal key, it goes to the user's own Devices only, and
  /// only what they wrote counts.
  static const entity = 'settings:person';

  /// "Move a Note to the Trash when its one-time Reminder is done":
  /// [on] while it is on; absent, null or any other value for off.
  static const trashDoneReminder = 'trashDoneReminder';

  static const on = 'on';

  /// Simple or Advanced (#197): [simple] or [advanced] once chosen;
  /// absent, null or any other value reads as Advanced, so nothing is
  /// hidden from someone who never chose.
  static const features = 'features';

  static const simple = 'simple';
  static const advanced = 'advanced';

  /// How dates are written in numbers (obf-1328): a [DateStyle]'s [DateStyle.wire];
  /// absent, null or any other value reads as [DateStyle.region], null
  /// having been "As the language" before obf-1377.
  static const dateStyle = 'dateStyle';

  /// The first day of the week (obf-1376): a [FirstDay]'s [FirstDay.wire];
  /// absent, null or any other value reads as [FirstDay.region].
  static const firstDay = 'firstDay';

  /// The person's own order of the Areas (#280): a JSON list of Area ids,
  /// first to last. Ids that are no Area here, repeats and anything not a
  /// string are skipped; absent, null or anything not a list reads as no
  /// order, so the Areas show by name.
  static const areaOrder = 'areaOrder';

  /// A quiet day (obf-1044): the field [quietDay] of each Day made quiet,
  /// the Day as the wall clock of the Device that made it quiet showed
  /// it; [on] while it lasts to midnight, the moment End was tapped once
  /// it ended, as an instant in UTC. Any other value reads as not quiet.
  static String quietDay(Day day) => '$quietDayPrefix$day';

  static const quietDayPrefix = 'quietDay@';

  /// A grammar the person added (obf-1037): the field [grammar] of its
  /// scope, holding the grammar's text, a Sublime syntax definition;
  /// null once removed. A text that does not read, is over
  /// [maxGrammarBytes] or is of another scope counts for nothing.
  static String grammar(String scope) => '$grammarPrefix$scope';

  static const grammarPrefix = 'grammar@';
}

/// How the apps write a date in numbers (obf-1328): as the region of the
/// Device does (obf-1377), or in one of four fixed forms.
enum DateStyle {
  /// As the region the Device reports writes it ([dateStyleOfRegion]),
  /// else as the app's language.
  region(''),

  /// 15.12.2026
  dayMonthYear('dmy'),

  /// 15/12/2026 (obf-1377)
  dayMonthYearSlashed('d/m/y'),

  /// 2026-12-15
  yearMonthDay('ymd'),

  /// 12/15/2026
  monthDayYear('mdy');

  const DateStyle(this.wire);

  /// Its value in the log; [region] is written as null.
  final String wire;

  /// The style [value] names; anything else, null included, reads as
  /// [region].
  static DateStyle of(String? value) => DateStyle.values.firstWhere(
    (style) => style != region && style.wire == value,
    orElse: () => region,
  );
}

/// The day weeks start on (obf-1376): as the region of the Device, or
/// one the person chose.
enum FirstDay {
  /// As the region the Device reports, else as the app's language.
  region(''),

  monday('monday'),
  sunday('sunday'),
  saturday('saturday');

  const FirstDay(this.wire);

  /// Its value in the log; [region] is written as null.
  final String wire;

  /// The day it names, `DateTime.monday` to `DateTime.sunday`; null for
  /// [region].
  int? get weekday => switch (this) {
    region => null,
    monday => DateTime.monday,
    sunday => DateTime.sunday,
    saturday => DateTime.saturday,
  };

  /// The day [value] names; anything else, null included, reads as
  /// [region].
  static FirstDay of(String? value) => FirstDay.values.firstWhere(
    (day) => day != region && day.wire == value,
    orElse: () => region,
  );
}

/// The regions whose weeks start on Sunday, as CLDR's week data has them
/// (obf-1376).
final _sundayRegions = {
  ...('AG AS BD BR BS BT BW BZ CA CN CO DM DO ET GT GU HK HN ID IL IN JM '
          'JP KE KH KR LA MH MM MO MT MX MZ NI NP PA PE PH PK PR PT PY SA SG '
          'SV TH TT TW UM US VE VI WS YE ZA ZW')
      .split(' '),
};

/// The regions whose weeks start on Saturday, as CLDR's week data has
/// them (obf-1376).
final _saturdayRegions = {
  ...'AE AF BH DJ DZ EG IQ IR JO KW LY OM QA SD SY'.split(' '),
};

/// The day weeks start on in [region], an ISO country code in any case,
/// `DateTime.monday` to `DateTime.sunday`, as CLDR's week data has it
/// (obf-1376): Sunday or Saturday where it says so, Monday in every other
/// region; null when [region] is no two ASCII letters, so the app's
/// language decides.
int? firstDayOfRegion(String? region) {
  if (region == null || !RegExp(r'^[A-Za-z]{2}$').hasMatch(region)) {
    return null;
  }
  final code = region.toUpperCase();
  if (_sundayRegions.contains(code)) return DateTime.sunday;
  if (_saturdayRegions.contains(code)) return DateTime.saturday;
  return DateTime.monday;
}

/// The regions writing a date month first, 12/15/2026 (obf-1377).
final _monthFirstRegions = {...'AS GU MH MP PA PH PR UM US VI'.split(' ')};

/// The regions writing a date year first, 2026-12-15 (obf-1377).
final _yearFirstRegions = {
  ...'AX BT CA CN GL HU IR JP KP KR LT MN NP SE TW ZA'.split(' '),
};

/// The regions writing a date day first with dots, 15.12.2026
/// (obf-1377).
final _dottedRegions = {
  ...('AL AM AT AZ BA BG BV BY CH CZ DE DK EE FI FO GE HR IL IS KZ LI LV '
          'MD ME MK NO PL RO RS RU SI SJ SK TJ TM TR UA XK')
      .split(' '),
};

/// The regions writing a date day first with slashes, 15/12/2026
/// (obf-1377).
final _slashedRegions = {
  ...('AD AE AG AI AO AR AU BB BD BE BH BJ BL BM BN BO BR BS BW BZ CC CD '
          'CG CI CK CM CO CR CU CV CX CY DJ DM DO EC EG EH ES FJ FK FM FR GA '
          'GB GD GF GG GI GM GN GP GQ GR GS GT GW GY HK HN HT ID IE IM IN IO '
          'IT JE JM JO KE KH KI KM KN KW KY LA LB LC LR LU LY MC MF MM MO MQ '
          'MR MS MU MV MW MX MY MZ NC NF NG NI NR NU NZ OM PE PF PG PK PM PN '
          'PS PT PW PY QA RE SA SB SC SD SG SH SL SM SS ST SV SX SY SZ TC TD '
          'TF TG TH TK TL TN TO TT TV TZ UG UY UZ VA VC VE VG VN VU WF WS YE '
          'YT ZM')
      .split(' '),
};

/// The fixed order [region], an ISO country code in any case, writes a
/// date in numbers (obf-1377), as CLDR's short date pattern in the
/// Gregorian calendar has it for the region's likely language (CLDR's
/// likely subtags), else, without dates for that language, for its
/// English or Norwegian, or Haiti's French and Paraguay's Spanish:
/// [DateStyle.monthDayYear] where that writes the month first with
/// slashes, [DateStyle.yearMonthDay] where it writes the year first,
/// [DateStyle.dayMonthYear] where it writes the day first with dots,
/// [DateStyle.dayMonthYearSlashed] where it writes the day first with
/// slashes (Britain, France, India; Arabic's marks of direction left
/// aside). Null where it writes another form (15-12-2026 in the
/// Netherlands or Chile), where CLDR's locale of another official
/// language there writes another order (Afghanistan, Algeria, Burkina
/// Faso, Burundi, the Central African Republic, Eritrea, Ethiopia, Ghana,
/// Iraq, Lesotho, Madagascar, Mali, Malta, Morocco, Namibia, Niger,
/// Somalia, Sri Lanka, Zimbabwe; South Africa keeps the year first its
/// English and Afrikaans write, Singapore the day first of its English,
/// Malay and Tamil, the Isle of Man that of its English, not Manx's year
/// first, Hong Kong and Macao that of their Chinese in traditional
/// characters and their English or Portuguese, not Cantonese's year
/// first), in the codes ISO 3166 withdrew or only
/// reserved (`UK`, `ZR`), and when [region] is no two ASCII letters: the
/// app's language decides there. Never [DateStyle.region]. As the Rust
/// core's `date_style_of_region`.
DateStyle? dateStyleOfRegion(String? region) {
  if (region == null || !RegExp(r'^[A-Za-z]{2}$').hasMatch(region)) {
    return null;
  }
  final code = region.toUpperCase();
  if (_monthFirstRegions.contains(code)) return DateStyle.monthDayYear;
  if (_yearFirstRegions.contains(code)) return DateStyle.yearMonthDay;
  if (_dottedRegions.contains(code)) return DateStyle.dayMonthYear;
  if (_slashedRegions.contains(code)) return DateStyle.dayMonthYearSlashed;
  return null;
}

/// The largest grammar the person may add, in UTF-8 bytes (obf-1037).
const maxGrammarBytes = 256 * 1024;

/// The most grammars the person may add (obf-1037).
const maxAddedGrammars = 32;

/// The grammars read before, by their text, so a change of the log
/// elsewhere reads none again; null for one refused.
final _readGrammars = <String, Grammar?>{};

Grammar? _readGrammar(String source) {
  if (_readGrammars.length > 2 * maxAddedGrammars) _readGrammars.clear();
  return _readGrammars.putIfAbsent(source, () {
    if (utf8.encode(source).length > maxGrammarBytes) return null;
    try {
      return Grammar.parse(source);
    } on GrammarRefused {
      return null;
    }
  });
}

/// The settings of the person rather than of this Device (#211): kept in
/// the log like an Override, so they are the same on all of the user's
/// own Devices and never reach another person. What another person's
/// Device wrote counts for nothing. The per-Device ones are
/// [DeviceSettings].
extension PersonSettings on Store {
  /// Whether Done on a one-time Reminder that is the only Routine or
  /// Reminder of a plain Note moves the Note to the trash with it
  /// ([Routines.checkOff]). Off until switched on; a value no app writes
  /// reads as off, so nothing is trashed by it.
  bool get trashesDoneReminder =>
      currentByOwn(
        PersonSettingKeys.entity,
        PersonSettingKeys.trashDoneReminder,
      ) ==
      PersonSettingKeys.on;

  /// Switches it on or off for all of the user's own Devices; the same
  /// again writes nothing.
  set trashesDoneReminder(bool on) {
    if (trashesDoneReminder == on) return;
    append(
      PersonSettingKeys.entity,
      PersonSettingKeys.trashDoneReminder,
      on ? PersonSettingKeys.on : null,
    );
  }

  /// Whether making Tallies, Sessions, Frogs and Topics, the format bar
  /// and Shared Area roles are offered (#197). Only [PersonSettingKeys.simple]
  /// hides them; never chosen, or a value no app writes, reads as
  /// Advanced. What exists stays visible and usable either way.
  bool get advanced =>
      currentByOwn(PersonSettingKeys.entity, PersonSettingKeys.features) !=
      PersonSettingKeys.simple;

  /// Chooses Simple or Advanced for all of the user's own Devices; the
  /// same value stored again writes nothing, while Advanced chosen where
  /// none was stored is written, so the choice is recorded.
  set advanced(bool on) {
    final value = on ? PersonSettingKeys.advanced : PersonSettingKeys.simple;
    if (currentByOwn(PersonSettingKeys.entity, PersonSettingKeys.features) ==
        value) {
      return;
    }
    append(PersonSettingKeys.entity, PersonSettingKeys.features, value);
  }

  /// How dates are written in numbers on all of the user's own Devices
  /// (obf-1328); never chosen, "As the language" as before obf-1377, or a
  /// value no app writes, reads as [DateStyle.region].
  DateStyle get dateStyle => DateStyle.of(
    currentByOwn(PersonSettingKeys.entity, PersonSettingKeys.dateStyle),
  );

  /// Chooses it for all of the user's own Devices; the same again writes
  /// nothing.
  set dateStyle(DateStyle style) {
    if (dateStyle == style) return;
    append(
      PersonSettingKeys.entity,
      PersonSettingKeys.dateStyle,
      style == DateStyle.region ? null : style.wire,
    );
  }

  /// The day weeks start on, on all of the user's own Devices
  /// (obf-1376); never chosen, or a value no app writes, reads as
  /// [FirstDay.region].
  FirstDay get firstDay => FirstDay.of(
    currentByOwn(PersonSettingKeys.entity, PersonSettingKeys.firstDay),
  );

  /// Chooses it for all of the user's own Devices; the same again writes
  /// nothing.
  set firstDay(FirstDay day) {
    if (firstDay == day) return;
    append(
      PersonSettingKeys.entity,
      PersonSettingKeys.firstDay,
      day == FirstDay.region ? null : day.wire,
    );
  }

  /// The day weeks start on, `DateTime.monday` to `DateTime.sunday`
  /// (obf-1376): the one the person chose, else the one of [region], the
  /// ISO country code the Device reports ([firstDayOfRegion]); null when
  /// neither says, for the app's language to.
  int? weekStart(String? region) =>
      firstDay.weekday ?? firstDayOfRegion(region);

  /// The person's quiet days (obf-1044), as the user's own Devices wrote
  /// them, the newest entry of each Day winning. A Day or a value no app
  /// writes is left out, so nothing is kept quiet by it.
  QuietDays get quietDays {
    final own = <String, bool>{};
    final held = <String, Entry>{};
    for (final e in loggedHistory(PersonSettingKeys.entity)) {
      if (!e.field.startsWith(PersonSettingKeys.quietDayPrefix)) continue;
      if (!own.putIfAbsent(e.device, () => writtenByOwn(e.device))) continue;
      final had = held[e.field];
      if (had == null || Store.latestWins(e, had) > 0) held[e.field] = e;
    }
    final ends = <Day, DateTime?>{};
    for (final MapEntry(key: field, value: e) in held.entries) {
      final text = field.substring(PersonSettingKeys.quietDayPrefix.length);
      final day = Day.tryParse(text);
      final value = e.value;
      if (day == null || '$day' != text || value == null) continue;
      if (value == PersonSettingKeys.on) {
        ends[day] = null;
      } else if (!value.contains(' ')) {
        if (Routines.skipOf(value) case (:final at, tomorrow: _)) {
          ends[day] = at.toUtc();
        }
      }
    }
    return QuietDays(ends);
  }

  /// When the quiet stretch now lies in ends on [wallClock]: midnight, or
  /// End once tapped; null while today is not quiet (obf-1044).
  DateTime? quietUntil(WallClock wallClock) =>
      quietDays.holding(clock(), wallClock)?.until;

  /// "Quiet today" (obf-1044): makes today, as [wallClock] shows it, a
  /// quiet day for all of the user's own Devices, until midnight on each.
  /// Nothing while it is quiet already.
  void quietToday(WallClock wallClock) {
    final now = clock();
    if (quietDays.holding(now, wallClock) != null) return;
    append(
      PersonSettingKeys.entity,
      PersonSettingKeys.quietDay(Day.today(now, wallClock)),
      PersonSettingKeys.on,
    );
  }

  /// End: today's quiet day ends now on all of the user's own Devices;
  /// what is still to come rings again. Nothing while today is not quiet.
  void endQuietDay(WallClock wallClock) {
    final now = clock();
    if (quietDays.holding(now, wallClock) == null) return;
    append(
      PersonSettingKeys.entity,
      PersonSettingKeys.quietDay(Day.today(now, wallClock)),
      now.toUtc().toIso8601String(),
    );
  }

  /// The grammars code is coloured with for this person (obf-1037): the
  /// built-in ones and those the person added, as the user's own Devices
  /// wrote them, the newest entry of each scope winning. One that does
  /// not read, is over [maxGrammarBytes] or is kept under another scope
  /// is left out, so the built-in one of its scope stays. Another
  /// person's grammars never count here: they never reach this Device,
  /// and what another person's Device wrote counts for nothing.
  Grammars get grammars => workedOut(Grammars, () {
    final own = <String, bool>{};
    final held = <String, Entry>{};
    for (final e in loggedHistory(PersonSettingKeys.entity)) {
      if (!e.field.startsWith(PersonSettingKeys.grammarPrefix)) continue;
      if (!own.putIfAbsent(e.device, () => writtenByOwn(e.device))) continue;
      final had = held[e.field];
      if (had == null || Store.latestWins(e, had) > 0) held[e.field] = e;
    }
    final added = <Grammar>[];
    for (final MapEntry(key: field, value: e) in held.entries) {
      final value = e.value;
      if (value == null) continue;
      final grammar = _readGrammar(value);
      final scope = field.substring(PersonSettingKeys.grammarPrefix.length);
      if (grammar != null && grammar.scope == scope) added.add(grammar);
    }
    added.sort((a, b) => a.scope.compareTo(b.scope));
    return Grammars.withAdded(added);
  });

  /// "Add grammar…" (obf-1037): adds the grammar in the file [bytes] for
  /// all of the user's own Devices, in the place of the one of its scope,
  /// built in or added before; the same again writes nothing. Throws
  /// [GrammarRefused] with what is wrong, adding nothing, when the file
  /// is over [maxGrammarBytes], is no UTF-8 text, does not read as a
  /// grammar or goes beyond what the cores read, or when it would be one
  /// more than [maxAddedGrammars].
  Grammar addGrammar(List<int> bytes) {
    if (bytes.length > maxGrammarBytes) {
      throw const GrammarRefused('over 256 KiB');
    }
    String source;
    try {
      source = utf8.decode(bytes);
    } on FormatException {
      throw const GrammarRefused('not a UTF-8 text');
    }
    if (source.startsWith('\u{FEFF}')) source = source.substring(1);
    final grammar = Grammar.parse(source);
    final added = grammars.added;
    final field = PersonSettingKeys.grammar(grammar.scope);
    if (added.every((g) => g.scope != grammar.scope) &&
        added.length >= maxAddedGrammars) {
      throw const GrammarRefused('more than 32 grammars');
    }
    if (currentByOwn(PersonSettingKeys.entity, field) != source) {
      append(PersonSettingKeys.entity, field, source);
    }
    return grammar;
  }

  /// Remove (obf-1037): the person's grammar of [scope] is gone from all
  /// of the user's own Devices, and the built-in one of its scope, if
  /// any, colours again. Nothing when there is none.
  void removeGrammar(String scope) {
    final field = PersonSettingKeys.grammar(scope);
    if (currentByOwn(PersonSettingKeys.entity, field) == null) return;
    append(PersonSettingKeys.entity, field, null);
  }

  /// Every Area in the person's own order (#280), as the Areas list and
  /// the sidebar show them: those in the stored order first, as it has
  /// them, then the Areas missing from it (a new one, a Shared Area joined
  /// later) by the name [shown] gives each, the one the app shows, in
  /// lower case; equal names go by id. Without [shown], by stored name.
  /// With no order stored, all of them by that name.
  List<Area> areasInOrder({String Function(Area area)? shown}) {
    final byId = {for (final area in Places(this).areas()) area.id: area};
    final ordered = <Area>[];
    for (final id in _heldAreaOrder()) {
      if (byId.remove(id) case final area?) ordered.add(area);
    }
    return [...ordered, ..._byShownName(byId.values, shown)];
  }

  /// Puts the Area [areaId] at [index] of [areasInOrder] by [shown],
  /// counted after it was taken out, for all of the user's own Devices.
  /// An index past either end puts it first or last. The whole order is
  /// stored, so a new Area goes to the end. Throws when [areaId] is no
  /// Area.
  void moveArea(String areaId, int index, {String Function(Area area)? shown}) {
    final ids = _shownAreaIds(shown);
    if (!ids.remove(areaId)) {
      throw ArgumentError.value(areaId, 'areaId', 'not an Area');
    }
    ids.insert(index.clamp(0, ids.length), areaId);
    _storeAreaOrder(ids, shown);
  }

  /// Puts the Areas in the order of [areaIds] for all of the user's own
  /// Devices; the Areas it leaves out follow in the order
  /// [areasInOrder] by [shown] had them. Ids that are no Area are
  /// skipped.
  void setAreaOrder(List<String> areaIds, {String Function(Area area)? shown}) {
    final had = _shownAreaIds(shown);
    final named = {...areaIds.where(had.contains)};
    _storeAreaOrder([
      ...named,
      ...had.where((id) => !named.contains(id)),
    ], shown);
  }

  /// Puts the Area [to] where [from] stands in the stored order, as a
  /// starter Area shared under a new id (#280). Nothing when [from] is
  /// not in it: [to] is then missing from it too, in the same place by
  /// name.
  void putAreaInPlaceOf(String from, String to) {
    final held = _heldAreaOrder();
    if (!held.contains(from)) return;
    final areas = {for (final area in Places(this).areas()) area.id};
    final ids = {
      for (final id in held)
        if (id == from) to else id,
    }.where(areas.contains);
    append(
      PersonSettingKeys.entity,
      PersonSettingKeys.areaOrder,
      jsonEncode([...ids]),
    );
  }

  List<String> _shownAreaIds(String Function(Area area)? shown) => [
    for (final area in areasInOrder(shown: shown)) area.id,
  ];

  /// Stores [ids] as the order; the order already shown by [shown]
  /// writes nothing.
  void _storeAreaOrder(List<String> ids, String Function(Area area)? shown) {
    if (jsonEncode(ids) == jsonEncode(_shownAreaIds(shown))) return;
    append(
      PersonSettingKeys.entity,
      PersonSettingKeys.areaOrder,
      jsonEncode(ids),
    );
  }

  /// The ids of the stored order, as written by the user's own Devices,
  /// the newest such entry winning; empty when there is none or it is
  /// not a list.
  List<String> _heldAreaOrder() {
    final value = currentByOwn(
      PersonSettingKeys.entity,
      PersonSettingKeys.areaOrder,
    );
    if (value == null) return const [];
    final Object? list;
    try {
      list = jsonDecode(value);
    } on FormatException {
      return const [];
    }
    if (list is! List) return const [];
    return [...list.whereType<String>()];
  }
}

/// [areas] by the name [shown] gives each, stored names without it, in
/// lower case as `toLowerCase` has it and compared by UTF-16 code units,
/// as the apps listed the Areas before #280; equal names go by id, so the
/// order is the same every time and in both cores.
List<Area> _byShownName(
  Iterable<Area> areas,
  String Function(Area area)? shown,
) {
  final keyed = [
    for (final area in areas)
      (area, (shown?.call(area) ?? area.name).toLowerCase()),
  ];
  keyed.sort((a, b) {
    final byName = a.$2.compareTo(b.$2);
    return byName != 0 ? byName : a.$1.id.compareTo(b.$1.id);
  });
  return [for (final (area, _) in keyed) area];
}
