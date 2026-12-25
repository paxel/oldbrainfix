import 'dart:async';

import 'package:flutter/services.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'agenda_widget.dart';
import 'notification_taps.dart';
import 'place_widget.dart';
import 'ring_sounds.dart';

/// The access alarms need (ADR 0004), each granted by the user.
enum AlarmPermission {
  /// Showing notifications at all.
  notifications,

  /// Alarms on the minute; without it they come inexact.
  exactAlarms,

  /// Full-screen alarms, for Escalation.
  fullScreen,

  /// The iPhone's alarms (AlarmKit), for Escalation: they ring through
  /// silent mode and Focus.
  alarms,
}

/// One planned alarm with the texts its notification shows.
class ArmedAlarm {
  final PlannedAlarm alarm;
  final String title;
  final String body;

  const ArmedAlarm({
    required this.alarm,
    required this.title,
    required this.body,
  });
}

/// One planned Heads-up (obf-1046) with the texts its notification
/// shows: the Note's title, as its Occurrence's, and how long until it
/// starts.
class ArmedHeadsUp {
  final PlannedHeadsUp headsUp;
  final String title;
  final String body;

  const ArmedHeadsUp({
    required this.headsUp,
    required this.title,
    required this.body,
  });
}

/// The planned Nudge with the texts its notification shows.
class ArmedNudge {
  final PlannedNudge nudge;
  final String title;
  final String body;

  const ArmedNudge({
    required this.nudge,
    required this.title,
    required this.body,
  });
}

/// The planned Changes Nudge (#109) with the texts its notification
/// shows: [title] names the people, [public] does not, for the lock
/// screen.
class ArmedChangesNudge {
  final PlannedChangesNudge nudge;
  final String title;
  final String body;
  final String public;

  const ArmedChangesNudge({
    required this.nudge,
    required this.title,
    required this.body,
    required this.public,
  });
}

/// The texts of the alarm notifications, in the reader's language. The
/// platform keeps them, so it can show alarms while the app is closed.
class AlarmLabels {
  final String channel;
  final String done;
  final String snooze;
  final String snoozeQuestion;

  /// The Nudge's three snoozes.
  final String snooze10;
  final String snooze30;
  final String snooze60;

  /// An Occurrence's three Snooze choices, in minutes with how each
  /// reads, at this Device's level (obf-1339).
  final List<(int, String)> snoozeChoices;

  /// Not today, its question and its choices (#269): Skip, and Tomorrow,
  /// which moves the Occurrence to the day after at the same time.
  final String notToday;
  final String notTodayQuestion;
  final String skip;
  final String tomorrow;

  /// The Catch-up Notification's title, and its text for one and for
  /// several Missed; the latter holds `{count}` for the number.
  final String catchUpTitle;
  final String catchUpOne;
  final String catchUpMany;

  /// The channels of the full-screen alarm and of its high-priority
  /// fallback.
  final String ringChannel;
  final String escalatedChannel;

  /// The channel of an Occurrence firing in the Quiet Hours, without
  /// sound or vibration (obf-1045).
  final String quietChannel;

  /// The channel of the Heads-ups (obf-1046), with sound.
  final String headsUpChannel;

  /// The channel of the Nudge.
  final String nudgeChannel;

  /// The words for each shipped sound by its name (obf-1256): the
  /// channel of an Occurrence ringing with one is named after it.
  final Map<String, String> sounds;

  /// The words for a sound of one's own (obf-1258): the channel of an
  /// Occurrence ringing with one is named after them.
  final String ownSound;

  const AlarmLabels({
    required this.channel,
    required this.done,
    required this.snooze,
    required this.snoozeQuestion,
    this.snoozeChoices = const [(10, '10 min'), (30, '30 min'), (60, '1 h')],
    required this.snooze10,
    required this.snooze30,
    required this.snooze60,
    required this.notToday,
    required this.notTodayQuestion,
    required this.skip,
    required this.tomorrow,
    required this.catchUpTitle,
    required this.catchUpOne,
    required this.catchUpMany,
    required this.ringChannel,
    required this.escalatedChannel,
    required this.quietChannel,
    required this.headsUpChannel,
    required this.nudgeChannel,
    this.sounds = const {},
    this.ownSound = '',
  });

