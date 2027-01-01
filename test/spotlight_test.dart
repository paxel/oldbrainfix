import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/l10n.dart';
import 'package:oldbrainfix/src/agenda_reader.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/appointments.dart';
import 'package:oldbrainfix/src/routine_editor_screen.dart'
    show deviceWallClock;
import 'package:oldbrainfix/src/spotlight.dart';
import 'package:oldbrainfix/src/settings_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'fake_appointments.dart';
import 'fake_profile.dart';
import 'open_settings.dart';

/// The tips of 0.7.0's new things (obf-1043): never in [before070].
const _new070 = {
  'agenda': ['agenda-quiet'],
  'capture': ['capture-more'],
  'editor': ['editor-remind', 'editor-code-language', 'editor-linked-from'],
  'routine': ['routine-heads-ups'],
  'settings': ['settings-show-tips'],
  // Code languages left the Settings for their own page (obf-1285).
  'code-languages': ['settings-grammar'],
};

/// The tips of 1.0.0's new things (obf-1214): never in [before070]
/// either, so an updated Device shows them once.
const _new100 = {
  'editor': ['editor-favourite', 'editor-format-bar', 'editor-login-code'],
  // The Areas list's 'areas-favourites' and 'areas-grooming' left with
  // their rows for the Dashboard (obf-1278).
  'selection': ['selection-all'],
  'settings': ['settings-passwords'],
};

/// The tips of 1.1.0's new things: never in [before070] either.
const _new110 = {
  'ask': ['ask-model', 'ask-new-chat'],
  'calendar': ['calendar-agenda'],
  'grooming': ['grooming-empty-places'],
  'routine': ['routine-ring', 'routine-own-sound'],
  // Categories left the Settings for the Finances page (obf-1283).
  'finances': ['settings-categories'],
  'editor': [
    'editor-show-formatted',
    'editor-rich-paste',
    'editor-split',
    'editor-section-more',
    'editor-relate',
    'editor-parts',
    'editor-person',
    'editor-person-birthday',
    'editor-account',
    'editor-import-statement',
  ],
};

/// The tips of 1.2.0's new things: never in [before070] either.
const _new120 = {
  'dashboard': [
    'dashboard-buttons',
    // The Kind buttons (obf-1299).
    'dashboard-kinds',
    'dashboard-quick',
    'dashboard-favourites',
  ],
  'finances': ['finances-actions'],
  // The paired Devices' Sync now (obf-1298).
  'sync': ['sync-now'],
};

/// The tips of 1.2.1's changed things: never in [before070] either. The
/// Agenda's "+" came back making Reminders, Routines and Sessions
/// (obf-1304), its tip under an id of its own; its days fold
/// (obf-1305).
const _new121 = {
  'agenda': ['agenda-add', 'agenda-fold'],
};

/// The tips of 1.3.0's new things: never in [before070] either. The
/// Date format under Look (obf-1328), Pause and Resume on the page
/// Running (obf-1325), the place widget (obf-1329), and Mail on the
/// Imports (obf-1323).
const _new130 = {
  // The date format (obf-1328) and the first day of the week (obf-1376).
  'settings': ['settings-date-style', 'settings-first-day'],
  'running': ['running-pause'],
  // Pause… in the Routine editor (obf-1378).
  'routine': ['routine-pause'],
  // A Person's bank accounts (obf-1363).
  'editor': ['editor-bank-accounts'],
  // Add card… on the Finances page (obf-1379).
  'finances': ['finances-add-card'],
  // The place widget (obf-1329), on the Favourites' heading.
  'dashboard': ['dashboard-place-widget'],
  // The Mailbox (obf-1323), on the Imports' Mail.
  'imports': ['imports-mail'],
};

/// The tips of 1.3.1's new things: never in [before070] either.
const _new131 = {
  // The ⋮ of an Attachment's row (obf-1401).
  'area': ['attachment-menu'],
};

/// The tips of 1.3.3's new things: never in [before070] either.
const _new133 = {
  // Turning a wide Note sideways (obf-1420).
  'editor': ['editor-turn'],
  // Two versions beside each other (obf-1421).
  'ask': ['ask-side-by-side'],
  // Large symbols over small text (obf-1422), and the way back after a
  // forgotten PIN (obf-1427).
  'settings': ['settings-pictograms', 'settings-app-lock'],
  // One emoji as the icon of an Area or a Topic (obf-1426).
  'area-look': ['own-emoji'],
};

