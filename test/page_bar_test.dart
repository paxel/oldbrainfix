import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/l10n.dart';
import 'package:oldbrainfix/src/look.dart';
import 'package:oldbrainfix/src/import_run.dart';
import 'package:oldbrainfix/src/page_bar.dart';
import 'package:oldbrainfix/src/spotlight.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_import.dart';

/// The narrowest phone width Android supports.
const _narrowest = 320.0;

/// A phone's width and a wide screen's.
const _phone = 432.0;
const _wide = 1000.0;

/// Roboto, the font a phone draws the titles in: the test font's square
/// glyphs are far wider and would measure nothing a phone shows.
Future<void> _loadRoboto() async {
  final runner = Platform.resolvedExecutable;
  final cut = runner.indexOf(
    '${Platform.pathSeparator}bin${Platform.pathSeparator}cache'
    '${Platform.pathSeparator}',
  );
  final root = cut < 0
      ? Platform.environment['FLUTTER_ROOT']!
      : runner.substring(0, cut);
  final dir = Directory(
    [root, 'bin', 'cache', 'artifacts', 'material_fonts'].join('/'),
  );
  final roboto = FontLoader('Roboto');
  for (final file in dir.listSync().whereType<File>()) {
    final name = file.uri.pathSegments.last;
    if (name.startsWith('Roboto-') && name.endsWith('.ttf')) {
      roboto.addFont(file.readAsBytes().then((b) => ByteData.sublistView(b)));
    }
  }
  await roboto.load();
}

/// Every fixed title a phone page shows. Titles made of the user's own
/// words (an Area's, a Topic's or a person's name) end in "…" when
/// longer than the line, as any long text there does.
List<String> _titles(AppLocalizations t) => [
  t.aboutTitle,
  t.addToShoppingList,
  t.agendaCalendarsTitle,
  t.allNotesTitle,
  t.allRoutinesTitle,
  t.appTitle,
  t.areaLocksTitle,
  t.areaOfferTitle,
  t.areaOffersWaitingTitle,
  t.areasTitle,
  t.backupsTitle,
  t.calendarPageTitle,
  t.captureContextTitle,
  t.conflictsTitle,
  t.fileInto,
  t.firstStartDevice,
  t.firstStartTitle,
  t.frogsTitle,
  t.historyTitle,
  t.hostTitle,
  t.mergeInto,
  t.namedPlacesTitle,
  t.newReminder,
  t.newRoutine,
  t.newSession,
  t.noteTitle,
  t.nudgeScreenTitle,
  t.peopleTitle,
  t.personAdd,
  t.photo,
  t.profileCropTitle,
  t.profileExchangeInPerson,
  t.profileTitle,
  t.reminder,
  t.restoreFoundTitle,
  t.restoreOffer,
  t.routine,
  t.sentItemTitle,
  t.sentItemsWaitingTitle,
  t.session,
  t.settingsTitle,
  t.setupTitle,
  t.speechModelTitle,
  t.starterSetTitle,
  t.syncTitle,
  t.tableTitle,
  t.tallyEntry,
  t.tallyField,
  t.tallyNewEntry,
  t.tallyNewField,
  t.trashTitle,
  t.unsorted,
];

