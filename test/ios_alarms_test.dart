import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/alarm_platform.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/ring_sounds.dart';
import 'package:oldbrainfix/src/setup_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// The iPhone's alarms (#238): [IosAlarms] on the same channel as
/// Android's, answered here as ios/Runner/AlarmsChannel.swift answers.
void main() {
  const channel = MethodChannel('io.github.paxel.oldbrainfix/alarms');
  late Store store;
  late Routines routines;
  late IosAlarms alarms;
  late Map<String, bool> granted;
  late List<Map<Object?, Object?>> pending;
  late List<MethodCall> calls;

  /// The sounds of one's own the Kotlin side holds, by their hashes.
  late Set<String> held;
  var now = DateTime(2026, 10, 24, 9);
  final today = Day(2026, 10, 24);

  setUp(() {
    now = DateTime(2026, 10, 24, 9);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    routines = Routines(store);
    // What the Swift side reports: its two permissions only.
    granted = {'notifications': true, 'alarms': true};
    pending = [];
    calls = [];
    held = {};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          switch (call.method) {
            case 'permissions':
              return Map.of(granted);
            case 'request':
              granted[call.arguments as String] = true;
              return null;
            case 'pending':
              return List.of(pending);
            case 'ack':
              final seq = call.arguments as int;
              pending.removeWhere((m) => (m['seq'] as int) <= seq);
              return null;
            case 'ringing':
            case 'pickOpened':
            case 'occurrenceOpened':
              return null;
            case 'nudgeOpened':
            case 'changesOpened':
            case 'unsortedOpened':
              return false;
            case 'arm':
              return null;
            // Android's keeping of the sounds of one's own (obf-1258):
            // it answers the hashes it lacks.
            case 'keepSounds':
              final planned = (call.arguments as List<Object?>).cast<String>();
              held.removeWhere((hash) => !planned.contains(hash));
              return [
                for (final hash in planned)
                  if (!held.contains(hash)) hash,
              ];
            case 'putSound':
              held.add(
                (call.arguments as Map<Object?, Object?>)['hash']! as String,
              );
              return null;
          }
          // Not on the iPhone yet, as the Agenda widget (#242).
          throw MissingPluginException();
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    store.close();
  });

  ClockTime at(int hour, [int minute = 0]) => ClockTime(hour, minute);

  test('offer no choice of sound: iOS has no sound picker (#244)', () {
    expect(IosAlarms().choosesSound, isFalse);
    expect(AndroidAlarms().choosesSound, isTrue);
  });

  test('play no sound to listen to: the Swift side plays no shipped one '
      'yet (obf-1256)', () async {
    expect(IosAlarms().previewsSound, isFalse);
    expect(AndroidAlarms().previewsSound, isTrue);
    // Android's Listen asks the channel by the sound's name, null for the
    // Device's own; a platform without it leaves the editor as it was.
    await AndroidAlarms().preview('bell');
    await AndroidAlarms().preview(null);
    expect(
      [
        for (final c in calls)
          if (c.method == 'preview') c.arguments,
      ],
      ['bell', null],
    );
  });

  test("pick and record no sound of one's own on the iPhone, and hand "
      "none over (obf-1258)", () async {
    expect(IosAlarms().ownSounds, isFalse);
    expect(AndroidAlarms().ownSounds, isTrue);
    await IosAlarms().keepOwnSounds({'a' * 64}, (_) => Uint8List(1));
    expect(calls, isEmpty);
  });

  test("Android hands over the bytes of only the sounds of one's own it "
      'lacks, each once (obf-1258)', () async {
    final (a, b) = ('a' * 64, 'b' * 64);
    held = {b, 'c' * 64};
    final read = <String>[];
    await AndroidAlarms().keepOwnSounds({b, a}, (hash) {
      read.add(hash);
      return Uint8List.fromList([1, 2, 3]);
    });
    expect([for (final c in calls) c.method], ['keepSounds', 'putSound']);
    expect(calls.first.arguments, [a, b]);
    expect(calls.last.arguments, {
      'hash': a,
      'bytes': Uint8List.fromList([1, 2, 3]),
    });
    expect(read, [a]);
    expect(held, {a, b});
  });

  test("the answer to picking or recording a sound of one's own reads as "
      'what it came to (obf-1258)', () {
    final bytes = Uint8List.fromList([0, 0, 0, 8]);
    final made = ownSoundAnswerOf({
      'bytes': bytes,
      'ms': 4100,
      'name': 'A.m4a',
    });
    expect(made, isA<OwnSoundMade>());
    made as OwnSoundMade;
    expect((made.bytes, made.ms, made.name), (bytes, 4100, 'A.m4a'));
    final recorded = ownSoundAnswerOf({'bytes': bytes, 'ms': 900});
    expect((recorded as OwnSoundMade?)?.name, isNull);
    final long = ownSoundAnswerOf({'refused': 'long', 'ms': 42000});
    expect((long as OwnSoundTooLong?)?.ms, 42000);
    expect(ownSoundAnswerOf({'refused': 'sound'}), isA<OwnSoundNoSound>());
    expect(ownSoundAnswerOf(null), isNull);
    expect(ownSoundAnswerOf({'ms': 3}), isNull);
  });

  Schedule daily(List<ClockTime> times) => Schedule(
    start: Day(2026, 10, 1),
    times: times,
    rule: Recurrence.parse('FREQ=DAILY'),
  );

  Future<void> start(WidgetTester tester) async {
    alarms = IosAlarms();
    await tester.pumpWidget(OldBrainFixApp(store: store, alarms: alarms));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  List<MethodCall> named(String method) => [
    for (final c in calls)
      if (c.method == method) c,
  ];

  final banner = find.textContaining('a permission is missing');

  testWidgets('the setup asks for notifications and alarms only', (
    tester,
  ) async {
    store.alarmSetupDone = false;
    granted = {'notifications': false, 'alarms': false};
    await start(tester);

    expect(find.byType(SetupScreen), findsOneWidget);
    expect(find.text('Step 1 of 2'), findsOneWidget);
    expect(find.text('Notifications'), findsOneWidget);
    await tap(tester, find.text('Allow'));
    expect([for (final c in named('request')) c.arguments], ['notifications']);
    expect(find.text('Allowed'), findsOneWidget);
    await tap(tester, find.text('Next'));

    expect(find.text('Step 2 of 2'), findsOneWidget);
    expect(find.text('Alarms'), findsOneWidget);
    expect(find.text('Alarms on the minute'), findsNothing);
    expect(find.text('Full-screen alarms'), findsNothing);
    // Passed by: escalated Occurrences fall back to notifications.
    await tap(tester, find.text('Done'));

    expect(find.byType(AgendaScreen), findsOneWidget);
    expect(store.alarmSetupDone, isTrue);
    expect(
      banner,
      findsNothing,
      reason: 'the alarms only matter while a Routine escalates',
    );
  });

  testWidgets('a missing alarms permission raises the banner once a '
      'Routine escalates', (tester) async {
    final pills = routines.create('pills', daily([at(20)]));
    granted['alarms'] = false;
    await start(tester);
    expect(banner, findsNothing);

    routines.setEscalation(pills.id, 3);
    await tester.pumpAndSettle();
    expect(banner, findsOneWidget);

    await tap(tester, banner);
    expect(find.text('Step 1 of 2'), findsOneWidget);
    await tap(tester, find.text('Next'));
    await tap(tester, find.text('Allow'));
    expect([for (final c in named('request')) c.arguments], ['alarms']);
    await tap(tester, find.text('Done'));
    expect(banner, findsNothing);
  });

  testWidgets('the plan reaches the channel', (tester) async {
    final pills = routines.create('pills\ntwo of them', daily([at(20)]));
    routines.setEscalation(pills.id, 2);
    await start(tester);

    final arm = named('arm').last.arguments as Map<Object?, Object?>;
    final armed = arm['alarms'] as List<Object?>;
    final first = armed.first as Map<Object?, Object?>;
    expect(first['routine'], pills.id);
    expect(first['occurrence'], '2026-10-24T20:00');
    expect(first['local'], [2026, 10, 24, 20, 0]);
    expect(first['escalate'], 2);
    expect(
      first.containsKey('quiet'),
      isFalse,
      reason: 'an escalating Routine rings through the Quiet Hours',
    );
    expect(first['title'], 'pills');
    final labels = arm['labels'] as Map<Object?, Object?>;
    expect(labels['done'], 'Done');
    expect(
      [labels['snooze10'], labels['snooze30'], labels['snooze60']],
      ['10 min', '30 min', '1 h'],
    );
    expect(labels['quietChannel'], 'Routines and Reminders in the Quiet Hours');
  });

  testWidgets('an alarm hands over the Quiet Hours it keeps quiet in', (
    tester,
  ) async {
    routines.create('pills', daily([at(20)]));
    await start(tester);

    final arm = named('arm').last.arguments as Map<Object?, Object?>;
    final first =
        (arm['alarms'] as List<Object?>).first as Map<Object?, Object?>;
    // 22:00 to 08:00 unless changed (obf-1045).
    expect(first['quiet'], [22, 0, 8, 0]);
    expect(arm['headsUps'], isEmpty);
  });

  testWidgets('each alarm hands over the sound its plan names (obf-1255)', (
    tester,
  ) async {
    routines.create('pills', daily([at(20)]));
    const bell = 'content://media/internal/audio/media/42';
    store.alarmSound = bell;
    await start(tester);

    var arm = named('arm').last.arguments as Map<Object?, Object?>;
    var alarms = [
      for (final a in arm['alarms'] as List<Object?>)
        a as Map<Object?, Object?>,
    ];
    expect(alarms, isNotEmpty);
    expect([for (final a in alarms) a['sound']], everyElement(bell));
    expect(arm['sound'], bell);

    // The app's own: named by no alarm, as the platform's JSON drops a
    // null.
    store.alarmSound = null;
    await tester.pumpWidget(const SizedBox());
    await start(tester);
    arm = named('arm').last.arguments as Map<Object?, Object?>;
    alarms = [
      for (final a in arm['alarms'] as List<Object?>)
        a as Map<Object?, Object?>,
    ];
    expect(alarms, isNotEmpty);
    expect([
      for (final a in alarms) a.containsKey('sound'),
    ], everyElement(isFalse));
    expect(arm['sound'], isNull);
  });

  testWidgets("a Routine's shipped sound reaches the channel by its name, "
      "in place of the Device's (obf-1256)", (tester) async {
    final pills = routines.create('pills', daily([at(20)]));
    routines.create('bins', daily([at(19)]));
    routines.setSound(pills.id, 'bell');
    store.alarmSound = 'content://media/internal/audio/media/42';
    await start(tester);

    final arm = named('arm').last.arguments as Map<Object?, Object?>;
    final alarms = [
      for (final a in arm['alarms'] as List<Object?>)
        a as Map<Object?, Object?>,
    ];
    final ofPills = [
      for (final a in alarms)
        if (a['routine'] == pills.id) a['sound'],
    ];
    expect(ofPills, isNotEmpty);
    expect(ofPills, everyElement('shipped:bell'));
    expect([
      for (final a in alarms)
        if (a['routine'] != pills.id) a['sound'],
    ], everyElement('content://media/internal/audio/media/42'));
  });

  testWidgets("a Routine's sound of one's own reaches Android by its hash, "
      'its bytes handed over before the plan (obf-1258)', (tester) async {
    final pills = routines.create('pills', daily([at(20)]));
    final bytes = Uint8List.fromList([
      0,
      0,
      0,
      0x10,
      ...'ftypM4A '.codeUnits,
      1,
      2,
    ]);
    routines.setOwnSound(pills.id, bytes, name: 'Pills.m4a', ms: 4000);
    final hash = routines.byId(pills.id)?.ownSound?.hash ?? '';
    await tester.pumpWidget(
      OldBrainFixApp(store: store, alarms: AndroidAlarms()),
    );
    await tester.pumpAndSettle();

    final methods = [for (final c in calls) c.method];
    expect(methods.indexOf('putSound'), lessThan(methods.lastIndexOf('arm')));
    final put = named('putSound').single.arguments as Map<Object?, Object?>;
    expect(put['hash'], hash);
    expect(put['bytes'], bytes);
    final arm = named('arm').last.arguments as Map<Object?, Object?>;
    expect([
      for (final a in arm['alarms'] as List<Object?>)
        (a as Map<Object?, Object?>)['sound'],
    ], everyElement('own:$hash'));
  });

  testWidgets("the iPhone gets the plan of a sound of one's own and no "
      'bytes (obf-1258)', (tester) async {
    final pills = routines.create('pills', daily([at(20)]));
    final bytes = Uint8List.fromList([
      0,
      0,
      0,
      0x10,
      ...'ftypM4A '.codeUnits,
      1,
      2,
    ]);
    routines.setOwnSound(pills.id, bytes, ms: 4000);
    await start(tester);
    expect(named('keepSounds'), isEmpty);
    expect(named('putSound'), isEmpty);
    expect(named('arm'), isNotEmpty);
  });

  testWidgets('the Heads-ups reach the channel apart from the alarms, on '
      'the wall clock, with how long until the start (obf-1046)', (
    tester,
  ) async {
    final pills = routines.create('pills', daily([at(20)]));
    routines.setHeadsUps(pills.id, [20, 1440]);
    await start(tester);

    final arm = named('arm').last.arguments as Map<Object?, Object?>;
    final headsUps = [
      for (final h in arm['headsUps'] as List<Object?>)
        h as Map<Object?, Object?>,
    ];
    // At 09:00: 19:40 for tonight, 20:00 for tomorrow's; yesterday's
    // 20:00 for tonight has passed.
    final [soon, day, ...] = headsUps;
    expect(soon['routine'], pills.id);
    expect(soon['occurrence'], '2026-10-24T20:00');
    expect(soon['local'], [2026, 10, 24, 19, 40]);
    expect(soon['minutes'], 20);
    expect(soon['id'], startsWith('headsUp:20:'));
    expect(soon['title'], 'pills');
    expect(soon['body'], 'in 20 min');
    expect(soon['quiet'], [22, 0, 8, 0]);
    expect(day['occurrence'], '2026-10-25T20:00');
    expect(day['local'], [2026, 10, 24, 20, 0]);
    expect(day['body'], 'in 1 day');
    expect(soon.containsKey('renag'), isFalse, reason: 'it never Re-nags');
    // None of them among the alarms.
    expect([
      for (final a in arm['alarms'] as List<Object?>)
        (a as Map<Object?, Object?>)['id'],
    ], everyElement(isNot(startsWith('headsUp:'))));
    final labels = arm['labels'] as Map<Object?, Object?>;
    expect(labels['headsUpChannel'], 'Heads-ups');
  });

  testWidgets('a Done and a snooze tapped on the lock screen reach the log '
      'and are acknowledged', (tester) async {
    final pills = routines.create('pills', daily([at(8), at(20)]));
    final dentist = routines.create(
      'dentist',
      Schedule(start: today, times: [at(15)]),
    );
    final tapped = DateTime.utc(2026, 10, 24, 6, 5);
    pending.addAll([
      {
        'seq': 4,
        'kind': 'done',
        'routine': pills.id,
        'occurrence': '2026-10-24T20:00',
        'at': tapped.millisecondsSinceEpoch,
        'until': 0,
        'line': '',
      },
      {
        'seq': 5,
        'kind': 'snooze',
        'routine': dentist.id,
        'occurrence': '2026-10-24T15:00',
        'at': tapped.millisecondsSinceEpoch,
        'until': DateTime(2026, 10, 24, 15, 10).millisecondsSinceEpoch,
        'line': '',
      },
    ]);
    await start(tester);

    final evening = Occurrence(today, at(20));
    expect(routines.byId(pills.id)?.doneAt(evening), tapped);
    expect(named('ack').last.arguments, 5);
    expect(pending, isEmpty);
    final arm = named('arm').last.arguments as Map<Object?, Object?>;
    final ids = [
      for (final a in arm['alarms'] as List<Object?>)
        (a as Map<Object?, Object?>)['id'],
    ];
    expect(ids, contains('snooze:${dentist.id}@2026-10-24T15:00'));
  });

  testWidgets('Skip and Tomorrow tapped on the lock screen reach the log '
      '(#269)', (tester) async {
    final pills = routines.create('pills', daily([at(8), at(20)]));
    final tapped = DateTime.utc(2026, 10, 24, 6, 5);
    pending.addAll([
      for (final (seq, kind, occurrence) in [
        (1, 'skip', '2026-10-24T08:00'),
        (2, 'tomorrow', '2026-10-24T20:00'),
      ])
        {
          'seq': seq,
          'kind': kind,
          'routine': pills.id,
          'occurrence': occurrence,
          'at': tapped.millisecondsSinceEpoch,
          'until': 0,
          'line': '',
        },
    ]);
    await start(tester);

    final routine = routines.byId(pills.id)!;
    expect(routine.skippedAt(Occurrence(today, at(8))), tapped);
    expect(routine.skippedAt(Occurrence(today, at(20))), tapped);
    expect(routine.tomorrow, contains('2026-10-24T20:00'));
    expect(named('ack').last.arguments, 2);
  });

  testWidgets('a tap while the app runs arrives through "actions"', (
    tester,
  ) async {
    final pills = routines.create('pills', daily([at(20)]));
    await start(tester);
    expect(tester.widget<Checkbox>(find.byType(Checkbox).first).value, isFalse);

    pending.add({
      'seq': 1,
      'kind': 'done',
      'routine': pills.id,
      'occurrence': '2026-10-24T20:00',
      'at': now.toUtc().millisecondsSinceEpoch,
      'until': 0,
      'line': '',
    });
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(const MethodCall('actions')),
          (_) {},
        );
    await tester.pumpAndSettle();

    expect(tester.widget<Checkbox>(find.byType(Checkbox).first).value, isTrue);
    expect(named('ack').last.arguments, 1);
  });

  testWidgets('nothing rings as a full-screen alarm on the iPhone', (
    tester,
  ) async {
    await start(tester);
    expect(await alarms.ringing(), isNull);
    expect(alarms.steps, isNot(contains(AlarmPermission.fullScreen)));
    expect(alarms.steps, isNot(contains(AlarmPermission.exactAlarms)));
  });
}