/// The tips [before070] names whose element left its screen since, so
/// its screen has them no more: the Profile picture left the Agenda's
/// bar for the Dashboard (obf-1276), and the capture "+" left the Agenda
/// for the Dashboard's Quick section (obf-1277), and the folder left the
/// Agenda's bar (obf-1279).
const _gone = {'agenda-profile', 'agenda-plus', 'agenda-browse'};

Set<String> _seen(Store store, String screen) => {
  for (final id in seenSpotlights(store, screen).split(','))
    if (id.isNotEmpty) id,
};

/// Reads as [InlineAgendaReader] does, but hands the Agenda's rows over
/// a moment later, as the app's isolate does (#207).
class _LateReader implements AgendaReader {
  const _LateReader();

  static const _inline = InlineAgendaReader();

  @override
  FutureOr<AgendaLoad> load(
    Store store,
    WallClock wallClock,
    UnitSystem system,
  ) {
    final load = _inline.load(store, wallClock, system);
    return Future.delayed(const Duration(seconds: 1), () => load);
  }

  @override
  FutureOr<AgendaLoad> read(
    Store store,
    WallClock wallClock,
    UnitSystem system,
  ) => _inline.read(store, wallClock, system);

  @override
  FutureOr<AlarmPlanRead> plan(
    Store store,
    WallClock wallClock,
    AppLocalizations t,
    String locale,
  ) => _inline.plan(store, wallClock, t, locale);
}

