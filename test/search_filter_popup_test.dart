import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/areas_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'open_settings.dart';

/// The popup under the search field that completes a search filter
/// (obf-1361): `+` or `-` offers the filter words, after the colon and
/// each comma the values that fit; a tap, Tab or Search on the keyboard
/// takes a row, a name with a blank in quotes; Escape leaves what is
/// typed as text.
void main() {
  late Store store;

  setUpAll(initializeDateFormatting);

  setUp(() {
    store = Store.inMemory(clock: () => DateTime.utc(2026, 12, 1, 8))
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    final places = Places(store);
    places.addArea('Car');
    final old = places.addArea('Old car');
    final work = places.addArea('Work');
    places.addTopic(work.id, 'People');
    places.addTopic(old.id, 'Service');
  });
  tearDown(() => store.close());

  Finder key(String value) => find.byKey(ValueKey(value));

  Finder inPopup(Finder finder) =>
      find.descendant(of: key('search-filter-popup'), matching: finder);

  Future<void> startAtAreas(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
  }

  Finder field() => find
      .descendant(
        of: find.byType(AreasScreen).last,
        matching: find.byType(TextField),
      )
      .last;

  /// What the search field of the Areas list on top holds.
  String searched(WidgetTester tester) =>
      tester.widget<TextField>(field()).controller!.text;

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(field(), text);
    await tester.pumpAndSettle();
  }

  testWidgets('a sign offers the filter words, the colon the values, a tap '
      'takes one, a name with a blank in quotes', (tester) async {
    await startAtAreas(tester);
    await type(tester, 'milk');
    expect(key('search-filter-popup'), findsNothing);

    await type(tester, 'milk +');
    for (final word in ['+kind:', '+area:', '+topic:', '+tag:']) {
      expect(key('search-filter-$word'), findsOneWidget, reason: word);
    }
    expect(inPopup(find.text('Keep: Area')), findsOneWidget);

    await tester.tap(key('search-filter-+area:'));
    await tester.pumpAndSettle();
    expect(searched(tester), 'milk +area:');
    expect(key('search-filter-Car'), findsOneWidget);
    expect(key('search-filter-Old car'), findsOneWidget);

    await tester.tap(key('search-filter-Old car'));
    await tester.pumpAndSettle();
    expect(searched(tester), 'milk +area:"Old car"');
    // Taken, it offers nothing more until a comma asks for the next.
    expect(key('search-filter-popup'), findsNothing);

    await type(tester, 'milk +area:"Old car",');
    expect(key('search-filter-Car'), findsOneWidget);
    expect(key('search-filter-Old car'), findsNothing);
  });

  testWidgets('Tab and Search on the keyboard take the row picked, the '
      'arrows pick one, a Topic shows its Area', (tester) async {
    await startAtAreas(tester);
    await type(tester, '-t');
    expect(key('search-filter--topic:'), findsOneWidget);
    expect(inPopup(find.text('Leave out: Topic')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(searched(tester), '-tag:');

    await type(tester, '-topic:');
    expect(inPopup(find.text('Work')), findsOneWidget);
    expect(inPopup(find.text('Old car')), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(searched(tester), '-topic:People');
  });

  testWidgets('Escape leaves the filter typed as text, typing on too', (
    tester,
  ) async {
    await startAtAreas(tester);
    await type(tester, '+a');
    expect(key('search-filter-+area:'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(key('search-filter-popup'), findsNothing);
    expect(searched(tester), '+a');
    await type(tester, '+ar');
    expect(key('search-filter-popup'), findsNothing);
    // A new filter offers again.
    await type(tester, '+ar -');
    expect(key('search-filter--area:'), findsOneWidget);
  });
}
