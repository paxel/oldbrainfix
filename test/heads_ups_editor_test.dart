import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/capture_choices.dart';
import 'package:oldbrainfix/src/look.dart';
import 'package:oldbrainfix/src/ring_sounds.dart';
import 'package:oldbrainfix/src/routine_editor_screen.dart';
import 'package:oldbrainfix/src/session_form_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';

Map<String, Object?> wire(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

/// An `.m4a` as far as the core looks: `ftyp` at byte 4 (obf-1258); [n]
/// tells two apart.
Uint8List m4a([int n = 1]) => Uint8List.fromList([
  0, 0, 0, 0x18, //
  ...'ftypM4A '.codeUnits,
  ...List.filled(16, n),
]);

/// The Heads-ups in the Routine editor (obf-1046): listed under the
/// schedule, the earliest warning first, removed by their ✕, added from
/// a menu at the finger, whole days only for an all-day schedule, saved
/// by Save and by leaving, and set by a Member who may change nothing
/// else. Below them the Ring (obf-1256): the sound every Device rings the
/// Routine with, and Listen.
void main() {
  late Store store;
  late Routines routines;
  late FakeAlarms alarms;
  // 09:00 on Saturday, 24 October 2026, on the test machine's clock.
  var now = DateTime(2026, 10, 24, 9);

  setUp(() {
    now = DateTime(2026, 10, 24, 9);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    routines = Routines(store);
    alarms = FakeAlarms();
  });
  tearDown(() => store.close());

  ClockTime at(int hour, [int minute = 0]) => ClockTime(hour, minute);

  Schedule daily(List<ClockTime> times) => Schedule(
    start: Day(2026, 10, 1),
    times: times,
    rule: Recurrence.parse('FREQ=DAILY'),
  );

  final panel = find.byKey(const ValueKey('headsUps'));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Opens the editor [screen] over the Agenda of [on].
  Future<void> open(
    WidgetTester tester,
    Store on,
    Widget Function(Notes notes, Places places) screen,
  ) async {
    await tester.pumpWidget(OldBrainFixApp(store: on, alarms: alarms));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(AgendaScreen));
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<bool>(builder: (_) => screen(Notes(on), Places(on))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(RoutineEditorScreen), findsOneWidget);
  }

  Future<void> edit(WidgetTester tester, Routine routine, {Store? on}) => open(
    tester,
    on ?? store,
    (notes, places) => RoutineEditorScreen(
      notes: notes,
      places: places,
      routineId: routine.id,
    ),
  );

  /// Scrolls the editor's lazy page until the Heads-ups are built and
  /// on screen.
  Future<void> showPanel(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      panel,
      200,
      scrollable: find
          .descendant(
            of: find.byType(RoutineEditorScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  /// The Heads-ups listed, in their order, in minutes.
  List<int> listed(WidgetTester tester) => [
    for (final chip in tester.widgetList<InputChip>(
      find.descendant(of: panel, matching: find.byType(InputChip)),
    ))
      int.parse((chip.key! as ValueKey<String>).value.split('-').last),
  ];

  /// The Heads-ups Add heads-up offers, in their order, in minutes,
  /// before Custom… at the end (obf-1087); its menu closes again.
  Future<List<int>> offered(WidgetTester tester) async {
    await showPanel(tester);
    await tap(tester, find.byKey(const ValueKey('addHeadsUp')));
    final items = tester
        .widgetList<PopupMenuItem<int>>(find.byType(PopupMenuItem<int>))
        .toList();
    expect(items.last.key, const ValueKey('addHeadsUp-custom'));
    expect(find.text('Custom…'), findsOneWidget);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    return [for (final item in items.take(items.length - 1)) item.value!];
  }

  /// Opens Custom…'s dialog from Add heads-up.
  Future<void> openCustom(WidgetTester tester) async {
    await showPanel(tester);
    await tap(tester, find.byKey(const ValueKey('addHeadsUp')));
    await tap(tester, find.byKey(const ValueKey('addHeadsUp-custom')));
    expect(find.text('Custom heads-up'), findsOneWidget);
  }

  final customAdd = find.byKey(const ValueKey('customHeadsUp-add'));

  bool addEnabled(WidgetTester tester) =>
      tester.widget<TextButton>(customAdd).onPressed != null;

  /// Types [count] in Custom…'s dialog and picks [unit] when given.
  Future<void> type(WidgetTester tester, String count, [String? unit]) async {
    await tester.enterText(
      find.byKey(const ValueKey('customHeadsUp-count')),
      count,
    );
    await tester.pumpAndSettle();
    if (unit != null) {
      await tap(tester, find.byKey(ValueKey('customHeadsUp-$unit')));
    }
  }

  /// Adds a custom Heads-up of [count] [unit]s.
  Future<void> addCustom(WidgetTester tester, String count, String unit) async {
    await openCustom(tester);
    await type(tester, count, unit);
    await tap(tester, customAdd);
  }

  Future<void> add(WidgetTester tester, int minutes) async {
    await showPanel(tester);
    await tap(tester, find.byKey(const ValueKey('addHeadsUp')));
    await tap(tester, find.byKey(ValueKey('addHeadsUp-$minutes')));
  }

  Future<void> remove(WidgetTester tester, int minutes) => tap(
    tester,
    find.descendant(
      of: find.byKey(ValueKey('headsUp-$minutes')),
      matching: find.byTooltip('Remove heads-up'),
    ),
  );

  testWidgets('lists the Heads-ups earliest first, removes and adds them, '
      'and Save writes them', (tester) async {
    final pills = routines.create('pills', daily([at(20)]));
    routines.setHeadsUps(pills.id, [20, 1440]);
    await edit(tester, pills);
    await showPanel(tester);
    expect(find.text('Heads-ups'), findsOneWidget);
    expect(listed(tester), [1440, 20]);
    expect(find.text('1 day before'), findsOneWidget);
    expect(find.text('20 min before'), findsOneWidget);
    // The timed choices, without the one set already.
    expect(await offered(tester), [5, 10, 15, 30, 60, 120, 2880, 10080]);

    await remove(tester, 20);
    await add(tester, 60);
    expect(listed(tester), [1440, 60]);
    expect(find.text('1 h before'), findsOneWidget);
    expect(routines.headsUps(pills.id), [20, 1440], reason: 'until Save');

    await tap(tester, find.text('Save'));
    expect(routines.headsUps(pills.id), [60, 1440]);
  });

  testWidgets('an all-day schedule offers and keeps whole days only', (
    tester,
  ) async {
    final bins = routines.create('bins', daily(const []));
    routines.setHeadsUps(bins.id, [30, 1440]);
    await edit(tester, bins);
    await showPanel(tester);
    expect(listed(tester), [1440]);
    expect(await offered(tester), [2880, 4320, 10080]);

    await add(tester, 4320);
    expect(find.text('3 days before'), findsOneWidget);
    expect(listed(tester), [4320, 1440]);
    await tap(tester, find.text('Save'));
    expect(routines.headsUps(bins.id), [1440, 4320]);
  });

  testWidgets('leaving with only a Heads-up changed saves it (#275)', (
    tester,
  ) async {
    final pills = routines.create('pills', daily([at(20)]));
    await edit(tester, pills);
    await add(tester, 15);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(RoutineEditorScreen), findsNothing);
    expect(routines.headsUps(pills.id), [15]);
  });

  testWidgets('a new Routine gets its Heads-ups once it is made', (
    tester,
  ) async {
    await open(
      tester,
      store,
      (notes, places) => RoutineEditorScreen(notes: notes, places: places),
    );
    await tester.enterText(find.byType(TextField).first, 'water');
    await tester.pumpAndSettle();
    // Every day, all day, as a new Routine starts.
    await add(tester, 1440);
    await tap(tester, find.text('Save'));
    final water = routines.all().singleWhere(
      (r) => routines.note(r)?.text == 'water',
    );
    expect(routines.headsUps(water.id), [1440]);
  });

  testWidgets('Custom… adds a number of minutes, hours, days or weeks, '
      'shown in the list and removed by its ✕ (obf-1087)', (tester) async {
    final pills = routines.create('pills', daily([at(20)]));
    await edit(tester, pills);
    await openCustom(tester);
    expect(
      [
        for (final unit in HeadsUpUnit.values)
          find.byKey(ValueKey('customHeadsUp-${unit.name}')),
      ].every((f) => f.evaluate().length == 1),
      isTrue,
    );
    await type(tester, '45', 'minutes');
    await tap(tester, customAdd);
    expect(find.text('Custom heads-up'), findsNothing);
    expect(listed(tester), [45]);
    expect(find.text('45 min before'), findsOneWidget);

    await addCustom(tester, '3', 'hours');
    expect(listed(tester), [180, 45]);
    expect(find.text('3 h before'), findsOneWidget);
    await remove(tester, 180);
    expect(listed(tester), [45]);

    await tap(tester, find.text('Save'));
    expect(routines.headsUps(pills.id), [45]);
  });

  testWidgets('a custom Heads-up already set shows, and its ✕ removes it', (
    tester,
  ) async {
    final pills = routines.create('pills', daily([at(20)]));
    routines.setHeadsUps(pills.id, [45, 7200]);
    await edit(tester, pills);
    await showPanel(tester);
    expect(listed(tester), [7200, 45]);
    expect(find.text('5 days before'), findsOneWidget);
    expect(find.text('45 min before'), findsOneWidget);
    await remove(tester, 45);
    await tap(tester, find.text('Save'));
    expect(routines.headsUps(pills.id), [7200]);
  });

  testWidgets('Custom… adds only from 1 to the most its unit takes, and '
      'Cancel adds nothing', (tester) async {
    final pills = routines.create('pills', daily([at(20)]));
    await edit(tester, pills);
    await openCustom(tester);
    expect(addEnabled(tester), isFalse, reason: 'nothing typed');
    expect(find.text('From 1 to 43200.'), findsOneWidget);
    await type(tester, '0');
    expect(addEnabled(tester), isFalse);
    await type(tester, '43200');
    expect(addEnabled(tester), isTrue);
    await type(tester, '721', 'hours');
    expect(find.text('From 1 to 720.'), findsOneWidget);
    expect(addEnabled(tester), isFalse);
    await type(tester, '5', 'weeks');
    expect(addEnabled(tester), isFalse);
    await type(tester, '4');
    expect(addEnabled(tester), isTrue);
    await tap(tester, find.text('Cancel'));
    expect(find.text('Custom heads-up'), findsNothing);
    expect(listed(tester), isEmpty);
  });

  testWidgets('an all-day schedule takes a custom Heads-up in days and '
      'weeks only', (tester) async {
    final bins = routines.create('bins', daily(const []));
    await edit(tester, bins);
    await openCustom(tester);
    expect(find.byKey(const ValueKey('customHeadsUp-minutes')), findsNothing);
    expect(find.byKey(const ValueKey('customHeadsUp-hours')), findsNothing);
    expect(find.text('From 1 to 30.'), findsOneWidget, reason: 'days first');
    await type(tester, '2', 'weeks');
    await tap(tester, customAdd);
    expect(listed(tester), [20160]);
    expect(find.text('2 weeks before'), findsOneWidget);
    await tap(tester, find.text('Save'));
    expect(routines.headsUps(bins.id), [20160]);
  });

  testWidgets('with every choice set, Add heads-up still offers Custom…, '
      'and a custom one already set is not set twice', (tester) async {
    final bins = routines.create('bins', daily(const []));
    routines.setHeadsUps(bins.id, HeadsUpKeys.allDayChoices);
    await edit(tester, bins);
    expect(await offered(tester), isEmpty);
    await addCustom(tester, '2', 'days');
    expect(listed(tester), [10080, 4320, 2880, 1440]);
    await tap(tester, find.text('Save'));
    expect(routines.headsUps(bins.id), HeadsUpKeys.allDayChoices);
  });

  final ring = find.byKey(const ValueKey('ring'));
  final listen = find.byKey(const ValueKey('ringListen'));

  /// Scrolls to the folded Ring and opens it.
  Future<void> openRing(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      ring,
      200,
      scrollable: find
          .descendant(
            of: find.byType(RoutineEditorScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tap(
      tester,
      find.descendant(of: ring, matching: find.byType(ListTile)).first,
    );
  }

  Future<void> pick(WidgetTester tester, String name) =>
      tap(tester, find.byKey(ValueKey('ringSound-$name')));

  group('the Ring (obf-1256)', () {
    testWidgets('stands after the Heads-ups, folded, with '
        "This Device's sound until one is picked, and in Advanced its "
        'Re-nag and Escalation (obf-1257)', (tester) async {
      final pills = routines.create('pills', daily([at(20)]));
      await edit(tester, pills);
      await openRing(tester);
      expect(find.text('Ring'), findsOneWidget);
      // The Heads-ups' panel keeps the gap under it.
      expect(
        tester.getTopLeft(ring).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(panel).dy),
      );
      // Re-nag and Escalation lie inside it, after Listen, and nowhere
      // else.
      for (final part in ['renag', 'escalation']) {
        final inRing = find.descendant(
          of: ring,
          matching: find.byKey(ValueKey(part)),
        );
        expect(inRing, findsOneWidget, reason: part);
        expect(find.byKey(ValueKey(part)), findsOneWidget, reason: part);
        expect(
          tester.getTopLeft(inRing).dy,
          greaterThan(tester.getBottomLeft(listen).dy),
          reason: part,
        );
      }
      expect(
        find.textContaining('an iPhone keeps its own sound for now'),
        findsOneWidget,
      );
      expect(find.text('Sound'), findsOneWidget);
      for (final label in [
        'Chime',
        'Bell',
        'Marimba',
        'Pulse',
        'Rising beeps',
        'Urgent',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // The subtitle and the first choice.
      expect(find.text("This Device's sound"), findsNWidgets(2));
    });

    testWidgets('in Simple shows the sound alone and keeps the Re-nag and '
        'Escalation set, which still ring (obf-1257)', (tester) async {
      store.advanced = false;
      final pills = routines.create('pills', daily([at(20)]));
      routines.setRenag(pills.id, const Duration(minutes: 5));
      routines.setEscalation(pills.id, 2);
      await edit(tester, routines.byId(pills.id)!);
      await openRing(tester);
      expect(find.byKey(const ValueKey('ringSound')), findsOneWidget);
      expect(find.byKey(const ValueKey('renag')), findsNothing);
      expect(find.byKey(const ValueKey('escalation')), findsNothing);
      await pick(tester, 'bell');
      await tap(tester, find.text('Save'));
      final saved = routines.byId(pills.id);
      expect(saved?.sound, 'bell');
      expect(saved?.renag, const Duration(minutes: 5));
      expect(saved?.escalation, 2);
      final ofPills = [
        for (final a in alarms.armed)
          if (a.alarm.routineId == pills.id) a.alarm,
      ];
      expect(ofPills, isNotEmpty);
      expect(
        ofPills.map((a) => (a.renag, a.escalation)),
        everyElement((const Duration(minutes: 5), 2)),
      );
    });

    testWidgets('its Re-nag and Escalation are saved by Save in Advanced '
        '(obf-1257)', (tester) async {
      final pills = routines.create('pills', daily([at(20)]));
      await edit(tester, pills);
      await openRing(tester);
      await tap(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('renagThis')),
          matching: find.text('15 min'),
        ),
      );
      await tap(tester, find.byKey(const ValueKey('escalationOn')));
      await tap(tester, find.text('Save'));
      final saved = routines.byId(pills.id);
      expect(saved?.renag, const Duration(minutes: 15));
      expect(saved?.escalation, defaultEscalation);
    });

    testWidgets('Bell picked is saved by Save, and shows when it opens '
        'again', (tester) async {
      final pills = routines.create('pills', daily([at(20)]));
      await edit(tester, pills);
      await openRing(tester);
      await pick(tester, 'bell');
      expect(routines.byId(pills.id)?.sound, isNull, reason: 'until Save');
      await tap(tester, find.text('Save'));
      expect(routines.byId(pills.id)?.sound, 'bell');
      // Armed at once with it.
      final ofPills = [
        for (final a in alarms.armed)
          if (a.alarm.routineId == pills.id) a.alarm.sound,
      ];
      expect(ofPills, isNotEmpty);
      expect(ofPills, everyElement('shipped:bell'));

      await edit(tester, routines.byId(pills.id)!);
      await openRing(tester);
      // The subtitle and the chip.
      expect(find.text('Bell'), findsNWidgets(2));
    });

    testWidgets("This Device's sound saves none", (tester) async {
      final pills = routines.create('pills', daily([at(20)]));
      routines.setSound(pills.id, 'urgent');
      await edit(tester, pills);
      await openRing(tester);
      await pick(tester, 'device');
      await tap(tester, find.text('Save'));
      expect(routines.byId(pills.id)?.sound, isNull);
      // Armed again with the Device's own, the app's chime here.
      final ofPills = [
        for (final a in alarms.armed)
          if (a.alarm.routineId == pills.id) a.alarm.sound,
      ];
      expect(ofPills, isNotEmpty);
      expect(ofPills, everyElement(isNull));
    });

    testWidgets('shows in the advanced editor too', (tester) async {
      final pills = routines.create('pills', daily([at(20)]));
      await edit(tester, pills);
      await tap(tester, find.text('Advanced'));
      expect(find.text('Repeat rule (RRULE)'), findsOneWidget);
      await openRing(tester);
      await pick(tester, 'marimba');
      await tap(tester, find.text('Save'));
      expect(routines.byId(pills.id)?.sound, 'marimba');
    });

    testWidgets('Listen plays the sound chosen, by its name', (tester) async {
      final pills = routines.create('pills', daily([at(20)]));
      await edit(tester, pills);
      await openRing(tester);
      await tap(tester, listen);
      await pick(tester, 'bell');
      await tap(tester, listen);
      expect(alarms.previewed, [null, 'bell']);
      expect(find.text('Listen'), findsOneWidget);
    });

    testWidgets('no Listen where the platform plays no sound', (tester) async {
      alarms.previewsSound = false;
      final pills = routines.create('pills', daily([at(20)]));
      await edit(tester, pills);
      await openRing(tester);
      expect(find.byKey(const ValueKey('ringSound')), findsOneWidget);
      expect(listen, findsNothing);
    });

    testWidgets('a new Routine rings with the sound picked once it is '
        'made', (tester) async {
      await open(
        tester,
        store,
        (notes, places) => RoutineEditorScreen(notes: notes, places: places),
      );
      await tester.enterText(find.byType(TextField).first, 'water plants');
      await tester.pumpAndSettle();
      await openRing(tester);
      await pick(tester, 'pulse');
      await tap(tester, find.text('Save'));
      final made = routines.all().singleWhere(
        (r) => routines.note(r)?.text == 'water plants',
      );
      expect(made.sound, 'pulse');
    });

    testWidgets('a sound a newer version named is kept by Save', (
      tester,
    ) async {
      final pills = routines.create('pills', daily([at(20)]));
      routines.setSound(pills.id, 'bell');
      store.append(pills.id, RoutineKeys.sound, 'cowbell');
      await edit(tester, routines.byId(pills.id)!);
      await openRing(tester);
      expect(find.byKey(const ValueKey('ringNewer')), findsOneWidget);
      // The subtitle: it rings with the Device's own here.
      expect(find.text("This Device's sound"), findsOneWidget);
      await tap(tester, find.text('Save'));
      expect(
        [
          for (final e in store.history(pills.id))
            if (e.field == RoutineKeys.sound) e.value,
        ].last,
        'cowbell',
      );
    });

    testWidgets('a Ring a newer version saved says so in place of the '
        'choice and is kept by Save', (tester) async {
      final pills = routines.create('pills', daily([at(20)]));
      store.append(pills.id, RoutineKeys.ringVersion, '2');
      await edit(tester, routines.byId(pills.id)!);
      await openRing(tester);
      expect(
        find.text(
          'Saved by a newer version of Old Brain Fix. Update the app to '
          'change it.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('ringSound')), findsNothing);
      // Its Re-nag and Escalation show, and take no change (obf-1257).
      expect(find.byKey(const ValueKey('renag')), findsOneWidget);
      expect(find.byKey(const ValueKey('renagThis')), findsNothing);
      expect(find.byKey(const ValueKey('escalationOn')), findsNothing);
      await tap(tester, listen);
      expect(alarms.previewed, [null], reason: "it rings the Device's own");
      await tap(tester, find.text('Save'));
      final after = routines.byId(pills.id);
      expect(after?.ringNewer, isTrue);
      expect(
        [
          for (final e in store.history(pills.id))
            if (e.field == RoutineKeys.ringVersion ||
                e.field == RoutineKeys.sound)
              e.value,
        ],
        ['2'],
      );
    });

    testWidgets("a capture's schedule carries the sound picked, and the "
        'Routine made with the Note rings with it', (tester) async {
      await tester.pumpWidget(OldBrainFixApp(store: store, alarms: alarms));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(AgendaScreen));
      final picked = Navigator.of(context).push(
        MaterialPageRoute<ScheduleChoice>(
          builder: (_) => RoutineEditorScreen(
            notes: Notes(store),
            places: Places(store),
            capture: (text: 'water plants', place: null),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await openRing(tester);
      await pick(tester, 'rising');
      await tap(tester, find.text('Save'));
      final choice = await picked;
      expect(choice?.sound, 'rising');

      final note = Notes(store).capture('water plants');
      final id = choice?.spawnFrom(store, note.id);
      expect(routines.byId(id ?? '')?.sound, 'rising');
    });

    testWidgets('reads in German', (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('de')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      final pills = routines.create('pills', daily([at(20)]));
      routines.setSound(pills.id, 'rising');
      await edit(tester, pills);
      await openRing(tester);
      expect(find.text('Klingeln'), findsOneWidget);
      expect(find.text('Ton'), findsOneWidget);
      expect(find.text('Ton dieses Geräts'), findsOneWidget);
      // The subtitle and the chip.
      expect(find.text('Steigende Töne'), findsNWidgets(2));
      expect(find.text('Anhören'), findsOneWidget);
    });
  });

  group("a sound of one's own (obf-1258)", () {
    final ownChip = find.byKey(const ValueKey('ringSound-own'));
    final pickFile = find.byKey(const ValueKey('ringOwnPick'));
    final record = find.byKey(const ValueKey('ringOwnRecord'));
    final stop = find.byKey(const ValueKey('ringOwnStop'));
    final refused = find.byKey(const ValueKey('ringOwnRefused'));

    bool chosen(WidgetTester tester, String value) =>
        tester
            .widget<ChoiceChips<String>>(
              find.byKey(const ValueKey('ringSound')),
            )
            .value ==
        value;

    bool saves(WidgetTester tester) =>
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Save'))
            .onPressed !=
        null;

    /// The values the Routine's sound was written with, in order.
    List<String?> soundWrites(String id) => [
      for (final e in store.history(id))
        if (e.field == RoutineKeys.sound) e.value,
    ];

    testWidgets('shows by its name and length, chosen, and Save keeps it '
        'as it is', (tester) async {
      final pills = routines.create('pills', daily([at(20)]));
      routines.setOwnSound(pills.id, m4a(), name: 'Pills.m4a', ms: 4200);
      final before = soundWrites(pills.id);
      await edit(tester, routines.byId(pills.id)!);
      await openRing(tester);
      // The subtitle and the choice after the shipped ones.
      expect(find.text('Pills.m4a · 0:04'), findsNWidgets(2));
      expect(ownChip, findsOneWidget);
      expect(chosen(tester, 'own:'), isTrue);
      expect(
        tester.getTopLeft(ownChip).dy,
        greaterThanOrEqualTo(
          tester.getTopLeft(find.byKey(const ValueKey('ringSound-urgent'))).dy,
        ),
      );
      expect(find.text('Own sound'), findsOneWidget);
      // Not in a Shared Area: no line about everyone there.
      expect(find.byKey(const ValueKey('ringOwnShared')), findsNothing);
      await tap(tester, listen);
      expect(alarms.previewedOwn, [m4a()]);
      expect(alarms.previewed, isEmpty);
      await tap(tester, find.text('Save'));
      expect(find.byType(RoutineEditorScreen), findsNothing);
      expect(soundWrites(pills.id), before);
      expect(routines.byId(pills.id)?.ownSound?.name, 'Pills.m4a');
    });

    testWidgets('a long name fits a narrow phone, cut, in English and '
        'German', (tester) async {
      tester.view
        ..physicalSize = const Size(648, 1152)
        ..devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final pills = routines.create('pills', daily([at(20)]));
      routines.setOwnSound(
        pills.id,
        m4a(),
        name: 'Morgendliche Erinnerung an die Tabletten Nummer zwei.m4a',
        ms: 29900,
      );
      for (final language in ['en', 'de']) {
        tester.platformDispatcher.localesTestValue = [Locale(language)];
        await edit(tester, routines.byId(pills.id)!);
        await openRing(tester);
        expect(
          find.text('Morgendliche Erinnerung an die Tablette… · 0:29'),
          findsNWidgets(2),
        );
        await tester.ensureVisible(find.byKey(const ValueKey('ringOwn')));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      }
      tester.platformDispatcher.clearLocalesTestValue();
    });

    testWidgets('a recording shows as such, and a shipped sound picked '
        'over it lets it go', (tester) async {
      final pills = routines.create('pills', daily([at(20)]));
      routines.setOwnSound(pills.id, m4a(), ms: 12000);
      await edit(tester, routines.byId(pills.id)!);
      await openRing(tester);
      expect(find.text('Recording · 0:12'), findsNWidgets(2));
      await pick(tester, 'bell');
      await tap(tester, find.text('Save'));
      final after = routines.byId(pills.id);
      expect(after?.sound, 'bell');
      expect(after?.ownSound, isNull);
    });

    testWidgets('a file picked is chosen, plays with Listen and is stored '
        'by Save', (tester) async {
      alarms.ownPicked = OwnSoundMade(m4a(2), ms: 2500, name: 'Snack.m4a');
      final pills = routines.create('pills', daily([at(20)]));
      routines.setSound(pills.id, 'bell');
      await edit(tester, routines.byId(pills.id)!);
      await openRing(tester);
      expect(ownChip, findsNothing);
      await tap(tester, pickFile);
      expect(alarms.ownPicks, 1);
      expect(find.text('Snack.m4a · 0:02'), findsNWidgets(2));
      expect(chosen(tester, 'own:'), isTrue);
      await tap(tester, listen);
      expect(alarms.previewedOwn, [m4a(2)]);
      await tap(tester, find.text('Save'));
      final after = routines.byId(pills.id);
      final own = after?.ownSound;
      expect(own?.name, 'Snack.m4a');
      expect(own?.ms, 2500);
      expect(after?.sound, '${RoutineKeys.ownSoundPrefix}${own?.hash}');
      expect(store.sound(own?.hash ?? ''), m4a(2));
    });

    testWidgets('a file too long or without a sound is refused with the '
        'reason, and the choice stays', (tester) async {
      final pills = routines.create('pills', daily([at(20)]));
      routines.setSound(pills.id, 'marimba');
      await edit(tester, routines.byId(pills.id)!);
      await openRing(tester);
      alarms.ownPicked = const OwnSoundTooLong(42400);
      await tap(tester, pickFile);
      expect(
        find.text(
          'This sound lasts 0:42. A sound of your own must be under 30 '
          'seconds.',
        ),
        findsOneWidget,
      );
      alarms.ownPicked = const OwnSoundNoSound();
      await tap(tester, pickFile);
      expect(
        find.text('This file holds no sound Old Brain Fix can play.'),
        findsOneWidget,
      );
      expect(refused, findsOneWidget);
      expect(ownChip, findsNothing);
      expect(chosen(tester, 'marimba'), isTrue);
      // Picking again clears the reason; the picker left without a file
      // says nothing.
      alarms.ownPicked = null;
      await tap(tester, pickFile);
      expect(refused, findsNothing);
      await tap(tester, find.text('Save'));
      expect(routines.byId(pills.id)?.sound, 'marimba');
    });

    testWidgets('Record runs up to 0:30 with Stop, Save waits for it, and '
        'the recording is stored', (tester) async {
      alarms.ownRecorded = OwnSoundMade(m4a(3), ms: 3100);
      final pills = routines.create('pills', daily([at(20)]));
      await edit(tester, pills);
      await openRing(tester);
      await tap(tester, record);
      expect(alarms.recording, isTrue);
      expect(find.text('0:00 / 0:30'), findsOneWidget);
      expect(pickFile, findsNothing);
      expect(saves(tester), isFalse);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('0:03 / 0:30'), findsOneWidget);
      await tap(tester, stop);
      expect(alarms.recording, isFalse);
      expect(find.text('Recording · 0:03'), findsNWidgets(2));
      expect(saves(tester), isTrue);
      await tap(tester, find.text('Save'));
      final own = routines.byId(pills.id)?.ownSound;
      expect(own?.name, isNull);
      expect(own?.ms, 3100);
    });

    testWidgets('a recording stops by itself at 29.5 seconds', (tester) async {
      alarms.ownRecorded = OwnSoundMade(m4a(), ms: 29500);
      final pills = routines.create('pills', daily([at(20)]));
      await edit(tester, pills);
      await openRing(tester);
      await tap(tester, record);
      await tester.pump(const Duration(seconds: 29));
      expect(find.text('0:29 / 0:30'), findsOneWidget);
      expect(alarms.recording, isTrue);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(alarms.recording, isFalse);
      expect(find.text('Recording · 0:29'), findsNWidgets(2));
    });

    testWidgets('Record without the microphone says so, and a page left '
        'while recording keeps nothing', (tester) async {
      alarms.recordStarts = false;
      final pills = routines.create('pills', daily([at(20)]));
      await edit(tester, pills);
      await openRing(tester);
      await tap(tester, record);
      expect(find.text('No microphone to record with.'), findsOneWidget);
      expect(stop, findsNothing);

      alarms.recordStarts = true;
      await tap(tester, record);
      expect(alarms.recording, isTrue);
      await tester.pumpWidget(const SizedBox());
      expect(alarms.ownDrops, 1);
      expect(alarms.recording, isFalse);
      expect(routines.byId(pills.id)?.sound, isNull);
    });

    testWidgets("a sound of one's own whose bytes are not here plays the "
        'chime it rings with then', (tester) async {
      final pills = routines.create('pills', daily([at(20)]));
      final hash = 'a' * 64;
      store.append(pills.id, RoutineKeys.soundFile(hash), '{"ms":5000}');
      store.append(pills.id, RoutineKeys.sound, 'own:$hash');
      await edit(tester, routines.byId(pills.id)!);
      await openRing(tester);
      expect(find.text('Recording · 0:05'), findsNWidgets(2));
      await tap(tester, listen);
      expect(alarms.previewed, ['chime']);
      expect(alarms.previewedOwn, isEmpty);
    });

    testWidgets('the iPhone offers neither Pick a file… nor Record, and '
        'says it rings with its own notification sound', (tester) async {
      alarms
        ..ownSounds = false
        ..previewsSound = false;
      final pills = routines.create('pills', daily([at(20)]));
      routines.setOwnSound(pills.id, m4a(), name: 'Pills.m4a', ms: 4000);
      await edit(tester, routines.byId(pills.id)!);
      await openRing(tester);
      expect(find.text('Pills.m4a · 0:04'), findsNWidgets(2));
      expect(pickFile, findsNothing);
      expect(record, findsNothing);
      expect(find.text('Own sound'), findsNothing);
      expect(
        find.text('This iPhone still rings with its own notification sound.'),
        findsOneWidget,
      );
      await pick(tester, 'pulse');
      expect(find.byKey(const ValueKey('ringOwnIphone')), findsNothing);
    });

    testWidgets("a capture's schedule carries the sound made, and the "
        'Routine made with the Note rings with it', (tester) async {
      alarms.ownPicked = OwnSoundMade(m4a(4), ms: 1500, name: 'Tea.m4a');
      await tester.pumpWidget(OldBrainFixApp(store: store, alarms: alarms));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(AgendaScreen));
      final picked = Navigator.of(context).push(
        MaterialPageRoute<ScheduleChoice>(
          builder: (_) => RoutineEditorScreen(
            notes: Notes(store),
            places: Places(store),
            capture: (text: 'tea', place: null),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await openRing(tester);
      await tap(tester, pickFile);
      await tap(tester, find.text('Save'));
      final choice = await picked;
      expect(choice?.sound, isNull);
      expect(choice?.ownSound?.name, 'Tea.m4a');

      // As a Session's form writes it, in one batch.
      final note = Notes(store).capture('tea');
      final id = store.batch(() => choice?.spawnFrom(store, note.id));
      final own = routines.byId(id ?? '')?.ownSound;
      expect(own?.name, 'Tea.m4a');
      expect(own?.ms, 1500);
      expect(store.sound(own?.hash ?? ''), m4a(4));
    });

    testWidgets("a Session's form keeps the sound made in its schedule", (
      tester,
    ) async {
      alarms.ownPicked = OwnSoundMade(m4a(5), ms: 2000, name: 'Gym.m4a');
      final pushUps = Notes(store).capture('Push-ups').id;
      Tallies(store).addField(pushUps, name: 'Done', unit: 'times');
      await tester.pumpWidget(OldBrainFixApp(store: store, alarms: alarms));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(AgendaScreen));
      unawaited(
        Navigator.of(context).push(
          MaterialPageRoute<String>(
            builder: (_) =>
                SessionFormScreen(notes: Notes(store), places: Places(store)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'gym');
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const ValueKey('session-form-schedule')));
      await openRing(tester);
      await tap(tester, pickFile);
      await tap(tester, find.text('Save'));
      await tester.pumpAndSettle();
      // The schedule's editor opened again holds it.
      await tap(tester, find.byKey(const ValueKey('session-form-schedule')));
      await openRing(tester);
      expect(find.text('Gym.m4a · 0:02'), findsNWidgets(2));
      await tap(tester, find.text('Save'));
      // The Session made rings with it.
      await tap(tester, find.byKey(ValueKey('session-pool-$pushUps')));
      await tap(tester, find.byKey(const ValueKey('session-form-save')));
      final own = Sessions(store).all().single.routine.ownSound;
      expect(own?.name, 'Gym.m4a');
      expect(own?.ms, 2000);
      expect(store.sound(own?.hash ?? ''), m4a(5));
    });
  });

  group('in a Shared Area', () {
    late Store ben;
    late Routine shared;

    setUp(() {
      store
        ..applyProfileDefaults(name: 'Desk')
        ..renameOwnProfile('Ann');
      ben = Store.inMemory(clock: () => now)
        ..starterSetOffered = true
        ..alarmSetupDone = true
        ..applyProfileDefaults(name: 'Pixel')
        ..renameOwnProfile('Ben');
      final house = Places(store).addArea('Household');
      final note = Notes(store).capture('Bins out', place: house.id);
      shared = routines.spawn(note.id, daily([at(19)]));
      routines.setHeadsUps(shared.id, [60]);
      // Ann's Routine rings with the Bell (obf-1256).
      routines.setSound(shared.id, 'bell');
      final area = store.share(house.id);
      // Ann's computer invites Ben's phone as a Member.
      final done = answerSync(
        store,
        wire(
          syncRequest(
            ben,
            store.versionVector(),
            name: 'Phone',
            hostDevice: store.deviceId,
            invited: true,
          ),
        ),
        name: 'Desk',
        inviting: Invite(area, role: AreaRole.member),
      )!;
      applyAnswer(ben, wire(done.answer), shared: true);
    });
    tearDown(() => ben.close());

    testWidgets('a Member sets their own Heads-ups and Save writes nothing '
        'else', (tester) async {
      final theirs = Routines(ben);
      expect(ben.mayChangeRoutine(shared.id), isFalse);
      expect(
        theirs.headsUps(shared.id),
        isEmpty,
        reason: "Ann's Heads-ups are hers",
      );
      await edit(tester, shared, on: ben);
      expect(
        find.text('Only a Manager of this Area can change this.'),
        findsOne,
      );
      // The schedule is shown, not changed: a tap where its Once shows
      // goes nowhere, as the locked schedule takes no touch.
      final once = find.text('Once');
      await tester.ensureVisible(once);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(once));
      await tester.pumpAndSettle();
      expect(find.text('Starts'), findsOneWidget);

      await add(tester, 30);
      expect(listed(tester), [30]);
      await tap(tester, find.text('Save'));
      expect(find.byType(RoutineEditorScreen), findsNothing);
      expect(theirs.headsUps(shared.id), [30]);
      expect(theirs.byId(shared.id)?.schedule.times, [at(19)]);
      expect(routines.headsUps(shared.id), [60]);
    });

    testWidgets('a Member sees the Ring and listens to it, but cannot '
        'change it (obf-1256)', (tester) async {
      final theirs = Routines(ben);
      expect(theirs.byId(shared.id)?.sound, 'bell');

      await edit(tester, theirs.byId(shared.id)!, on: ben);
      await openRing(tester);
      final chips = tester.widget<ChoiceChips<String>>(
        find.byKey(const ValueKey('ringSound')),
      );
      expect(chips.onChanged, isNull);
      expect(chips.value, 'bell');
      await tap(tester, find.byKey(const ValueKey('ringSound-urgent')));
      // Nor its Re-nag or Escalation (obf-1257).
      await tap(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('renagThis')),
          matching: find.text('5 min'),
        ),
      );
      await tap(tester, find.byKey(const ValueKey('escalationOn')));
      await tap(tester, listen);
      expect(alarms.previewed, ['bell']);
      await tap(tester, find.text('Save'));
      expect(find.byType(RoutineEditorScreen), findsNothing);
      expect(theirs.byId(shared.id)?.sound, 'bell');
      expect(theirs.byId(shared.id)?.renag, isNull);
      expect(theirs.byId(shared.id)?.escalation, isNull);
    });
    testWidgets("under a sound of one's own, everyone there hears it; a "
        'Member sees it without Pick a file… or Record (obf-1258)', (
      tester,
    ) async {
      routines.setOwnSound(shared.id, m4a(), name: 'Bins.m4a', ms: 6000);
      final done = answerSync(
        store,
        wire(
          syncRequest(
            ben,
            store.versionVector(),
            name: 'Phone',
            hostDevice: store.deviceId,
          ),
        ),
        name: 'Desk',
      )!;
      applyAnswer(ben, wire(done.answer), shared: true);

      await edit(tester, routines.byId(shared.id)!);
      await openRing(tester);
      const line =
          'Everyone in this Shared Area hears this sound, and it syncs to '
          'their Devices.';
      expect(find.text(line), findsOneWidget);
      expect(find.byKey(const ValueKey('ringOwnPick')), findsOneWidget);
      // Not under a shipped sound.
      await tap(tester, find.byKey(const ValueKey('ringSound-bell')));
      expect(find.text(line), findsNothing);

      final theirs = Routines(ben);
      expect(theirs.byId(shared.id)?.ownSound?.name, 'Bins.m4a');
      await tester.pumpWidget(const SizedBox());
      await edit(tester, theirs.byId(shared.id)!, on: ben);
      await openRing(tester);
      expect(find.text('Bins.m4a · 0:06'), findsNWidgets(2));
      expect(find.text(line), findsOneWidget);
      expect(find.byKey(const ValueKey('ringOwn')), findsNothing);
      expect(find.byKey(const ValueKey('ringOwnPick')), findsNothing);
      expect(find.byKey(const ValueKey('ringOwnRecord')), findsNothing);
      await tap(tester, find.text('Save'));
      expect(theirs.byId(shared.id)?.ownSound?.name, 'Bins.m4a');

      // On an iPhone, which rings its own sound, only that is said.
      alarms.ownSounds = false;
      await tester.pumpWidget(const SizedBox());
      await edit(tester, theirs.byId(shared.id)!, on: ben);
      await openRing(tester);
      expect(find.text(line), findsNothing);
      expect(find.byKey(const ValueKey('ringOwnIphone')), findsOneWidget);
    });
  });
}
