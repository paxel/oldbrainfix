import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/help_notes.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_alarms.dart';
import 'fake_profile.dart';

/// The help Notes' parts as a test hands them in: one release's notes
/// and a picture per group, so the app makes them without its assets.
class FakeHelp implements HelpSource {
  final Map<String, Map<String, String>> notes;

  const FakeHelp([
    this.notes = const {
      '0.4.0': {'en': 'Added\n• Help Notes.', 'de': 'Neu\n• Hilfe-Notizen.'},
    },
  ]);

  @override
  Future<Map<String, Map<String, String>>> whatsNew() async => notes;

  @override
  Future<Uint8List> picture(String path) async =>
      Uint8List.fromList(path.codeUnits);
}

/// A word holds a letter or a digit, as the guide's box rules count them
/// (#171): `+` and `▸` are none.
int words(String line) => line
    .split(RegExp(r'\s+'))
    .where((w) => w.contains(RegExp(r'[\p{L}\p{N}]', unicode: true)))
    .length;

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final de = lookupAppLocalizations(const Locale('de'));

  group('the texts', () {
    /// What the Quick start must not teach (ADR 0042): Advanced's kinds,
    /// Topics, the format bar and roles.
    final advanced = RegExp(
      'Tally|Session|Frog|Topic|format bar|role|Strichliste|'
      'Einheit|Frosch|Thema|Formatleiste|Rolle',
      caseSensitive: false,
    );

    test('Quick start: as many Lines in each language, each saying where '
        'and how on the phone in at most about 20 words (#260), nothing of '
        'Advanced', () {
      expect(quickStartLines(de), hasLength(quickStartLines(en).length));
      for (final t in [en, de]) {
        for (final line in quickStartLines(t)) {
          expect(words(line), lessThanOrEqualTo(20), reason: line);
          expect(line, isNot(matches(advanced)));
        }
      }
      // Where and how, as the user asked: the phone's places and taps.
      expect(
        quickStartLines(en).first,
        'Tap the round + at the bottom right of the Agenda, then Text, '
        'type a thought and tap 1 h.',
      );
      for (final (t, tap) in [(en, 'tap'), (de, 'tippe')]) {
        for (final line in quickStartLines(t)) {
          expect(line.toLowerCase(), contains(tap), reason: line);
        }
      }
      // The Profile is on the Dashboard (obf-1276).
      expect(quickStartLines(en)[6], contains('Profile on the Dashboard'));
      expect(quickStartLines(de)[6], contains('Startseite auf Profil'));
    });

    test('the Quick start\'s Description links each Line\'s place, then '
        'holds the desktop\'s way for each Line, in their order, nothing of '
        'Advanced (#260, #261)', () {
      final count = quickStartLines(en).length;
      for (final t in [en, de]) {
        final description = quickStartDescription(t).split('\n');
        expect(description.first, t.helpQuickStartPlacesTitle);
        final places = description.sublist(1, count + 1);
        expect(places, [
          for (final (i, place) in quickStartPlaces(t).indexed)
            '${i + 1}. $place',
        ]);
        expect(description[count + 1], '');
        final desktop = description.sublist(count + 2);
        expect(desktop.first, t.helpQuickStartDesktopTitle);
        expect(desktop.skip(1).toList(), hasLength(count));
        for (final line in description) {
          expect(line, isNot(matches(advanced)), reason: line);
        }
      }
      expect(
        quickStartDescription(en).split('\n')[count + 3],
        'Capture: File ▸ New Note or Ctrl+N, type, then Ctrl+Enter.',
      );
      // Every place but this Checklist's own is a link that opens.
      final links = [
        for (final block in Markdown.parse(quickStartDescription(en)))
          for (final span in block.spans)
            if (span.kind == MarkdownSpanKind.link) span.url,
      ];
      expect(links, [
        'oldbrainfix://agenda',
        'oldbrainfix://unsorted',
        'oldbrainfix://routines',
        'oldbrainfix://routines',
        'oldbrainfix://agenda',
        'oldbrainfix://settings/backups',
        'oldbrainfix://settings/sync',
      ]);
      expect(links.every(Markdown.mayOpen), isTrue);
      expect(quickStartPlaces(en)[4], 'Here, in this Checklist.');
    });

    test('What the icons mean ends with a link to the guide (#261)', () {
      expect(
        helpIconsText(en).split('\n').last,
        '[Everything else is in the user guide.](oldbrainfix://guide)',
      );
      expect(
        helpIconsText(de).split('\n').last,
        '[Alles Weitere steht in der Anleitung.](oldbrainfix://guide)',
      );
    });

    test('every icon named in the text has a picture in both languages', () {
      for (final t in [en, de]) {
        final text = helpIconsText(t);
        expect(text.split('\n').first, t.helpIconsTitle);
        for (final group in helpIconGroups) {
          final at = text.indexOf('\n\n${group.heading(t)}\n');
          expect(at, isNonNegative, reason: group.heading(t));
          for (final icon in group.icons) {
            final line = '\n${icon.name(t)}: ${icon.means(t)}';
            // Under its own group's heading, before the next one.
            expect(text.indexOf(line, at), isNonNegative, reason: line);
          }
          expect(
            File(group.asset(t.localeName)).existsSync(),
            isTrue,
            reason: group.asset(t.localeName),
          );
        }
      }
    });

    test('every icon that leads to an Advanced feature says "in Advanced" '
        '(#197); File into… does not, as Simple files into Topics too', () {
      // Tally and Session kinds, Frog and Session in "+" and the alarm
      // clock, Make it a Tally in ⋮, New Session, and making new Topics.
      for (final (t, marker) in [(en, 'in Advanced'), (de, 'in Erweitert')]) {
        final advanced = {
          t.helpIconKindMeans,
          t.helpIconPlaceMeans,
          t.helpIconAddMeans,
          t.helpIconNewSessionMeans,
          t.helpIconAlarmMeans,
          t.helpIconMoreMeans,
        };
        for (final group in helpIconGroups) {
          for (final icon in group.icons) {
            final line = '${icon.name(t)}: ${icon.means(t)}';
            final named = RegExp(
              'Tally|Session|Frog|Strichliste|Einheit|Frosch',
            ).hasMatch(line);
            expect(
              line.contains(marker),
              advanced.contains(icon.means(t)) || named,
              reason: line,
            );
          }
        }
      }
    });

    test('the Agenda group shows the Agenda bar\'s icons in its order, New '
        'Session after New Routine (#246), then the Unsorted banner', () {
      final agenda = helpIconGroups.singleWhere((g) => g.slug == 'agenda');
      expect(
        [for (final icon in agenda.icons) icon.icon],
        [
          Icons.folder_outlined,
          Icons.format_list_bulleted,
          Icons.add_alarm,
          Icons.event_repeat,
          Icons.move_to_inbox,
        ],
      );
      expect(
        helpIconsText(en),
        contains(
          '\nNew Session: makes a Session with a new Note, in Advanced.',
        ),
      );
      expect(
        helpIconsText(de),
        contains(
          '\nNeue Einheit: legt in Erweitert eine Einheit mit einer neuen '
          'Notiz an.',
        ),
      );
    });

    test('the bundled What\'s new reads by version and language', () {
      expect(parseWhatsNew('{"0.4.0": {"de": "Neu", "en": "Added"}, "x": 1}'), {
        '0.4.0': {'de': 'Neu', 'en': 'Added'},
      });
      final bundled = File('assets/help/whats_new.json').readAsStringSync();
      for (final notes in parseWhatsNew(bundled).values) {
        expect(notes.keys, containsAll(['en', 'de']));
      }
    });
  });

  group('on start', () {
    late Store store;

    setUp(() => store = Store.inMemory());
    tearDown(() => store.close());

    Future<void> start(
      WidgetTester tester, {
      HelpSetup? help = const HelpSetup(FakeHelp(), version: '0.4.0'),
      String language = 'en',
    }) async {
      tester.platformDispatcher.localesTestValue = [Locale(language)];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await tester.pumpWidget(
        OldBrainFixApp(
          store: store,
          alarms: FakeAlarms(),
          profile: FakeProfilePlatform(name: 'Pixel'),
          help: help,
        ),
      );
      await tester.pumpAndSettle();
    }

    /// The help Notes in the Area "Old Brain Fix", by text.
    List<String> helpNotes() {
      final area = Places(store)
          .areas()
          .where((a) => a.name == 'Old Brain Fix')
          .single;
      expect(area.icon, 'brain');
      return [for (final n in Notes(store).inside(area.id)) n.text]..sort();
    }

    testWidgets('a fresh install gets no help Note: no Quick start, no '
        'What the icons mean (obf-1043), no What\'s new', (tester) async {
      // Past the alarm setup, so the first start ends on the Agenda.
      store.alarmSetupDone = true;
      await start(tester);
      await tester.tap(find.byKey(const ValueKey('first-new')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      final person = store.ownProfile!.id;
      expect(Places(store).areaById(HelpNotes.areaId(person)), isNull);
      for (final id in [
        HelpNotes.quickStartId(person),
        HelpNotes.iconsId(person),
      ]) {
        expect(store.loggedHistory(id), isEmpty, reason: id);
      }
      expect(store.localSetting(HelpNotes.versionSetting), '0.4.0');
      expect(find.textContaining('Quick start'), findsNothing);
    });

    testWidgets('an update gets that release\'s What\'s new only, in the '
        'Device\'s language', (tester) async {
      store
        ..applyProfileDefaults(name: 'Pixel')
        ..starterSetOffered = true;
      await start(tester, language: 'de');
      expect(helpNotes(), ['Neu in 0.4.0\n\nNeu\n• Hilfe-Notizen.']);
      // The next start makes nothing again.
      final written = store.allEntries().length;
      await tester.pumpWidget(const SizedBox());
      await start(tester, language: 'de');
      expect(store.allEntries().length, written);
    });

    testWidgets('without help Notes handed in, the app makes none', (
      tester,
    ) async {
      store
        ..applyProfileDefaults(name: 'Pixel')
        ..starterSetOffered = true;
      await start(tester, help: null);
      expect(Places(store).areas(), isEmpty);
      expect(store.localSetting(HelpNotes.versionSetting), isNull);
    });
  });
}
