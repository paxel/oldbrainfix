import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/file_into_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

Map<String, Object?> wire(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

/// File into…: its filter, the places filed into last and the new
/// Areas and Topics made from it (#272).
void main() {
  late Store store;
  late Places places;
  late Area home;
  late Topic kitchen;
  late Area work;
  late Topic meetings;
  final en = lookupAppLocalizations(const Locale('en'));

  setUp(() {
    store = Store.inMemory()..starterSetOffered = true;
    places = Places(store);
    home = places.addArea('Household');
    kitchen = places.addTopic(home.id, 'Kitchen');
    places.addTopic(home.id, 'Garden');
    work = places.addArea('Work');
    meetings = places.addTopic(work.id, 'Meetings');
  });
  tearDown(() => store.close());

  Finder key(String k) => find.byKey(ValueKey(k));

  /// File into… pushed over a page, as the app opens it; [picked] holds
  /// what it popped with once it closed.
  Future<List<String?>> open(WidgetTester tester, {String? current}) async {
    tester.view.physicalSize = const Size(2400, 3600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final picked = <String?>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked.add(
              await Navigator.of(context).push(
                MaterialPageRoute<String>(
                  builder: (_) =>
                      FileIntoScreen(places: places, current: current),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return picked;
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Finder inScreen(Finder finder) =>
      find.descendant(of: find.byType(FileIntoScreen), matching: finder);

  /// Taps the arrow beside [area], which shows or hides its Topics.
  Future<void> fold(WidgetTester tester, Area area) =>
      tap(tester, key('file-into-fold-${area.id}'));

  String? tooltipOf(WidgetTester tester, Area area) =>
      tester.widget<IconButton>(key('file-into-fold-${area.id}')).tooltip;

  Finder checkIn(String rowKey) =>
      find.descendant(of: key(rowKey), matching: find.byIcon(Icons.check));

  group('the tree of folded Areas (obf-1262)', () {
    testWidgets('every Area starts folded, its arrow beside it', (
      tester,
    ) async {
      await open(tester);
      expect(inScreen(find.text('Household')), findsOneWidget);
      expect(inScreen(find.text('Work')), findsOneWidget);
      expect(find.text('Kitchen'), findsNothing);
      expect(find.text('Garden'), findsNothing);
      expect(find.text('Meetings'), findsNothing);
      expect(key('file-into-new-topic-${home.id}'), findsNothing);
      expect(tooltipOf(tester, home), en.fileIntoUnfold);
      expect(tooltipOf(tester, work), en.fileIntoUnfold);
      expect(find.byIcon(Icons.check), findsNothing);
      // A + in front of the Area's name, outside its row (obf-1371).
      expect(
        find.descendant(
          of: key('file-into-fold-${home.id}'),
          matching: find.byIcon(Icons.add_box_outlined),
        ),
        findsOneWidget,
      );
      expect(
        tester.getRect(key('file-into-fold-${home.id}')).right,
        lessThanOrEqualTo(
          tester.getRect(inScreen(find.text('Household'))).left,
        ),
      );
    });

    testWidgets('the Area the Note sits in starts open, its place marked', (
      tester,
    ) async {
      await open(tester, current: kitchen.id);
      expect(find.text('Kitchen'), findsOneWidget);
      expect(find.text('Garden'), findsOneWidget);
      expect(find.text('Meetings'), findsNothing, reason: 'Work is folded');
      expect(tooltipOf(tester, home), en.fileIntoFold);
      expect(checkIn('file-into-topic-${kitchen.id}'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
    });

    testWidgets('a Note in an Area opens that Area, the Area marked', (
      tester,
    ) async {
      await open(tester, current: work.id);
      expect(find.text('Meetings'), findsOneWidget);
      expect(find.text('Kitchen'), findsNothing);
      expect(checkIn('file-into-area-${work.id}'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
    });

    testWidgets('a tap on a folded Area\'s name files into the Area', (
      tester,
    ) async {
      final picked = await open(tester);
      await tap(tester, inScreen(find.text('Household')));
      expect(picked, [home.id]);
      expect(store.recentlyFiledInto, [home.id]);
    });

    testWidgets('the arrow opens and folds the Topics, filing nothing', (
      tester,
    ) async {
      final picked = await open(tester);
      await fold(tester, home);
      expect(find.byType(FileIntoScreen), findsOneWidget);
      expect(find.text('Kitchen'), findsOneWidget);
      expect(find.text('Garden'), findsOneWidget);
      expect(find.text('Meetings'), findsNothing);
      expect(tooltipOf(tester, home), en.fileIntoFold);

      await fold(tester, home);
      expect(find.text('Kitchen'), findsNothing);
      expect(tooltipOf(tester, home), en.fileIntoUnfold);
      expect(picked, isEmpty);
      expect(store.recentlyFiledInto, isEmpty);

      await fold(tester, work);
      await tap(tester, find.text('Meetings'));
      expect(picked, [meetings.id]);
    });

    testWidgets('a Topic is the last level: it has no arrow of its own', (
      tester,
    ) async {
      // Topics do not nest (CONTEXT.md), so nothing folds under one.
      await open(tester);
      await fold(tester, home);
      for (final topic in places.topics(home.id)) {
        expect(
          find.descendant(
            of: key('file-into-topic-${topic.id}'),
            matching: find.byType(IconButton),
          ),
          findsNothing,
        );
      }
    });

    testWidgets('New Topic… ends an open Area\'s Topics', (tester) async {
      await open(tester);
      await fold(tester, home);
      final newTopic = tester.getTopLeft(key('file-into-new-topic-${home.id}'));
      for (final name in ['Kitchen', 'Garden']) {
        expect(tester.getTopLeft(find.text(name)).dy, lessThan(newTopic.dy));
      }
      expect(key('file-into-new-topic-${work.id}'), findsNothing);
    });

    testWidgets('an Area with nothing to show has no arrow', (tester) async {
      final empty = places.addArea('Car');
      store.advanced = false;
      await open(tester);
      expect(key('file-into-area-${empty.id}'), findsOneWidget);
      expect(key('file-into-fold-${empty.id}'), findsNothing);
      expect(key('file-into-fold-${home.id}'), findsOneWidget);
    });

    testWidgets('the filter opens every Area with a hit, and folds back', (
      tester,
    ) async {
      final archive = places.addTopic(work.id, 'Archive');
      await open(tester);
      // "ar" is in Garden and in Archive: both Areas open at once.
      await tester.enterText(find.byType(TextField), 'ar');
      await tester.pumpAndSettle();
      expect(find.text('Garden'), findsOneWidget);
      expect(key('file-into-topic-${archive.id}'), findsOneWidget);
      expect(find.text('Kitchen'), findsNothing);
      expect(find.text('Meetings'), findsNothing);
      expect(tooltipOf(tester, home), en.fileIntoFold);

      // Its arrow folds an Area with a hit too.
      await fold(tester, home);
      expect(find.text('Garden'), findsNothing);

      await tap(tester, find.byTooltip(en.clearSearch));
      expect(find.text('Garden'), findsNothing);
      expect(find.text('Archive'), findsNothing);
      expect(tooltipOf(tester, work), en.fileIntoUnfold);
    });

    testWidgets('the places filed into last stay on top, unfolded', (
      tester,
    ) async {
      store.filedInto(kitchen.id);
      await open(tester);
      final recent = key('file-into-recent-${kitchen.id}');
      expect(recent, findsOneWidget);
      expect(
        tester.getTopLeft(recent).dy,
        lessThan(tester.getTopLeft(key('file-into-area-${home.id}')).dy),
      );
      // Its Area in the tree stays folded.
      expect(key('file-into-topic-${kitchen.id}'), findsNothing);
    });
  });

  testWidgets('a pick is kept as filed into last, the latest of three on top', (
    tester,
  ) async {
    var picked = await open(tester);
    expect(find.text(en.fileIntoRecent), findsNothing);
    await fold(tester, home);
    await tap(tester, find.text('Kitchen'));
    expect(picked, [kitchen.id]);
    expect(store.recentlyFiledInto, [kitchen.id]);

    store
      ..filedInto(meetings.id)
      ..filedInto(work.id);
    picked = await open(tester);
    expect(find.text(en.fileIntoRecent), findsOneWidget);
    final rows = [
      for (final id in [work.id, meetings.id, kitchen.id])
        tester.getTopLeft(key('file-into-recent-$id')).dy,
    ];
    expect(rows, orderedEquals([...rows]..sort()), reason: 'latest first');
    // A recent Topic names its Area under it.
    expect(
      find.descendant(
        of: key('file-into-recent-${kitchen.id}'),
        matching: find.text('Household'),
      ),
      findsOneWidget,
    );
    await tap(tester, key('file-into-recent-${meetings.id}'));
    expect(picked, [meetings.id]);
    expect(store.recentlyFiledInto, [meetings.id, work.id, kitchen.id]);
  });

  testWidgets('a recent place deleted since is left out', (tester) async {
    store
      ..filedInto(kitchen.id)
      ..filedInto('gone');
    places.deleteTopic(kitchen.id, NotesGo.unsorted);
    await open(tester);
    expect(find.text(en.fileIntoRecent), findsNothing);
    expect(find.text('Kitchen'), findsNothing);
  });

  testWidgets('the filter shows the Areas and Topics whose names match', (
    tester,
  ) async {
    store.filedInto(meetings.id);
    await open(tester);
    expect(find.byIcon(Icons.search), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'gar');
    await tester.pumpAndSettle();
    expect(find.text('Garden'), findsOneWidget);
    expect(find.text('Household'), findsOneWidget, reason: 'its Area');
    expect(find.text('Kitchen'), findsNothing);
    expect(find.text('Work'), findsNothing);
    expect(find.text(en.fileIntoRecent), findsNothing);

    // An Area that matches shows with all its Topics.
    await tester.enterText(find.byType(TextField), 'WORK');
    await tester.pumpAndSettle();
    expect(find.text('Meetings'), findsOneWidget);
    expect(find.text('Household'), findsNothing);

    await tester.enterText(find.byType(TextField), 'dentist');
    await tester.pumpAndSettle();
    expect(find.text(en.fileIntoNoMatch), findsOneWidget);
    expect(key('file-into-new-area'), findsOneWidget);

    await tap(tester, find.byTooltip(en.clearSearch));
    expect(find.text('Kitchen'), findsNothing, reason: 'folded again');
    expect(inScreen(find.text('Household')), findsOneWidget);
    expect(find.text(en.fileIntoRecent), findsOneWidget);
  });

  testWidgets('New Area… makes the Area with the filter\'s text and picks it', (
    tester,
  ) async {
    final picked = await open(tester);
    await tester.enterText(find.byType(TextField), 'Dentist');
    await tester.pumpAndSettle();
    await tap(tester, key('file-into-new-area'));
    expect(find.text(en.newArea), findsOneWidget);
    expect(find.text(en.create), findsOneWidget, reason: 'not Rename');
    await tap(tester, find.text(en.create));

    final dentist = places.areas().singleWhere((a) => a.name == 'Dentist');
    expect(picked, [dentist.id]);
    expect(store.recentlyFiledInto, [dentist.id]);
  });

  testWidgets('New Topic… makes the Topic in its Area and picks it', (
    tester,
  ) async {
    final picked = await open(tester);
    // Filtered to Work: the filter's text matched Work, so the name
    // starts empty.
    await tester.enterText(find.byType(TextField), 'work');
    await tester.pumpAndSettle();
    await tap(tester, key('file-into-new-topic-${work.id}'));
    expect(find.text(en.newTopic), findsOneWidget);
    final field = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(field).controller?.text, isEmpty);
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Travel',
    );
    await tap(tester, find.text(en.create));

    final travel = places
        .topics(work.id)
        .singleWhere((t) => t.name == 'Travel');
    expect(picked, [travel.id]);
    expect(store.recentlyFiledInto, [travel.id]);
  });

  testWidgets('New Area… with a taken name says so and makes nothing '
      '(obf-1220)', (tester) async {
    final picked = await open(tester);
    // The filter's text is another Area's name: the reason shows at once.
    await tester.enterText(find.byType(TextField), 'work ');
    await tester.pumpAndSettle();
    await tap(tester, key('file-into-new-area'));
    expect(find.text(en.areaNameTaken), findsOneWidget);
    final create = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(TextButton, en.create),
    );
    expect(tester.widget<TextButton>(create).onPressed, isNull);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(places.areas(), hasLength(2));
    expect(picked, isEmpty);
  });

  testWidgets('New Topic… refuses a Topic name of its Area, not of another', (
    tester,
  ) async {
    final picked = await open(tester);
    final field = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await fold(tester, work);
    await tap(tester, key('file-into-new-topic-${work.id}'));
    await tester.enterText(field, 'meetings');
    await tester.pump();
    expect(find.text(en.topicNameTaken), findsOneWidget);
    final create = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(TextButton, en.create),
    );
    expect(tester.widget<TextButton>(create).onPressed, isNull);

    await tester.enterText(field, 'Kitchen');
    await tester.pump();
    expect(find.text(en.topicNameTaken), findsNothing);
    await tap(tester, create);

    final made = places.topics(work.id).singleWhere((t) => t.name == 'Kitchen');
    expect(made.id, isNot(kitchen.id));
    expect(picked, [made.id]);
    expect(places.topics(work.id), hasLength(2));
  });

  testWidgets('a name dialog left with Cancel makes nothing and stays', (
    tester,
  ) async {
    final picked = await open(tester);
    await tap(tester, key('file-into-new-area'));
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Car',
    );
    await tap(tester, find.text(en.cancel));
    await fold(tester, home);
    await tap(tester, key('file-into-new-topic-${home.id}'));
    await tap(tester, find.text(en.cancel));

    expect(places.areas(), hasLength(2));
    expect(places.topics(home.id), hasLength(2));
    expect(picked, isEmpty);
    expect(inScreen(find.text('Household')), findsOneWidget);
    expect(store.recentlyFiledInto, isEmpty);
  });

  testWidgets('with no Area yet, New Area… is there', (tester) async {
    for (final area in places.areas()) {
      places.deleteArea(area.id, NotesGo.unsorted);
    }
    final picked = await open(tester);
    await tap(tester, key('file-into-new-area'));
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Car',
    );
    await tap(tester, find.text(en.create));
    expect(picked, [places.areas().single.id]);
  });

  testWidgets('in Simple, New Topic… is not offered; New Area… is', (
    tester,
  ) async {
    store.advanced = false;
    await open(tester);
    await fold(tester, home);
    expect(find.text('Kitchen'), findsOneWidget);
    expect(find.text(en.fileIntoNewTopic), findsNothing);
    expect(key('file-into-new-area'), findsOneWidget);
  });

  testWidgets('a Member of a Shared Area gets no New Topic… there', (
    tester,
  ) async {
    store
      ..alarmSetupDone = true
      ..applyProfileDefaults(name: 'Desk')
      ..renameOwnProfile('Ann');
    final ben = Store.inMemory()
      ..starterSetOffered = true
      ..alarmSetupDone = true
      ..applyProfileDefaults(name: 'Pixel')
      ..renameOwnProfile('Ben');
    addTearDown(ben.close);
    final area = store.share(home.id);
    // Ann's computer invites Ben's phone as a Member, as a LAN session
    // would.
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
    final own = Places(ben).addArea('Mine');
    places = Places(ben);

    await open(tester);
    expect(inScreen(find.text('Household')), findsOneWidget);
    await fold(tester, home);
    await fold(tester, own);
    expect(key('file-into-new-topic-${home.id}'), findsNothing);
    expect(key('file-into-new-topic-${own.id}'), findsOneWidget);
  });
}
