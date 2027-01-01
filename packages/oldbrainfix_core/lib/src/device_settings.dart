import 'dart:convert';

import 'ask.dart';
import 'grooming.dart';
import 'nudges.dart';
import 'schedule.dart';
import 'schedule_sentence.dart';
import 'shopping_lists.dart';
import 'store.dart';
import 'tally_units.dart';

/// Which theme this Device shows: the system's, or a fixed one.
enum ThemeChoice { system, light, dark }

/// How large this Device shows the text of Notes, Lines, Sections, the
/// Agenda's rows and Ask's answers (#326, obf-1019): its own step, apart from "Fat fingers", which grows icons and buttons.
/// The step multiplies the system's font size and "Fat fingers".
enum TextSize {
  normal(1.0),
  larger(1.15),
  largest(1.3);

  /// How many times the normal size the text shows.
  final double factor;

  const TextSize(this.factor);
}

/// What the quick note (the text capture screen) shows beyond its text
/// field, its Photo, Voice, Gallery and Paste, its Nudge buttons, "To
/// full editor" and the alarm clock for a Routine or Reminder (#223), each
/// once this Device switched it on (#142).
enum QuickNoteControl {
  /// "File into…".
  fileInto('quickNoteFileInto'),

  /// Frog and Session in the alarm clock's menu, and "Make it a Tally"
  /// (Q481); the clock offers a Routine or Reminder without it (#223).
  schedule('quickNoteSchedule'),

  /// "Add to a Shopping List".
  shopping('quickNoteShopping'),

  /// The Importance.
  importance('quickNoteImportance'),

  /// The format bar above the keyboard (ADR 0033).
  formatBar('quickNoteFormatBar');

  /// The local setting that holds "true" while it is switched on.
  final String key;

  const QuickNoteControl(this.key);
}

/// The playback speeds of voice recordings offered, 1 being normal speed.
const playbackSpeeds = [0.5, 0.75, 1.0, 1.5, 2.0];

/// The speech models a Device may name (ADR 0007), as both apps call
/// them: whisper.cpp's `base` and `small`.
const speechModelNames = ['base', 'small'];

/// How the speech model in use came onto a Device (obf-1098).
enum SpeechModelSource {
  /// Downloaded from Old Brain Fix's own release.
  download,

  /// Taken from a file the user picked.
  file,
}

/// The speech model chosen on a Device, by one of [speechModelNames], and
/// how it came there (obf-1098).
typedef SpeechModelChoice = ({String name, SpeechModelSource source});

/// [choice] as a local setting keeps it: `base:download`, `small:file`.
String _speechModelText(SpeechModelChoice choice) =>
    '${choice.name}:${choice.source.name}';

/// The choice in [text], written as [_speechModelText] writes it; null
/// for anything else.
SpeechModelChoice? _speechModelOf(String? text) {
  final parts = (text ?? '').split(':');
  if (parts.length != 2 || !speechModelNames.contains(parts.first)) {
    return null;
  }
  final source = SpeechModelSource.values.asNameMap()[parts.last];
  return source == null ? null : (name: parts.first, source: source);
}

/// How long Snooze's three choices wait (obf-1339): for a morning
/// Routine put off until the evening, the longer levels spare snoozing
/// it again every hour.
enum SnoozeLevel {
  normal([10, 30, 60]),
  lazy([60, 120, 180]),
  depression([120, 240, 480]);

  /// The three choices, in minutes, shortest first.
  final List<int> minutes;

  const SnoozeLevel(this.minutes);
}

