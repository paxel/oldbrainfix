import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/areas_screen.dart';
import 'package:oldbrainfix/src/browser.dart';
import 'package:oldbrainfix/src/favourites_screen.dart';
import 'package:oldbrainfix/src/home_pages.dart';
import 'package:oldbrainfix/src/l10n.dart';
import 'package:oldbrainfix/src/note_card.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/setting_badges.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'card_menu.dart';
import 'editor_actions.dart';

/// Favourites on the phone (obf-1208): a star from a card's ⋮, the menu
/// of an Area and of a Topic and the Note editor's badge; the place
/// Favourites at the top of the Areas list lists only what is starred,
/// and reading it reads no more for many Notes than for a few.
void main() {
  late Store store;
  late Notes notes;
  late Places places;
  var now = DateTime.utc(2026, 12, 3, 9);

  setUp(() {
    now = DateTime.utc(2026, 12, 3, 9);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    // Every group of the editor's bar open, as left (obf-1239).
    openEditorGroups(store);
    notes = Notes(store);
    places = Places(store);
  });
  tearDown(() => store.close());

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// The app on the Areas list.
  Future<void> openAreas(WidgetTester tester) async {
    tall(tester);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Search and browse'));
  }

  Future<void> openFavourites(WidgetTester tester) =>
      tap(tester, key('favourites-row'));

  Finder onFavourites(Finder finder) =>
      find.descendant(of: find.byType(FavouritesScreen), matching: finder);

  /// The card of the Note whose text holds [text].
  Finder card(String text) => find
      .ancestor(
        of: find.textContaining(text, findRichText: true),
        matching: find.byType(NoteCard),
      )
      .first;

  testWidgets('a Note starred from its card\'s ⋮ shows a star and is '
      'listed in Favourites; Remove there takes it off', (tester) async {
    final milk = notes.capture('Buy milk').id;
    notes.capture('Call the plumber');
    await openAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));
    expect(
      find.descendant(
        of: card('Buy milk'),
        matching: key('note-favourite-mark'),
      ),
      findsNothing,
    );

    await tap(
      tester,
      find.descendant(of: card('Buy milk'), matching: key('note-menu')),
    );
    await openCardGroup(tester, 'note-star');
    expect(find.text('Add to Favourites'), findsOneWidget);
    await tap(tester, key('note-star'));
    expect(store.isStarred(milk), isTrue);
    expect(
      find.descendant(
        of: card('Buy milk'),
        matching: key('note-favourite-mark'),
      ),
      findsOneWidget,
    );

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('1 starred'), findsOneWidget);
    await openFavourites(tester);
    expect(
      onFavourites(find.textContaining('Buy milk', findRichText: true)),
      findsOneWidget,
    );
    expect(
      onFavourites(find.textContaining('plumber', findRichText: true)),
      findsNothing,
    );
    expect(onFavourites(find.text('Notes')), findsOneWidget);
    expect(onFavourites(find.text('Areas')), findsNothing);

    await tap(tester, onFavourites(key('note-menu')));
    await openCardGroup(tester, 'note-star');
    expect(find.text('Remove from Favourites'), findsOneWidget);
    await tap(tester, key('note-star'));
    expect(store.isStarred(milk), isFalse);
    expect(
      onFavourites(find.textContaining('Buy milk', findRichText: true)),
      findsNothing,
    );
    expect(
      find.text('Star Areas, Topics and Notes to find them here.'),
      findsOneWidget,
    );
  });

  testWidgets('an Area starred from its menu and a Topic from its menu are '
      'listed, each opening its page; unstarred they go', (tester) async {
    final health = places.addArea('Health');
    final running = places.addTopic(health.id, 'Running');
    places.addArea('Work');
    await openAreas(tester);

    await tap(tester, key('area-menu-${health.id}'));
    await tap(tester, key('area-star-${health.id}'));
    expect(store.isStarred(health.id), isTrue);

    await tap(tester, find.text('Health'));
    await tap(tester, key('topic-menu-${running.id}'));
    await tap(tester, key('topic-star-${running.id}'));
    expect(store.isStarred(running.id), isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('2 starred'), findsOneWidget);

    await openFavourites(tester);
    expect(key('favourite-area-${health.id}'), findsOneWidget);
    expect(key('favourite-topic-${running.id}'), findsOneWidget);
    expect(onFavourites(find.text('Work')), findsNothing);
    expect(onFavourites(find.text('Areas')), findsOneWidget);
    expect(onFavourites(find.text('Topics')), findsOneWidget);

    await tap(tester, key('favourite-topic-${running.id}'));
    expect(find.byType(TopicScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, key('favourite-area-${health.id}'));
    expect(find.byType(AreaScreen), findsOneWidget);

    // Unstarred from the Area page's Topic menu.
    await tap(tester, key('topic-menu-${running.id}'));
    expect(find.text('Remove from Favourites'), findsOneWidget);
    await tap(tester, key('topic-star-${running.id}'));
    expect(store.isStarred(running.id), isFalse);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(key('favourite-topic-${running.id}'), findsNothing);
    expect(key('favourite-area-${health.id}'), findsOneWidget);
  });

  testWidgets('the Area menu keeps to seven entries, its exports under '
      'Export', (tester) async {
    final health = places.addArea('Health');
    await openAreas(tester);
    await tap(tester, key('area-menu-${health.id}'));
    expect(menuEntries(tester), lessThanOrEqualTo(7));
    expect(key('area-pack-${health.id}'), findsNothing);
    await tap(tester, key('area-export-${health.id}'));
    expect(key('area-pack-${health.id}'), findsOneWidget);
    expect(key('area-axt-${health.id}'), findsOneWidget);
  });

  testWidgets('a starred Note in the trash is neither listed nor counted', (
    tester,
  ) async {
    final old = notes.capture('Old receipt').id;
    store.setStarred(old, true);
    notes.trash(old);
    await openAreas(tester);
    expect(find.text('Nothing starred yet'), findsOneWidget);
    await openFavourites(tester);
    expect(
      onFavourites(find.textContaining('Old receipt', findRichText: true)),
      findsNothing,
    );
    expect(
      find.text('Star Areas, Topics and Notes to find them here.'),
      findsOneWidget,
    );
  });

  testWidgets('with nothing starred Favourites says how to fill it', (
    tester,
  ) async {
    places.addArea('Health');
    notes.capture('Buy milk');
    await openAreas(tester);
    expect(key('favourites-row'), findsOneWidget);
    expect(find.text('Nothing starred yet'), findsOneWidget);
    await openFavourites(tester);
    expect(
      find.text('Star Areas, Topics and Notes to find them here.'),
      findsOneWidget,
    );
    expect(onFavourites(find.byType(NoteCard)), findsNothing);
  });

  testWidgets('the Note editor\'s badge stars the Note and takes the star '
      'off', (tester) async {
    final milk = notes.capture('Buy milk').id;
    await openAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));
    await tester.longPress(card('Buy milk'));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    final badge = key('badge-favourite');
    String? shown() => tester.widget<SettingBadge>(badge).value;
    expect(shown(), 'Off');
    await tap(tester, badge);
    await tap(tester, key('badge-switch'));
    expect(store.isStarred(milk), isTrue);
    await tap(tester, key('badge-switch'));
    expect(store.isStarred(milk), isFalse);
    await tap(tester, key('badge-switch'));
    await tap(tester, key('badge-close'));
    expect(shown(), 'On');
  });

  testWidgets('the Favourites row of the Areas list reads as often for many '
      'Notes as for a few', (tester) async {
    final home = places.addArea('Home');
    void seed(int count) {
      for (var i = 0; i < count; i++) {
        now = now.add(const Duration(minutes: 1));
        notes.capture('Note $i', place: home.id);
      }
    }

    seed(3);
    store.setStarred(notes.capture('Starred', place: home.id).id, true);
    tall(tester);
    // Beside the Agenda while the Agenda shows: the tags under the
    // search field, which read every Note on purpose, wait meanwhile
    // (obf-1074), so only the list itself and its Favourites row read.
    final shown = ValueNotifier(HomePager.agenda);
    addTearDown(shown.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AreasScreen(
          notes: notes,
          places: places,
          trail: BrowserTrail(),
          onBack: () {},
          pageShown: shown,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 starred'), findsOneWidget);

    var round = 0;
    Future<int> reads() async {
      // A change of the log the list reads again after.
      places.rename(home.id, 'Home ${round++}');
      final before = store.historyReads + store.loggedReads;
      await tester.pump();
      return store.historyReads + store.loggedReads - before;
    }

    // The first read after the start reads what then stays.
    await reads();
    final few = await reads();
    seed(40);
    await tester.pumpAndSettle();
    expect(await reads(), few);
    expect(find.text('1 starred'), findsOneWidget);
  });
}
