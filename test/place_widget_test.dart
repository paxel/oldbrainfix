import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/alarm_platform.dart';
import 'package:oldbrainfix/src/alarm_sync.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/areas_screen.dart';
import 'package:oldbrainfix/src/lock_platform.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/place_widget.dart';
import 'package:oldbrainfix/src/routine_editor_screen.dart'
    show deviceWallClock;
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';

/// The home-screen place widget (obf-1329): the list the app hands the
/// widgets, and what a tap on one opens.
void main() {
  late Store store;
  late Places places;
  late Notes notes;
  final en = lookupAppLocalizations(const Locale('en'));
  final de = lookupAppLocalizations(const Locale('de'));

  setUpAll(initializeDateFormatting);

  setUp(() {
    store = Store.inMemory(clock: () => DateTime(2026, 12, 17, 9))
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    places = Places(store);
    notes = Notes(store);
  });
  tearDown(() => store.close());

  Map<String, Map<String, Object?>> byId(PlaceWidgetList list) => {
    for (final place in list.places) place.id: place.toMap(),
  };

  group('the list', () {
    test('holds every Area in order with its Topics, then the starred '
        'Notes, each with its look and where it lies', () {
      final home = places.addArea('Home');
      places
        ..setColour(home.id, 'c62828')
        ..setIcon(home.id, 'home');
      final repairs = places.addTopic(home.id, 'Repairs');
      places.setTopicIcon(repairs.id, 'repairs');
      final bills = places.addTopic(home.id, 'Bills');
      final work = places.addArea('Work');
      final roof = notes.capture(
        'Fix the roof\nbefore winter',
        place: repairs.id,
      );
      final loose = notes.capture('Call Anna');
      notes.capture('Not starred', place: work.id);
      store
        ..setStarred(roof.id, true)
        ..setStarred(loose.id, true);

      final list = PlaceWidgetList.of(store, en);

      final ids = [for (final p in list.places) p.id];
      expect(ids.take(4), [
        home.id,
        // A Topic by its stored name.
        bills.id,
        repairs.id,
        work.id,
      ]);
      // The starred Notes after them, none other.
      expect(ids.skip(4).toSet(), {roof.id, loose.id});
      final shown = byId(list);
      expect(shown[home.id], {
        'id': home.id,
        'kind': 'area',
        'name': 'Home',
        'glyph': '🏠',
        'colour': 'C62828',
        'ink': 'FFFFFF',
      });
      expect(shown[repairs.id], {
        'id': repairs.id,
        'kind': 'topic',
        'name': 'Repairs',
        'within': 'Home',
        'glyph': '🔧',
        'colour': 'C62828',
        'ink': 'FFFFFF',
      });
      // Without an icon or a colour.
      expect(shown[bills.id]?['glyph'], topicGlyph);
      expect(shown[work.id], {
        'id': work.id,
        'kind': 'area',
        'name': 'Work',
        'glyph': areaGlyph,
      });
      expect(shown[roof.id], {
        'id': roof.id,
        'kind': 'note',
        'name': 'Fix the roof',
        'within': 'Home / Repairs',
        'glyph': noteGlyph,
        'colour': 'C62828',
        'ink': 'FFFFFF',
      });
      expect(shown[loose.id], {
        'id': loose.id,
        'kind': 'note',
        'name': 'Call Anna',
        'glyph': noteGlyph,
      });
      // Version 1 writes no `v` (ADR 0034).
      expect(list.toMap().containsKey('v'), isFalse);
      expect(list.toMap()['locked'], 'Locked');
      expect(list.toMap()['gone'], 'Not available here');
    });

    test('keeps of a locked Area, its Topics and its starred Notes only '
        'what they are, open or not', () {
      final vault = places.addArea('Passwords');
      places.setColour(vault.id, '1565C0');
      final bank = places.addTopic(vault.id, 'Bank');
      final pin = notes.capture('Card PIN 1234', place: bank.id);
      store
        ..setStarred(pin.id, true)
        ..setPin('2468', iterations: 10)
        ..setAreaLocked(vault.id, true);

      final shown = byId(PlaceWidgetList.of(store, en));

      expect(shown[vault.id], {'id': vault.id, 'kind': 'area', 'locked': true});
      expect(shown[bank.id], {'id': bank.id, 'kind': 'topic', 'locked': true});
      expect(shown[pin.id], {'id': pin.id, 'kind': 'note', 'locked': true});
      expect(
        PlaceWidgetList.of(store, en).toMap().toString(),
        isNot(anyOf(contains('Passwords'), contains('Bank'), contains('PIN'))),
      );
    });

    test('names a Starter Set place and "Locked" in the reader\'s '
        'language', () {
      places.plantStarterSet({'household'});
      final list = PlaceWidgetList.of(store, de);
      expect(list.locked, 'Gesperrt');
      expect(list.gone, 'Hier nicht verfügbar');
      expect(
        list.places.first.name,
        isNot(PlaceWidgetList.of(store, en).places.first.name),
      );
    });

    test('has a glyph for every icon an Area or Topic can carry', () {
      for (final key in areaIcons) {
        expect(placeGlyph(key), isNotNull, reason: key);
      }
      expect(placeGlyph(null), isNull);
      expect(placeGlyph('gone'), isNull);
    });

    test('writes dark words on a light colour and white on a dark one', () {
      expect(inkOn('F9A825'), '1B1F1E');
      expect(inkOn('AED581'), '1B1F1E');
      expect(inkOn('C62828'), 'FFFFFF');
      expect(inkOn('283593'), 'FFFFFF');
    });
  });

  group('a tap', () {
    test('reads as the link of a Note, or of an Area or Topic', () {
      final note = placeLink('note', 'note:a:1');
      expect(note?.kind, AppLinkKind.note);
      expect(note?.target, 'note:a:1');
      final topic = placeLink('area', 'topic:b');
      expect(topic?.kind, AppLinkKind.place);
      expect(topic?.target, 'topic:b');
      expect(placeLink('note', ''), isNull);
      expect(placeLink('settings', 'x'), isNull);
      expect(placeLink(null, null), isNull);
    });
  });

  group('the app', () {
    late FakeAlarms alarms;

    setUp(() => alarms = FakeAlarms());

    Future<void> start(WidgetTester tester) async {
      await tester.pumpWidget(
        OldBrainFixApp(
          store: store,
          alarms: alarms,
          lock: const NoBiometrics(),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('hands the list over on start and again only when it '
        'changed', (tester) async {
      final home = places.addArea('Home');
      await start(tester);
      expect(alarms.places, isNotEmpty);
      expect(byId(alarms.places.last)[home.id]?['name'], 'Home');
      final handed = alarms.places.length;

      notes.capture('nees mor sauce');
      await tester.pumpAndSettle();
      expect(alarms.places, hasLength(handed));

      places.rename(home.id, 'House');
      await tester.pumpAndSettle();
      expect(alarms.places, hasLength(handed + 1));
      expect(byId(alarms.places.last)[home.id]?['name'], 'House');
    });

    testWidgets('a tapped Topic opens its page, a tapped Note its editor', (
      tester,
    ) async {
      final home = places.addArea('Home');
      final repairs = places.addTopic(home.id, 'Repairs');
      final roof = notes.capture('Fix the roof', place: repairs.id);
      await start(tester);

      alarms.tapPlace(AppLink(AppLinkKind.place, repairs.id));
      await tester.pumpAndSettle();
      expect(find.byType(TopicScreen), findsOneWidget);

      alarms.tapPlace(AppLink(AppLinkKind.note, roof.id));
      await tester.pumpAndSettle();
      expect(find.byType(NoteEditorScreen), findsOneWidget);
    });

    testWidgets('a tapped place that is gone says so at the top', (
      tester,
    ) async {
      await start(tester);
      alarms.tapPlace(const AppLink(AppLinkKind.place, 'area:gone'));
      await tester.pumpAndSettle();
      expect(find.byType(AreaScreen), findsNothing);
      expect(find.text('Not available here'), findsOneWidget);
    });

    testWidgets('a place in a locked Area asks for the PIN, then opens', (
      tester,
    ) async {
      final vault = places.addArea('Passwords');
      store
        ..setPin('2468', iterations: 10)
        ..setAreaLocked(vault.id, true);
      await start(tester);
      expect(byId(alarms.places.last)[vault.id]?['locked'], isTrue);

      alarms.tapPlace(AppLink(AppLinkKind.place, vault.id));
      await tester.pumpAndSettle();
      expect(find.byType(AreaScreen), findsNothing);
      expect(find.byKey(const ValueKey('pinField')), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('pinField')), '2468');
      await tester.tap(find.text('Unlock').last);
      await tester.pumpAndSettle();
      expect(find.byType(AreaScreen), findsOneWidget);
    });

    testWidgets('a place tapped behind the App Lock opens once unlocked', (
      tester,
    ) async {
      final home = places.addArea('Home');
      store
        ..setPin('2468', iterations: 10)
        ..appLockOn = true;
      await start(tester);

      alarms.tapPlace(AppLink(AppLinkKind.place, home.id));
      await tester.pumpAndSettle();
      expect(find.byType(AreaScreen), findsNothing);

      await tester.enterText(find.byKey(const ValueKey('lockPin')), '2468');
      await tester.tap(find.byKey(const ValueKey('unlockPin')));
      await tester.pumpAndSettle();
      expect(find.byType(AreaScreen), findsOneWidget);
    });
  });

  test('locking an Area hands the list over again, masked', () async {
    final vault = places.addArea('Passwords');
    final alarms = FakeAlarms();
    final sync = AlarmSync(
      store: store,
      platform: alarms,
      wallClock: deviceWallClock,
    );
    addTearDown(sync.dispose);
    sync.setTexts(en, 'en');
    await sync.refresh();
    await sync.settle();
    expect(byId(alarms.places.last)[vault.id]?['name'], 'Passwords');

    store
      ..setPin('2468', iterations: 10)
      ..setAreaLocked(vault.id, true);
    // As the Area Locks' page does after a change.
    await sync.refresh();
    await sync.settle();
    expect(byId(alarms.places.last)[vault.id], {
      'id': vault.id,
      'kind': 'area',
      'locked': true,
    });
  });
}