/// Settings of this Device, kept as local settings and never synced
/// (ADR 0008).
extension DeviceSettings on Store {
  static const _theme = 'theme';
  static const _starterSetOffered = 'starterSetOffered';
  static const _locationExplained = 'locationExplained';
  static const _alarmSetupDone = 'alarmSetupDone';
  static const _renagMinutes = 'renagMinutes';
  static const _snoozeLevel = 'snoozeLevel';
  static const _missedSeen = 'missedSeen';
  static const _quietHours = 'quietHours';
  static const _quietHoursOff = 'quietHoursOff';
  static const _allDayFrom = 'allDayFrom';
  static const _nudgeRepeatMinutes = 'nudgeRepeatMinutes';
  static const _calendarContext = 'calendarContext';
  static const _bluetoothContext = 'bluetoothContext';
  static const _agendaCalendar = 'agendaCalendar';
  static const _agendaCalendars = 'agendaCalendars';
  static const _streaksOff = 'streaksOff';
  static const _alertsOff = 'alertsOff';
  static const _agendaHideChecked = 'agendaHideChecked';
  static const _groomingSections = 'groomingSections';
  static const _fatFingers = 'fatFingers';
  static const _pictograms = 'pictograms';
  static const _textSize = 'textSize';
  static const _twoRowEditorOff = 'twoRowEditorOff';
  static const _playbackSpeed = 'playbackSpeed';
  static const _alarmSound = 'alarmSound';
  static const _unitSystem = 'unitSystem';
  static const _shoppingAgenda = 'shoppingAgenda';
  static const _quickNoteNudgeButtonsOff = 'quickNoteNudgeButtonsOff';
  static const _lastShoppingList = 'lastShoppingList';
  static const _recentlyFiledInto = 'recentlyFiledInto';
  static const _recentlyAddedTo = 'recentlyAddedTo';
  static const _askAllowed = 'askAllowed';
  static const _askOn = 'askOn';
  static const _speechModel = 'speechModel';
  static const _speechModelOffer = 'speechModelOffer';

  /// How many places filed into File into… shows at its top (#272), and
  /// how many Notes added to Add to Note… shows at its top (#308).
  static const recentPlacesKept = 3;

  /// The Re-nag interval when nothing else is set.
  static const defaultRenag = Duration(minutes: 10);

  /// How long an ignored Nudge waits before it comes again, when nothing
  /// else is set.
  static const defaultNudgeRepeat = Duration(hours: 1);

  /// The Quiet Hours when nothing else is set: 22:00 to 08:00.
  static final defaultQuietHours = QuietHours(
    ClockTime(22, 0),
    ClockTime(8, 0),
  );

  /// When all-day Occurrences start to ring when nothing else is set
  /// (#201).
  static final defaultAllDayFrom = ClockTime(15, 0);

  /// When the day starts without Quiet Hours (#271).
  static final defaultDayStart = ClockTime(9, 0);

  /// The theme override; anything unknown follows the system.
  ThemeChoice get themeChoice =>
      ThemeChoice.values.asNameMap()[localSetting(_theme)] ??
      ThemeChoice.system;

  set themeChoice(ThemeChoice choice) => setLocalSetting(_theme, choice.name);

  /// Whether this Device has already offered the Starter Set on first
  /// start.
  bool get starterSetOffered => localSetting(_starterSetOffered) == 'true';

  set starterSetOffered(bool offered) =>
      setLocalSetting(_starterSetOffered, '$offered');

  /// Whether this Device has already explained why Notes record where
  /// they were captured and asked for the location permission.
  bool get locationExplained => localSetting(_locationExplained) == 'true';

  set locationExplained(bool explained) =>
      setLocalSetting(_locationExplained, '$explained');

  /// Whether this Device has walked through the alarm setup once; after
  /// that only the red banner leads back to it.
  bool get alarmSetupDone => localSetting(_alarmSetupDone) == 'true';

  set alarmSetupDone(bool done) => setLocalSetting(_alarmSetupDone, '$done');

  /// The sound this Device rings every Occurrence with, as the system's
  /// sound picker named it; null for the app's own sound. Escalation
  /// keeps the system alarm sound either way.
  String? get alarmSound {
    final sound = localSetting(_alarmSound);
    return sound == null || sound.trim().isEmpty ? null : sound;
  }

  /// Null or blank goes back to the app's own sound.
  set alarmSound(String? sound) => sound == null || sound.trim().isEmpty
      ? removeLocalSetting(_alarmSound)
      : setLocalSetting(_alarmSound, sound);