/// Opens a page with [title] and [actions] on a screen [width] wide, as a
/// route over another, so it has a way back.
Future<void> _open(
  WidgetTester tester,
  double width, {
  required String title,
  List<Widget> actions = const [],
  Locale locale = const Locale('en'),
  bool fatFingers = false,
  Widget? titleIcon,
  ImportJobs? jobs,
}) async {
  tester.view
    ..physicalSize = Size(width * 2, 1600)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final navigator = GlobalKey<NavigatorState>();
  // A fresh app for each page, not one more route on the last.
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: navigator,
      theme: lookTheme(Brightness.light, fatFingers: fatFingers),
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(),
      builder: (context, child) =>
          jobs == null ? child! : ImportJobsScope(jobs: jobs, child: child!),
    ),
  );
  navigator.currentState!.push(
    MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        appBar: pageBar(
          context,
          title: title,
          titleIcon: titleIcon,
          actions: actions,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_loadRoboto);

  final trash = IconButton(
    tooltip: 'Trash',
    onPressed: () {},
    icon: const Icon(Icons.delete_outline),
  );

  testWidgets('on a phone a title that fits sits beside the buttons, on '
      'their row (obf-1310)', (tester) async {
    await _open(tester, _phone, title: 'Note', actions: [trash]);
    final title = tester.getRect(find.text('Note'));
    final back = tester.getRect(find.byTooltip('Back'));
    final button = tester.getRect(find.byTooltip('Trash'));
    expect(title.center.dy, closeTo(back.center.dy, 1));
    expect(title.center.dy, closeTo(button.center.dy, 1));
    expect(title.left, greaterThan(back.right));
    expect(title.right, lessThan(button.left));
    expect(tester.getSize(find.byType(AppBar)).height, kToolbarHeight);
  });

  testWidgets('on a phone a title too long for beside the buttons is on the '
      'line under them', (tester) async {
    const long = 'A title far too long to stand beside four buttons';
    await _open(
      tester,
      _phone,
      title: long,
      actions: [trash, trash, trash, trash],
    );
    final title = tester.getRect(find.text(long));
    final back = tester.getRect(find.byTooltip('Back'));
    final button = tester.getRect(find.byTooltip('Trash').first);
    expect(title.top, greaterThanOrEqualTo(back.bottom));
    expect(title.top, greaterThanOrEqualTo(button.bottom));
    expect(title.left, lessThan(button.left), reason: 'start-aligned');
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text(long)),
      findsOneWidget,
    );
  });

  testWidgets('a button with words counts as wide as they are', (tester) async {
    // "Rearrange" and the way back leave no room for this title beside it
    // on the narrowest phone, though one button would.
    final done = TextButton(
      onPressed: () {},
      child: const Text('Done with every Area'),
    );
    await _open(tester, _narrowest, title: 'All Notes', actions: [done]);
    final title = tester.getRect(find.text('All Notes'));
    final button = tester.getRect(find.byType(TextButton));
    expect(title.top, greaterThanOrEqualTo(button.bottom));
  });

  testWidgets('on a wide screen the title is beside the buttons', (
    tester,
  ) async {
    await _open(tester, _wide, title: 'Note', actions: [trash]);
    final title = tester.getRect(find.text('Note'));
    final back = tester.getRect(find.byTooltip('Back'));
    final button = tester.getRect(find.byTooltip('Trash'));
    expect(title.center.dy, closeTo(back.center.dy, 1));
    expect(title.center.dy, closeTo(button.center.dy, 1));
    expect(title.left, greaterThan(back.right));
  });

  testWidgets('a page without any button keeps its title on its one row', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(_phone * 2, 1600)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: lookTheme(Brightness.light),
        home: Builder(
          builder: (context) =>
              Scaffold(appBar: pageBar(context, title: 'Lock')),
        ),
      ),
    );
    expect(tester.getSize(find.byType(AppBar)).height, kToolbarHeight);
  });

  for (final language in ['en', 'de']) {
    testWidgets('no fixed title is cut on the narrowest phone ($language)', (
      tester,
    ) async {
      final locale = Locale(language);
      final t = lookupAppLocalizations(locale);
      for (final title in _titles(t)) {
        await _open(
          tester,
          _narrowest,
          title: title,
          actions: [trash],
          locale: locale,
        );
        final text = tester.renderObject<RenderParagraph>(find.text(title));
        expect(text.didExceedMaxLines, isFalse, reason: title);
        // A title on two lines makes the bar taller, not cut at its edge.
        final bar = tester.getRect(find.byType(AppBar));
        expect(
          tester.getRect(find.text(title)).bottom,
          lessThanOrEqualTo(bar.bottom),
          reason: title,
        );
      }
    });

    testWidgets('a title beside the buttons is never cut, at any phone '
        'width, with any buttons ($language, obf-1310)', (tester) async {
      final locale = Locale(language);
      final t = lookupAppLocalizations(locale);
      // Save as the editors give it, also under its tip (obf-1043).
      TextButton save() => TextButton(onPressed: () {}, child: Text(t.save));
      final sets = <String, List<Widget> Function()>{
        'none': () => [],
        'one': () => [trash],
        'three': () => [trash, trash, trash],
        'four': () => [trash, trash, trash, trash],
        'save': () => [save()],
        'icon and tipped save': () => [
          trash,
          Spotlight(id: 'page-bar-test', child: save()),
        ],
      };
      var beside = 0;
      var under = 0;
      for (final fat in [false, true]) {
        for (final width in [320.0, 344.0, 360.0, 384.0, 392.0, 411.0, 432.0]) {
          for (final MapEntry(key: name, value: actions) in sets.entries) {
            for (final title in _titles(t)) {
              for (final icon in [false, true]) {
                if (icon && title != t.appTitle) continue;
                await _open(
                  tester,
                  width,
                  title: title,
                  actions: actions(),
                  locale: locale,
                  fatFingers: fat,
                  titleIcon: icon
                      ? const SizedBox(width: 36, height: 28)
                      : null,
                );
                final why = '$title, $width wide, $name, fat $fat';
                final text = tester.renderObject<RenderParagraph>(
                  find.text(title),
                );
                expect(text.didExceedMaxLines, isFalse, reason: why);
                final rect = tester.getRect(find.text(title));
                final back = tester.getRect(find.byType(BackButton));
                if (rect.top >= back.bottom) {
                  under++;
                  continue;
                }
                beside++;
                final buttons = find.descendant(
                  of: find.byType(AppBar),
                  matching: find.byWidgetPredicate(
                    (w) => w is IconButton || w is TextButton,
                  ),
                );
                for (final button in buttons.evaluate()) {
                  final box = button.renderObject! as RenderBox;
                  final left = box.localToGlobal(Offset.zero).dx;
                  if (left <= back.left) continue;
                  expect(rect.right, lessThanOrEqualTo(left), reason: why);
                }
              }
            }
          }
        }
      }
      expect(beside, greaterThan(0));
      expect(under, greaterThan(0));
    });
  }

  group('a full bar (UI laws, "The bar")', () {
    BarAction action(String label) =>
        BarAction(icon: Icons.star, label: label, onPressed: () {});
    const calendar = Icon(Icons.event);

    test('shows every action while they fit', () {
      final actions = [action('a'), calendar, action('b')];
      expect(barActions(actions, 3), actions);
    });

    test('keeps the actions that fit in their order, then ⋮ with the rest; '
        'a button with its own menu never goes into ⋮', () {
      final a = action('a');
      final b = action('b');
      final shown = barActions([a, calendar, b, action('c')], 3);
      expect(shown, hasLength(3));
      expect(shown.take(2), [a, calendar]);
      expect(shown.last, isNot(isA<BarAction>()));
      expect(shown, isNot(contains(b)));
    });

    test('one that stands in ⋮ goes there with room to spare (obf-1078)', () {
      final a = action('a');
      final running = BarAction(
        icon: Icons.timelapse,
        label: 'Running',
        onPressed: () {},
        inMenu: true,
      );
      final shown = barActions([a, running, calendar], 10);
      expect(shown, hasLength(3));
      expect(shown.take(2), [a, calendar]);
      expect(shown.last, isNot(isA<BarAction>()));
      expect(barActions([a, calendar], 10), [a, calendar]);
    });

    test('those that fold first go into ⋮ before the others, the rest from '
        'the end (obf-1185)', () {
      BarAction folding(String label) => BarAction(
        icon: Icons.star,
        label: label,
        onPressed: () {},
        foldsFirst: true,
      );
      final a = folding('a');
      final b = action('b');
      final c = action('c');
      final d = folding('d');
      final e = action('e');
      final actions = [calendar, a, b, c, d, e];
      // Room for all of them: nothing folds.
      expect(barActions(actions, 6), actions);
      // Two too many: the two that fold first.
      final two = barActions(actions, 5);
      expect(two.take(4), [calendar, b, c, e]);
      expect(two.last, isNot(isA<BarAction>()));
      // Three too many: then the last of the others.
      final three = barActions(actions, 4);
      expect(three.take(3), [calendar, b, c]);
      expect(three.last, isNot(isA<BarAction>()));
      // One that folds first and one from the end, not the last two.
      final mixed = barActions([calendar, a, b, c, e], 4);
      expect(mixed.take(3), [calendar, b, c]);
      expect(mixed, hasLength(4));
    });
  });

  testWidgets('the activity icon stands last; on a full bar the last '
      'button goes into ⋮ only while it shows (obf-1326)', (tester) async {
    final jobs = ImportJobs(
      store: Store.inMemory(),
      runner: InlineJobRunner(FakeImportFolders()),
    );
    addTearDown(jobs.dispose);
    final labels = ['a', 'b', 'c', 'd', 'e', 'f'];
    await _open(
      tester,
      360,
      title: 'Note',
      jobs: jobs,
      actions: [
        for (final label in labels)
          BarAction(icon: Icons.star, label: label, onPressed: () {}),
      ],
    );
    for (final label in labels) {
      expect(find.byTooltip(label), findsOneWidget, reason: label);
    }
    expect(find.byKey(const Key('activityIcon')), findsNothing);

    jobs.running.value = ImportJob(ImportKind.folder, name: 'Notes');
    await tester.pump();
    expect(tester.takeException(), isNull);
    final icon = tester.getRect(find.byKey(const Key('activityIcon')));
    expect(icon.right, lessThanOrEqualTo(360));
    expect(find.byTooltip('f'), findsNothing);
    for (final label in labels.take(4)) {
      expect(tester.getRect(find.byTooltip(label)).right, lessThan(icon.left));
    }

    jobs.running.value = null;
    await tester.pump();
    expect(find.byKey(const Key('activityIcon')), findsNothing);
    expect(find.byTooltip('f'), findsOneWidget);
  });
}
