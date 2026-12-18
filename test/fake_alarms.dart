import 'dart:async';
import 'dart:typed_data';

import 'package:oldbrainfix/src/agenda_widget.dart';
import 'package:oldbrainfix/src/alarm_platform.dart';
import 'package:oldbrainfix/src/notification_taps.dart';
import 'package:oldbrainfix/src/place_widget.dart';
import 'package:oldbrainfix/src/ring_sounds.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// An [AlarmPlatform] that records what was armed and answers as told.
class FakeAlarms implements AlarmPlatform {
  /// What was armed last.
  List<ArmedAlarm> armed = [];

  /// The Heads-ups armed last (obf-1046).
  List<ArmedHeadsUp> headsUps = [];
  AlarmLabels? labels;

  /// How often the plan was handed over.
  int arms = 0;

  /// Taps not acknowledged yet.
  final pending = <AlarmAction>[];

  /// The seq acknowledged last.
  int? acknowledged;

  Map<AlarmPermission, bool> granted = {
    for (final p in AlarmPermission.values) p: true,
  };

  /// Whether asking grants a permission.
  bool grantOnRequest = true;
  final requested = <AlarmPermission>[];

  final _actions = StreamController<void>.broadcast();

  /// A notification is tapped while the app runs.
  void tap(AlarmAction action) {
    pending.add(action);
    _actions.add(null);
  }

  /// The ids armed last, in order.
  List<String> get ids => [for (final a in armed) a.alarm.id];

  @override
  bool get available => true;

  /// Whether the Alarm sound row shows; false answers as the iPhone.
  @override
  bool choosesSound = true;

  /// The setup's steps; Android's unless a test answers as the iPhone.
  @override
  List<AlarmPermission> steps = const [
    AlarmPermission.notifications,
    AlarmPermission.exactAlarms,
    AlarmPermission.fullScreen,
  ];

  /// The Occurrences whose notifications were taken away last, as
  /// `routine@occurrence`.
  List<String> done = [];

  /// The Nudge armed last; null when none was.
  ArmedNudge? nudge;

  /// The Changes Nudge armed last; null when none was.
  ArmedChangesNudge? changes;

  /// The sound armed last; null for the app's own.
  String? sound;

  @override
  Future<void> arm(
    List<ArmedAlarm> alarms,
    AlarmLabels labels, {
    List<(String, Occurrence)> done = const [],
    List<ArmedHeadsUp> headsUps = const [],
    ArmedNudge? nudge,
    ArmedChangesNudge? changes,
    String? sound,
  }) async {
    armed = alarms;
    this.headsUps = headsUps;
    this.sound = sound;
    this.nudge = nudge;
    this.changes = changes;
    this.labels = labels;
    this.done = [for (final (r, o) in done) '$r@${o.key}'];
    arms++;
  }

  @override
  Future<List<AlarmAction>> pendingActions() async => List.of(pending);

  @override
  Future<void> acknowledge(int seq) async {
    pending.removeWhere((a) => a.seq <= seq);
    acknowledged = seq;
  }

  @override
  Stream<void> get actionsArrived => _actions.stream;

  /// What rings full screen now.
  Ringing? ringingNow;

  /// The answers from the full-screen alarm: null for Done, else the
  /// snooze.
  final answers = <Duration?>[];

  /// A full-screen alarm starts ringing, or stops with null.
  void ring(Ringing? ringing) {
    ringingNow = ringing;
    _actions.add(null);
  }

  @override
  Future<Ringing?> ringing() async => ringingNow;

  /// Answered, it stops ringing and is queued like a tap.
  @override
  Future<void> answerRing(Ringing ring, {Duration? snooze}) async {
    answers.add(snooze);
    ringingNow = null;
    final seq = (pending.isEmpty ? acknowledged ?? 0 : pending.last.seq) + 1;
    final now = DateTime.now().toUtc();
    pending.add(
      snooze == null
          ? DoneTapped(seq, ring.routineId, ring.occurrenceKey, now)
          : SnoozeTapped(
              seq,
              ring.routineId,
              ring.occurrenceKey,
              now,
              now.add(snooze),
            ),
    );
  }

  var _nudgeTapped = false;

  /// The Nudge's notification is tapped while the app runs.
  void tapNudge() {
    _nudgeTapped = true;
    _arrived('nudge');
    _actions.add(null);
  }

  @override
  Future<bool> nudgeOpened() async {
    final tapped = _nudgeTapped;
    _nudgeTapped = false;
    return tapped;
  }

  var _changesTapped = false;

  /// The Changes Nudge's notification is tapped while the app runs.
  void tapChanges() {
    _changesTapped = true;
    _arrived('changes');
    _actions.add(null);
  }

  @override
  Future<bool> changesOpened() async {
    final tapped = _changesTapped;
    _changesTapped = false;
    return tapped;
  }

  var _catchUpTapped = false;

  /// The Catch-up Notification is tapped while the app runs (obf-1039).
  void tapCatchUp() {
    _catchUpTapped = true;
    _arrived('catchUp');
    _actions.add(null);
  }

  @override
  Future<bool> catchUpOpened() async {
    final tapped = _catchUpTapped;
    _catchUpTapped = false;
    return tapped;
  }

  /// The Agenda widget's snapshots, in the order they were handed over.
  final agendas = <AgendaSnapshot>[];

  @override
  Future<void> showAgenda(AgendaSnapshot snapshot) async =>
      agendas.add(snapshot);