  Map<String, String> toMap() => {
    'channel': channel,
    'done': done,
    'snooze': snooze,
    'snoozeQuestion': snoozeQuestion,
    'snooze10': snooze10,
    'snooze30': snooze30,
    'snooze60': snooze60,
    'snoozeMinutes': [for (final (m, _) in snoozeChoices) m].join(','),
    for (final (i, (_, label)) in snoozeChoices.indexed)
      'snoozeChoice$i': label,
    'notToday': notToday,
    'notTodayQuestion': notTodayQuestion,
    'skip': skip,
    'tomorrow': tomorrow,
    'catchUpTitle': catchUpTitle,
    'catchUpOne': catchUpOne,
    'catchUpMany': catchUpMany,
    'ringChannel': ringChannel,
    'escalatedChannel': escalatedChannel,
    'quietChannel': quietChannel,
    'headsUpChannel': headsUpChannel,
    'nudgeChannel': nudgeChannel,
    for (final MapEntry(:key, :value) in sounds.entries) 'sound:$key': value,
    if (ownSound.isNotEmpty) 'ownSound': ownSound,
  };
}

/// Done, a snooze or Not today tapped on a notification, or a box
/// checked in the Agenda widget, waiting to be applied.
sealed class AlarmAction {
  /// Counts up; acknowledging one acknowledges everything before it.
  final int seq;

  /// When it was tapped.
  final DateTime at;

  const AlarmAction(this.seq, this.at);
}

class DoneTapped extends AlarmAction {
  final String routineId;
  final String occurrenceKey;

  const DoneTapped(int seq, this.routineId, this.occurrenceKey, DateTime at)
    : super(seq, at);
}

class SnoozeTapped extends AlarmAction {
  final String routineId;
  final String occurrenceKey;

  /// When the Occurrence rings again.
  final DateTime until;

  const SnoozeTapped(
    int seq,
    this.routineId,
    this.occurrenceKey,
    DateTime at,
    this.until,
  ) : super(seq, at);
}

/// Not today ▸ Skip tapped on a notification (#269).
class SkipTapped extends AlarmAction {
  final String routineId;
  final String occurrenceKey;

  const SkipTapped(int seq, this.routineId, this.occurrenceKey, DateTime at)
    : super(seq, at);
}

/// Not today ▸ Tomorrow tapped on a notification (#269).
class TomorrowTapped extends AlarmAction {
  final String routineId;
  final String occurrenceKey;

  const TomorrowTapped(int seq, this.routineId, this.occurrenceKey, DateTime at)
    : super(seq, at);
}

/// A Line of a Checklist Routine's Occurrence checked in the Agenda
/// widget, for that Occurrence only (#153).
class LineTapped extends AlarmAction {
  final String routineId;
  final String occurrenceKey;
  final String lineId;

  const LineTapped(
    int seq,
    this.routineId,
    this.occurrenceKey,
    this.lineId,
    DateTime at,
  ) : super(seq, at);
}

/// A Frog checked off in the Agenda widget (#153).
class FrogTapped extends AlarmAction {
  final String frogId;

  const FrogTapped(int seq, this.frogId, DateTime at) : super(seq, at);
}

/// A Shopping List's Line checked in the Agenda widget (#153).
class ShoppingTapped extends AlarmAction {
  final String lineId;

  const ShoppingTapped(int seq, this.lineId, DateTime at) : super(seq, at);
}

/// A Line of a Checklist without a Routine checked in the Agenda widget
/// (#209).
class ChecklistTapped extends AlarmAction {
  final String lineId;

  const ChecklistTapped(int seq, this.lineId, DateTime at) : super(seq, at);
}

/// A Session's pick tapped on the Agenda widget (#209): the pick of the
/// Tally [noteId] for the Occurrence [occurrenceKey] of the Session
/// [sessionId], whose entry form opens.
typedef WidgetPick = ({String sessionId, String occurrenceKey, String noteId});

/// The app link a place widget's tap opens (obf-1329): a Note's for
/// [kind] "note", an Area's or Topic's for "area"; null for anything
/// else.
AppLink? placeLink(Object? kind, Object? id) => switch ((kind, id)) {
  ('note', final String target) when target.isNotEmpty => AppLink(
    AppLinkKind.note,
    target,
  ),
  ('area', final String target) when target.isNotEmpty => AppLink(
    AppLinkKind.place,
    target,
  ),
  _ => null,
};