  /// How often an ignored Occurrence fires again, unless its Routine has
  /// its own interval.
  Duration get renagInterval {
    final minutes = int.tryParse(localSetting(_renagMinutes) ?? '');
    return minutes == null || minutes < 1
        ? defaultRenag
        : Duration(minutes: minutes);
  }

  set renagInterval(Duration interval) {
    if (interval.inMinutes < 1) {
      throw ArgumentError.value(interval, 'interval', 'at least a minute');
    }
    setLocalSetting(_renagMinutes, '${interval.inMinutes}');
  }

  /// How long Snooze's three choices wait on this Device (obf-1339);
  /// Normal until one is picked.
  SnoozeLevel get snoozeLevel {
    final name = localSetting(_snoozeLevel);
    for (final level in SnoozeLevel.values) {
      if (level.name == name) return level;
    }
    return SnoozeLevel.normal;
  }

  set snoozeLevel(SnoozeLevel level) =>
      setLocalSetting(_snoozeLevel, level.name);

  /// When the user last tapped "seen" on the Missed Summary on this
  /// Device; null before the first time.
  DateTime? get missedSeen =>
      DateTime.tryParse(localSetting(_missedSeen) ?? '')?.toUtc();

  set missedSeen(DateTime? seen) =>
      setLocalSetting(_missedSeen, seen?.toUtc().toIso8601String() ?? '');

  /// This Device's Quiet Hours, kept while they are switched off.
  QuietHours get quietHours {
    final parts = (localSetting(_quietHours) ?? '').split('-');
    final from = ClockTime.tryParse(parts.first);
    final until = parts.length == 2 ? ClockTime.tryParse(parts.last) : null;
    return from == null || until == null
        ? defaultQuietHours
        : QuietHours(from, until);
  }

  set quietHours(QuietHours quiet) =>
      setLocalSetting(_quietHours, '${quiet.start}-${quiet.end}');

  /// Whether Nudges wait out the Quiet Hours on this Device; on unless
  /// switched off.
  bool get quietHoursOn => localSetting(_quietHoursOff) != 'true';

  set quietHoursOn(bool on) => setLocalSetting(_quietHoursOff, '${!on}');

  /// When this Device's day starts, at which a Reminder for "tomorrow"
  /// rings (#271): when its Quiet Hours end, or 09:00 while they are
  /// switched off or empty.
  ClockTime get dayStart {
    final quiet = quietHours;
    return quietHoursOn && quiet.start != quiet.end
        ? quiet.end
        : defaultDayStart;
  }

  /// Now by the store's clock on [wallClock], with this Device's
  /// [dayStart]: what the schedule sentence's relative words and the
  /// quick Reminder chips are read at (#271).
  SentenceNow sentenceNow(WallClock wallClock) =>
      SentenceNow.at(wallClock(clock().toUtc()), dayStart);

  /// From when on this Device an all-day Occurrence rings, on the wall
  /// clock; before that it only shows on the Agenda (#201).
  ClockTime get allDayFrom =>
      ClockTime.tryParse(localSetting(_allDayFrom) ?? '') ?? defaultAllDayFrom;

  set allDayFrom(ClockTime time) => setLocalSetting(_allDayFrom, '$time');

  /// How long an ignored Nudge waits before it comes again.
  Duration get nudgeRepeat {
    final minutes = int.tryParse(localSetting(_nudgeRepeatMinutes) ?? '');
    return minutes == null || minutes < 1
        ? defaultNudgeRepeat
        : Duration(minutes: minutes);
  }

  set nudgeRepeat(Duration interval) {
    if (interval.inMinutes < 1) {
      throw ArgumentError.value(interval, 'interval', 'at least a minute');
    }
    setLocalSetting(_nudgeRepeatMinutes, '${interval.inMinutes}');
  }

  /// Whether Notes captured on this Device record the calendar events
  /// running; off until the user switches it on.
  bool get calendarContextOn => localSetting(_calendarContext) == 'true';

  set calendarContextOn(bool on) => setLocalSetting(_calendarContext, '$on');

