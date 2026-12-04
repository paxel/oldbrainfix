import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:oldbrainfix/src/announcements.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/areas_screen.dart';
import 'package:oldbrainfix/src/import_screen.dart';
import 'package:oldbrainfix/src/imports_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'announced.dart';
import 'fake_alarms.dart';
import 'fake_files.dart';
import 'fake_import.dart';
import 'open_settings.dart';

void main() {
  late Store store;
  late FakeAlarms alarms;

  setUp(() {
    store = Store.inMemory()
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    alarms = FakeAlarms();
  });
  tearDown(() => store.close());

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(OldBrainFixApp(store: store, alarms: alarms));
    await tester.pumpAndSettle();
  }

  /// [text] in the dialog on top, not on the Import's page under it.
  Finder inDialog(String text) =>
      find.descendant(of: find.byType(AlertDialog), matching: find.text(text));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).last,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group("the Areas list's ⋮ (obf-1096)", () {
    Future<void> openMenu(WidgetTester tester) async {
      await tester.pumpWidget(
        OldBrainFixApp(
          store: store,
          alarms: alarms,
          folders: FakeImportFolders(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('browse')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('areas-more')));
      await tester.pumpAndSettle();
    }

    List<String> entries(WidgetTester tester) => [
      for (final item in tester.widgetList<PopupMenuItem<VoidCallback>>(
        find.byType(PopupMenuItem<VoidCallback>),
      ))
        (item.child! as Text).data!,
    ];

    testWidgets('stands with no Area and with one, without Rearrange', (
      tester,
    ) async {
      expect(Places(store).areas(), isEmpty);
      await openMenu(tester);
      expect(entries(tester), ['Import…', 'Running']);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      Places(store).addArea('Home');
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('areas-more')));
      await tester.pumpAndSettle();
      expect(entries(tester), ['Import…', 'Running']);
    });

    testWidgets('holds Import… between Rearrange and Running, which opens '
        'the two Imports', (tester) async {
      Places(store)
        ..addArea('Home')
        ..addArea('Work');
      await openMenu(tester);
      expect(entries(tester), ['Rearrange', 'Import…', 'Running']);
      await tester.tap(find.byKey(const ValueKey('areas-import')));
      await tester.pumpAndSettle();
      expect(find.byType(ImportsScreen), findsOneWidget);
      expect(find.text('Import a folder'), findsOneWidget);
      expect(find.text('Import from Google Keep'), findsOneWidget);
    });
  });

  group('Areas ▸ ⋮ ▸ Import… ▸ Import a folder', () {
    late FakeImportFolders folders;
    late Announcements announcements;
    final march = DateTime.utc(2025, 3, 1, 8);

    setUp(() {
      folders = FakeImportFolders();
      announcements = Announcements();
    });
    tearDown(() => announcements.dispose());

    Future<void> importFrom(WidgetTester tester) async {
      await tester.pumpWidget(
        OldBrainFixApp(
          store: store,
          alarms: alarms,
          folders: folders,
          announcements: announcements,
        ),
      );
      await tester.pumpAndSettle();
      await openImports(tester);
      await tap(tester, find.byKey(const ValueKey('importFolder')));
    }

    testWidgets('is offered only where a folder can be picked', (tester) async {
      await start(tester);
      await tester.tap(find.byKey(const ValueKey('browse')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('areas-more')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('areas-import')), findsNothing);
      expect(find.text('Running'), findsOneWidget);
    });

    testWidgets('a Markdown file\'s task list items come in as boxes (#263)', (
      tester,
    ) async {
      folders.put('Shop.md', march, utf8.encode('- [ ] milk\n- [x] bread'));
      await importFrom(tester);

      final area = Places(store)
          .areas()
          .singleWhere((a) => a.name == 'From Notes');
      final note = Notes(store).inside(area.id).single;
      expect(note.shownText, '# Shop\n- ☐ milk\n- ✅ bread');
      expect(note.boxes.map((b) => b.state), [BoxState.open, BoxState.done]);
    });

    testWidgets('reads AsciiDoc, Org, reStructuredText and HTML files too, '
        'each a formatted Note', (tester) async {
      folders
        ..put('Garden.ADOC', march, utf8.encode('= Garden\n*Water* daily'))
        ..put('week.org', march, utf8.encode('* Monday'))
        ..put('Soup.rst', march, utf8.encode('Cut **onions**'))
        ..put('Trip.htm', march, utf8.encode('<h1>Trip</h1><script>x</script>'))
        ..put('slides.pdf', march, utf8.encode('%PDF'));
      await importFrom(tester);

      // The file of another kind is not read.
      expect(folders.read, ['Garden.ADOC', 'week.org', 'Soup.rst', 'Trip.htm']);
      final area = Places(store)
          .areas()
          .singleWhere((a) => a.name == 'From Notes');
      final inside = Notes(store).inside(area.id);
      expect(
        inside.map((n) => n.text),
        unorderedEquals([
          '# Garden\n**Water** daily',
          '# week\n# Monday',
          '# Soup\nCut **onions**',
          '# Trip',
        ]),
      );
      expect(inside.map((n) => n.textFormat).toSet(), {TextFormats.markdown});
    });

    testWidgets('makes Notes of the Markdown and text files of a folder and '
        'its folders in a new Area, dated by their files, none Unsorted; '
        'the announcement opens the Area', (tester) async {
      folders
        ..put('Dentist.txt', march, utf8.encode('Tuesday 9:00'))
        ..put('Shopping.MD', march, utf8.encode('# Shopping\n- Milk'))
        ..put('Work/Plan.md', null, utf8.encode('Ship it'))
        ..put('photo.jpg', march, const [0xff, 0xd8])
        ..put('Huge.txt', march, const [0x41], size: Imports.maxFileBytes + 1);
      await importFrom(tester);

      // No values in the announcement (UI laws).
      expect(announcements.visible, 'Import finished.');
      // Neither the photo nor the file too large is read.
      expect(folders.read, ['Dentist.txt', 'Shopping.MD', 'Work/Plan.md']);
      final area = Places(store)
          .areas()
          .singleWhere((a) => a.name == 'From Notes');
      final notes = Notes(store);
      final inside = notes.inside(area.id);
      expect(
        inside.map((n) => n.text),
        unorderedEquals([
          'Dentist\nTuesday 9:00',
          '# Shopping\n- Milk',
          '# Plan\nShip it',
        ]),
      );
      expect(
        inside.firstWhere((n) => n.text.startsWith('Dentist')).captured,
        march,
      );
      expect(notes.unsorted(), isEmpty);
      expect(find.text('Import a folder'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      // The picked folder's lasting access goes after the Import.
      expect(folders.released, ['content://tree/primary%3ANotes']);
      expect(folders.kept, [<String>[]]);

      await tapVisible(tester, announcements);
      expect(
        inDialog(
          '3 Notes went into the new Area From Notes.\n\n'
          '2 files were skipped:\n'
          'Folder: Notes\nOther files: 1\nToo large: 1',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('importOpenArea')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(AreaScreen), findsOneWidget);
      expect(find.text('From Notes'), findsWidgets);
      // Back goes to the Areas list, the imported Area chosen there.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(AreasScreen), findsOneWidget);
    });

    testWidgets('shows that the folder is read on a page of its own that '
        'can be left, and takes no second Import meanwhile (obf-1061)', (
      tester,
    ) async {
      folders
        ..put('Dentist.txt', march, utf8.encode('Tuesday 9:00'))
        ..hold = Completer<void>();
      await tester.pumpWidget(
        OldBrainFixApp(
          store: store,
          alarms: alarms,
          folders: folders,
          announcements: announcements,
        ),
      );
      await tester.pumpAndSettle();
      await openImports(tester);
      final row = find.byKey(const ValueKey('importFolder'));
      await tester.tap(row);
      // The line under the bar moves and never settles meanwhile.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.byType(ImportScreen), findsOneWidget);
      expect(find.text('Reading the folder…'), findsOneWidget);
      expect(find.byKey(const Key('syncLineMoving')), findsOneWidget);

      // Left, the Import goes on; its row says so and opens the page again.
      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.byType(ImportScreen), findsNothing);
      expect(find.text('Reading the folder…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.widget<ListTile>(row).enabled, isTrue);
      expect(
        tester
            .widget<ListTile>(find.byKey(const ValueKey('importKeep')))
            .enabled,
        isFalse,
      );
      await tester.tap(row);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.byType(ImportScreen), findsOneWidget);
      expect(folders.released, isEmpty);

      folders.hold!.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('syncLineMoving')), findsNothing);
      expect(
        find.text('1 Note went into the new Area From Notes.'),
        findsOneWidget,
      );
      expect(announcements.visible, 'Import finished.');
      // The page's Open leads into the new Area.
      await tester.tap(find.byKey(const ValueKey('importPageOpenArea')));
      await tester.pumpAndSettle();
      expect(find.byType(ImportScreen), findsNothing);
      expect(find.byType(AreaScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(AreasScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ImportsScreen), findsOneWidget);
      expect(tester.widget<ListTile>(row).enabled, isTrue);
      expect(find.text('Reading the folder…'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('a second Import of the folder makes a second Area, and a '
        'folder without skipped files says only what came in; the sync '
        'folder keeps its access', (tester) async {
      Places(store).addArea('From Notes');
      store.chooseSyncFolder('content://tree/primary%3ANotes');
      folders.put('Dentist.txt', march, utf8.encode('Tuesday 9:00'));
      await importFrom(tester);
      expect(folders.kept, [
        ['content://tree/primary%3ANotes'],
      ]);
      expect(announcements.visible, 'Import finished.');
      await tapVisible(tester, announcements);
      expect(
        inDialog('1 Note went into the new Area From Notes (2).'),
        findsOneWidget,
      );
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('a folder of nothing usable makes no Area and says why', (
      tester,
    ) async {
      folders.put('photo.jpg', march, const [0xff, 0xd8]);
      final before = Places(store).areas().length;
      await importFrom(tester);
      expect(Places(store).areas(), hasLength(before));
      expect(folders.released, hasLength(1));
      await expectFailureAnnounced(
        tester,
        announcements,
        'No file found to import.',
        title: 'Nothing imported',
        cause:
            'The folder and its folders hold no Markdown file (.md, '
            '.markdown), text file (.txt), AsciiDoc file (.adoc, .asciidoc, '
            '.asc), Org file (.org), reStructuredText file (.rst) or HTML '
            'file (.html, .htm) that could be taken; other files and files '
            'that are too large are skipped.',
        fix: 'Pick the folder the notes lie in. Nothing was changed.',
      );
    });

    testWidgets('a folder that cannot be read is announced as failed, and '
        'backing out of the picker does nothing', (tester) async {
      folders.picks = null;
      await importFrom(tester);
      expect(announcements.visible, isNull);

      folders
        ..picks = 'content://tree/primary%3ANotes'
        ..fails = true;
      await tap(tester, find.byKey(const ValueKey('importFolder')));
      await expectFailureAnnounced(
        tester,
        announcements,
        'The folder could not be imported.',
        title: 'Import failed',
        cause: 'The folder or one of its files could not be read.',
        fix:
            'Nothing was imported. Copy the folder onto the phone and import '
            'it from there.',
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      // Backing out took no access; the failed Import gives its up.
      expect(folders.released, hasLength(1));
    });
  });

  group('Areas ▸ ⋮ ▸ Import… ▸ Import from Google Keep', () {
    late FakeImportFolders folders;
    late Announcements announcements;
    // A moment of Keep's, in microseconds since 1970.
    final made = DateTime.utc(2025, 3, 1, 8).microsecondsSinceEpoch;
    final jpeg = [0xff, 0xd8, 0xff, 0xd9];

    setUp(() {
      folders = FakeImportFolders();
      announcements = Announcements();
    });
    tearDown(() => announcements.dispose());

    List<int> note(Map<String, Object?> fields) =>
        utf8.encode(jsonEncode({'createdTimestampUsec': made, ...fields}));

    /// A Takeout of Keep: a note with labels, its photo, one missing and a
    /// voice recording; a list with a checked Line; a note in the trash; a
    /// note too large; the twins and labels Keep writes beside them, and a
    /// photo of another Google product.
    void takeout(void Function(String path, List<int> bytes) put) {
      put(
        'Takeout/Keep/Garden.json',
        note({
          'title': 'Garden',
          'textContent': 'Water the roses',
          'labels': [
            {'name': 'Home Garden'},
          ],
          'attachments': [
            {'filePath': 'roses.jpg', 'mimetype': 'image/jpeg'},
            {'filePath': 'gone.png', 'mimetype': 'image/png'},
            {'filePath': 'voice.3gp', 'mimetype': 'audio/3gpp'},
          ],
        }),
      );
      put('Takeout/Keep/roses.jpg', jpeg);
      put('Takeout/Keep/voice.3gp', const [1, 2, 3]);
      put(
        'Takeout/Keep/Packing.json',
        note({
          'title': 'Packing',
          'listContent': [
            {'text': 'Passport', 'isChecked': true},
            {'text': 'Charger', 'isChecked': false},
          ],
        }),
      );
      put(
        'Takeout/Keep/Old.json',
        note({'title': 'Old', 'textContent': 'Gone', 'isTrashed': true}),
      );
      put(
        'Takeout/Keep/Huge.json',
        List.filled(Imports.maxFileBytes + 10, 0x20),
      );
      put('Takeout/Keep/Garden.html', utf8.encode('<html></html>'));
      put('Takeout/Keep/Labels.txt', utf8.encode('Home Garden'));
      put('Takeout/Drive/holiday.jpg', jpeg);
    }

    Future<void> importKeep(
      WidgetTester tester,
      String choice, {
      bool settle = true,
    }) async {
      await tester.pumpWidget(
        OldBrainFixApp(
          store: store,
          alarms: alarms,
          folders: folders,
          announcements: announcements,
        ),
      );
      await tester.pumpAndSettle();
      await openImports(tester);
      await tap(tester, find.byKey(const ValueKey('importKeep')));
      expect(
        find.text(
          'Is the Takeout export a zip file, or a folder unpacked from it?',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(ValueKey(choice)));
      // A spinner never settles while the export is held.
      settle ? await tester.pumpAndSettle() : await tester.pump();
    }

    /// Expects the Notes of [takeout] in the new Area "From Google Keep",
    /// none Unsorted, the list a Checklist off the Agenda; then the
    /// announcement's dialog with what went where, and the Area opened.
    Future<void> expectImported(WidgetTester tester) async {
      // No values in the announcement (UI laws).
      expect(announcements.visible, 'Import finished.');
      final area = Places(store)
          .areas()
          .singleWhere((a) => a.name == 'From Google Keep');
      final notes = Notes(store);
      final inside = notes.inside(area.id);
      expect(
        inside.map((n) => n.text),
        unorderedEquals(['Garden\nWater the roses\n#Home-Garden', 'Packing']),
      );
      final garden = inside.singleWhere((n) => n.text.startsWith('Garden'));
      expect(garden.photos, hasLength(1));
      expect(notes.photoBytes(garden.photos.single), jpeg);
      expect(garden.captured, DateTime.utc(2025, 3, 1, 8));
      final packing = inside.singleWhere((n) => n.text == 'Packing');
      final lines = Checklists(store).byNote(packing.id)!.lines;
      expect(lines.map((l) => (l.text, l.checked)), [
        ('Passport', true),
        ('Charger', false),
      ]);
      expect(Checklists(store).onAgenda(packing.id), ListOnAgenda.off);
      expect(notes.unsorted(), isEmpty);
      expect(find.text('Import from Google Keep'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tapVisible(tester, announcements);
      expect(
        inDialog(
          '2 Notes went into the new Area From Google Keep.\n'
          '1 of them is a Checklist. Checklists stay off the Agenda until '
          'you switch them on.\n'
          '1 photo went into the Area with them.\n\n'
          '4 notes or files were skipped:\n'
          "In Keep's trash: 1\nMissing attachment: 1\nNot a photo: 1\n"
          'Too large: 1\nNot text: 0',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('importOpenArea')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(AreaScreen), findsOneWidget);
      expect(find.text('From Google Keep'), findsWidgets);
    }

    testWidgets('makes Notes, Checklists and photos of a Takeout zip in a new '
        'Area, reading only what the core takes, and deletes the copies', (
      tester,
    ) async {
      takeout(folders.putZip);
      await importKeep(tester, 'importKeepZip');

      // Only the notes and photos of Keep are copied out of the zip, at
      // their limits; neither the twins nor another product's photo.
      expect(folders.unzipped, [
        {
          'Takeout/Keep/Garden.json': Imports.maxFileBytes,
          'Takeout/Keep/roses.jpg': Imports.maxPhotoBytes,
          'Takeout/Keep/Packing.json': Imports.maxFileBytes,
          'Takeout/Keep/Old.json': Imports.maxFileBytes,
          'Takeout/Keep/Huge.json': Imports.maxFileBytes,
        },
      ]);
      // The note too large is not read.
      expect(folders.read, isNot(contains('Takeout/Keep/Huge.json')));
      expect(folders.dropped, 1);
      // A zip leaves no lasting access to give up.
      expect(folders.released, isEmpty);
      await expectImported(tester);
    });

    testWidgets('makes the same of an unpacked Takeout folder and gives up '
        'its lasting access', (tester) async {
      takeout((path, bytes) => folders.put(path, null, bytes));
      await importKeep(tester, 'importKeepFolder');

      expect(folders.read, [
        'Takeout/Keep/Garden.json',
        'Takeout/Keep/roses.jpg',
        'Takeout/Keep/Packing.json',
        'Takeout/Keep/Old.json',
      ]);
      expect(folders.released, ['content://tree/primary%3ANotes']);
      expect(folders.kept, [<String>[]]);
      expect(folders.unzipped, isEmpty);
      await expectImported(tester);
    });

    testWidgets('shows that the export is read on a page of its own and '
        'takes no second Import meanwhile (obf-1061)', (tester) async {
      takeout(folders.putZip);
      folders.hold = Completer<void>();
      await importKeep(tester, 'importKeepZip', settle: false);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.byType(ImportScreen), findsOneWidget);
      expect(find.text('Reading the export…'), findsOneWidget);

      await tester.pageBack();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      final keep = find.byKey(const ValueKey('importKeep'));
      expect(find.text('Reading the export…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.widget<ListTile>(keep).enabled, isTrue);
      expect(
        tester
            .widget<ListTile>(find.byKey(const ValueKey('importFolder')))
            .enabled,
        isFalse,
      );

      folders.hold!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Reading the export…'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(announcements.visible, 'Import finished.');
    });

    testWidgets('an export of nothing usable makes no Area and says why', (
      tester,
    ) async {
      folders
        ..putZip(
          'Takeout/Keep/Old.json',
          note({'title': 'Old', 'textContent': 'Gone', 'isTrashed': true}),
        )
        ..putZip('Takeout/Keep/Labels.txt', utf8.encode('Home'));
      final before = Places(store).areas().length;
      await importKeep(tester, 'importKeepZip');
      expect(Places(store).areas(), hasLength(before));
      expect(folders.dropped, 1);
      expect(announcements.visible, 'No Keep note found.');
      await tapVisible(tester, announcements);
      expect(find.text('Nothing imported'), findsOneWidget);
      expect(
        find.text(
          'The export holds no note of Google Keep that could be taken; notes '
          "in Keep's trash and files that are too large are skipped. "
          'Pick the Takeout zip file, or the folder unpacked from it, with '
          'the folder Keep inside. Nothing was changed.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining("In Keep's trash: 1"), findsOneWidget);
    });

    testWidgets('a zip that cannot be read is announced as failed, and its '
        'copies go', (tester) async {
      folders.zipFails = true;
      await importKeep(tester, 'importKeepZip');
      await expectFailureAnnounced(
        tester,
        announcements,
        'The export could not be imported.',
        title: 'Import failed',
        cause:
            'The zip file or the folder, or one of the files in it, could '
            'not be read.',
        fix:
            'Nothing was imported. Download the export again, copy it onto '
            'the phone and import it from there.',
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(folders.dropped, 1);
      expect(
        Places(store).areas().where((a) => a.name == 'From Google Keep'),
        isEmpty,
      );
    });

    testWidgets('Cancel in the question and backing out of either picker '
        'do nothing', (tester) async {
      takeout(folders.putZip);
      await importKeep(tester, 'importKeepZip');
      expect(folders.unzipped, hasLength(1));
      announcements.dismiss();
      folders.unzipped.clear();
      // Back from the Import's page to the Imports.
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tap(tester, find.byKey(const ValueKey('importKeep')));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);

      folders.zipPicks = null;
      await tap(tester, find.byKey(const ValueKey('importKeep')));
      await tester.tap(find.byKey(const ValueKey('importKeepZip')));
      await tester.pumpAndSettle();

      folders.picks = null;
      await tap(tester, find.byKey(const ValueKey('importKeep')));
      await tester.tap(find.byKey(const ValueKey('importKeepFolder')));
      await tester.pumpAndSettle();

      expect(announcements.visible, isNull);
      expect(folders.unzipped, isEmpty);
      expect(folders.read, hasLength(4));
      expect(folders.dropped, 1);
      expect(folders.released, isEmpty);
    });
  });

  group('the same source imported again (obf-1078)', () {
    late FakeImportFolders folders;
    late Announcements announcements;
    final march = DateTime.utc(2025, 3, 1, 8);

    setUp(() {
      folders = FakeImportFolders()
        ..put('Dentist.txt', march, utf8.encode('Tuesday 9:00'));
      announcements = Announcements();
    });
    tearDown(() => announcements.dispose());

    Finder question() => find.byKey(const ValueKey('importFillIn'));

    /// A few frames: the line under the bar moves while the question
    /// waits, so nothing settles.
    Future<void> frames(WidgetTester tester) async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
    }

    /// Taps the row [key] again, up to the question.
    Future<void> again(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await frames(tester);
    }

    /// The app on the Imports, the folder imported once and its page left.
    Future<void> importedOnce(WidgetTester tester) async {
      await tester.pumpWidget(
        OldBrainFixApp(
          store: store,
          alarms: alarms,
          folders: folders,
          announcements: announcements,
        ),
      );
      await tester.pumpAndSettle();
      await openImports(tester);
      await tap(tester, find.byKey(const ValueKey('importFolder')));
      // The first Import of a folder asks nothing.
      expect(question(), findsNothing);
      expect(announcements.visible, 'Import finished.');
      announcements.dismiss();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ImportsScreen), findsOneWidget);
    }

    /// The Notes of the Area named [name].
    List<Note> inside(String name) => Notes(store)
        .inside(Places(store).areas().singleWhere((a) => a.name == name).id);

    testWidgets('asks once whether it fills in the first, naming its date '
        'and Area; Fill in adds only the missing files to that Area', (
      tester,
    ) async {
      await importedOnce(tester);
      folders.put('Plan.md', march, utf8.encode('Ship it'));
      final earlier = Imports(store).earlier(
        ImportSourceKind.folder,
        'content://tree/primary%3ANotes',
        ['Dentist.txt'],
      )!;
      final date = DateFormat.yMd('en').format(earlier.at.toLocal());

      await again(tester, 'importFolder');
      expect(
        inDialog(
          'Fill in the Import of $date into From Notes? Only what that '
          'Import did not bring in is added there.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('importAsNew')), findsOneWidget);
      await tester.tap(question());
      await tester.pumpAndSettle();

      expect(
        inside('From Notes').map((n) => n.text),
        unorderedEquals(['Dentist\nTuesday 9:00', '# Plan\nShip it']),
      );
      expect(
        Places(store).areas().where((a) => a.name == 'From Notes (2)'),
        isEmpty,
      );
      const said =
          '1 Note went into the Area From Notes.\n'
          '1 was imported before and is left out.';
      expect(find.text(said), findsOneWidget);
      expect(find.byKey(const ValueKey('importPageOpenArea')), findsOneWidget);
      expect(announcements.visible, 'Import finished.');
      await tapVisible(tester, announcements);
      expect(inDialog(said), findsOneWidget);
    });

    testWidgets('Import as new makes a new Area with every file, as the '
        'first Import did', (tester) async {
      await importedOnce(tester);
      folders.put('Plan.md', march, utf8.encode('Ship it'));
      await again(tester, 'importFolder');
      await tester.tap(find.byKey(const ValueKey('importAsNew')));
      await tester.pumpAndSettle();

      expect(inside('From Notes'), hasLength(1));
      expect(inside('From Notes (2)'), hasLength(2));
      expect(
        find.text('2 Notes went into the new Area From Notes (2).'),
        findsOneWidget,
      );
    });

    testWidgets('with nothing missing it says so, offering no Area to open', (
      tester,
    ) async {
      await importedOnce(tester);
      final areas = Places(store).areas().length;
      await again(tester, 'importFolder');
      await tester.tap(question());
      await tester.pumpAndSettle();

      expect(Places(store).areas(), hasLength(areas));
      expect(inside('From Notes'), hasLength(1));
      expect(find.text('Nothing new: 1 already imported'), findsOneWidget);
      expect(find.byKey(const ValueKey('importPageOpenArea')), findsNothing);
      expect(announcements.visible, 'Import finished.');
      await tapVisible(tester, announcements);
      expect(inDialog('Nothing new: 1 already imported'), findsOneWidget);
      expect(find.byKey(const ValueKey('importOpenArea')), findsNothing);
    });

    testWidgets('Cancel writes nothing and takes its page away', (
      tester,
    ) async {
      await importedOnce(tester);
      folders.put('Plan.md', march, utf8.encode('Ship it'));
      final areas = Places(store).areas().length;
      await again(tester, 'importFolder');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(ImportScreen), findsNothing);
      expect(find.byType(ImportsScreen), findsOneWidget);
      expect(Places(store).areas(), hasLength(areas));
      expect(inside('From Notes'), hasLength(1));
      expect(announcements.visible, isNull);
      // Its folder's access goes all the same.
      expect(folders.released, hasLength(2));
      // Nothing is running any more: the row takes a new Import.
      expect(
        tester
            .widget<ListTile>(find.byKey(const ValueKey('importFolder')))
            .enabled,
        isTrue,
      );
    });

    testWidgets('another folder is not asked about, even of the same name '
        'and files', (tester) async {
      await importedOnce(tester);
      folders.picks = 'content://tree/primary%3AOther%2FNotes';
      await tap(tester, find.byKey(const ValueKey('importFolder')));

      expect(question(), findsNothing);
      expect(inside('From Notes'), hasLength(1));
      expect(inside('From Notes (2)'), hasLength(1));
    });

    testWidgets('a Google Keep zip imported again is filled in too', (
      tester,
    ) async {
      folders.putZip(
        'Takeout/Keep/Garden.json',
        utf8.encode(
          jsonEncode({
            'createdTimestampUsec': march.microsecondsSinceEpoch,
            'title': 'Garden',
            'textContent': 'Water the roses',
          }),
        ),
      );
      await tester.pumpWidget(
        OldBrainFixApp(
          store: store,
          alarms: alarms,
          folders: folders,
          announcements: announcements,
        ),
      );
      await tester.pumpAndSettle();
      await openImports(tester);
      Future<void> importZip() async {
        await tap(tester, find.byKey(const ValueKey('importKeep')));
        await tester.tap(find.byKey(const ValueKey('importKeepZip')));
        await frames(tester);
      }

      await importZip();
      await tester.pumpAndSettle();
      expect(question(), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      folders.putZip(
        'Takeout/Keep/Packing.json',
        utf8.encode(
          jsonEncode({
            'createdTimestampUsec': march.microsecondsSinceEpoch,
            'title': 'Packing',
          }),
        ),
      );
      await importZip();
      expect(inDialog('Import from Google Keep'), findsOneWidget);
      await tester.tap(question());
      await tester.pumpAndSettle();

      expect(
        inside('From Google Keep').map((n) => n.text),
        unorderedEquals(['Garden\nWater the roses', 'Packing']),
      );
      expect(
        find.text(
          '1 Note went into the Area From Google Keep.\n'
          '1 was imported before and is left out.',
        ),
        findsOneWidget,
      );

      // Cancelled, the zip is not read, and the picker's copy goes.
      await tester.pageBack();
      await tester.pumpAndSettle();
      final dropped = folders.dropped;
      await importZip();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(ImportScreen), findsNothing);
      expect(folders.dropped, dropped + 1);
      expect(inside('From Google Keep'), hasLength(2));
    });
  });

  group('Areas ▸ ⋮ ▸ Import… ▸ Import passwords (obf-1199)', () {
    late FakeImportFolders folders;
    late Directory dir;
    late FakeFiles files;
    late Announcements announcements;

    setUp(() {
      folders = FakeImportFolders();
      dir = Directory.systemTemp.createTempSync('passwords_');
      files = FakeFiles(dir);
      announcements = Announcements();
    });
    tearDown(() {
      announcements.dispose();
      dir.deleteSync(recursive: true);
    });

    /// Picks [name] holding [text] on the Imports page.
    Future<void> importPasswords(
      WidgetTester tester,
      String name,
      String text,
    ) async {
      files.nextPicked = [
        (
          name: name,
          bytes: Uint8List.fromList(utf8.encode(text)),
          type: 'text/csv',
        ),
      ];
      await tester.pumpWidget(
        OldBrainFixApp(
          store: store,
          alarms: alarms,
          folders: folders,
          files: files,
          announcements: announcements,
        ),
      );
      await tester.pumpAndSettle();
      await openImports(tester);
      await tap(tester, find.byKey(const ValueKey('importPasswords')));
    }

    testWidgets('is offered only where a file can be picked', (tester) async {
      await tester.pumpWidget(
        OldBrainFixApp(store: store, alarms: alarms, folders: folders),
      );
      await tester.pumpAndSettle();
      await openImports(tester);
      expect(find.byKey(const ValueKey('importKeep')), findsOneWidget);
      expect(find.byKey(const ValueKey('importPasswords')), findsNothing);
    });

    testWidgets('makes a Login of each row of a Chrome export in a new Area, '
        'deletes the copy and offers to hide the Area from AI', (tester) async {
      await importPasswords(
        tester,
        'Chrome Passwords.csv',
        'name,url,username,password,note\n'
            'Example,https://example.com,emil,s3cret,Note\n'
            ',https://second.example,ann,other,\n'
            'Nothing,,ann,,\n',
      );
      // No values in the announcement (UI laws).
      expect(announcements.visible, 'Import finished.');
      final area = Places(store)
          .areas()
          .singleWhere((a) => a.name == 'From Chrome Passwords');
      final inside = Notes(store).inside(area.id);
      expect(
        inside.map((n) => n.text),
        unorderedEquals(['Example\nNote', 'second.example']),
      );
      final example = inside.singleWhere((n) => n.text.startsWith('Example'));
      final login = Logins(store).byNote(example.id);
      expect(login?.username, 'emil');
      expect(login?.password, 's3cret');
      expect(login?.addresses, ['https://example.com']);
      expect(Notes(store).unsorted(), isEmpty);
      // The picker's copy, which holds the passwords, is gone.
      expect(dir.listSync(), isEmpty);

      expect(
        find.byKey(const ValueKey('passwords-import-offer')),
        findsOneWidget,
      );
      expect(find.text('Lock this Area and hide it from AI?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('passwords-import-make')));
      await tester.pumpAndSettle();
      // Without a PIN it is hidden from AI, not locked, and says so.
      expect(
        find.byKey(const ValueKey('passwords-import-not-locked')),
        findsOneWidget,
      );
      expect(store.isMarkedHiddenFromAi(area.id), isTrue);
      expect(Places(store).areaById(area.id)?.icon, 'key');
      expect(store.isAreaLocked(area.id), isFalse);
      await tester.tap(find.byKey(const ValueKey('passwords-import-ok')));
      await tester.pumpAndSettle();

      await tapVisible(tester, announcements);
      expect(
        inDialog(
          '2 Notes went into the new Area From Chrome Passwords.\n\n'
          '1 row was skipped:\n'
          'No password and no address: 1\n'
          'Not a login, such as a note: 0',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Not now leaves the Area as it is', (tester) async {
      await importPasswords(
        tester,
        'logins.csv',
        '"url","username","password","httpRealm","formActionOrigin","guid",'
            '"timeCreated","timeLastUsed","timePasswordChanged"\n'
            '"https://www.example.com","emil","pw","","","{a}","1","1","1"\n',
      );
      final area = Places(store)
          .areas()
          .singleWhere((a) => a.name == 'From logins');
      await tester.tap(find.byKey(const ValueKey('passwords-import-not-now')));
      await tester.pumpAndSettle();
      expect(store.isMarkedHiddenFromAi(area.id), isFalse);
      expect(Notes(store).inside(area.id).single.text, 'example.com');
    });

    testWidgets('a file that is no password export makes no Area, says why '
        'and deletes the copy', (tester) async {
      await importPasswords(tester, 'list.csv', 'item,count\nmilk,2\n');
      expect(Places(store).areas(), isEmpty);
      expect(dir.listSync(), isEmpty);
      expect(announcements.visible, 'This file is no password export.');
      expect(
        find.byKey(const ValueKey('passwords-import-offer')),
        findsNothing,
      );
      await tapVisible(tester, announcements);
      expect(find.text('Nothing imported'), findsOneWidget);
    });
  });
}