/// An Occurrence's notification tapped (#270): the Occurrence
/// [occurrenceKey] of the Routine [routineId], which the Agenda shows
/// marked (obf-1039).
typedef OpenedOccurrence = ({String routineId, String occurrenceKey});

/// A snooze tapped on the Nudge: the Notes Unsorted then wait until
/// [until].
class NudgeSnoozed extends AlarmAction {
  final DateTime until;

  const NudgeSnoozed(super.seq, super.at, this.until);
}

/// An Occurrence ringing as a full-screen alarm (Escalation), with the
/// texts its notification shows.
class Ringing {
  final String routineId;
  final String occurrenceKey;
  final String title;
  final String body;

  const Ringing({
    required this.routineId,
    required this.occurrenceKey,
    required this.title,
    required this.body,
  });

  @override
  bool operator ==(Object other) =>
      other is Ringing &&
      other.routineId == routineId &&
      other.occurrenceKey == occurrenceKey &&
      other.title == title &&
      other.body == body;

  @override
  int get hashCode => Object.hash(routineId, occurrenceKey, title, body);
}

/// The sound picked for Occurrences to ring with: its URI, null for
/// the app's own sound (#102).
typedef PickedSound = ({String? sound});

/// The seam to the platform's alarm layer (android/…/Scheduler.kt).
/// Widget tests hand in a fake.
abstract interface class AlarmPlatform {
  /// Whether this Device has an alarm layer at all; setup and banner
  /// only show where it has.
  bool get available;

  /// Whether the user chooses the sound Occurrences ring with; the
  /// iPhone has no sound picker (#243), so it rings with the system's.
  bool get choosesSound;

  /// The permissions this platform's alarms need, in the order the
  /// setup asks for them; the others do not exist here.
  List<AlarmPermission> get steps;

  /// Arms exactly [alarms], the [headsUps], the [nudge] and the Changes
  /// Nudge [changes], replacing everything armed before, and takes away
  /// the notifications of the Occurrences in [done], given as Routine id
  /// and Occurrence, and the Nudge's or the Changes Nudge's when there is
  /// none. Each Occurrence rings with the sound its alarm names
  /// ([PlannedAlarm.sound], obf-1255); [sound] is this Device's, null for
  /// the app's own, for an alarm naming none.
  Future<void> arm(
    List<ArmedAlarm> alarms,
    AlarmLabels labels, {
    List<(String, Occurrence)> done = const [],
    List<ArmedHeadsUp> headsUps = const [],
    ArmedNudge? nudge,
    ArmedChangesNudge? changes,
    String? sound,
  });

  /// Whether the Nudge's notification was tapped since this was last
  /// asked; asking clears it.
  Future<bool> nudgeOpened();

  /// Whether the Changes Nudge's notification was tapped since this was
  /// last asked; asking clears it.
  Future<bool> changesOpened();

  /// Whether the Catch-up Notification was tapped since this was last
  /// asked; asking clears it (obf-1039).
  Future<bool> catchUpOpened();

  /// Hands the home-screen Agenda widget what it shows from now on.
  Future<void> showAgenda(AgendaSnapshot snapshot);

  /// Whether the Agenda widget's Unsorted count was tapped since this
  /// was last asked; asking clears it.
  Future<bool> unsortedOpened();

  /// The Session's pick tapped on the Agenda widget since this was last
  /// asked, or null; asking clears it.
  Future<WidgetPick?> pickOpened();

  /// Hands the home-screen place widgets the Areas, Topics and Notes
  /// they show and offer from now on (obf-1329).
  Future<void> showPlaces(PlaceWidgetList places);

  /// The Area, Topic or Note whose place widget was tapped since this
  /// was last asked, as an app link, or null; asking clears it
  /// (obf-1329).
  Future<AppLink?> placeOpened();

  /// The Occurrence whose notification was tapped since this was last
  /// asked, or null; asking clears it.
  Future<OpenedOccurrence?> occurrenceOpened();

  /// The last notification tap since this was last asked, for the trace
  /// of the taps (obf-1039): its kind, how the app was then and when;
  /// null when there was none or the platform does not tell. Asking
  /// clears it.
  Future<TapArrival?> tapArrived();

  /// The taps not acknowledged yet, oldest first.
  Future<List<AlarmAction>> pendingActions();