  /// Whether this Device's Agenda shows the appointments of the
  /// calendars picked in [agendaCalendars]; off until switched on.
  bool get agendaCalendarOn => localSetting(_agendaCalendar) == 'true';

  set agendaCalendarOn(bool on) => setLocalSetting(_agendaCalendar, '$on');

  /// The ids of this Device's calendars whose appointments the Agenda
  /// shows; none until the user picks some. Kept while the switch is
  /// off, so turning it on again brings them back.
  Set<String> get agendaCalendars {
    try {
      if (jsonDecode(localSetting(_agendaCalendars) ?? '[]')
          case final List<Object?> ids) {
        return {...ids.whereType<String>()};
      }
    } on FormatException {
      // A broken setting picks none.
    }
    return {};
  }

  set agendaCalendars(Set<String> ids) =>
      setLocalSetting(_agendaCalendars, jsonEncode([...ids]..sort()));

  /// Whether Notes captured on this Device record the connected
  /// Bluetooth devices; off until the user switches it on.
  bool get bluetoothContextOn => localSetting(_bluetoothContext) == 'true';

  set bluetoothContextOn(bool on) => setLocalSetting(_bluetoothContext, '$on');

  /// Whether this Device shows notifications for Occurrences, Heads-ups
  /// and Nudges ("Notifications on this phone", obf-1261); on unless
  /// switched off. The desktop core keeps the same key, `alerts_on`.
  bool get alertsOn => localSetting(_alertsOff) != 'true';

  set alertsOn(bool on) => setLocalSetting(_alertsOff, '${!on}');

  /// Whether this Device shows Streaks; on unless switched off. Adherence
  /// shows either way.
  bool get streaksOn => localSetting(_streaksOff) != 'true';

  set streaksOn(bool on) => setLocalSetting(_streaksOff, '${!on}');

  /// Whether this Device's Agenda, and its widget, hide what is checked
  /// instead of striking it through (#217): a Done Occurrence, a checked
  /// Line, a pick with its entry, and a group with nothing left; off
  /// until switched on.
  bool get agendaHidesChecked => localSetting(_agendaHideChecked) == 'true';

  set agendaHidesChecked(bool on) => setLocalSetting(_agendaHideChecked, '$on');

  /// The sections of Grooming ticked on this Device (obf-1271), the only
  /// ones it searches and shows: only the duplicates until others are
  /// ticked; a name this app does not know is left out.
  Set<GroomingSection> get groomingSections {
    final stored = localSetting(_groomingSections);
    if (stored == null) return {GroomingSection.duplicates};
    try {
      if (jsonDecode(stored) case final List<Object?> names) {
        return {
          for (final section in GroomingSection.values)
            if (names.contains(section.name)) section,
        };
      }
    } on FormatException {
      // A broken setting ticks the duplicates only.
    }
    return {GroomingSection.duplicates};
  }

  set groomingSections(Set<GroomingSection> sections) => setLocalSetting(
    _groomingSections,
    jsonEncode([
      for (final section in GroomingSection.values)
        if (sections.contains(section)) section.name,
    ]),
  );

  /// Whether this Device shows text, icons and tap targets 1.3 times
  /// their size, "Fat fingers" on the phone and "Bigger text and icons"
  /// on the desktop (#224); off until switched on.
  bool get fatFingers => localSetting(_fatFingers) == 'true';

  set fatFingers(bool on) => setLocalSetting(_fatFingers, '$on');

  /// Whether this Device shows every action as a large symbol with its
  /// words small under it, "Pictograms" (obf-1422); off until switched
  /// on.
  bool get pictograms => localSetting(_pictograms) == 'true';

  set pictograms(bool on) => setLocalSetting(_pictograms, '$on');

  /// The step of this Device's text (#326, obf-1019); anything unknown
  /// shows it normal.
  TextSize get textSize =>
      TextSize.values.asNameMap()[localSetting(_textSize)] ?? TextSize.normal;

  set textSize(TextSize size) => setLocalSetting(_textSize, size.name);