  var _unsortedTapped = false;

  /// The Agenda widget's Unsorted count is tapped while the app runs.
  void tapUnsorted() {
    _unsortedTapped = true;
    _actions.add(null);
  }

  @override
  Future<bool> unsortedOpened() async {
    final tapped = _unsortedTapped;
    _unsortedTapped = false;
    return tapped;
  }

  WidgetPick? _pickTapped;

  /// A Session's pick is tapped on the Agenda widget while the app runs.
  void tapPick(WidgetPick pick) {
    _pickTapped = pick;
    _actions.add(null);
  }

  @override
  Future<WidgetPick?> pickOpened() async {
    final tapped = _pickTapped;
    _pickTapped = null;
    return tapped;
  }

  /// The place widgets' lists (obf-1329), in the order they were handed
  /// over.
  final places = <PlaceWidgetList>[];

  @override
  Future<void> showPlaces(PlaceWidgetList list) async => places.add(list);

  AppLink? _placeTapped;

  /// A place widget of the Area, Topic or Note [link] names is tapped
  /// while the app runs (obf-1329).
  void tapPlace(AppLink link) {
    _placeTapped = link;
    _actions.add(null);
  }

  @override
  Future<AppLink?> placeOpened() async {
    final tapped = _placeTapped;
    _placeTapped = null;
    return tapped;
  }

  OpenedOccurrence? _occurrenceTapped;

  /// An Occurrence's notification, or its Heads-up's ([kind] "headsUp"),
  /// is tapped while the app runs (#270), as the platform tells it came
  /// [from] (obf-1039).
  void tapOccurrence(
    OpenedOccurrence opened, {
    String kind = 'occurrence',
    TapFrom from = TapFrom.running,
  }) {
    _occurrenceTapped = opened;
    _arrived(kind, from: from);
    _actions.add(null);
  }

  TapArrival? _tapArrived;

  /// When the taps in the trace are told to have come (obf-1039).
  var tappedAt = DateTime.utc(2026, 10, 24, 9);

  void _arrived(String kind, {TapFrom from = TapFrom.running}) =>
      _tapArrived = (kind: kind, from: from, at: tappedAt);

  @override
  Future<TapArrival?> tapArrived() async {
    final arrived = _tapArrived;
    _tapArrived = null;
    return arrived;
  }

  @override
  Future<OpenedOccurrence?> occurrenceOpened() async {
    final tapped = _occurrenceTapped;
    _occurrenceTapped = null;
    return tapped;
  }

  @override
  Future<Map<AlarmPermission, bool>> permissions() async => {
    for (final p in steps) p: granted[p] ?? false,
  };

  @override
  Future<void> request(AlarmPermission permission) async {
    requested.add(permission);
    if (grantOnRequest) granted[permission] = true;
  }

  /// What the sound picker answers; null leaves it without a choice.
  PickedSound? soundPicked;

  /// The sounds the picker was opened on, null for the app's own.
  final pickedFrom = <String?>[];

  @override
  Future<PickedSound?> pickSound(String? current, String title) async {
    pickedFrom.add(current);
    return soundPicked;
  }

  /// Whether Listen shows (obf-1256); false answers as the iPhone.
  @override
  bool previewsSound = true;

  /// The sounds played by [preview], by their names, null for this
  /// Device's own.
  final previewed = <String?>[];

  @override
  Future<void> preview(String? sound) async => previewed.add(sound);

  /// Whether a sound of one's own is picked, recorded and rung
  /// (obf-1258); false answers as the iPhone.
  @override
  bool ownSounds = true;

  /// What Pick a file… answers; null leaves the picker without one.
  OwnSoundAnswer? ownPicked;

  /// How often Pick a file… opened the picker.
  int ownPicks = 0;

  @override
  Future<OwnSoundAnswer?> pickOwnSound() async {
    ownPicks++;
    return ownPicked;
  }

  /// Whether Record gets the microphone.
  bool recordStarts = true;

  /// Whether a recording runs now.
  bool recording = false;

  /// What Stop answers.
  OwnSoundAnswer? ownRecorded;

  /// How often a recording was dropped.
  int ownDrops = 0;

  @override
  Future<bool> recordOwnSound() async => recording = recordStarts;

  @override
  Future<OwnSoundAnswer?> stopOwnSound() async {
    if (!recording) return null;
    recording = false;
    return ownRecorded;
  }

  @override
  Future<void> dropOwnSound() async {
    recording = false;
    ownDrops++;
  }

  /// The sounds of one's own Listen played, by their bytes.
  final previewedOwn = <Uint8List>[];

  @override
  Future<void> previewOwnSound(Uint8List bytes) async =>
      previewedOwn.add(bytes);

  /// The sounds of one's own kept, by their hashes, with their bytes.
  final keptSounds = <String, Uint8List>{};

  /// The hashes of the sounds of one's own handed over at each keeping.
  final keptRounds = <Set<String>>[];

  @override
  Future<void> keepOwnSounds(
    Set<String> hashes,
    Uint8List? Function(String hash) bytes,
  ) async {
    keptRounds.add(hashes);
    keptSounds.removeWhere((hash, _) => !hashes.contains(hash));
    for (final hash in hashes) {
      if (keptSounds.containsKey(hash)) continue;
      if (bytes(hash) case final kept?) keptSounds[hash] = kept;
    }
  }
}
