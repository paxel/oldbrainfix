import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/areas_screen.dart';
import 'package:oldbrainfix/src/dashboard_screen.dart';
import 'package:oldbrainfix/src/note_card.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/setting_badges.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'card_menu.dart';
import 'editor_actions.dart';
import 'fake_alarms.dart';

/// Favourites on the phone (obf-1208): a star from a card's ⋮, the menu
/// of an Area and of a Topic and the Note editor's badge; the Dashboard
/// lists only what is starred under its Quick section (obf-1278), and
/// the Areas list has no row of Favourites or Grooming any more.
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

  /// The app on the Dashboard.
  Future<void> openDashboard(WidgetTester tester) async {
    tall(tester);
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        alarms: FakeAlarms(),
        startOnDashboard: true,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The app on the Areas list, one page past the Agenda.
  Future<void> openAreas(WidgetTester tester) async {
    await openDashboard(tester);
    await tap(tester, key('dashboard-areas'));
  }

  /// Back from the Areas list over the Agenda to the Dashboard.
  Future<void> backToDashboard(WidgetTester tester) async {
    for (var i = 0; i < 2; i++) {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    expect(find.byType(DashboardScreen).hitTestable(), findsOneWidget);
  }

  Finder onDashboard(Finder finder) =>
      find.descendant(of: find.byType(DashboardScreen), matching: finder);

  /// The card of the Note whose text holds [text].
  Finder card(String text) => find
      .ancestor(
        of: find.textContaining(text, findRichText: true),
        matching: find.byType(NoteCard),
      )
      .first;

  const empty = 'Star Areas, Topics and Notes to find them here.';

  testWidgets('a Note starred from its card\'s ⋮ shows a star and is '
      'listed on the Dashboard as a compact card; Remove there takes it '
      'off', (tester) async {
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
    await backToDashboard(tester);
    expect(
      onDashboard(find.textContaining('Buy milk', findRichText: true)),
      findsOneWidget,
    );
    expect(
      onDashboard(find.textContaining('plumber', findRichText: true)),
      findsNothing,
    );
    expect(onDashboard(find.text('Notes')), findsOneWidget);
    expect(onDashboard(find.text('Topics')), findsNothing);
    expect(onDashboard(find.text(empty)), findsNothing);
    final shown = tester.widget<NoteCard>(onDashboard(find.byType(NoteCard)));
    expect(shown.full, isFalse);

    await tap(tester, onDashboard(key('note-menu')));
    await openCardGroup(tester, 'note-star');
    expect(find.text('Remove from Favourites'), findsOneWidget);
    await tap(tester, key('note-star'));
    expect(store.isStarred(milk), isFalse);
    expect(
      onDashboard(find.textContaining('Buy milk', findRichText: true)),
      findsNothing,
    );
    expect(onDashboard(find.text(empty)), findsOneWidget);
  });

  testWidgets('an Area starred from its menu and a Topic from its menu are '
      'listed on the Dashboard under Quick, each opening its page; '
      'unstarred they go', (tester) async {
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
    await backToDashboard(tester);

    expect(key('favourite-area-${health.id}'), findsOneWidget);
    expect(key('favourite-topic-${running.id}'), findsOneWidget);
    expect(onDashboard(find.text('Work')), findsNothing);
    // The group's heading, besides the button Areas.
    expect(onDashboard(find.text('Areas')), findsNWidgets(2));
    expect(onDashboard(find.text('Topics')), findsOneWidget);
    // Under the Quick section's last button.
    expect(
      tester.getTopLeft(key('favourite-area-${health.id}')).dy,
      greaterThan(tester.getBottomLeft(key('dashboard-quick-reminder')).dy),
    );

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

  testWidgets('the Areas list has no row of Favourites or Grooming', (
    tester,
  ) async {
    places.addArea('Health');
    await openAreas(tester);
    expect(find.byType(AreasScreen), findsOneWidget);
    expect(key('favourites-row'), findsNothing);
    expect(key('grooming-row'), findsNothing);
  });

  testWidgets('a locked Area\'s starred Topics and Notes are left out '
      'while it is closed', (tester) async {
    final diary = places.addArea('Diary');
    final days = places.addTopic(diary.id, 'Days');
    final secret = notes.capture('Secret plan', place: diary.id).id;
    store
      ..setStarred(diary.id, true)
      ..setStarred(days.id, true)
      ..setStarred(secret, true);
    store
      ..setPin('2468', iterations: 10)
      ..setAreaLocked(diary.id, true);
    await openDashboard(tester);
    expect(key('favourite-area-${diary.id}'), findsOneWidget);
    expect(key('favourite-topic-${days.id}'), findsNothing);
    expect(
      onDashboard(find.textContaining('Secret plan', findRichText: true)),
      findsNothing,
    );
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

  testWidgets('a starred Note in the trash is not listed', (tester) async {
    final old = notes.capture('Old receipt').id;
    store.setStarred(old, true);
    notes.trash(old);
    await openDashboard(tester);
    expect(
      onDashboard(find.textContaining('Old receipt', findRichText: true)),
      findsNothing,
    );
    expect(onDashboard(find.text(empty)), findsOneWidget);
  });

  testWidgets('with nothing starred the Dashboard says how to fill it', (
    tester,
  ) async {
    places.addArea('Health');
    notes.capture('Buy milk');
    await openDashboard(tester);
    expect(onDashboard(find.text('Favourites')), findsOneWidget);
    expect(onDashboard(find.text(empty)), findsOneWidget);
    expect(onDashboard(find.byType(NoteCard)), findsNothing);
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
}