  /// Whether the Note editor and Amend on this Device type in two rows,
  /// the bottom one above the keyboard; on unless switched off, which
  /// gives the system's text field back.
  bool get twoRowEditorOn => localSetting(_twoRowEditorOff) != 'true';

  set twoRowEditorOn(bool on) => setLocalSetting(_twoRowEditorOff, '${!on}');

  /// Whether the quick note on this Device shows [control]; off until
  /// switched on.
  bool quickNoteShows(QuickNoteControl control) =>
      localSetting(control.key) == 'true';

  void setQuickNoteShows(QuickNoteControl control, bool on) =>
      setLocalSetting(control.key, '$on');

  /// Whether the quick note on this Device shows the three Nudge buttons;
  /// on unless switched off, which gives a single Save in their place.
  bool get quickNoteNudgeButtonsOn =>
      localSetting(_quickNoteNudgeButtonsOff) != 'true';

  set quickNoteNudgeButtonsOn(bool on) =>
      setLocalSetting(_quickNoteNudgeButtonsOff, '${!on}');

  /// The Note id of the Shopping List a capture on this Device went into
  /// last, at the top of the lists to pick from (#276); null for none. It
  /// may name a list gone since.
  String? get lastShoppingList => switch (localSetting(_lastShoppingList)) {
    final id? when id.isNotEmpty => id,
    _ => null,
  };

  set lastShoppingList(String? noteId) => noteId == null
      ? removeLocalSetting(_lastShoppingList)
      : setLocalSetting(_lastShoppingList, noteId);

  /// The ids of the Areas and Topics this Device last filed into, the
  /// latest first, at most [recentPlacesKept] (#272). They may name a
  /// place deleted since; File into… shows only those it lists.
  List<String> get recentlyFiledInto => _recent(_recentlyFiledInto);

  /// Puts [placeId] first among [recentlyFiledInto], once, and forgets
  /// the oldest beyond [recentPlacesKept].
  void filedInto(String placeId) => _used(_recentlyFiledInto, placeId);

  /// The ids of the Notes this Device last added a capture or an
  /// Unsorted Note to with Add to Note…, the latest first, at most
  /// [recentPlacesKept] (#308). They may name a Note gone since; Add to
  /// Note… shows only those it lists.
  List<String> get recentlyAddedTo => _recent(_recentlyAddedTo);

  /// Puts [noteId] first among [recentlyAddedTo], once, and forgets the
  /// oldest beyond [recentPlacesKept].
  void addedTo(String noteId) => _used(_recentlyAddedTo, noteId);

  /// The ids kept under [key], the latest first, each once, at most
  /// [recentPlacesKept]; none for a broken setting.
  List<String> _recent(String key) {
    try {
      if (jsonDecode(localSetting(key) ?? '[]') case final List<Object?> ids) {
        return [
          ...{...ids.whereType<String>()},
        ].take(recentPlacesKept).toList();
      }
    } on FormatException {
      // A broken setting names none.
    }
    return [];
  }

  /// Puts [id] first among the ids kept under [key], as [_recent] reads
  /// them.
  void _used(String key, String id) => setLocalSetting(
    key,
    jsonEncode(
      [
        id,
        ..._recent(key).where((kept) => kept != id),
      ].take(recentPlacesKept).toList(),
    ),
  );

  /// Whether this phone offers Ask (#333): the Ask page, its button in
  /// the Agenda's bar and the address by hand on the Sync page; off
  /// until switched on, as Ask is experimental. An address by hand kept
  /// meanwhile still serves sync either way.
  bool get askOn => localSetting(_askOn) == 'true';

  set askOn(bool on) => setLocalSetting(_askOn, '$on');

  /// Whether the user allowed this Device to send questions to its own
  /// [provider] (#267, obf-1192, App Store guideline 5.1.2(i)): once for
  /// each protocol, host and model, as an OpenAI-compatible host such as
  /// OpenRouter hands a question on to the model's maker. Another
  /// provider asks again; the key plays no part.
  bool askAllowed(AskProvider provider) =>
      _askAllowedList.contains(_askKey(provider));