  /// The taps up to [seq] are applied; the platform forgets them.
  Future<void> acknowledge(int seq);

  /// A notification was tapped while the app runs, or a full-screen
  /// alarm started or stopped.
  Stream<void> get actionsArrived;

  /// The Occurrence ringing as a full-screen alarm now, or null.
  Future<Ringing?> ringing();

  /// Done, or a snooze for [snooze], from the full-screen alarm: it stops
  /// ringing, and the answer is queued like a tap on the notification.
  Future<void> answerRing(Ringing ring, {Duration? snooze});

  Future<Map<AlarmPermission, bool>> permissions();

  /// Asks for [permission] or opens its system settings page; the answer
  /// shows in [permissions] once the user is back.
  Future<void> request(AlarmPermission permission);

  /// Opens the system's sound picker under [title], [current] marked
  /// (null for the app's own sound); null when it was left without a
  /// choice.
  Future<PickedSound?> pickSound(String? current, String title);

  /// Whether [preview] plays a sound here (obf-1256); the Routine
  /// editor's Listen shows only where it does.
  bool get previewsSound;

  /// Plays the shipped sound [sound] once, by its name, or this Device's
  /// own for null (obf-1256), stopping one still playing.
  Future<void> preview(String? sound);

  /// Whether a sound of one's own is picked, recorded and rung here
  /// (obf-1258): the Routine editor offers Pick a file… and Record only
  /// where it is, and only then are the bytes of one handed over.
  bool get ownSounds;

  /// Opens the system's file picker for a sound file and converts the
  /// one picked (obf-1258); null when it was left without one.
  Future<OwnSoundAnswer?> pickOwnSound();

  /// Starts recording a sound of one's own, asking for the microphone
  /// first (obf-1258); whether it records.
  Future<bool> recordOwnSound();

  /// Ends the recording, cut at 29.5 seconds, and converts it; null when
  /// none ran.
  Future<OwnSoundAnswer?> stopOwnSound();

  /// Ends the recording without keeping it.
  Future<void> dropOwnSound();

  /// Plays the sound of one's own [bytes] once, as Listen, stopping one
  /// still playing (obf-1258).
  Future<void> previewOwnSound(Uint8List bytes);

  /// Keeps the sounds of one's own the plan rings, by their [hashes],
  /// reading the [bytes] of those not there yet, and lets go of the
  /// others (obf-1258).
  Future<void> keepOwnSounds(
    Set<String> hashes,
    Uint8List? Function(String hash) bytes,
  );
}

/// No alarm layer: the default where none is handed in.
class NoAlarms implements AlarmPlatform {
  const NoAlarms();

  @override
  bool get available => false;

  @override
  bool get choosesSound => false;

  @override
  List<AlarmPermission> get steps => const [];

  @override
  Future<void> arm(
    List<ArmedAlarm> alarms,
    AlarmLabels labels, {
    List<(String, Occurrence)> done = const [],
    List<ArmedHeadsUp> headsUps = const [],
    ArmedNudge? nudge,
    ArmedChangesNudge? changes,
    String? sound,
  }) async {}

  @override
  Future<bool> nudgeOpened() async => false;

  @override
  Future<bool> changesOpened() async => false;

  @override
  Future<bool> catchUpOpened() async => false;

  @override
  Future<void> showAgenda(AgendaSnapshot snapshot) async {}

  @override
  Future<bool> unsortedOpened() async => false;

  @override
  Future<WidgetPick?> pickOpened() async => null;

  @override
  Future<void> showPlaces(PlaceWidgetList places) async {}

  @override
  Future<AppLink?> placeOpened() async => null;

  @override
  Future<OpenedOccurrence?> occurrenceOpened() async => null;

  @override
  Future<TapArrival?> tapArrived() async => null;

  @override
  Future<List<AlarmAction>> pendingActions() async => const [];

  @override
  Future<void> acknowledge(int seq) async {}

  @override
  Stream<void> get actionsArrived => const Stream.empty();

  @override
  Future<Ringing?> ringing() async => null;

  @override
  Future<void> answerRing(Ringing ring, {Duration? snooze}) async {}

  @override
  Future<Map<AlarmPermission, bool>> permissions() async => const {};

  @override
  Future<void> request(AlarmPermission permission) async {}

  @override
  Future<PickedSound?> pickSound(String? current, String title) async => null;

  @override
  bool get previewsSound => false;

