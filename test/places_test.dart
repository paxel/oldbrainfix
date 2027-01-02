import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/note_card.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/area_look.dart';
import 'package:oldbrainfix/src/starter_set_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'open_settings.dart';

void main() {
  Store openStore({bool offered = true}) {
    final store = Store.inMemory()..starterSetOffered = offered;
    addTearDown(store.close);
    return store;
  }

  void speakGerman(WidgetTester tester) {
    tester.platformDispatcher.localesTestValue = const [Locale('de')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  }

  Future<void> openAreas(WidgetTester tester) async {
    await swipeToAreas(tester);
    await tester.pumpAndSettle();
  }

  Future<void> openAllNotes(WidgetTester tester) async {
    await openAreas(tester);
    await tester.tap(find.byTooltip('All Notes'));
    await tester.pumpAndSettle();
  }

  Future<void> rowMenu(WidgetTester tester, String row, String item) async {
    await tester.tap(
      find.descendant(
        of: find.ancestor(of: find.text(row), matching: find.byType(Row)).first,
        matching: find.byWidgetPredicate((w) => w is PopupMenuButton),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(item).last);
    await tester.pumpAndSettle();
  }

  Future<void> typeName(WidgetTester tester, String name, String button) async {
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      name,
    );
    // The button follows the name typed (obf-1220).
    await tester.pump();
    await tester.tap(find.text(button).last);
    await tester.pumpAndSettle();
  }

  Finder nameField() => find.descendant(
    of: find.byType(AlertDialog),
    matching: find.byType(TextField),
  );

  TextButton dialogButton(WidgetTester tester, String label) =>
      tester.widget<TextButton>(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(TextButton, label),
        ),
      );

  /// The fill of the button labelled [label]: a step that deletes is
  /// filled on the error colour (obf-1081).
  Color? buttonFill(WidgetTester tester, String label) => tester
      .widget<Material>(
        find
            .ancestor(of: find.text(label), matching: find.byType(Material))
            .first,
      )
      .color;

  Color errorColour(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(AlertDialog))).colorScheme.error;

  group('Starter Set', () {
    // Tall enough for Simple or Advanced above every Area (#197).
    void tall(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('first start offers it with everything ticked', (tester) async {
      tall(tester);
      final store = openStore(offered: false);
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('first-new')));
      await tester.pumpAndSettle();

      expect(find.byType(StarterSetScreen), findsOneWidget);
      final boxes = tester.widgetList<CheckboxListTile>(
        find.byType(CheckboxListTile, skipOffstage: false),
      );
      expect(boxes.length, greaterThan(4));
      expect(boxes.every((box) => box.value == true), isTrue);
      for (final name in ['Household', 'Kitchen', 'Work', 'To sort out']) {
        expect(find.text(name), findsOneWidget);
      }
    });

    testWidgets('keeps what stays ticked and is not offered again', (
      tester,
    ) async {
      tall(tester);
      final store = openStore(offered: false);
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('first-new')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Kitchen'));
      await tester.tap(find.text('Work'));
      await tester.pump();
      // A Topic stays unticked when its Area goes.
      expect(
        tester
            .widget<CheckboxListTile>(
              find.ancestor(
                of: find.text('Meetings'),
                matching: find.byType(CheckboxListTile),
              ),
            )
            .value,
        isFalse,
      );
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();

      expect(find.byType(AgendaScreen), findsOneWidget);
      expect(store.starterSetOffered, isTrue);
      final places = Places(store);
      expect(places.areas().map((a) => a.name), ['Car', 'Health', 'Household']);
      final home = places.areas().firstWhere((a) => a.name == 'Household');
      expect(places.topics(home.id).map((t) => t.name), ['Cleaning', 'Garden']);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      expect(find.byType(StarterSetScreen), findsNothing);
    });

    testWidgets('names show in German; renamed and own ones as typed', (
      tester,
    ) async {
      tall(tester);
      speakGerman(tester);
      final store = openStore(offered: false);
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('first-new')));
      await tester.pumpAndSettle();
      expect(find.text('Haushalt'), findsOneWidget);
      expect(find.text('Zu klären'), findsOneWidget);
      await tester.tap(find.text("Los geht's"));
      await tester.pumpAndSettle();

      final places = Places(store);
      final car = places.areas().firstWhere((a) => a.starter == 'car');
      places.rename(car.id, 'Karre');
      places.addArea('Misc');
      await openAreas(tester);

      expect(find.text('Haushalt'), findsOneWidget);
      expect(find.text('Gesundheit'), findsOneWidget);
      expect(find.text('Karre'), findsOneWidget);
      expect(find.text('Auto'), findsNothing);
      expect(find.text('Misc'), findsOneWidget);
      expect(find.text('Household'), findsNothing);
    });
  });

  group('Areas and Topics', () {
    testWidgets('an Area is created, renamed and given Topics', (tester) async {
      final store = openStore();
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await openAreas(tester);
      expect(find.text('No Areas yet. Tap + to make one.'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await typeName(tester, 'Hobby', 'Create');
      expect(find.text('Hobby'), findsOneWidget);

      await rowMenu(tester, 'Hobby', 'Rename');
      await typeName(tester, 'Hobbies', 'Rename');
      expect(find.text('Hobbies'), findsOneWidget);
      expect(Places(store).areas().single.name, 'Hobbies');

      await tester.tap(find.text('Hobbies'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New Topic'));
      await tester.pumpAndSettle();
      await typeName(tester, 'Model trains', 'Create');
      expect(find.text('Model trains'), findsOneWidget);
      final area = Places(store).areas().single;
      expect(Places(store).topics(area.id).single.name, 'Model trains');
    });

    testWidgets('a taken Area name is refused under the field (obf-1220)', (
      tester,
    ) async {
      final store = openStore();
      final places = Places(store);
      places.addArea('Hobby');
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await openAreas(tester);
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.enterText(nameField(), 'hobby ');
      await tester.pump();

      expect(find.text('Another Area is called so already.'), findsOneWidget);
      expect(dialogButton(tester, 'Create').onPressed, isNull);
      // Done on the keyboard makes nothing either.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.widget<TextField>(nameField()).controller?.text, 'hobby ');
      expect(places.areas().map((a) => a.name), ['Hobby']);

      await tester.enterText(nameField(), 'Hobby 2');
      await tester.pump();
      expect(find.text('Another Area is called so already.'), findsNothing);
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(places.areas().map((a) => a.name), ['Hobby', 'Hobby 2']);
    });

    testWidgets('a name taken while the dialog is open keeps it open', (
      tester,
    ) async {
      final store = openStore();
      final places = Places(store);
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await openAreas(tester);
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.enterText(nameField(), 'Hobby');
      await tester.pump();
      // A sync lands between the typing and Create.
      places.addArea('Hobby');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Another Area is called so already.'), findsOneWidget);
      expect(tester.widget<TextField>(nameField()).controller?.text, 'Hobby');
      expect(places.areas(), hasLength(1));
    });

    testWidgets('a Topic takes a name of another Area\'s Topic, not of its '
        'own Area\'s', (tester) async {
      final store = openStore();
      final places = Places(store);
      final home = places.addArea('Household');
      final kitchen = places.addTopic(home.id, 'Kitchen');
      places.addTopic(home.id, 'Garden');
      final work = places.addArea('Work');
      places.addTopic(work.id, 'Meetings');
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await openAreas(tester);
      await tester.tap(find.text('Household'));
      await tester.pumpAndSettle();

      await rowMenu(tester, 'Kitchen', 'Rename');
      await tester.enterText(nameField(), 'GARDEN');
      await tester.pump();
      expect(
        find.text('Another Topic of this Area is called so already.'),
        findsOneWidget,
      );
      expect(dialogButton(tester, 'Rename').onPressed, isNull);

      await typeName(tester, 'Meetings', 'Rename');
      expect(find.byType(AlertDialog), findsNothing);
      expect(places.topicById(kitchen.id)?.name, 'Meetings');
    });

    testWidgets('a duplicate that arrived keeps its own name free', (
      tester,
    ) async {
      final store = openStore();
      final places = Places(store);
      places.addArea('Garden');
      final other = places.addArea('Yard');
      // A sync brought a second "Garden".
      store.append(other.id, PlaceKeys.name, 'Garden');
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await openAreas(tester);

      await tester.tap(
        find.descendant(
          of: find
              .ancestor(
                of: find.text('Garden').last,
                matching: find.byType(Row),
              )
              .first,
          matching: find.byWidgetPredicate((w) => w is PopupMenuButton),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename').last);
      await tester.pumpAndSettle();
      expect(find.text('Another Area is called so already.'), findsNothing);
      await tester.enterText(nameField(), 'GARDEN');
      await tester.pump();
      expect(find.text('Another Area is called so already.'), findsNothing);
      await tester.tap(find.text('Rename').last);
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(places.areas().map((a) => a.name), contains('GARDEN'));
    });

    testWidgets('a starter\'s German name is taken on a German phone', (
      tester,
    ) async {
      speakGerman(tester);
      final store = openStore();
      final places = Places(store);
      places.addArea('Household', starter: 'household');
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await openAreas(tester);
      expect(find.text('Haushalt'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.enterText(nameField(), 'haushalt');
      await tester.pump();

      expect(find.text('Ein anderer Bereich heißt schon so.'), findsOneWidget);
      expect(dialogButton(tester, 'Anlegen').onPressed, isNull);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(places.areas(), hasLength(1));
    });

    testWidgets('an empty Topic deletes after one red confirm', (tester) async {
      final store = openStore();
      final places = Places(store);
      final home = places.addArea('Household');
      places.addTopic(home.id, 'Kitchen');
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await openAreas(tester);
      await tester.tap(find.text('Household'));
      await tester.pumpAndSettle();

      await rowMenu(tester, 'Kitchen', 'Delete');
      expect(find.text('Delete the Topic “Kitchen”?'), findsOneWidget);
      expect(buttonFill(tester, 'Delete'), errorColour(tester));
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Kitchen'), findsNothing);
      expect(places.topics(home.id), isEmpty);
    });

    testWidgets('an empty Area deletes with its Topics after one confirm', (
      tester,
    ) async {
      final store = openStore();
      final places = Places(store);
      final home = places.addArea('Household');
      final kitchen = places.addTopic(home.id, 'Kitchen');
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await openAreas(tester);

      await rowMenu(tester, 'Household', 'Delete');
      expect(find.text('Delete the Area “Household”?'), findsOneWidget);
      expect(find.text('Its Topics are deleted with it.'), findsOneWidget);
      expect(buttonFill(tester, 'Delete'), errorColour(tester));
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Household'), findsNothing);
      expect(places.areas(), isEmpty);
      expect(places.topicById(kitchen.id), isNull);
    });

    testWidgets('a Topic with Notes asks where they go', (tester) async {
      final store = openStore();
      final places = Places(store);
      final notes = Notes(store);
      final home = places.addArea('Household');
      final kitchen = places.addTopic(home.id, 'Kitchen');
      final note = notes.capture('nees mor sauce');
      notes.file(note.id, kitchen.id);
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await openAreas(tester);
      await tester.tap(find.text('Household'));
      await tester.pumpAndSettle();

      await rowMenu(tester, 'Kitchen', 'Delete');
      expect(find.textContaining('1 Note inside.'), findsOneWidget);
      expect(find.text('Move to Unsorted'), findsOneWidget);
      expect(buttonFill(tester, 'Move to “Household”'), errorColour(tester));
      await tester.tap(find.text('Move to “Household”'));
      await tester.pumpAndSettle();

      expect(places.topics(home.id), isEmpty);
      expect(notes.byId(note.id)?.place, home.id);
    });

    testWidgets('an Area with Notes sends them back to Unsorted', (
      tester,
    ) async {
      final store = openStore();
      final places = Places(store);
      final notes = Notes(store);
      final home = places.addArea('Household');
      final kitchen = places.addTopic(home.id, 'Kitchen');
      notes.file(notes.capture('a').id, home.id);
      notes.file(notes.capture('b').id, kitchen.id);
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await openAreas(tester);

      await rowMenu(tester, 'Household', 'Delete');
      expect(find.text('Delete the Area “Household”?'), findsOneWidget);
      expect(find.textContaining('2 Notes inside.'), findsOneWidget);
      expect(find.textContaining('Its Topics are deleted'), findsOneWidget);
      expect(find.textContaining('Where should they go?'), findsOneWidget);
      // Cancel, Unsorted, trash: an Area has no Area to move them into.
      final actions = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      );
      expect(actions, findsNWidgets(3));
      expect(buttonFill(tester, 'Move to trash'), errorColour(tester));
      await tester.tap(find.text('Move to Unsorted'));
      await tester.pumpAndSettle();

      expect(places.areas(), isEmpty);
      expect(notes.all().every((n) => n.isUnsorted), isTrue);
      await tester.tap(find.byTooltip('All Notes'));
      await tester.pumpAndSettle();
      expect(find.text('Unsorted'), findsNWidgets(2));
    });

    testWidgets('an Area with Notes can trash them with its Topics', (
      tester,
    ) async {
      final store = openStore();
      final places = Places(store);
      final notes = Notes(store);
      final home = places.addArea('Household');
      final kitchen = places.addTopic(home.id, 'Kitchen');
      notes.capture('a', place: home.id);
      notes.capture('b', place: kitchen.id);
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await openAreas(tester);

      await rowMenu(tester, 'Household', 'Delete');
      await tester.tap(find.text('Move to trash'));
      await tester.pumpAndSettle();

      expect(places.areas(), isEmpty);
      expect(notes.all(), isEmpty);
      expect(notes.trashed(), hasLength(2));
    });

    testWidgets('a Topic with Notes can trash them', (tester) async {
      final store = openStore();
      final places = Places(store);
      final notes = Notes(store);
      final home = places.addArea('Household');
      final kitchen = places.addTopic(home.id, 'Kitchen');
      final note = notes.capture('nees mor sauce', place: kitchen.id);
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await openAreas(tester);
      await tester.tap(find.text('Household'));
      await tester.pumpAndSettle();

      await rowMenu(tester, 'Kitchen', 'Delete');
      expect(buttonFill(tester, 'Move to trash'), errorColour(tester));
      await tester.tap(find.text('Move to trash'));
      await tester.pumpAndSettle();

      expect(places.topics(home.id), isEmpty);
      expect(notes.byId(note.id)?.isTrashed, isTrue);
      expect(find.text('nees mor sauce'), findsNothing);
    });

    testWidgets('an Area gets a colour and an icon', (tester) async {
      final store = openStore();
      final places = Places(store);
      final car = places.addArea('Car');
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await openAreas(tester);

      await rowMenu(tester, 'Car', 'Colour and icon');
      await tester.tap(find.byType(CircleAvatar).first);
      // 36 colours and about 200 icons: the car lies below the fold, where
      // the page has not built it yet (obf-1424).
      await tester.scrollUntilVisible(
        find.byIcon(Icons.directions_car),
        200,
        scrollable: find
            .descendant(
              of: find.byType(AreaLookScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.directions_car));
      await tester.pumpAndSettle();

      final looked = places.areaById(car.id);
      expect(looked?.colour, areaPalette.first);
      expect(looked?.icon, 'car');
    });
  });

  group('filing', () {
    testWidgets('a new Note shows as Unsorted, filing moves it out', (
      tester,
    ) async {
      final store = openStore();
      final places = Places(store);
      final home = places.addArea('Household');
      places.setColour(home.id, '2E7D32');
      places.setIcon(home.id, 'home');
      places.addTopic(home.id, 'Kitchen');
      final note = Notes(store).capture('nees mor sauce');
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await openAllNotes(tester);
      expect(find.text('Unsorted'), findsOneWidget);

      await tester.tap(find.byTooltip('File into…'));
      await tester.pumpAndSettle();
      // Kitchen shows once its Area is open (obf-1262).
      await tester.tap(find.byKey(ValueKey('file-into-fold-${home.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kitchen'));
      await tester.pumpAndSettle();

      expect(find.text('Unsorted'), findsNothing);
      expect(find.text('Household / Kitchen'), findsOneWidget);
      expect(Notes(store).byId(note.id)?.isUnsorted, isFalse);
      // The Area's colour and icon mark the card.
      final card = find.byType(NoteCard);
      final icon = tester.widget<Icon>(
        find.descendant(of: card, matching: find.byIcon(Icons.home)),
      );
      expect(icon.color, const Color(0xFF2E7D32));
      final edge = tester
          .widgetList<Container>(
            find.descendant(of: card, matching: find.byType(Container)),
          )
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.border)
          .whereType<Border>()
          // The separators are borders too, at the bottom.
          .where((b) => b.left != BorderSide.none)
          .single;
      expect(edge.left.color, const Color(0xFF2E7D32));
    });

    testWidgets('a Note can be filed straight into an Area', (tester) async {
      final store = openStore();
      final places = Places(store);
      final home = places.addArea('Household');
      places.addTopic(home.id, 'Kitchen');
      final note = Notes(store).capture('nees mor sauce');
      await tester.pumpWidget(OldBrainFixApp(store: store));
      await openAllNotes(tester);

      await tester.tap(find.byTooltip('File into…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Household'));
      await tester.pumpAndSettle();

      expect(find.text('Household'), findsOneWidget);
      expect(Notes(store).byId(note.id)?.place, home.id);
    });
  });
}
