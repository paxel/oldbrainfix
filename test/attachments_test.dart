import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/announcements.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/attachment_reader.dart';
import 'package:oldbrainfix/src/attachment_views.dart';
import 'package:oldbrainfix/src/calendar_import_screen.dart';
import 'package:oldbrainfix/src/capture_screen.dart';
import 'package:oldbrainfix/src/file_platform.dart';
import 'package:oldbrainfix/src/l10n.dart';
import 'package:oldbrainfix/src/merge_into_screen.dart';
import 'package:oldbrainfix/src/note_card.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/people_cards.dart';
import 'package:oldbrainfix/src/photo_platform.dart';
import 'package:oldbrainfix/src/schedule_text.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'bundle_test.dart' show FakeBundles;
import 'editor_actions.dart';
import 'fake_files.dart';
import 'fake_ocr.dart';
import 'fake_photos.dart';
import 'open_capture.dart';
import 'open_settings.dart';

/// Attachments on the phone (#267, ADR 0047): a file of any kind picked
/// in Capture, the editor or shared in goes onto the Note; it shows with
/// its name and size, alone as the Note's card, opens with the system's
/// app, its text is read here or left to the computer and goes into the
/// Note's text (obf-1234), and the file is removed as a photo is.
void main() {
  // The app's own way of keeping a picked file, off the UI isolate.
  final keepAside = keepDeviceFile;
  late Store store;
  late Notes notes;
  late Directory dir;
  late FakeFiles files;
  late FakePhotos photos;
  late FakeOcr ocr;
  late FakeBundles bundles;
  late Announcements announcements;

  setUp(() {
    // The reading runs in place, where the test's clock reaches it.
    fileTextWork = <R>(work) async => work();
    cardsWork = <R>(work) async => work();
    keepDeviceFile = (files, path) async => files.putFrom(path);
    writeOpenedFile = (path, bytes) async => File(path).writeAsBytesSync(bytes);
    store = Store.inMemory(clock: () => DateTime.utc(2026, 11, 12, 9))
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    // Every group of the editor's bar open, as left (obf-1239).
    openEditorGroups(store);
    notes = Notes(store);
    dir = Directory.systemTemp.createTempSync('attachments_');
    files = FakeFiles(dir);
    photos = FakePhotos();
    ocr = FakeOcr();
    bundles = FakeBundles(dir);
    announcements = Announcements();
  });
  tearDown(() {
    fileTextWork = Isolate.run;
    cardsWork = Isolate.run;
    keepDeviceFile = keepAside;
    store.close();
    announcements.dispose();
    dir.deleteSync(recursive: true);
  });

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Lets the reader's and the file system's work arrive, then draws.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pumpAndSettle();
    }
  }

  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        files: files,
        photos: photos,
        ocr: ocr,
        bundles: bundles,
        announcements: announcements,
      ),
    );
    await settle(tester);
  }

  Future<void> allNotes(WidgetTester tester) async {
    await start(tester);
    await swipeToAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));
  }

  const anna = 'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Anna Schmidt\r\nEND:VCARD\r\n';
  const ben = 'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Ben\r\nEND:VCARD\r\n';

  Uint8List bytesOf(String text) => Uint8List.fromList(utf8.encode(text));

  /// [text] as an Attachment Text goes into a plain Note's text.
  String block(String text) => ExtractedText.block(TextFormats.plain, text);

  testWidgets('File in Capture attaches the picked files; a text file\'s '
      'text is read here and goes into the Note\'s text', (tester) async {
    files.nextPicked = [
      (name: 'Shopping.txt', bytes: bytesOf('Milk\nBread\n'), type: ''),
      (name: 'Plan.zip', bytes: Uint8List(1200), type: 'application/zip'),
    ];
    await start(tester);
    await openCaptureBy(tester, 'file');
    await settle(tester);
    expect(find.byType(CaptureScreen), findsOneWidget);
    expect(files.picks, 1);
    final note = notes.all().single;
    expect(note.attachments.map((a) => a.name), ['Shopping.txt', 'Plan.zip']);
    expect(note.attachments.first.mediaType, 'text/plain');
    expect(find.text('Shopping.txt'), findsOneWidget);
    expect(find.text('1 KB'), findsOneWidget);
    // Held for a Note not saved yet, a file has no menu (obf-1401).
    for (final file in note.attachments) {
      expect(key('capture-file-${file.hash}'), findsOneWidget);
      expect(key('file-menu:${file.hash}'), findsNothing);
    }
    // The copies on this Device go once attached.
    expect(dir.listSync().whereType<File>(), isEmpty);
    await saveCapture(tester);
    await settle(tester);

    final read = notes.byId(note.id)!;
    expect(read.text, block('Milk\nBread'));
    expect(read.removedAttachmentTexts, [read.attachments.first.hash]);
    // A .zip has no text and is not read.
    expect(read.attachmentTexts, isEmpty);
    await swipeToAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));
    expect(
      find.descendant(
        of: find.byType(NoteCard),
        matching: find.textContaining('Milk', findRichText: true),
      ),
      findsWidgets,
    );
    expect(key('file-text:${read.attachments.first.hash}'), findsNothing);
  });

  testWidgets('a Note of one file alone shows the file as its card, titled '
      'by its name, also where only its words fit', (tester) async {
    final id = notes
        .capture(
          '',
          files: [NewFile(name: 'Lease 2026.pdf', bytes: bytesOf('%PDF'))],
        )
        .id;
    await allNotes(tester);
    final row = tester.widget<AttachmentRow>(
      find.descendant(
        of: key('file:${notes.byId(id)!.attachments.single.hash}'),
        matching: find.byType(AttachmentRow),
      ),
    );
    expect(row.large, isTrue);
    expect(find.text('Lease 2026.pdf'), findsOneWidget);
    // Its pages were not counted: a computer reads it.
    expect(find.text('The text follows from the computer.'), findsOneWidget);

    final t = lookupAppLocalizations(const Locale('en'));
    final note = notes.byId(id)!;
    expect(noteText(t, note), 'Lease 2026.pdf');
    // Nameless, it is an Attachment; with a photo, it stays a photo Note.
    final nameless = notes.byId(
      notes
          .capture(
            '',
            files: [NewFile(name: '', bytes: bytesOf('x'))],
          )
          .id,
    )!;
    expect(noteText(t, nameless), 'Attachment');
    final withPhoto = notes.byId(
      notes
          .capture(
            '',
            photos: [onePixelPng],
            files: [NewFile(name: 'a.txt', bytes: bytesOf('a'))],
          )
          .id,
    )!;
    expect(noteText(t, withPhoto), 'Photo');
  });

  testWidgets('a file shared in opens Capture with it attached, as one Note', (
    tester,
  ) async {
    await start(tester);
    final copy = File('${dir.path}/shared-1')
      ..writeAsBytesSync(bytesOf('Dear tenant'));
    photos.share(
      SharedItem(
        files: [
          DeviceFile(path: copy.path, name: 'Letter.txt', type: 'text/plain'),
        ],
      ),
    );
    await settle(tester);
    expect(find.byType(CaptureScreen), findsOneWidget);
    expect(find.text('Letter.txt'), findsOneWidget);
    final note = notes.all().single;
    expect(note.attachments.single.name, 'Letter.txt');
    expect(copy.existsSync(), isFalse);
    expect(
      note.isUnsorted || note.place == null,
      isTrue,
      reason: 'kept even when the user just goes back',
    );
  });

  test('a picked file is copied and hashed off the UI isolate into the '
      'store\'s files, in chunks, and attached by its hash', () async {
    keepDeviceFile = keepAside;
    final disk = Store.open('${dir.path}/db.sqlite');
    addTearDown(disk.close);
    // Larger than one chunk, so the hash runs over several.
    final bytes = Uint8List.fromList([
      for (var i = 0; i < (1 << 20) + 300; i++) i % 251,
    ]);
    final copy = File('${dir.path}/picked')..writeAsBytesSync(bytes);
    // As the bytes hash whole.
    final whole = MemoryBlobs().putFrom(copy.path);
    final read = await readPickedFiles(files, [
      DeviceFile(path: copy.path, name: 'Big.bin'),
    ], disk);
    final file = read.files.single;
    expect(file.hash, whole);
    expect(file.size, bytes.length);
    expect(copy.existsSync(), isFalse);
    expect(disk.hasFile(file.hash!), isTrue);
    expect(Directory('${dir.path}/files').listSync().map((f) => f.path), [
      '${dir.path}/files/${file.hash}',
    ]);
    final note = Notes(disk).capture('', files: read.files);
    expect(note.attachments.single.hash, file.hash);
    expect(note.attachments.single.size, bytes.length);
    expect(Notes(disk).fileBytes(file.hash!), bytes);
  });

  test('a file said to be kept whose bytes are not here is refused', () {
    final missing = NewFile.kept(name: 'Gone.pdf', hash: 'a' * 64, size: 3);
    final note = notes.capture('Papers').id;
    expect(() => notes.attachFile(note, missing), throwsArgumentError);
    expect(() => notes.capture('', files: [missing]), throwsArgumentError);
    expect(notes.byId(note)?.attachments, isEmpty);
    expect(notes.all().length, 1);
  });

  testWidgets('a file larger than 256 MB is not attached and said at the '
      'top; the others are', (tester) async {
    final large = File('${dir.path}/large');
    final raf = large.openSync(mode: FileMode.write);
    raf
      ..setPositionSync(maxFileBytes)
      ..writeByteSync(1)
      ..closeSync();
    final small = File('${dir.path}/small')..writeAsBytesSync(bytesOf('ok'));
    final picked = [
      DeviceFile(path: large.path, name: 'Film.mkv'),
      DeviceFile(path: small.path, name: 'ok.txt'),
    ];
    final read = await readPickedFiles(files, picked, store);
    expect(read.files.map((f) => f.name), ['ok.txt']);
    // Kept before it is named, and nothing kept of the one left out.
    expect(read.files.single.bytes, isEmpty);
    expect(store.file(read.files.single.hash!), bytesOf('ok'));
    expect(read.tooLarge, isTrue);
    expect(read.refused.single, startsWith('Film.mkv'));
    expect(large.existsSync(), isFalse);
    expect(small.existsSync(), isFalse);

    await start(tester);
    final context = tester.element(find.byType(Scaffold).first);
    announceNotAttached(context.t, announcements, Navigator.of(context), read);
    expect(announcements.visible, 'A file was not attached.');
  });

  testWidgets('a PDF of up to ten pages is read here, its scans by the OCR; '
      'a longer one is left to the computer', (tester) async {
    final short = Uint8List(300);
    final long = Uint8List(400);
    final scan = Uint8List(77);
    files.pdfs[short.length] = [
      const PdfPage(text: 'Invoice 42'),
      PdfPage(scan: scan),
    ];
    files.pdfs[long.length] = List.filled(12, const PdfPage(text: 'p'));
    ocr.texts[scan.length] = 'Total 19.99';
    final picked = [
      for (final (name, bytes) in [('Invoice.pdf', short), ('Book.pdf', long)])
        DeviceFile(
          path: (File('${dir.path}/$name')..writeAsBytesSync(bytes)).path,
          name: name,
          type: 'application/pdf',
        ),
    ];
    final read = await readPickedFiles(files, picked, store);
    expect(read.files.map((f) => f.pages), [2, 12]);
    final id = notes.capture('Bills', files: read.files).id;
    final attached = notes.byId(id)!.attachments;
    expect(attached.map((a) => a.computer), [false, true]);

    await allNotes(tester);
    await settle(tester);
    final note = notes.byId(id)!;
    expect(note.text, 'Bills\n\n${block('Invoice 42\n\nTotal 19.99')}');
    expect(note.removedAttachmentTexts, [attached.first.hash]);
    expect(ocr.readPhotos.single.length, scan.length);
    expect(ocr.idles, greaterThan(0));
    expect(find.text('The text follows from the computer.'), findsOneWidget);
    expect(find.text('300 B · 2 pages'), findsOneWidget);
  });

  test('a scan the OCR cannot read, or a phone without one, writes no '
      'text: the file waits for a computer', () async {
    final pdf = Uint8List(321);
    final scan = Uint8List(55);
    files.pdfs[pdf.length] = [
      const PdfPage(text: 'Page one'),
      PdfPage(scan: scan),
    ];
    final id = notes
        .capture(
          '',
          files: [NewFile(name: 'Scan.pdf', bytes: pdf, pages: 2)],
        )
        .id;
    for (final runs in [true, false]) {
      final reader = AttachmentReader(
        notes: notes,
        files: files,
        ocr: FakeOcr(runs: runs),
        spare: () => dir,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      reader.dispose();
      expect(notes.byId(id)!.attachmentTexts, isEmpty, reason: 'OCR $runs');
    }
    expect(dir.listSync(), isEmpty);
  });

  testWidgets('a tap on a file opens it with the system\'s app; one whose '
      'bytes are not here is said at the top', (tester) async {
    notes.capture(
      'Lease',
      files: [
        NewFile(
          name: 'Lease.pdf',
          bytes: bytesOf('%PDF-1.4'),
          mediaType: 'application/pdf',
        ),
      ],
    );
    await allNotes(tester);
    await tap(tester, find.text('Lease.pdf'));
    await settle(tester);
    expect(files.opened.single.type, 'application/pdf');
    expect(files.opened.single.bytes, utf8.encode('%PDF-1.4'));

    files.opens = false;
    await tap(tester, find.text('Lease.pdf'));
    await settle(tester);
    expect(announcements.visible, 'An Attachment was not opened.');
  });

  /// A Note holding Lease.pdf, shown in All Notes; the file's hash.
  Future<String> lease(WidgetTester tester) async {
    final note = notes.capture(
      'Lease',
      files: [
        NewFile(
          name: 'Lease.pdf',
          bytes: bytesOf('%PDF-1.4'),
          mediaType: 'application/pdf',
        ),
      ],
    );
    await allNotes(tester);
    return note.attachments.single.hash;
  }

  testWidgets('the ⋮ of a file shares that one file to an app with its media '
      'type, and Open in it opens it as a tap does (obf-1401)', (tester) async {
    final hash = await lease(tester);
    await tap(tester, key('file-menu:$hash'));
    expect(find.text('Open'), findsOneWidget);
    await tap(tester, find.text('Share to an app'));
    await settle(tester);
    expect(bundles.shared, ['${dir.path}/Lease.pdf']);
    expect(bundles.types, ['application/pdf']);
    expect(
      File(bundles.shared.single).readAsBytesSync(),
      utf8.encode('%PDF-1.4'),
    );
    expect(announcements.visible, isNull);
    expect(files.opened, isEmpty);

    // A share sheet left without an app says nothing.
    bundles.dismisses = true;
    await tap(tester, key('file-menu:$hash'));
    await tap(tester, key('file-share'));
    await settle(tester);
    expect(bundles.shared, hasLength(2));
    expect(announcements.visible, isNull);

    await tap(tester, key('file-menu:$hash'));
    await tap(tester, key('file-open'));
    await settle(tester);
    expect(files.opened.single.type, 'application/pdf');
    expect(files.opened.single.bytes, utf8.encode('%PDF-1.4'));
    expect(bundles.shared, hasLength(2));
  });

  testWidgets('a long press on a file opens the same menu, not the editor '
      '(obf-1401)', (tester) async {
    await lease(tester);
    await tester.longPress(find.text('Lease.pdf'));
    await tester.pumpAndSettle();
    expect(key('file-open'), findsOneWidget);
    expect(key('file-share'), findsOneWidget);
    expect(find.byType(NoteEditorScreen), findsNothing);
    expect(files.opened, isEmpty);
    await tap(tester, key('file-share'));
    await settle(tester);
    expect(bundles.shared, ['${dir.path}/Lease.pdf']);
  });

  testWidgets('a file no app takes is said at the top (obf-1401)', (
    tester,
  ) async {
    final hash = await lease(tester);
    bundles.shares = false;
    await tap(tester, key('file-menu:$hash'));
    await tap(tester, key('file-share'));
    await settle(tester);
    expect(bundles.shared, hasLength(1));
    expect(announcements.visible, 'An Attachment was not shared.');
  });

  testWidgets('a file whose bytes are not here is not shared, said at the '
      'top (obf-1401)', (tester) async {
    // Named by the log, its bytes still to come from another Device.
    final hash = 'a' * 64;
    store.append(
      notes.capture('Plan').id,
      NoteKeys.file(hash),
      jsonEncode({'name': 'Plan.zip', 'type': 'application/zip', 'size': 3}),
    );
    await allNotes(tester);
    await tap(tester, key('file-menu:$hash'));
    await tap(tester, key('file-share'));
    await settle(tester);
    expect(bundles.shared, isEmpty);
    expect(announcements.visible, 'An Attachment was not shared.');
  });

  /// A PDF of 12 pages, left to a computer, on a new Note [text]; its
  /// pages say [says] where the PDF reader reads it.
  ({String id, String hash}) longPdf(String text, {String? says}) {
    final bytes = Uint8List(430);
    if (says != null) {
      files.pdfs[bytes.length] = List.filled(12, PdfPage(text: says));
    }
    final note = notes.capture(
      text,
      files: [NewFile(name: 'Book.pdf', bytes: bytes, pages: 12)],
    );
    expect(note.attachments.single.computer, isTrue);
    return (id: note.id, hash: note.attachments.single.hash);
  }

  /// What a PDF of [longPdf] reads as.
  String twelve(String says) => List.filled(12, says).join('\n\n');

  testWidgets('Read text now reads a file left to a computer into the '
      'Note\'s text, which nothing here does by itself, and the row says so '
      'meanwhile (obf-1403)', (tester) async {
    final gate = Completer<void>();
    files = _GatedFiles(dir, gate.future);
    final (:id, :hash) = longPdf('Novel', says: 'Chapter');
    await allNotes(tester);
    await settle(tester);
    expect(files.read, isEmpty);
    expect(notes.byId(id)!.text, 'Novel');
    expect(key('file-text-later:$hash'), findsOneWidget);

    await tap(tester, key('file-menu:$hash'));
    expect(find.text('Read text now'), findsOneWidget);
    // Something moves while it reads: no settling until it is done.
    await tester.tap(key('file-read-now'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(key('file-reading:$hash'), findsOneWidget);
    expect(key('file-text-later:$hash'), findsNothing);
    expect(notes.byId(id)!.text, 'Novel');

    gate.complete();
    await tester.pump();
    await settle(tester);
    final read = notes.byId(id)!;
    expect(read.text, 'Novel\n\n${block(twelve('Chapter'))}');
    expect(read.removedAttachmentTexts, [hash]);
    expect(key('file-reading:$hash'), findsNothing);
    expect(key('file-text-later:$hash'), findsNothing);
    expect(announcements.visible, isNull);

    // Read, it is not offered again.
    await tap(tester, key('file-menu:$hash'));
    expect(key('file-open'), findsOneWidget);
    expect(key('file-read-now'), findsNothing);
  });

  testWidgets('Read text now is not offered for a small file, one without '
      'text, one read already or one whose bytes are not here '
      '(obf-1403)', (tester) async {
    String hold(String name) => notes
        .capture(
          'With $name',
          files: [NewFile(name: name, bytes: bytesOf(name))],
        )
        .attachments
        .single
        .hash;
    final done = longPdf('Read');
    notes.setAttachmentText(done.id, done.hash, 'By the computer');
    final missing = 'b' * 64;
    store.append(
      notes.capture('Far').id,
      NoteKeys.file(missing),
      jsonEncode({
        'computer': true,
        'name': 'Far.pdf',
        'pages': 40,
        'size': 9,
        'type': 'application/pdf',
      }),
    );
    final hashes = [hold('Small.txt'), hold('Plan.zip'), done.hash, missing];
    await allNotes(tester);
    await settle(tester);
    for (final hash in hashes) {
      await tap(tester, key('file-menu:$hash'));
      expect(key('file-open'), findsOneWidget, reason: hash);
      expect(key('file-read-now'), findsNothing, reason: hash);
      // A tap beside the menu closes it.
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(key('file-open'), findsNothing, reason: hash);
    }
  });

  testWidgets('a file Read text now cannot read is said at the top and '
      'stays offered (obf-1403)', (tester) async {
    final (:id, :hash) = longPdf('Locked');
    await allNotes(tester);
    await tap(tester, key('file-menu:$hash'));
    await tap(tester, key('file-read-now'));
    await settle(tester);
    expect(
      announcements.visible,
      'The text of an Attachment could not be read.',
    );
    expect(notes.byId(id)!.text, 'Locked');
    expect(key('file-text-later:$hash'), findsOneWidget);
    await tap(tester, key('file-menu:$hash'));
    expect(key('file-read-now'), findsOneWidget);
  });

  testWidgets('a file Read text now finds no text in is said at the top and '
      'counts as read (obf-1403)', (tester) async {
    final (:id, :hash) = longPdf('Blank', says: '');
    await allNotes(tester);
    await tap(tester, key('file-menu:$hash'));
    await tap(tester, key('file-read-now'));
    await settle(tester);
    expect(announcements.visible, 'No text was found in the Attachment.');
    expect(notes.byId(id)!.text, 'Blank');
    expect(notes.byId(id)!.removedAttachmentTexts, [hash]);
    expect(key('file-text-later:$hash'), findsNothing);
  });

  testWidgets('Read text now is offered only where the reader reads the '
      'store shown, never in a Legacy space (obf-1403)', (tester) async {
    final (:id, :hash) = longPdf('Mine', says: 'Mine');
    final card = notes.capture(
      'Card',
      files: [NewFile(name: 'Anna.vcf', bytes: bytesOf(anna))],
    );
    final space = Store.inMemory();
    addTearDown(space.close);
    final reader = AttachmentReader(
      notes: notes,
      files: files,
      ocr: ocr,
      spare: () => dir,
    );
    addTearDown(reader.dispose);
    for (final (shown, offered) in [(notes, true), (Notes(space), false)]) {
      late List<PopupMenuEntry<VoidCallback>> menu;
      late List<PopupMenuEntry<VoidCallback>> cardMenu;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AttachmentReaderScope(
            reader: reader,
            child: Builder(
              builder: (context) {
                menu = attachmentMenu(
                  context,
                  shown,
                  notes.byId(id)!.attachments.single,
                  id,
                );
                cardMenu = attachmentMenu(
                  context,
                  shown,
                  card.attachments.single,
                  card.id,
                );
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(reader.mayReadNow(id, hash), isTrue);
      expect(
        menu.map((entry) => entry.key),
        offered
            ? contains(const ValueKey('file-read-now'))
            : isNot(contains(const ValueKey('file-read-now'))),
      );
      // Nor does a file leave its Note there (obf-1404).
      expect(menu.map((entry) => entry.key), [
        const ValueKey('file-open'),
        const ValueKey('file-share'),
        if (offered) ...[
          const ValueKey('file-read-now'),
          const ValueKey('file-move'),
          const ValueKey('file-make-note'),
        ],
      ]);
      // Nor is one imported from there (obf-1405).
      expect(cardMenu.map((entry) => entry.key), [
        const ValueKey('file-open'),
        const ValueKey('file-share'),
        if (offered) ...[
          const ValueKey('file-import'),
          const ValueKey('file-move'),
          const ValueKey('file-make-note'),
        ],
      ]);
    }
  });

  test('a file asked for twice is read once, and one a computer read '
      'meanwhile gets no second block (obf-1403)', () async {
    final gate = Completer<void>();
    files = _GatedFiles(dir, gate.future);
    final (:id, :hash) = longPdf('Novel', says: 'Chapter');
    final reader = AttachmentReader(
      notes: notes,
      files: files,
      ocr: ocr,
      spare: () => dir,
    );
    addTearDown(reader.dispose);
    final asked = [reader.readNow(id, hash), reader.readNow(id, hash)];
    expect(reader.readsNow(id, hash), isTrue);
    expect(reader.mayReadNow(id, hash), isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    // The computer's text comes with a sync.
    notes.setAttachmentText(id, hash, 'By the computer');
    gate.complete();
    expect(await Future.wait(asked), [
      AttachmentReading.taken,
      AttachmentReading.taken,
    ]);
    expect(files.read.where((r) => r == 'pages'), hasLength(1));
    expect(notes.byId(id)!.text, 'Novel\n\n${block('By the computer')}');
    expect(reader.readsNow(id, hash), isFalse);
  });

  /// A Note [text] in [place] holding Plan.zip.
  ({String id, String hash}) withPlan(String text, {String? place}) {
    final note = notes.capture(
      text,
      place: place,
      files: [NewFile(name: 'Plan.zip', bytes: bytesOf('plan'))],
    );
    return (id: note.id, hash: note.attachments.single.hash);
  }

  Finder inPicker(Finder finder) =>
      find.descendant(of: find.byType(MergeIntoScreen), matching: finder);

  testWidgets('Move to another Note… offers every other Note, of any Kind, '
      'and puts the file on the one picked (obf-1404)', (tester) async {
    final (:id, :hash) = withPlan('Trip');
    final flat = notes.capture('Flat').id;
    final packing = notes.capture('Packing').id;
    Checklists(store).make(packing);
    await allNotes(tester);
    await tap(tester, key('file-menu:$hash'));
    await tap(tester, find.text('Move to another Note…'));
    expect(
      tester
          .widgetList<NoteCard>(inPicker(find.byType(NoteCard)))
          .map((card) => card.note.id),
      unorderedEquals([flat, packing]),
    );
    expect(inPicker(find.text('Move to another Note…')), findsOneWidget);

    await tap(
      tester,
      inPicker(find.textContaining('Flat', findRichText: true)).first,
    );
    expect(find.byType(MergeIntoScreen), findsNothing);
    expect(notes.byId(id)!.attachments, isEmpty);
    expect(notes.byId(flat)!.attachments.single.name, 'Plan.zip');
    expect(notes.fileBytes(hash), bytesOf('plan'));
    expect(announcements.visible, 'Moved to “Flat”');
    expect(announcements.visibleOffer, 'Open');
  });

  testWidgets('a Note picked that went to the trash meanwhile takes no '
      'file, said at the top (obf-1404)', (tester) async {
    final (:id, :hash) = withPlan('Trip');
    final flat = notes.capture('Flat').id;
    await allNotes(tester);
    await tap(tester, key('file-menu:$hash'));
    await tap(tester, key('file-move'));
    notes.trash(flat);
    await tester.pumpAndSettle();
    await tap(
      tester,
      inPicker(find.textContaining('Flat', findRichText: true)).first,
    );
    expect(announcements.visible, 'An Attachment was not moved.');
    expect(notes.byId(id)!.attachments.single.hash, hash);
    expect(notes.byId(flat)!.attachments, isEmpty);
  });

  testWidgets('Make a Note of it in the editor makes a Note in the same '
      'Area holding the file, whose row goes, and Open opens it '
      '(obf-1404)', (tester) async {
    final home = Places(store).addArea('Home').id;
    final (:id, :hash) = withPlan('Trip', place: home);
    await allNotes(tester);
    await tester.longPress(find.text('Trip').first);
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    await revealInEditor(tester, key('file-menu:$hash'));
    await tap(tester, key('file-menu:$hash'));
    await tap(tester, find.text('Make a Note of it'));

    final made = notes.all().singleWhere((note) => note.id != id);
    expect(made.place, home);
    expect(made.text, isEmpty);
    expect(made.attachments.single.hash, hash);
    expect(notes.byId(id)!.attachments, isEmpty);
    expect(notes.byId(id)!.text, 'Trip');
    expect(key('file:$hash'), findsNothing);
    expect(announcements.visible, 'Moved to its own Note');

    announcements.visibleAction?.call();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<NoteEditorScreen>(find.byType(NoteEditorScreen).last)
          .noteId,
      made.id,
    );
  });

  testWidgets(
    'in the picker of Move to another Note… a tap on a card that holds '
    'a file picks its Note and opens nothing (obf-1404)',
    (tester) async {
      final (:id, :hash) = withPlan('Trip');
      final flat = notes.capture(
        'Flat',
        files: [NewFile(name: 'Lease.zip', bytes: bytesOf('lease'))],
      );
      await allNotes(tester);
      await tap(tester, key('file-menu:$hash'));
      await tap(tester, key('file-move'));
      // Wherever its card is tapped, its file's place included.
      final row = inPicker(find.byType(NoteCard));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(row));
      await tester.pumpAndSettle();
      expect(find.byType(MergeIntoScreen), findsNothing);
      expect(files.opened, isEmpty);
      expect(notes.byId(id)!.attachments, isEmpty);
      expect(
        notes.byId(flat.id)!.attachments.map((file) => file.name),
        unorderedEquals(['Lease.zip', 'Plan.zip']),
      );
    },
  );

  testWidgets('in that picker the card of a Note without words draws its '
      'file\'s row; a tap on it picks the Note and opens nothing '
      '(obf-1404)', (tester) async {
    final (:id, :hash) = withPlan('Trip');
    final lease = notes.capture(
      '',
      files: [NewFile(name: 'Lease.zip', bytes: bytesOf('lease'))],
    );
    final held = lease.attachments.single.hash;
    await allNotes(tester);
    for (final part in [key('file:$held'), key('file-menu:$held')]) {
      await tap(tester, key('file-menu:$hash'));
      await tap(tester, key('file-move'));
      final inside = inPicker(part);
      expect(inside, findsOneWidget);
      await tester.ensureVisible(inside);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(inside));
      await tester.pumpAndSettle();
      expect(find.byType(MergeIntoScreen), findsNothing);
      expect(key('file-open'), findsNothing);
      expect(files.opened, isEmpty);
      expect(notes.byId(id)!.attachments, isEmpty);
      expect(
        notes.byId(lease.id)!.attachments.map((file) => file.name),
        unorderedEquals(['Lease.zip', 'Plan.zip']),
      );
      // Back again, for the other part.
      notes.moveAttachment(lease.id, hash, id);
      await tester.pumpAndSettle();
    }
  });

  /// A Note 'Party' holding [name] with [text]; the file's hash.
  ({String id, String hash}) withContacts(
    String text, {
    String name = 'people.vcf',
    String type = '',
  }) {
    final note = notes.capture(
      'Party',
      files: [NewFile(name: name, bytes: bytesOf(text), mediaType: type)],
    );
    return (id: note.id, hash: note.attachments.single.hash);
  }

  testWidgets('Import… is offered for a contact file only, by its ending or '
      'its type (obf-1405)', (tester) async {
    final ending = withContacts(anna).hash;
    final typed = withContacts(ben, name: 'contact', type: 'text/vcard').hash;
    final other = withPlan('Trip').hash;
    await allNotes(tester);
    for (final (hash, offered) in [
      (ending, true),
      (typed, true),
      (other, false),
    ]) {
      await tap(tester, key('file-menu:$hash'));
      expect(key('file-open'), findsOneWidget);
      expect(key('file-import'), offered ? findsOneWidget : findsNothing);
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Import… on a contact file asks once with how many it holds; '
      'Cancel makes nothing, Import makes the Persons, and the Attachment '
      'stays (obf-1405)', (tester) async {
    final (:id, :hash) = withContacts('$anna$ben');
    await allNotes(tester);
    await tap(tester, key('file-menu:$hash'));
    await tap(tester, find.text('Import…'));
    expect(find.text('Import these contacts?'), findsOneWidget);
    expect(
      find.text('The file holds 2 contacts. Each becomes a Person.'),
      findsOneWidget,
    );
    await tap(tester, find.text('Cancel'));
    await settle(tester);
    expect(PersonCards(store).persons(), isEmpty);
    expect(announcements.visible, isNull);

    await tap(tester, key('file-menu:$hash'));
    await tap(tester, key('file-import'));
    await tap(tester, key('file-import-yes'));
    await settle(tester);
    expect([
      for (final person in PersonCards(store).persons())
        notes.byId(person)?.text,
    ], unorderedEquals([contains('Anna Schmidt'), contains('Ben')]));
    expect(announcements.visible, 'Import finished.');
    expect(notes.byId(id)!.attachments.single.hash, hash);
    expect(notes.fileBytes(hash), bytesOf('$anna$ben'));
  });

  testWidgets('a contact file without a contact is said at the top and asks '
      'nothing (obf-1405)', (tester) async {
    final (:id, :hash) = withContacts('nothing in here');
    await allNotes(tester);
    await tap(tester, key('file-menu:$hash'));
    await tap(tester, key('file-import'));
    await settle(tester);
    expect(find.text('Import these contacts?'), findsNothing);
    expect(announcements.visible, 'The file holds no contact.');
    expect(PersonCards(store).persons(), isEmpty);
    expect(notes.byId(id)!.attachments.single.hash, hash);
  });

  /// A calendar file with a dentist's appointment to come, written for
  /// Berlin, and a fair that is over.
  final calendar = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'BEGIN:VEVENT',
    'UID:dentist@example.org',
    'DTSTART;TZID=Europe/Berlin:20261201T140000',
    'SUMMARY:Dentist',
    'END:VEVENT',
    'BEGIN:VEVENT',
    'UID:fair@example.org',
    'DTSTART;VALUE=DATE:20200101',
    'SUMMARY:Fair',
    'END:VEVENT',
    'END:VCALENDAR',
    '',
  ].join('\r\n');

  /// A Note 'Invitation' in [place] holding the calendar file [text].
  ({String id, String hash}) withEvents(
    String text, {
    String name = 'dates.ics',
    String type = '',
    String? place,
  }) {
    final note = notes.capture(
      'Invitation',
      place: place,
      files: [NewFile(name: name, bytes: bytesOf(text), mediaType: type)],
    );
    return (id: note.id, hash: note.attachments.single.hash);
  }

  testWidgets('Import… is offered for a calendar file by its ending or its '
      'type, but not in the trash (obf-1407)', (tester) async {
    final ending = withEvents(calendar).id;
    final typed = withEvents(calendar, name: 'dates', type: 'text/calendar').id;
    final trashed = withEvents(calendar).id;
    notes.trash(trashed);
    final reader = AttachmentReader(
      notes: notes,
      files: files,
      ocr: ocr,
      spare: () => dir,
    );
    addTearDown(reader.dispose);
    for (final (id, offered) in [
      (ending, true),
      (typed, true),
      (trashed, false),
    ]) {
      late List<PopupMenuEntry<VoidCallback>> menu;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AttachmentReaderScope(
            reader: reader,
            child: Builder(
              builder: (context) {
                menu = attachmentMenu(
                  context,
                  notes,
                  notes.byId(id)!.attachments.single,
                  id,
                );
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        menu.any((entry) => entry.key == const ValueKey('file-import')),
        offered,
      );
    }
  });

  testWidgets('Import… on a calendar file shows what becomes a Reminder and '
      'what does not and why; Cancel makes nothing, Import makes them where '
      'the Note lies, and once here nothing is left to import '
      '(obf-1407)', (tester) async {
    final home = Places(store).addArea('Home').id;
    final (:id, :hash) = withEvents(calendar, place: home);
    await allNotes(tester);
    Future<void> open() async {
      await tap(tester, key('file-menu:$hash'));
      await tap(tester, key('file-import'));
      expect(find.byType(CalendarImportScreen), findsOneWidget);
    }

    final t = lookupAppLocalizations(const Locale('en'));
    final when = Schedule(start: Day(2026, 12, 1), times: [ClockTime(14, 0)]);
    await open();
    expect(find.text('Import these events?'), findsOneWidget);
    expect(find.text('Each becomes a Reminder.'), findsOneWidget);
    expect(find.text('Dentist'), findsOneWidget);
    expect(find.text(scheduleText(t, 'en', when)), findsOneWidget);
    expect(
      find.text('Time as written for Europe/Berlin, not converted'),
      findsOneWidget,
    );
    expect(find.text('Not imported'), findsOneWidget);
    expect(find.text('Fair'), findsOneWidget);
    expect(find.text('Is already over'), findsOneWidget);
    await tap(tester, key('events-cancel'));
    expect(find.byType(CalendarImportScreen), findsNothing);
    expect(notes.all().map((note) => note.id), [id]);
    expect(announcements.visible, isNull);

    await open();
    await tap(tester, key('events-import'));
    expect(announcements.visible, '1 Reminder made.');
    final made = notes.all().singleWhere((note) => note.id != id);
    expect(made.text, 'Dentist');
    expect(made.place, home);
    final reminder = Routines(store).ofNote(made.id).single;
    expect(reminder.schedule.start, Day(2026, 12, 1));
    expect(reminder.schedule.times, [ClockTime(14, 0)]);
    expect(notes.byId(id)!.attachments.single.hash, hash);
    expect(notes.fileBytes(hash), bytesOf(calendar));

    await open();
    expect(key('events-import'), findsNothing);
    expect(
      find.text('The file holds no event that can be imported.'),
      findsOneWidget,
    );
    expect(find.text('Is already here'), findsOneWidget);
    await tap(tester, key('events-cancel'));
    expect(notes.all(), hasLength(2));
  });

  testWidgets('a file named as a calendar that is none is said at the top '
      '(obf-1407)', (tester) async {
    final (:id, :hash) = withEvents('no calendar');
    await allNotes(tester);
    await tap(tester, key('file-menu:$hash'));
    await tap(tester, key('file-import'));
    expect(find.byType(CalendarImportScreen), findsNothing);
    expect(
      announcements.visible,
      'The file is not a calendar file Old Brain Fix can read.',
    );
    expect(notes.all().map((note) => note.id), [id]);
  });

  testWidgets('a calendar file whose Note went to the trash behind its '
      'preview makes nothing, said at the top (obf-1407)', (tester) async {
    final (:id, :hash) = withEvents(calendar);
    await allNotes(tester);
    await tap(tester, key('file-menu:$hash'));
    await tap(tester, key('file-import'));
    notes.trash(id);
    await tester.pumpAndSettle();
    await tap(tester, key('events-import'));
    expect(announcements.visible, 'Import failed');
    expect(notes.all(), isEmpty);
  });

  testWidgets('a Mail\'s Note has the menu on its files: a nameless '
      'invitation opens its preview, its PDF moves, and the invitation '
      'becomes a Note of its own '
      '(obf-1401)', (tester) async {
    final mail = Mail(store)
      ..setUp(
        host: 'imap.example.org',
        port: 993,
        username: 'anna@example.org',
        password: 'secret',
      );
    final taken = mail.take(
      bytesOf(
        [
          'From: Ben Example <ben@example.org>',
          'To: anna@example.org',
          'Subject: Your appointment',
          'Date: Mon, 9 Nov 2026 09:30:00 +0100',
          'Message-ID: <invitation@example.org>',
          'MIME-Version: 1.0',
          'Content-Type: multipart/mixed; boundary="b"',
          '',
          '--b',
          'Content-Type: text/plain; charset=utf-8',
          '',
          'See the letter.',
          '--b',
          // As mail clients send an invitation: without a file name.
          'Content-Type: text/calendar; charset=utf-8; method=REQUEST',
          '',
          calendar,
          '--b',
          'Content-Type: application/pdf; name="Letter.pdf"',
          'Content-Disposition: attachment; filename="Letter.pdf"',
          'Content-Transfer-Encoding: base64',
          '',
          base64Encode(bytesOf('%PDF-1.4')),
          '--b--',
          '',
        ].join('\r\n'),
      ),
    );
    final id = taken.noteId!;
    final flat = notes.capture('Flat').id;
    final held = notes.byId(id)!.attachments;
    final invitation = held.singleWhere((f) => f.mediaType == 'text/calendar');
    final letter = held.singleWhere((f) => f.name == 'Letter.pdf');
    expect(invitation.name, isEmpty);

    await allNotes(tester);
    expect(key('file-menu:${letter.hash}'), findsOneWidget);
    expect(key('file-menu:${invitation.hash}'), findsOneWidget);
    // Without a name it goes by the word for a file.
    expect(find.text('Attachment'), findsOneWidget);
    await tap(tester, key('file-menu:${invitation.hash}'));
    await tap(tester, key('file-import'));
    expect(find.byType(CalendarImportScreen), findsOneWidget);
    expect(find.text('Dentist'), findsOneWidget);
    await tap(tester, key('events-cancel'));

    await tap(tester, key('file-menu:${letter.hash}'));
    await tap(tester, key('file-move'));
    await tap(
      tester,
      inPicker(find.textContaining('Flat', findRichText: true)).first,
    );
    expect(notes.byId(flat)!.attachments.single.name, 'Letter.pdf');
    expect(notes.byId(id)!.attachments.single.hash, invitation.hash);

    await tap(tester, key('file-menu:${invitation.hash}'));
    await tap(tester, key('file-make-note'));
    final made = notes.all().singleWhere(
      (note) => note.id != id && note.id != flat,
    );
    expect(made.attachments.single.hash, invitation.hash);
    expect(made.place, notes.byId(id)!.place);
    expect(notes.byId(id)!.attachments, isEmpty);
    expect(notes.byId(id)!.text, contains('See the letter.'));
  });

  testWidgets('an app (.apk) asks before it opens, once, and Cancel '
      'opens nothing', (tester) async {
    notes.capture(
      'Game',
      files: [NewFile(name: 'game.apk', bytes: bytesOf('PK'))],
    );
    // A name that says PDF and the media type of an app asks too.
    notes.capture(
      'Lease',
      files: [
        NewFile(
          name: 'Lease.pdf',
          bytes: bytesOf('PK'),
          mediaType: apkMediaType,
        ),
      ],
    );
    await allNotes(tester);
    await tap(tester, find.text('game.apk'));
    expect(find.text('Open this file?'), findsOneWidget);
    expect(
      find.text('"game.apk" could install an app. Open it anyway?'),
      findsOneWidget,
    );
    await tap(tester, find.text('Cancel'));
    await settle(tester);
    expect(files.opened, isEmpty);
    await tap(tester, find.text('game.apk'));
    await tap(tester, key('fileRiskOpen'));
    await settle(tester);
    expect(files.opened.single.bytes, utf8.encode('PK'));

    await tap(tester, find.text('Lease.pdf'));
    expect(find.text('Open this file?'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    await settle(tester);
    expect(files.opened, hasLength(1));
  });

  test('only an app is asked about on the phone', () {
    Attachment file(String name, [String type = '']) => Attachment.read(
      'abc',
      jsonEncode({'name': name, 'type': type, 'size': 1}),
    );
    expect(mayInstall(file('game.APK')), isTrue);
    expect(mayInstall(file('bundle.xapk')), isTrue);
    expect(mayInstall(file('a.pdf', apkMediaType)), isTrue);
    expect(mayInstall(file('Lease.pdf', 'application/pdf')), isFalse);
    expect(mayInstall(file('setup.exe')), isFalse);
    expect(mayInstall(file('apk')), isFalse);
  });

  testWidgets('the editor removes the file after asking once, its text '
      'staying in the Note\'s text; Read the text again adds one more '
      'block (obf-1234)', (tester) async {
    final id = notes
        .capture(
          'Rent',
          files: [NewFile(name: 'Rent.txt', bytes: bytesOf('500 EUR'))],
        )
        .id;
    final hash = notes.byId(id)!.attachments.single.hash;
    await allNotes(tester);
    await settle(tester);
    final text = 'Rent\n\n${block('500 EUR')}';
    expect(notes.byId(id)!.text, text);
    await tester.longPress(
      find.textContaining('Rent', findRichText: true).first,
    );
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
    expect(key('remove-text:$hash'), findsNothing);

    await tap(tester, key('again:$hash'));
    await settle(tester);
    final twice = '$text\n\n${block('500 EUR')}';
    expect(notes.byId(id)!.text, twice);

    // It removes: filled on the error colour (obf-1107).
    expect(
      tester
          .widget<Material>(
            find
                .descendant(
                  of: key('remove:$hash'),
                  matching: find.byType(Material),
                )
                .first,
          )
          .color,
      Theme.of(tester.element(key('remove:$hash'))).colorScheme.error,
    );
    await tap(tester, key('remove:$hash'));
    expect(find.text('Remove this Attachment?'), findsOneWidget);
    await tap(tester, find.text('Remove'));
    final note = notes.byId(id)!;
    expect(note.attachments, isEmpty);
    expect(note.removedAttachments, isEmpty);
    expect(note.text, twice);
    expect(find.text(twice), findsOneWidget);
  });

  testWidgets('the editor\'s Attach a file adds files to the Note', (
    tester,
  ) async {
    final id = notes.capture('Trip').id;
    files.nextPicked = [
      (name: 'Tickets.pdf', bytes: Uint8List(10), type: 'application/pdf'),
    ];
    await allNotes(tester);
    await tester.longPress(find.text('Trip'));
    await tester.pumpAndSettle();
    await revealInEditor(tester, key('attach-file'));
    await tap(tester, key('attach-file'));
    await settle(tester);
    expect(notes.byId(id)!.attachments.single.name, 'Tickets.pdf');
    expect(find.text('Tickets.pdf'), findsOneWidget);
  });

  test('a PDF nobody counted, as a Mail\'s, is counted here: a short one is '
      'then read here, a long one stays the computer\'s, one that cannot be '
      'counted is tried once (obf-1400)', () async {
    final short = Uint8List(310);
    final long = Uint8List(410);
    final broken = Uint8List(510);
    files.pdfs[short.length] = [const PdfPage(text: 'Invoice 42')];
    files.pdfs[long.length] = List.filled(12, const PdfPage(text: 'p'));
    final id = notes
        .capture(
          'Mail',
          files: [
            for (final (name, bytes) in [
              ('Invoice.pdf', short),
              ('Terms.pdf', long),
              ('Broken.pdf', broken),
            ])
              NewFile(name: name, bytes: bytes, mediaType: 'application/pdf'),
          ],
        )
        .id;
    expect(notes.byId(id)!.attachments.map((a) => a.computer), [
      true,
      true,
      true,
    ]);
    final reader = AttachmentReader(
      notes: notes,
      files: files,
      ocr: ocr,
      spare: () => dir,
    );
    addTearDown(reader.dispose);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    final note = notes.byId(id)!;
    expect(note.attachments.map((a) => (a.name, a.pages, a.computer)), [
      ('Invoice.pdf', 1, false),
      ('Terms.pdf', 12, true),
      ('Broken.pdf', null, true),
    ]);
    expect(note.text, 'Mail\n\n${block('Invoice 42')}');
    expect(notes.uncountedPdfs().map((f) => f.hash), [
      note.attachments.last.hash,
    ]);
    expect(dir.listSync(), isEmpty);
  });

  test('a reader without a PDF reader leaves the PDF unread', () async {
    final id = notes
        .capture(
          '',
          files: [NewFile(name: 'a.pdf', bytes: Uint8List(3), pages: 1)],
        )
        .id;
    final reader = AttachmentReader(
      notes: notes,
      files: const NoFiles(),
      ocr: ocr,
      spare: () => dir,
    );
    addTearDown(reader.dispose);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(notes.byId(id)!.attachmentTexts, isEmpty);
    expect(dir.listSync(), isEmpty);
  });
}

/// [FakeFiles] whose PDF reader answers once [gate] opens.
class _GatedFiles extends FakeFiles {
  final Future<void> gate;

  _GatedFiles(super.dir, this.gate);

  @override
  Future<int?> pdfPages(String path) async {
    final pages = await super.pdfPages(path);
    await gate;
    return pages;
  }
}
