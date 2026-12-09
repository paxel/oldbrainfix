import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/browser.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// Select all in a phone Note list's selection bar (obf-1206).
void main() {
  late Store store;
  late Places places;
  late Notes notes;
  var now = DateTime.utc(2026, 11, 10, 8);

  setUp(() {
    now = DateTime.utc(2026, 11, 10, 8);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    places = Places(store);
    notes = Notes(store);
  });
  tearDown(() => store.close());

  void tick() => now = now.add(const Duration(minutes: 1));

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// A tall phone, so every card of the list is built.
  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
  }

  Finder box(String id) => key('select-$id');

  bool ticked(WidgetTester tester, String id) =>
      tester.widget<Checkbox>(box(id)).value ?? false;

  /// Notes of [texts], a minute apart, Unsorted or in [place].
  List<String> capture(List<String> texts, {String? place}) {
    final ids = <String>[];
    for (final text in texts) {
      ids.add(notes.capture(text, place: place).id);
      tick();
    }
    return ids;
  }

  testWidgets('in Unsorted Select all ticks every card, a second tap none', (
    tester,
  ) async {
    final ids = capture(['apples', 'bread', 'coffee']);
    await start(tester);
    await tap(tester, key('unsortedBanner'));
    await tap(tester, key('selectNotes'));
    expect(find.text('0 selected'), findsOneWidget);
    expect(find.byTooltip('Select all'), findsOneWidget);

    await tap(tester, key('selection-all'));
    for (final id in ids) {
      expect(ticked(tester, id), isTrue);
    }
    expect(find.text('3 selected'), findsOneWidget);
    expect(find.byTooltip('Select none'), findsOneWidget);

    await tap(tester, key('selection-all'));
    for (final id in ids) {
      expect(ticked(tester, id), isFalse);
    }
    // The boxes stay: only the ticks went.
    expect(find.text('0 selected'), findsOneWidget);
    expect(find.byTooltip('Select all'), findsOneWidget);

    // One ticked by hand: Select all ticks the rest.
    await tap(tester, box(ids[1]));
    expect(find.text('1 selected'), findsOneWidget);
    await tap(tester, key('selection-all'));
    expect(find.text('3 selected'), findsOneWidget);
    // Unticking one by hand brings Select all back.
    await tap(tester, box(ids[0]));
    expect(find.text('2 selected'), findsOneWidget);
    expect(find.byTooltip('Select all'), findsOneWidget);
  });

  testWidgets('Select all ticks only the cards a search shows', (tester) async {
    final home = places.addArea('Household');
    final ids = capture([
      'apple pie',
      'bread',
      'apple juice',
      'coffee',
      'milk',
    ], place: home.id);
    await start(tester);
    await tap(tester, find.byTooltip('Search and browse'));
    await tester.enterText(find.byType(TextField), 'apple');
    await tester.pump(BrowserSearchField.pause);
    await tester.pumpAndSettle();
    await tap(tester, key('selectNotes'));
    expect(box(ids[0]), findsOneWidget);
    expect(box(ids[2]), findsOneWidget);
    expect(box(ids[1]), findsNothing);

    await tap(tester, key('selection-all'));
    expect(find.text('2 selected'), findsOneWidget);
    expect(ticked(tester, ids[0]), isTrue);
    expect(ticked(tester, ids[2]), isTrue);

    // What it acts on is the two shown, nothing unseen.
    // In ⋮ where the bar is full (obf-1033).
    if (key('selection-trash').evaluate().isEmpty) {
      await tap(tester, key('bar-more'));
    }
    await tap(tester, key('selection-trash'));
    expect(
      [for (final id in ids) notes.byId(id)?.isTrashed],
      [true, false, true, false, false],
    );
  });

  testWidgets('the Trash selects all of its cards', (tester) async {
    final ids = capture(['apples', 'bread']);
    for (final id in ids) {
      Routines(store).trashNote(id);
    }
    await start(tester);
    await tap(tester, find.byTooltip('Search and browse'));
    await tap(tester, find.byTooltip('Trash'));
    await tap(tester, key('selectNotes'));
    await tap(tester, key('selection-all'));
    expect(find.text('2 selected'), findsOneWidget);
    await tap(tester, key('selection-restore'));
    for (final id in ids) {
      expect(notes.byId(id)?.isTrashed, isFalse);
    }
  });

  testWidgets('at 360 pt with Fat fingers Select all is within reach', (
    tester,
  ) async {
    store.fatFingers = true;
    final ids = capture(['apples', 'bread', 'coffee']);
    tester.view.physicalSize = const Size(945, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    await tap(tester, key('unsortedBanner'));
    if (key('selectNotes').evaluate().isEmpty) {
      await tap(tester, key('bar-more'));
    }
    await tap(tester, key('selectNotes'));
    expect(tester.takeException(), isNull);

    final inMore = key('selection-all').evaluate().isEmpty;
    final reach = inMore ? key('bar-more') : key('selection-all');
    expect(tester.getRect(reach).right, lessThanOrEqualTo(360));
    if (inMore) await tap(tester, key('bar-more'));
    await tap(tester, key('selection-all'));
    expect(tester.takeException(), isNull);
    expect(find.text('3 selected'), findsOneWidget);
    for (final id in ids) {
      expect(ticked(tester, id), isTrue);
    }
  });
}
