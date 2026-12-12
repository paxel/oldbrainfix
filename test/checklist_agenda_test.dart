import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/setting_badges.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'card_menu.dart';
import 'editor_actions.dart';
import 'reveal.dart';
import 'open_settings.dart';

/// Checklists on the Agenda (#143, #208, #219): each without a Routine
/// shows today as a heading with its name and its open Lines indented
/// under it, each with its box, after the Shopping Lists' rows, until
/// every Line is checked; or as its heading alone with the count, or not
/// at all, as the user chooses under "Show on the Agenda" in the ⋮ of its
/// card or its editor's badge.
void main() {
  late Store store;
  late Notes notes;
  late Checklists lists;
  // 09:00 on Saturday, 24 October 2026, on the test machine's clock.
  var now = DateTime(2026, 10, 24, 9);

  setUp(() {
    now = DateTime(2026, 10, 24, 9);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    // Every group of the editor's bar open, as left (obf-1239).
    openEditorGroups(store);
    notes = Notes(store);
    lists = Checklists(store);
  });
  tearDown(() => store.close());

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) await reveal(tester, finder);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
  }

  /// Starts the app and opens every Note's card from the browser.
  Future<void> startAtNotes(WidgetTester tester) async {
    await start(tester);
    await swipeToAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));
  }

  String lineId(String note, String text) =>
      lists.byNote(note)!.lines.firstWhere((l) => l.text == text).id;

  /// "Before the trip" with Passport, Tickets and Charger, Passport
  /// checked, captured at [at].
  String trip([DateTime? at]) {
    now = at ?? DateTime(2026, 10, 20, 18);
    final id = notes.capture('Before the trip\nPassport\nTickets\nCharger').id;
    lists.make(id);
    lists.check(lineId(id, 'Passport'));
    now = DateTime(2026, 10, 24, 9);
    return id;
  }

  /// Every Checklist row on the Agenda, by key.
  Iterable<String> checklistRows() => [
    for (final element
        in find
            .byWidgetPredicate(
              (w) => switch (w.key) {
                ValueKey<String>(:final value) => value.startsWith(
                  'checklist-row-',
                ),
                _ => false,
              },
            )
            .evaluate())
      (element.widget.key! as ValueKey<String>).value,
  ];

  /// Which of the three choices of the ⋮ open shows chosen.
  List<bool> menuChosen() => [
    for (final way in ListOnAgenda.values)
      find
          .descendant(
            of: key('note-show-on-agenda-${way.name}'),
            matching: find.byIcon(Icons.radio_button_checked),
          )
          .evaluate()
          .isNotEmpty,
  ];

  testWidgets('a new Checklist shows today as a heading with its open Lines '
      'indented, each with its box, a Line checked struck for the day; a '
      'tap opens the list', (tester) async {
    final id = trip();
    await start(tester);
    expect(checklistRows(), ['checklist-row-$id']);
    Finder inRow(Finder finder) =>
        find.descendant(of: key('checklist-row-$id'), matching: finder);
    expect(inRow(find.text('Before the trip')), findsOneWidget);
    expect(find.textContaining('of 3 open'), findsNothing);
    expect(inRow(find.text('Passport')), findsNothing, reason: 'open only');
    final tickets = lineId(id, 'Tickets');
    final charger = lineId(id, 'Charger');
    expect(inRow(find.byType(Checkbox)), findsNWidgets(2));
    // Indented: each Line's box starts where the heading's words do.
    expect(
      tester.getTopLeft(key('checklist-check-$tickets')).dx,
      greaterThanOrEqualTo(tester.getTopLeft(find.text('Before the trip')).dx),
    );
    expect(
      tester.getSize(key('checklist-check-$tickets')).height,
      greaterThanOrEqualTo(40),
    );
    await tap(tester, key('checklist-check-$tickets'));
    expect(
      lists.byNote(id)!.lines.firstWhere((l) => l.id == tickets).checked,
      isTrue,
    );
    // Struck for the day where it was (#276); its box unchecks it.
    expect(
      tester.widget<Checkbox>(key('checklist-check-$tickets')).value,
      isTrue,
    );
    expect(inRow(find.text('Passport')), findsNothing, reason: 'days ago');
    await tap(tester, key('checklist-check-$tickets'));
    expect(
      lists.byNote(id)!.lines.firstWhere((l) => l.id == tickets).checked,
      isFalse,
    );
    expect(
      tester.widget<Checkbox>(key('checklist-check-$tickets')).value,
      isFalse,
    );
    expect(key('checklist-check-$charger'), findsOneWidget);
    await tap(tester, key('checklist-line-$charger'));
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    expect(key('checklist'), findsOneWidget);
  });

  testWidgets('a tap on the heading opens the list in a new Line after the '
      'open ones, keyboard up; left unused, it writes nothing (#276)', (
    tester,
  ) async {
    final id = trip();
    final charger = lineId(id, 'Charger');
    final map = lists.add(id, 'Map');
    lists.check(map);
    await start(tester);
    final count = store.allEntries().length;
    await tap(tester, find.text('Before the trip'));
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    final field = tester.widget<TextField>(
      find.descendant(
        of: key('checklist-field-new-1'),
        matching: find.byType(TextField),
      ),
    );
    expect(field.focusNode?.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    double top(String value) => tester.getTopLeft(key(value)).dy;
    expect(
      top('checklist-field-$charger'),
      lessThan(top('checklist-field-new-1')),
    );
    expect(top('checklist-field-new-1'), lessThan(top('checklist-field-$map')));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(store.allEntries(), hasLength(count));
  });

  testWidgets('oldest capture first, after the all-day Occurrences and the '
      'Shopping Lists, before the timed Occurrences', (tester) async {
    final later = trip(DateTime(2026, 10, 22, 8));
    now = DateTime(2026, 10, 10, 8);
    final first = notes.capture('Garage\nSort screws').id;
    lists.make(first);
    final groceries = notes.capture('Groceries\nMilk').id;
    ShoppingLists(store).make(groceries);
    final routines = Routines(store);
    routines.create(
      'Bins out',
      Schedule(start: Day(2026, 10, 1), rule: Recurrence.parse('FREQ=DAILY')),
    );
    routines.create(
      'Evening pills',
      Schedule(
        start: Day(2026, 10, 1),
        times: [ClockTime(20, 0)],
        rule: Recurrence.parse('FREQ=DAILY'),
      ),
    );
    now = DateTime(2026, 10, 24, 9);
    await start(tester);
    expect(checklistRows(), ['checklist-row-$first', 'checklist-row-$later']);
    double top(Finder finder) => tester.getTopLeft(finder.first).dy;
    final order = [
      top(find.text('Bins out')),
      top(key('shopping-row-$groceries')),
      top(key('checklist-row-$first')),
      top(key('checklist-row-$later')),
      top(find.text('Evening pills')),
    ];
    expect(order, [...order]..sort());
    expect(find.text('Garage'), findsOneWidget);
  });

  testWidgets('every Line checked, it stays for the day with those checked '
      'today, then it is gone (#276)', (tester) async {
    final id = trip();
    lists.check(lineId(id, 'Tickets'));
    lists.check(lineId(id, 'Charger'));
    await start(tester);
    expect(checklistRows(), ['checklist-row-$id']);
    expect(find.text('Tickets'), findsOneWidget);
    expect(find.text('Passport'), findsNothing, reason: 'days ago');
    now = DateTime(2026, 10, 25, 9);
    await tester.pumpWidget(const SizedBox());
    await start(tester);
    expect(checklistRows(), isEmpty);
    expect(
      find.text('Nothing due today. Capture a thought from the Dashboard.'),
      findsOneWidget,
    );
  });

  testWidgets('where this Device hides what is checked, a Line checked '
      'leaves at once, the list with its last (#217, #276)', (tester) async {
    store.agendaHidesChecked = true;
    final id = trip();
    lists.check(lineId(id, 'Tickets'));
    await start(tester);
    await tap(tester, key('checklist-check-${lineId(id, 'Charger')}'));
    expect(checklistRows(), isEmpty);
  });

  testWidgets('switched off, it stays off the Agenda', (tester) async {
    final id = trip();
    lists.setOnAgenda(id, ListOnAgenda.off);
    await start(tester);
    expect(checklistRows(), isEmpty);
  });

  testWidgets('shown as its count, it is its heading with how many are '
      'open, without Lines; a tap opens the list', (tester) async {
    final id = trip();
    lists.setOnAgenda(id, ListOnAgenda.count);
    await start(tester);
    expect(checklistRows(), ['checklist-row-$id']);
    expect(find.text('Before the trip: 2 of 3 open'), findsOneWidget);
    expect(find.text('Tickets'), findsNothing);
    expect(
      find.descendant(
        of: key('checklist-row-$id'),
        matching: find.byType(Checkbox),
      ),
      findsNothing,
    );
    await tap(tester, find.text('Before the trip: 2 of 3 open'));
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  });

  testWidgets('shown as its count, every Line checked, it is gone', (
    tester,
  ) async {
    final id = trip();
    lists.setOnAgenda(id, ListOnAgenda.count);
    lists.check(lineId(id, 'Tickets'));
    lists.check(lineId(id, 'Charger'));
    await start(tester);
    expect(checklistRows(), isEmpty);
  });

  testWidgets('the card\'s ⋮ offers the three ways as radio buttons, the '
      'one it has marked', (tester) async {
    final id = trip();
    await startAtNotes(tester);
    await tap(tester, key('note-menu'));
    await openCardGroup(tester, 'note-show-on-agenda-off');
    expect(find.text('Show on the Agenda'), findsOneWidget);
    expect(key('note-show-on-agenda'), findsNothing, reason: 'no switch');
    expect(menuChosen(), [false, false, true]);
    await tap(tester, key('note-show-on-agenda-count'));
    expect(lists.onAgenda(id), ListOnAgenda.count);
    await tap(tester, key('note-menu'));
    await openCardGroup(tester, 'note-show-on-agenda-off');
    expect(menuChosen(), [false, true, false]);
    await tap(tester, key('note-show-on-agenda-off'));
    expect(lists.onAgenda(id), ListOnAgenda.off);
    await tap(tester, key('note-menu'));
    await openCardGroup(tester, 'note-show-on-agenda-lines');
    await tap(tester, key('note-show-on-agenda-lines'));
    expect(lists.onAgenda(id), ListOnAgenda.lines);
  });

  testWidgets('the editor\'s badge names it and chooses it, also without '
      'boxes', (tester) async {
    final id = trip();
    await start(tester);
    await tap(tester, key('checklist-row-$id'));
    expect(key('badge-ticks'), findsNothing);
    expect(
      tester.widget<SettingBadge>(key('badge-agenda')).value,
      'Each open Line on its own row',
    );
    await tap(tester, key('badge-agenda'));
    await tap(tester, key('shopping-agenda-count'));
    expect(lists.onAgenda(id), ListOnAgenda.count);
    expect(
      tester.widget<SettingBadge>(key('badge-agenda')).value,
      'One row with the number of open Lines',
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Before the trip: 2 of 3 open'), findsOneWidget);
  });

  testWidgets('a Checklist with a Routine shows as its Occurrence only, '
      'without the choice', (tester) async {
    final id = trip();
    Routines(store).spawn(
      id,
      Schedule(start: Day(2026, 10, 1), rule: Recurrence.parse('FREQ=DAILY')),
    );
    await startAtNotes(tester);
    await tap(tester, key('note-menu'));
    await openCardGroup(tester, 'note-to-plain');
    expect(key('note-show-on-agenda'), findsNothing);
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Before the trip').first);
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    expect(key('badge-agenda'), findsNothing);
  });

  testWidgets('no row for a Checklist with a Routine', (tester) async {
    final id = trip();
    Routines(store).spawn(
      id,
      Schedule(start: Day(2026, 10, 1), rule: Recurrence.parse('FREQ=DAILY')),
    );
    await start(tester);
    expect(checklistRows(), isEmpty);
    expect(find.text('Before the trip'), findsWidgets, reason: 'its rows');
  });

  testWidgets('a Checklist of a Masked Area is a row that tells nothing', (
    tester,
  ) async {
    final id = trip();
    store.setPin('2468', iterations: 10);
    final home = Places(store).addArea('Home');
    notes.file(id, home.id);
    store.setAreaLocked(home.id, true);
    store.setAreaMasked(home.id, true);
    await start(tester);
    expect(checklistRows(), ['checklist-row-$id']);
    expect(find.text('Private Checklist: 2 of 3 open'), findsOneWidget);
    expect(find.textContaining('Before the trip'), findsNothing);
    expect(find.text('Tickets'), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
  });
}