/// A word holds a letter or a digit; "+" and "…" are none.
int _words(String text) => text
    .split(RegExp(r'\s+'))
    .where((w) => w.contains(RegExp(r'[\p{L}\p{N}]', unicode: true)))
    .length;

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final de = lookupAppLocalizations(const Locale('de'));

  group('the manifest', () {
    test('holds each id once, with one short sentence in English and '
        'German', () {
      final ids = [
        for (final items in spotlightManifest.values)
          for (final item in items) item.id,
      ];
      expect(ids.toSet(), hasLength(ids.length));
      for (final items in spotlightManifest.values) {
        for (final item in items) {
          for (final t in [en, de]) {
            final text = item.text(t);
            expect(text, isNotEmpty, reason: item.id);
            expect(_words(text), lessThanOrEqualTo(15), reason: text);
          }
        }
      }
    });

    test('before070 names only tips its screen has, none of 0.7.0', () {
      for (final MapEntry(key: screen, value: ids) in before070.entries) {
        final items = {
          for (final item in spotlightManifest[screen] ?? <SpotlightItem>[])
            item.id,
        };
        for (final id in ids) {
          if (_gone.contains(id)) continue;
          expect(items, contains(id), reason: '$screen: $id');
        }
      }
      // Each map on its own: a screen with tips in several releases is a
      // key of each.
      for (final added in [
        _new070,
        _new100,
        _new110,
        _new120,
        _new121,
        _new130,
        _new131,
        _new133,
      ]) {
        for (final MapEntry(key: screen, value: ids) in added.entries) {
          for (final id in ids) {
            expect(spotlightScreenOf(id), screen, reason: id);
            expect(before070[screen] ?? const [], isNot(contains(id)));
          }
        }
      }
    });

    test('due is what was not shown, in the manifest order', () {
      final items = spotlightManifest['agenda']!;
      expect(
        [for (final item in dueSpotlights('agenda-today', items)) item.id],
        ['agenda-add', 'agenda-unsorted', 'agenda-quiet', 'agenda-fold'],
      );
      expect(dueSpotlights('', items), hasLength(items.length));
    });
  });

  group('marks', () {
    late Store store;

    setUp(() => store = Store.inMemory());
    tearDown(() => store.close());

    test('a fresh Device keeps every tip due', () {
      seedSpotlights(store, firstStartDue: true);
      for (final screen in spotlightManifest.keys) {
        expect(_seen(store, screen), isEmpty, reason: screen);
      }
      expect(store.localSetting(spotlightsStartedKey), '1');
    });

    test('an upgraded Device counts what 0.6.1 had as shown; the tips of '
        '0.7.0 stay due', () {
      seedSpotlights(store, firstStartDue: false);
      for (final MapEntry(key: screen, value: ids) in before070.entries) {
        expect(_seen(store, screen), ids.toSet(), reason: screen);
      }
      for (final MapEntry(key: screen, value: ids) in {
        ..._new070,
        ..._new100,
      }.entries) {
        final due = {
          for (final item in dueSpotlights(
            seenSpotlights(store, screen),
            spotlightManifest[screen]!,
          ))
            item.id,
        };
        expect(due, containsAll(ids), reason: screen);
      }
      expect(store.localSetting(spotlightsStartedKey), '1');
    });

    test('seeding runs once: Show tips again is not undone by a '
        'restart', () {
      seedSpotlights(store, firstStartDue: false);
      resetSpotlights(store);
      expect(store.localSetting(spotlightsStartedKey), '1');
      seedSpotlights(store, firstStartDue: false);
      for (final screen in spotlightManifest.keys) {
        expect(_seen(store, screen), isEmpty, reason: screen);
      }
    });

    test('the harness marks every tip of every screen shown', () {
      markAllSpotlightsSeen(store);
      for (final MapEntry(key: screen, value: items)
          in spotlightManifest.entries) {
        expect(
          dueSpotlights(seenSpotlights(store, screen), items),
          isEmpty,
          reason: screen,
        );
      }
    });

    test('Show tips is on by default, kept off under tipsOff, and Show '
        'tips again switches it on', () {
      final tips = TipsSwitch.of(store);
      expect(tips.value, isTrue);
      expect(TipsSwitch.of(store), same(tips));
      tips.set(false);
      expect(tips.value, isFalse);
      expect(store.localSetting(tipsOffKey), 'true');
      markSpotlightsSeen(store, 'agenda', ['agenda-today']);
      resetSpotlights(store);
      expect(tips.value, isTrue);
      expect(store.localSetting(tipsOffKey), isNull);
      expect(_seen(store, 'agenda'), isEmpty);
    });

    test('marks add to those there', () {
      markSpotlightsSeen(store, 'agenda', ['agenda-quiet']);
      markSpotlightsSeen(store, 'agenda', ['agenda-today', 'agenda-quiet']);
      expect(_seen(store, 'agenda'), {'agenda-quiet', 'agenda-today'});
    });
  });

  group('placement', () {
    const screen = Size(400, 800);

    void inside(Rect target) {
      final place = tipPlacement(target, screen);
      final top = place.top ?? screen.height - place.bottom! - tipMinHeight;
      final card = Rect.fromLTWH(place.left, top, place.width, tipMinHeight);
      expect(place.left, greaterThanOrEqualTo(tipMargin - 0.001));
      expect(
        place.left + place.width,
        lessThanOrEqualTo(screen.width - tipMargin + 0.001),
      );
      expect(card.top, greaterThanOrEqualTo(tipMargin - 0.001));
      expect(card.bottom, lessThanOrEqualTo(screen.height - tipMargin + 0.001));
      expect(card.overlaps(target), isFalse, reason: '$target');
    }

    test('a card stays inside the screen and off a small target', () {
      inside(const Rect.fromLTWH(340, 8, 48, 48));
      inside(const Rect.fromLTWH(0, 0, 48, 48));
      inside(const Rect.fromLTWH(330, 720, 56, 56));
      inside(const Rect.fromLTWH(16, 380, 368, 48));
      inside(const Rect.fromLTWH(-20, 790, 60, 40));
    });

    test('a card is no wider than 400 on a wide screen', () {
      final place = tipPlacement(
        const Rect.fromLTWH(600, 100, 48, 48),
        const Size(1200, 800),
      );
      expect(place.width, tipMaxWidth);
    });
  });

  group('a tour', () {
    late Store store;
    late ValueNotifier<bool> unsorted;

    setUp(() {
      store = Store.inMemory();
      unsorted = ValueNotifier(false);
    });
    tearDown(() {
      unsorted.dispose();
      store.close();
    });

    /// A page with three of the Agenda's anchors; the Unsorted count only
    /// while [unsorted] says so, Quiet today last in the bar.
    Widget host({bool scope = true, bool held = false}) => MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      navigatorObservers: [spotlightRoutes],
      builder: scope
          ? (context, child) => SpotlightScope(
              store: store,
              child: child ?? const SizedBox.shrink(),
            )
          : null,
      home: SpotlightHold(
        held: held,
        child: Scaffold(
          appBar: AppBar(
            actions: [
              Spotlight(
                id: 'agenda-quiet',
                child: IconButton(
                  onPressed: () {},
                  icon: const Icon(Icons.notifications_off_outlined),
                ),
              ),
            ],
          ),
          body: ListView(
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: unsorted,
                builder: (_, on, _) => on
                    ? const Spotlight(
                        id: 'agenda-unsorted',
                        child: SizedBox(height: 48, child: Text('3 Unsorted')),
                      )
                    : const SizedBox.shrink(),
              ),
              const Spotlight(
                id: 'agenda-today',
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Today'),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final tip = find.byType(SpotlightTip);
    final next = find.byKey(const ValueKey('spotNext'));
    final skip = find.byKey(const ValueKey('spotSkip'));

    testWidgets('none runs without the scope', (tester) async {
      await tester.pumpWidget(host(scope: false));
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
      expect(_seen(store, 'agenda'), isEmpty);
    });

    testWidgets('each tip is marked before it shows; Next chains, the '
        'last says Got it, an absent element stays due', (tester) async {
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaToday), findsOneWidget);
      expect(_seen(store, 'agenda'), {'agenda-today'});
      expect(find.text(en.spotNext), findsOneWidget);
      expect(find.text(en.spotSkip), findsOneWidget);

      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaQuiet), findsOneWidget);
      expect(find.text(en.spotDone), findsOneWidget);

      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
      expect(_seen(store, 'agenda'), {'agenda-today', 'agenda-quiet'});
    });

    testWidgets('an element that shows later gets its tip then, once', (
      tester,
    ) async {
      markSpotlightsSeen(store, 'agenda', ['agenda-today', 'agenda-quiet']);
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(tip, findsNothing);

      unsorted.value = true;
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaUnsorted), findsOneWidget);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(tip, findsNothing);

      unsorted.value = false;
      await tester.pumpAndSettle();
      unsorted.value = true;
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
    });

    testWidgets('a tip follows its element when the page moves it in a '
        'later frame (obf-1214)', (tester) async {
      markSpotlightsSeen(store, 'agenda', ['agenda-unsorted', 'agenda-quiet']);
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaToday), findsOneWidget);
      final card = find.byKey(const ValueKey('spotCard'));
      final before = tester.getRect(card);

      // The Unsorted count comes in above it: Today moves down by 48.
      unsorted.value = true;
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaToday), findsOneWidget);
      expect(tester.getRect(card).top, before.top + 48);
    });

    testWidgets('a page pushed over a tip stays; back, the tip still '
        'answers (obf-1214)', (tester) async {
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaToday), findsOneWidget);
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      navigator
          .push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('on top')),
            ),
          )
          .ignore();
      await tester.pumpAndSettle();
      expect(find.text('on top'), findsOneWidget);

      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaToday), findsOneWidget);
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaQuiet), findsOneWidget);
    });

    testWidgets('a tip whose element leaves the page closes (obf-1214)', (
      tester,
    ) async {
      markSpotlightsSeen(store, 'agenda', ['agenda-today']);
      unsorted.value = true;
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaUnsorted), findsOneWidget);

      unsorted.value = false;
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaUnsorted), findsNothing);
    });

    testWidgets('an element not on gets no tip until it is on '
        '(obf-1214)', (tester) async {
      final on = ValueNotifier(false);
      addTearDown(on.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          navigatorObservers: [spotlightRoutes],
          builder: (context, child) => SpotlightScope(
            store: store,
            child: child ?? const SizedBox.shrink(),
          ),
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: on,
              builder: (_, shows, _) => Spotlight(
                id: 'editor-format-bar',
                on: shows,
                child: const TextField(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
      expect(_seen(store, 'editor'), isEmpty);

      on.value = true;
      await tester.pumpAndSettle();
      expect(find.text(en.spotEditorFormatBar), findsOneWidget);
    });

    testWidgets('Skip ends the tour and marks the rest shown; an absent '
        'element stays due', (tester) async {
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      await tester.tap(skip);
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
      expect(_seen(store, 'agenda'), {'agenda-today', 'agenda-quiet'});
    });

    testWidgets('with Show tips off no tip shows and none is marked; on '
        'again, they show', (tester) async {
      TipsSwitch.of(store).set(false);
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
      expect(_seen(store, 'agenda'), isEmpty);

      // A new thing neither.
      unsorted.value = true;
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
      expect(_seen(store, 'agenda'), isEmpty);

      TipsSwitch.of(store).set(true);
      await tester.pumpWidget(host(held: true));
      await tester.pumpAndSettle();
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaToday), findsOneWidget);
    });

    testWidgets('No more tips switches Show tips off at once; the rest '
        'stays due', (tester) async {
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(find.text(en.spotNoMoreTips), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spotOff')));
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
      expect(TipsSwitch.of(store).value, isFalse);
      expect(store.localSetting(tipsOffKey), 'true');
      expect(_seen(store, 'agenda'), {'agenda-today'});

      // The page coming back on top shows none.
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaitedPush(navigator);
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
    });

    testWidgets('a German card with its three buttons stays inside a '
        'narrow screen with large text', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final (target, scale, text) in [
        (const Rect.fromLTWH(260, 580, 56, 56), 1.3, de.spotSettingsTipsSwitch),
        (const Rect.fromLTWH(260, 4, 56, 48), 1.3, de.spotSettingsTipsSwitch),
        // Tall, with little room below: the card sits at its lowest, and
        // its buttons, a row each, fit the room it keeps.
        (const Rect.fromLTWH(16, 40, 288, 420), 1.0, de.spotNext),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child ?? const SizedBox.shrink(),
            ),
            home: SpotlightTip(
              key: ValueKey(target),
              target: target,
              text: text,
              isLast: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final card = tester.getRect(find.byKey(const ValueKey('spotCard')));
        expect(card.top, greaterThanOrEqualTo(0), reason: '$target');
        expect(card.bottom, lessThanOrEqualTo(640), reason: '$target');
        expect(find.text(de.spotNoMoreTips), findsOneWidget);
      }
    });

    testWidgets('a tap outside the card ends the tour', (tester) async {
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(tip, findsOneWidget);
      // Left of the card, which keeps 24 from the edge.
      await tester.tapAt(const Offset(4, 300));
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
      expect(_seen(store, 'agenda'), hasLength(2));
    });

    testWidgets('Back ends the tour', (tester) async {
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(tip, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
      expect(_seen(store, 'agenda'), hasLength(2));
    });

    testWidgets('the card sits beside its element, inside the screen', (
      tester,
    ) async {
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      final card = tester.getRect(find.byKey(const ValueKey('spotCard')));
      final today = tester.getRect(find.text('Today'));
      final size = tester.getSize(find.byType(Scaffold));
      expect(card.overlaps(today), isFalse);
      expect(card.left, greaterThanOrEqualTo(0));
      expect(card.top, greaterThanOrEqualTo(0));
      expect(card.right, lessThanOrEqualTo(size.width));
      expect(card.bottom, lessThanOrEqualTo(size.height));
    });

    testWidgets('a held page shows its tips once it is let go', (tester) async {
      await tester.pumpWidget(host(held: true));
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
      expect(_seen(store, 'agenda'), isEmpty);

      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaToday), findsOneWidget);
    });

    testWidgets('all marked, nothing shows', (tester) async {
      markAllSpotlightsSeen(store);
      unsorted.value = true;
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
    });

    testWidgets('a page on top holds the tour of the one under it', (
      tester,
    ) async {
      markAllSpotlightsSeen(store);
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaitedPush(navigator);
      await tester.pumpAndSettle();
      resetSpotlights(store);
      unsorted.value = true;
      await tester.pumpAndSettle();
      expect(tip, findsNothing);

      // Back on top, its tips still due show.
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaToday), findsOneWidget);
    });
  });

  group('the app', () {
    late Store store;

    setUp(() => store = Store.inMemory()..alarmSetupDone = true);
    tearDown(() => store.close());

    Future<void> start(
      WidgetTester tester, {
      bool spotlights = true,
      AgendaReader? reader,
      AppointmentSource appointments = const NoAppointments(),
    }) async {
      tester.platformDispatcher.localesTestValue = [const Locale('en')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await tester.pumpWidget(
        OldBrainFixApp(
          store: store,
          alarms: FakeAlarms(),
          profile: FakeProfilePlatform(name: 'Pixel'),
          spotlights: spotlights,
          agendaReader: reader ?? const InlineAgendaReader(),
          appointments: appointments,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows no tip unless main.dart switches them on', (
      tester,
    ) async {
      store.starterSetOffered = true;
      await start(tester, spotlights: false);
      expect(find.byType(SpotlightTip), findsNothing);
      expect(store.localSetting(spotlightsStartedKey), isNull);
    });

    testWidgets('an upgraded Device sees on the Agenda only the tips of '
        'what is new', (tester) async {
      store.starterSetOffered = true;
      await start(tester);
      // The "+" came back (obf-1304), its tip under an id of its own.
      expect(find.text(en.spotAgendaAdd), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spotNext')));
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaQuiet), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spotNext')));
      await tester.pumpAndSettle();
      // The days fold (obf-1305), on the first one folded.
      expect(find.text(en.spotAgendaFold), findsOneWidget);
      expect(find.text(en.spotDone), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spotNext')));
      await tester.pumpAndSettle();
      expect(find.byType(SpotlightTip), findsNothing);
    });

    testWidgets('the Calendar page explains its switch for the Agenda\'s '
        'appointments (obf-1248)', (tester) async {
      store.starterSetOffered = true;
      seedSpotlights(store, firstStartDue: false);
      markAllSpotlightsSeen(store);
      store.removeLocalSetting(spotlightKey('calendar'));
      await start(tester, appointments: FakeAppointments());
      await tester.tap(find.byKey(const ValueKey('monthCalendar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('calendarPage')));
      await tester.pumpAndSettle();
      expect(find.text(en.spotCalendarAgenda), findsOneWidget);
      expect(find.text(en.spotDone), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spotNext')));
      await tester.pumpAndSettle();
      expect(find.byType(SpotlightTip), findsNothing);
      expect(_seen(store, 'calendar'), {'calendar-agenda'});
    });

    testWidgets('a list of cards explains the ⋮ of an Attachment once, '
        'however many rows show (obf-1401)', (tester) async {
      store.starterSetOffered = true;
      final notes = Notes(store);
      for (final name in ['Plan.zip', 'Photos.zip']) {
        notes.capture(
          'Note with $name',
          files: [NewFile(name: name, bytes: utf8.encode(name))],
        );
      }
      seedSpotlights(store, firstStartDue: false);
      markAllSpotlightsSeen(store);
      store.removeLocalSetting(spotlightKey('area'));
      markSpotlightsSeen(store, 'area', [
        for (final item in spotlightManifest['area']!)
          if (item.id != 'attachment-menu') item.id,
      ]);
      await start(tester);
      await swipeToAreas(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(en.allNotesTitle));
      await tester.pumpAndSettle();
      expect(find.byTooltip(en.attachmentMenu('Plan.zip')), findsOneWidget);
      expect(find.byTooltip(en.attachmentMenu('Photos.zip')), findsOneWidget);
      expect(find.text(en.spotAttachmentMenu), findsOneWidget);
      expect(find.text(en.spotDone), findsOneWidget);
      expect(_seen(store, 'area'), contains('attachment-menu'));
      await tester.tap(find.byKey(const ValueKey('spotNext')));
      await tester.pumpAndSettle();
      expect(find.byType(SpotlightTip), findsNothing);
    });

    testWidgets('the Note editor shows its new tips in place: Favourite, '
        'then the Format bar\'s on the text (obf-1214)', (tester) async {
      store.starterSetOffered = true;
      Notes(store).capture('Buy milk');
      seedSpotlights(store, firstStartDue: false);
      markAllSpotlightsSeen(store);
      store.removeLocalSetting(spotlightKey('editor'));
      markSpotlightsSeen(store, 'editor', [
        for (final item in spotlightManifest['editor']!)
          if (!{'editor-favourite', 'editor-format-bar'}.contains(item.id))
            item.id,
      ]);
      await start(tester);
      await swipeToAreas(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(en.allNotesTitle));
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Buy milk').first);
      await tester.pumpAndSettle();
      expect(find.text(en.spotEditorFavourite), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spotNext')));
      await tester.pumpAndSettle();
      // The text lost its focus to the card, and the tip stays.
      expect(find.text(en.spotEditorFormatBar), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text(en.spotEditorFormatBar), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spotNext')));
      await tester.pumpAndSettle();
      expect(find.byType(SpotlightTip), findsNothing);
    });

    testWidgets('the Note editor explains Show as formatted text under a '
        'text read out as Markdown (obf-1235)', (tester) async {
      store.starterSetOffered = true;
      Notes(store).capture('Lease\n\n${ExtractedText.header}\n# Rent');
      seedSpotlights(store, firstStartDue: false);
      markAllSpotlightsSeen(store);
      store.removeLocalSetting(spotlightKey('editor'));
      markSpotlightsSeen(store, 'editor', [
        for (final item in spotlightManifest['editor']!)
          if (item.id != 'editor-show-formatted') item.id,
      ]);
      await start(tester);
      await swipeToAreas(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(en.allNotesTitle));
      await tester.pumpAndSettle();
      await tester.longPress(find.textContaining('Lease').first);
      await tester.pumpAndSettle();
      expect(find.text(en.spotEditorShowFormatted), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spotNext')));
      await tester.pumpAndSettle();
      expect(find.byType(SpotlightTip), findsNothing);
      expect(_seen(store, 'editor'), contains('editor-show-formatted'));
    });

    testWidgets('the Note editor explains a rich paste on the text it goes '
        'into (obf-1174)', (tester) async {
      store.starterSetOffered = true;
      Notes(store).capture('Plan');
      seedSpotlights(store, firstStartDue: false);
      markAllSpotlightsSeen(store);
      store.removeLocalSetting(spotlightKey('editor'));
      markSpotlightsSeen(store, 'editor', [
        for (final item in spotlightManifest['editor']!)
          if (item.id != 'editor-rich-paste') item.id,
      ]);
      await start(tester);
      await swipeToAreas(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(en.allNotesTitle));
      await tester.pumpAndSettle();
      await tester.longPress(find.textContaining('Plan').first);
      await tester.pumpAndSettle();
      expect(find.text(en.spotEditorRichPaste), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spotNext')));
      await tester.pumpAndSettle();
      expect(find.byType(SpotlightTip), findsNothing);
      expect(_seen(store, 'editor'), contains('editor-rich-paste'));
    });

    testWidgets('the Note editor explains Split to own Note on the text '
        'marked in it (obf-1236)', (tester) async {
      store.starterSetOffered = true;
      Notes(store).capture('Plan');
      seedSpotlights(store, firstStartDue: false);
      markAllSpotlightsSeen(store);
      store.removeLocalSetting(spotlightKey('editor'));
      markSpotlightsSeen(store, 'editor', [
        for (final item in spotlightManifest['editor']!)
          if (item.id != 'editor-split') item.id,
      ]);
      await start(tester);
      await swipeToAreas(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(en.allNotesTitle));
      await tester.pumpAndSettle();
      await tester.longPress(find.textContaining('Plan').first);
      await tester.pumpAndSettle();
      expect(find.text(en.spotEditorSplit), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spotNext')));
      await tester.pumpAndSettle();
      expect(find.byType(SpotlightTip), findsNothing);
      expect(_seen(store, 'editor'), contains('editor-split'));
    });

    testWidgets('the Note editor explains Relate to… in its Add group '
        '(obf-1237)', (tester) async {
      store.starterSetOffered = true;
      Notes(store).capture('Plan');
      seedSpotlights(store, firstStartDue: false);
      markAllSpotlightsSeen(store);
      store.removeLocalSetting(spotlightKey('editor'));
      markSpotlightsSeen(store, 'editor', [
        for (final item in spotlightManifest['editor']!)
          if (item.id != 'editor-relate') item.id,
      ]);
      await start(tester);
      await swipeToAreas(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(en.allNotesTitle));
      await tester.pumpAndSettle();
      await tester.longPress(find.textContaining('Plan').first);
      await tester.pumpAndSettle();
      expect(find.text(en.spotEditorRelate), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spotNext')));
      await tester.pumpAndSettle();
      expect(find.byType(SpotlightTip), findsNothing);
      expect(_seen(store, 'editor'), contains('editor-relate'));
    });

    testWidgets('the Note editor explains the parts below a Note at its '
        'first part (obf-1238)', (tester) async {
      store.starterSetOffered = true;
      final trip = Notes(store).capture('Trip to Rome').id;
      for (final day in ['Day one', 'Day two']) {
        Relations(store)
            .relate(Notes(store).capture(day).id, trip, RelationKinds.partOf);
      }
      seedSpotlights(store, firstStartDue: false);
      markAllSpotlightsSeen(store);
      store.removeLocalSetting(spotlightKey('editor'));
      markSpotlightsSeen(store, 'editor', [
        for (final item in spotlightManifest['editor']!)
          if (item.id != 'editor-parts') item.id,
      ]);
      await start(tester);
      await swipeToAreas(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(en.allNotesTitle));
      await tester.pumpAndSettle();
      await tester.longPress(find.textContaining('Trip to Rome').first);
      await tester.pumpAndSettle();
      expect(find.text(en.spotEditorParts), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spotNext')));
      await tester.pumpAndSettle();
      expect(find.byType(SpotlightTip), findsNothing);
      expect(_seen(store, 'editor'), contains('editor-parts'));
    });

    testWidgets('on a quiet day the Quiet today tip does not show, and '
        'stays due, while the Agenda reads late (obf-1214)', (tester) async {
      store.starterSetOffered = true;
      store.quietToday(deviceWallClock);
      await start(tester, reader: const _LateReader());
      // Nothing shows while the rows are on their way.
      expect(find.byType(SpotlightTip), findsNothing);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('quietDayLine')), findsOneWidget);
      // The "+"'s tip (obf-1304) shows, then the folds' (obf-1305), then
      // none.
      expect(find.text(en.spotAgendaAdd), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spotNext')));
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaFold), findsOneWidget);
      expect(find.text(en.spotDone), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spotNext')));
      await tester.pumpAndSettle();
      expect(find.byType(SpotlightTip), findsNothing);
      expect(_seen(store, 'agenda'), isNot(contains('agenda-quiet')));
    });

    testWidgets('a new person gets the Agenda\'s whole tour after the '
        'first start', (tester) async {
      await start(tester);
      expect(find.byType(SpotlightTip), findsNothing);
      await tester.tap(find.byKey(const ValueKey('first-new')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      // The "+" first (obf-1304), then Today.
      expect(find.text(en.spotAgendaAdd), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('spotNext')));
      await tester.pumpAndSettle();
      expect(find.text(en.spotAgendaToday), findsOneWidget);
      expect(store.localSetting(spotlightsStartedKey), '1');
    });

    testWidgets('the Settings switch follows No more tips on a tip over '
        'them, and switches the tips on again', (tester) async {
      store.starterSetOffered = true;
      seedSpotlights(store, firstStartDue: false);
      markAllSpotlightsSeen(store);
      store.removeLocalSetting(spotlightKey('settings'));
      markSpotlightsSeen(store, 'settings', [
        for (final item in spotlightManifest['settings']!)
          if (item.id != 'settings-tips-switch') item.id,
      ]);
      await start(tester);
      await openSettingsPage(tester, SettingsPage.help);
      expect(find.text(en.spotSettingsTipsSwitch), findsOneWidget);
      final on = find.byKey(const ValueKey('tipsOn'));
      expect(tester.widget<Switch>(on).value, isTrue);

      await tester.tap(find.byKey(const ValueKey('spotOff')));
      await tester.pumpAndSettle();
      expect(find.byType(SpotlightTip), findsNothing);
      expect(tester.widget<Switch>(on).value, isFalse);
      expect(store.localSetting(tipsOffKey), 'true');

      await tester.tap(on);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(on).value, isTrue);
      expect(store.localSetting(tipsOffKey), isNull);
    });

    testWidgets('Show tips off is kept on this Device: a new start shows '
        'no tip and the switch off', (tester) async {
      store.setLocalSetting(tipsOffKey, 'true');
      await start(tester);
      await tester.tap(find.byKey(const ValueKey('first-new')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      expect(find.byType(SpotlightTip), findsNothing);
      expect(_seen(store, 'agenda'), isEmpty);
      await openSettingsPage(tester, SettingsPage.help);
      expect(find.byType(SpotlightTip), findsNothing);
      expect(
        tester.widget<Switch>(find.byKey(const ValueKey('tipsOn'))).value,
        isFalse,
      );
    });

    testWidgets('Show tips again with Show tips off switches it on', (
      tester,
    ) async {
      store.starterSetOffered = true;
      seedSpotlights(store, firstStartDue: false);
      markAllSpotlightsSeen(store);
      TipsSwitch.of(store).set(false);
      await start(tester);
      await openSettingsPage(tester, SettingsPage.help);
      final row = find.byKey(const ValueKey('showTips'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text(en.settingsShowTipsDone), findsOneWidget);
      expect(
        tester.widget<Switch>(find.byKey(const ValueKey('tipsOn'))).value,
        isTrue,
      );
      expect(store.localSetting(tipsOffKey), isNull);
    });

    testWidgets('Show tips again brings them back on this Device, without '
        'seeding again', (tester) async {
      store.starterSetOffered = true;
      seedSpotlights(store, firstStartDue: false);
      markAllSpotlightsSeen(store);
      await start(tester);
      expect(find.byType(SpotlightTip), findsNothing);
      await openSettingsPage(tester, SettingsPage.help);
      final row = find.byKey(const ValueKey('showTips'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text(en.settingsShowTipsDone), findsOneWidget);
      for (final screen in spotlightManifest.keys) {
        expect(_seen(store, screen), isEmpty, reason: screen);
      }
      expect(store.localSetting(spotlightsStartedKey), '1');

      // Back on the Dashboard, where the Profile is (obf-1276), its
      // whole tour. Back through Help, Settings and the Profile page; a
      // tip on the way takes a step of its own.
      for (var i = 0; i < 6; i++) {
        if (find.text(en.spotDashboardButtons).evaluate().isNotEmpty) break;
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      expect(find.text(en.spotDashboardButtons), findsOneWidget);
    });
  });
}

/// A plain page on top, its Future left to run.
void unawaitedPush(NavigatorState navigator) {
  navigator
      .push(MaterialPageRoute<void>(builder: (_) => const Scaffold()))
      .ignore();
}