  @override
  Future<void> preview(String? sound) async {}

  @override
  bool get ownSounds => false;

  @override
  Future<OwnSoundAnswer?> pickOwnSound() async => null;

  @override
  Future<bool> recordOwnSound() async => false;

  @override
  Future<OwnSoundAnswer?> stopOwnSound() async => null;

  @override
  Future<void> dropOwnSound() async {}

  @override
  Future<void> previewOwnSound(Uint8List bytes) async {}

  @override
  Future<void> keepOwnSounds(
    Set<String> hashes,
    Uint8List? Function(String hash) bytes,
  ) async {}
}

/// Chaos Alert's Kotlin alarm layer behind the app's method channel.
class AndroidAlarms implements AlarmPlatform {
  static const _channel = MethodChannel('io.github.paxel.oldbrainfix/alarms');

  /// Picking and recording a sound of one's own (obf-1258), which need
  /// the app's window.
  static const _ringSounds = MethodChannel(
    'io.github.paxel.oldbrainfix/ringSounds',
  );
  final _actions = StreamController<void>.broadcast();

  AndroidAlarms() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'actions') _actions.add(null);
    });
  }

  @override
  bool get available => true;

  @override
  bool get choosesSound => true;

  @override
  List<AlarmPermission> get steps => const [
    AlarmPermission.notifications,
    AlarmPermission.exactAlarms,
    AlarmPermission.fullScreen,
  ];

  @override
  Future<void> arm(
    List<ArmedAlarm> alarms,
    AlarmLabels labels, {
    List<(String, Occurrence)> done = const [],
    List<ArmedHeadsUp> headsUps = const [],
    ArmedNudge? nudge,
    ArmedChangesNudge? changes,
    String? sound,
  }) => _call(
    () => _channel.invokeMethod<void>('arm', {
      'alarms': [
        for (final ArmedAlarm(:alarm, :title, :body) in alarms)
          {
            'id': alarm.id,
            'routine': alarm.routineId,
            'occurrence': alarm.occurrence.key,
            if (alarm.wall case final wall?)
              // Wall-clock fields, so Android re-arms at the same local
              // time after a time-zone or clock change.
              'local': [
                wall.day.year,
                wall.day.month,
                wall.day.day,
                wall.time.hour,
                wall.time.minute,
              ]
            else
              'at': alarm.at.millisecondsSinceEpoch,
            'renag': alarm.renag.inMinutes,
            'escalate': ?alarm.escalation,
            // On the wall clock, like the Nudge's: a firing in them shows
            // without sound (obf-1045).
            if (alarm.quiet case final quiet?)
              'quiet': [
                quiet.start.hour,
                quiet.start.minute,
                quiet.end.hour,
                quiet.end.minute,
              ],
            // On the wall clock as well, like 'local'.
            'end': [
              alarm.ends.day.year,
              alarm.ends.day.month,
              alarm.ends.day.day,
              alarm.ends.time.hour,
              alarm.ends.time.minute,
            ],
            'title': title,
            'body': body,
            // The sound it rings with (obf-1255); left out for the app's
            // own, as the platform's JSON drops a null.
            'sound': ?alarm.sound,
          },
      ],
      // Apart from the alarms (obf-1046): one plain notification each,
      // in its Occurrence's, never Re-nagging.
      'headsUps': [
        for (final ArmedHeadsUp(:headsUp, :title, :body) in headsUps)
          {
            'id': headsUp.id,
            'routine': headsUp.routineId,
            'occurrence': headsUp.occurrence.key,
            // On the wall clock, like an alarm's 'local'.
            'local': [
              headsUp.wall.day.year,
              headsUp.wall.day.month,
              headsUp.wall.day.day,
              headsUp.wall.time.hour,
              headsUp.wall.time.minute,
            ],
            'minutes': headsUp.minutes,
            // Without sound in them, whether the Routine escalates or not.
            if (headsUp.quiet case final quiet?)
              'quiet': [
                quiet.start.hour,
                quiet.start.minute,
                quiet.end.hour,
                quiet.end.minute,
              ],
            'title': title,
            'body': body,
          },
      ],
      'labels': labels.toMap(),
      'sound': sound,
      'done': [
        for (final (routine, occurrence) in done)
          {'routine': routine, 'occurrence': occurrence.key},
      ],
      if (nudge case ArmedNudge(:final nudge, :final title, :final body))
        'nudge': {
          'anchors': [
            for (final (:due, :captured) in nudge.anchors)
              [due.millisecondsSinceEpoch, captured.millisecondsSinceEpoch],
          ],
          if (nudge.snooze case (:final at, :final until)) ...{
            'snoozeAt': at.millisecondsSinceEpoch,
            'snoozeUntil': until.millisecondsSinceEpoch,
          },
          'repeat': nudge.repeat.inMinutes,
          // On the wall clock, so they hold in whatever zone the phone is.
          if (nudge.quiet case final quiet?)
            'quiet': [
              quiet.start.hour,
              quiet.start.minute,
              quiet.end.hour,
              quiet.end.minute,
            ],
          'since': ?nudge.since?.millisecondsSinceEpoch,
          'title': title,
          'body': body,
        },
      if (changes case ArmedChangesNudge(
        nudge: final changes,
        :final title,
        :final body,
        :final public,
      ))
        // Followed like the Nudge, without a snooze.
        'changes': {
          'anchors': [
            for (final (:due, :captured) in changes.anchors)
              [due.millisecondsSinceEpoch, captured.millisecondsSinceEpoch],
          ],
          'repeat': changes.repeat.inMinutes,
          if (changes.quiet case final quiet?)
            'quiet': [
              quiet.start.hour,
              quiet.start.minute,
              quiet.end.hour,
              quiet.end.minute,
            ],
          'since': ?changes.since?.millisecondsSinceEpoch,
          'title': title,
          'body': body,
          'public': public,
        },
    }),
  );

  @override
  Future<bool> nudgeOpened() async =>
      await _call(() => _channel.invokeMethod<bool>('nudgeOpened')) ?? false;

  @override
  Future<bool> changesOpened() async =>
      await _call(() => _channel.invokeMethod<bool>('changesOpened')) ?? false;

  @override
  Future<bool> catchUpOpened() async =>
      await _call(() => _channel.invokeMethod<bool>('catchUpOpened')) ?? false;

  @override
  Future<void> showAgenda(AgendaSnapshot snapshot) =>
      _call(() => _channel.invokeMethod<void>('agenda', snapshot.toMap()));

  @override
  Future<bool> unsortedOpened() async =>
      await _call(() => _channel.invokeMethod<bool>('unsortedOpened')) ?? false;

  @override
  Future<WidgetPick?> pickOpened() async {
    final raw = await _call(
      () => _channel.invokeMapMethod<String, Object?>('pickOpened'),
    );
    return switch ((raw?['session'], raw?['occurrence'], raw?['note'])) {
      (final String session, final String occurrence, final String note)
          when session.isNotEmpty && occurrence.isNotEmpty && note.isNotEmpty =>
        (sessionId: session, occurrenceKey: occurrence, noteId: note),
      _ => null,
    };
  }

  @override
  Future<void> showPlaces(PlaceWidgetList places) =>
      _call(() => _channel.invokeMethod<void>('places', places.toMap()));

  @override
  Future<AppLink?> placeOpened() async {
    final raw = await _call(
      () => _channel.invokeMapMethod<String, Object?>('placeOpened'),
    );
    return placeLink(raw?['kind'], raw?['id']);
  }

  @override
  Future<OpenedOccurrence?> occurrenceOpened() async {
    final raw = await _call(
      () => _channel.invokeMapMethod<String, Object?>('occurrenceOpened'),
    );
    return switch ((raw?['routine'], raw?['occurrence'])) {
      (final String routine, final String occurrence)
          when routine.isNotEmpty && occurrence.isNotEmpty =>
        (routineId: routine, occurrenceKey: occurrence),
      _ => null,
    };
  }

  @override
  Future<TapArrival?> tapArrived() async {
    final raw = await _call(
      () => _channel.invokeMapMethod<String, Object?>('tapArrived'),
    );
    return tapArrivalOf(raw);
  }

  @override
  Future<List<AlarmAction>> pendingActions() async {
    final raw =
        await _call(
          () => _channel.invokeListMethod<Map<Object?, Object?>>('pending'),
        ) ??
        const [];
    return [for (final m in raw) ?_action(m)];
  }

  @override
  Future<void> acknowledge(int seq) =>
      _call(() => _channel.invokeMethod<void>('ack', seq));

  @override
  Stream<void> get actionsArrived => _actions.stream;

  @override
  Future<Ringing?> ringing() async {
    final raw = await _call(
      () => _channel.invokeMapMethod<String, Object?>('ringing'),
    );
    if (raw == null) return null;
    final (routine, occurrence, title, body) = (
      raw['routine'],
      raw['occurrence'],
      raw['title'],
      raw['body'],
    );
    if (routine is! String || occurrence is! String) return null;
    return Ringing(
      routineId: routine,
      occurrenceKey: occurrence,
      title: title is String ? title : '',
      body: body is String ? body : '',
    );
  }

  @override
  Future<void> answerRing(Ringing ring, {Duration? snooze}) => _call(
    () => _channel.invokeMethod<void>('answerRing', {
      'routine': ring.routineId,
      'occurrence': ring.occurrenceKey,
      'title': ring.title,
      'body': ring.body,
      'snooze': ?snooze?.inMinutes,
    }),
  );

  @override
  Future<Map<AlarmPermission, bool>> permissions() async {
    final raw =
        await _call(
          () => _channel.invokeMapMethod<String, bool>('permissions'),
        ) ??
        const {};
    return {for (final p in steps) p: raw[p.name] ?? false};
  }

  @override
  Future<void> request(AlarmPermission permission) =>
      _call(() => _channel.invokeMethod<void>('request', permission.name));

  @override
  Future<PickedSound?> pickSound(String? current, String title) async {
    final raw = await _call(
      () => _channel.invokeMapMethod<String, Object?>('pickSound', {
        'current': current,
        'title': title,
      }),
    );
    if (raw == null) return null;
    final sound = raw['sound'];
    return (sound: sound is String ? sound : null);
  }

  @override
  bool get previewsSound => true;

  @override
  Future<void> preview(String? sound) async {
    try {
      await _call(() => _channel.invokeMethod<void>('preview', sound));
    } on PlatformException {
      // A sound that does not play leaves the editor as it was.
    }
  }

  @override
  bool get ownSounds => true;

  @override
  Future<OwnSoundAnswer?> pickOwnSound() async {
    try {
      return ownSoundAnswerOf(
        await _call(() => _ringSounds.invokeMapMethod<String, Object?>('pick')),
      );
    } on PlatformException {
      return const OwnSoundNoSound();
    }
  }

  @override
  Future<bool> recordOwnSound() async {
    try {
      final allowed =
          await _call(() => _ringSounds.invokeMethod<bool>('allow')) ?? false;
      if (!allowed) return false;
      return await _call(() => _ringSounds.invokeMethod<bool>('record')) ??
          false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<OwnSoundAnswer?> stopOwnSound() async {
    try {
      return ownSoundAnswerOf(
        await _call(() => _ringSounds.invokeMapMethod<String, Object?>('stop')),
      );
    } on PlatformException {
      return const OwnSoundNoSound();
    }
  }

  @override
  Future<void> dropOwnSound() async {
    try {
      await _call(() => _ringSounds.invokeMethod<void>('drop'));
    } on PlatformException {
      // Nothing was recording.
    }
  }

  @override
  Future<void> previewOwnSound(Uint8List bytes) async {
    try {
      await _call(() => _channel.invokeMethod<void>('previewOwn', bytes));
    } on PlatformException {
      // A sound that does not play leaves the editor as it was.
    }
  }

  @override
  Future<void> keepOwnSounds(
    Set<String> hashes,
    Uint8List? Function(String hash) bytes,
  ) async {
    // The platform lets go of the others and answers those it lacks;
    // only their bytes cross, each once.
    final lacking =
        await _call(
          () => _channel.invokeListMethod<String>('keepSounds', [
            ...hashes.toList()..sort(),
          ]),
        ) ??
        const [];
    for (final hash in lacking) {
      if (!hashes.contains(hash)) continue;
      final kept = bytes(hash);
      if (kept == null) continue;
      await _call(
        () => _channel.invokeMethod<void>('putSound', {
          'hash': hash,
          'bytes': kept,
        }),
      );
    }
  }

  /// [run] on the alarm channel; null where the platform has no such
  /// channel or method, as the iPhone's Agenda widget until #242, so the
  /// app runs on there without it. A platform error still fails.
  static Future<T?> _call<T>(Future<T?> Function() run) async {
    try {
      return await run();
    } on MissingPluginException {
      return null;
    }
  }

  static AlarmAction? _action(Map<Object?, Object?> m) {
    final seq = m['seq'];
    final routine = m['routine'];
    final occurrence = m['occurrence'];
    final at = m['at'];
    if (seq is! int || routine is! String || occurrence is! String) {
      return null;
    }
    if (at is! int) return null;
    final tapped = DateTime.fromMillisecondsSinceEpoch(at, isUtc: true);
    return switch ((m['kind'], m['until'])) {
      ('nudgeSnooze', final int until) => NudgeSnoozed(
        seq,
        tapped,
        DateTime.fromMillisecondsSinceEpoch(until, isUtc: true),
      ),
      ('done', _) => DoneTapped(seq, routine, occurrence, tapped),
      ('skip', _) => SkipTapped(seq, routine, occurrence, tapped),
      ('tomorrow', _) => TomorrowTapped(seq, routine, occurrence, tapped),
      ('line', _) => switch (m['line']) {
        final String line when line.isNotEmpty => LineTapped(
          seq,
          routine,
          occurrence,
          line,
          tapped,
        ),
        _ => null,
      },
      ('frog', _) when routine.isNotEmpty => FrogTapped(seq, routine, tapped),
      ('shopping', _) => switch (m['line']) {
        final String line when line.isNotEmpty => ShoppingTapped(
          seq,
          line,
          tapped,
        ),
        _ => null,
      },
      ('checklist', _) => switch (m['line']) {
        final String line when line.isNotEmpty => ChecklistTapped(
          seq,
          line,
          tapped,
        ),
        _ => null,
      },
      ('snooze', final int until) => SnoozeTapped(
        seq,
        routine,
        occurrence,
        tapped,
        DateTime.fromMillisecondsSinceEpoch(until, isUtc: true),
      ),
      _ => null,
    };
  }
}

/// What the platform's [raw] answer to picking or recording a sound of
/// one's own says (obf-1258): the sound made, or why it was refused; null
/// for none, also for an answer it cannot read.
OwnSoundAnswer? ownSoundAnswerOf(Map<String, Object?>? raw) {
  if (raw == null) return null;
  return switch ((raw['refused'], raw['bytes'], raw['ms'])) {
    ('long', _, final int ms) => OwnSoundTooLong(ms),
    ('sound', _, _) => const OwnSoundNoSound(),
    (null, final Uint8List bytes, final int ms) => OwnSoundMade(
      bytes,
      ms: ms,
      name: switch (raw['name']) {
        final String name when name.isNotEmpty => name,
        _ => null,
      },
    ),
    _ => null,
  };
}

/// The tap [raw] tells of (android/…/NotificationTaps.kt): its kind, how
/// the app was ("running", "background", "cold") and when, in
/// milliseconds; null for none or one it cannot read.
TapArrival? tapArrivalOf(Map<String, Object?>? raw) {
  final (kind, from, at) = (raw?['kind'], raw?['from'], raw?['at']);
  if (kind is! String || kind.isEmpty || at is! int) return null;
  return (
    kind: kind,
    from:
        TapFrom.values.where((f) => f.name == from).firstOrNull ??
        TapFrom.unknown,
    at: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
  );
}

/// The iPhone's alarm layer (ios/Runner/AlarmsChannel.swift): the same
/// channel and calls as on Android, with AlarmKit for Escalation in place
/// of exact and full-screen alarms. AlarmKit's own alarm screen replaces
/// the full-screen alarm, so nothing ever rings here as [ringing].
class IosAlarms extends AndroidAlarms {
  /// No sound picker on iOS: notifications ring with the iPhone's
  /// notification sound, AlarmKit alarms with its alarm sound (#244).
  @override
  bool get choosesSound => false;

  /// Not on the iPhone yet: the Swift side plays no shipped sound.
  @override
  bool get previewsSound => false;

  /// Nor a sound of one's own (obf-1258): the iPhone rings with its own
  /// notification sound, so none is picked, recorded or handed over.
  @override
  bool get ownSounds => false;

  @override
  Future<void> keepOwnSounds(
    Set<String> hashes,
    Uint8List? Function(String hash) bytes,
  ) async {}

  @override
  List<AlarmPermission> get steps => const [
    AlarmPermission.notifications,
    AlarmPermission.alarms,
  ];
}