  /// Keeps that the user allowed questions to [provider].
  void allowAsking(AskProvider provider) {
    final key = _askKey(provider);
    final kept = _askAllowedList;
    if (kept.contains(key)) return;
    setLocalSetting(_askAllowed, jsonEncode([...kept, key]));
  }

  List<String> get _askAllowedList {
    try {
      if (jsonDecode(localSetting(_askAllowed) ?? '[]')
          case final List<Object?> keys) {
        return keys.whereType<String>().toList();
      }
    } on FormatException {
      // A broken setting allows none.
    }
    return [];
  }

  static String _askKey(AskProvider provider) => jsonEncode([
    provider.protocol.name,
    askHostOf(provider.url),
    provider.model,
  ]);

  /// The system this Device shows the known units of Tallies in, when
  /// one was chosen; null follows the region.
  UnitSystem? get chosenUnitSystem =>
      UnitSystem.values.asNameMap()[localSetting(_unitSystem)];

  /// Null follows the region again.
  set chosenUnitSystem(UnitSystem? system) => system == null
      ? removeLocalSetting(_unitSystem)
      : setLocalSetting(_unitSystem, system.name);

  /// The system this Device shows the known units of Tallies in: the one
  /// chosen, else the one of [region], the ISO country code the system
  /// reports.
  UnitSystem unitSystem(String? region) =>
      chosenUnitSystem ?? TallyUnits.systemForRegion(region);

  /// How this Device's Agenda showed Shopping Lists before each list had
  /// its own choice (#186); one row per list on a day when Lines came
  /// back unless another way was chosen. Read only for the default of a
  /// list nobody chose for ([ShoppingOnAgenda.fromDevice]); no app offers
  /// it any more.
  ShoppingAgenda get shoppingAgenda =>
      ShoppingAgenda.read(localSetting(_shoppingAgenda));

  /// How fast this Device plays voice recordings: one of
  /// [playbackSpeeds], normal speed when none was chosen. A Backup
  /// carries it in a record of its own (ADR 0016, #86).
  double get playbackSpeed => chosenPlaybackSpeed ?? 1;

  /// The playback speed chosen on this Device; null when none of
  /// [playbackSpeeds] was.
  double? get chosenPlaybackSpeed {
    final speed = double.tryParse(localSetting(_playbackSpeed) ?? '');
    return speed != null && playbackSpeeds.contains(speed) ? speed : null;
  }

  /// Keeps [speed] as written since 0.1.1: "1.0", "1.5".
  set playbackSpeed(double speed) {
    if (!playbackSpeeds.contains(speed)) {
      throw ArgumentError.value(speed, 'speed', 'not a speed offered');
    }
    setLocalSetting(_playbackSpeed, '$speed');
  }

  /// The speech model in use on this Device and how it came, as the app
  /// keeps it once a model is checked and in use (obf-1098); null while
  /// there is none. A Backup carries it, never the model's file.
  SpeechModelChoice? get speechModelChoice =>
      _speechModelOf(localSetting(_speechModel));

  /// Null once the model is dropped. A name not in [speechModelNames] is
  /// refused.
  set speechModelChoice(SpeechModelChoice? choice) {
    if (choice == null) return removeLocalSetting(_speechModel);
    if (!speechModelNames.contains(choice.name)) {
      throw ArgumentError.value(choice.name, 'name', 'not a speech model');
    }
    setLocalSetting(_speechModel, _speechModelText(choice));
  }

  /// The speech model a restored Backup's Device had chosen, while the
  /// app has not offered it yet (obf-1098): to download once more with
  /// one tap, or to pick from a file again when it was taken from one.
  /// Null when there is none to offer.
  SpeechModelChoice? get speechModelOffer =>
      _speechModelOf(localSetting(_speechModelOffer));

  /// Forgets the offer, once the user took it or turned it down.
  void dropSpeechModelOffer() => removeLocalSetting(_speechModelOffer);
}
