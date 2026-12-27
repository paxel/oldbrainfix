import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'remove_media_test.dart' show extracted, found, photo, syncAll;
import 'shared_areas_test.dart' show exchange, ticking;

Uint8List _b(String text) => Uint8List.fromList(utf8.encode(text));

NewFile _file(String name, String bytes, {int? pages, String type = ''}) =>
    NewFile(name: name, bytes: _b(bytes), pages: pages, mediaType: type);

DateTime _wall(DateTime utc) => utc;

void main() {
  late DateTime Function() clock;
  late Store ann;
  late Notes notes;

  setUp(() {
    clock = ticking();
    ann = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ann');
    notes = Notes(ann);
  });
  tearDown(() => ann.close());

  List<String> hashes(List<({String noteId, String hash})> blobs) => [
    for (final b in blobs) b.hash,
  ];

  test('a file is attached as it is and waits to be read where its kind '
      'allows', () {
    final big = Uint8List(FileTexts.phoneBytes + 1);
    final note = notes.capture(
      'Papers',
      files: [
        _file('Lease.pdf', '%PDF-1.4 lease', pages: 2),
        _file('Scan.pdf', '%PDF-1.4 scan', pages: 40),
        _file('notes.md', '# Notes'),
        NewFile(name: 'big.txt', bytes: big),
        _file('plan.dwg', 'dwg'),
      ],
    );
    expect(
      [for (final a in note.attachments) a.name],
      ['Lease.pdf', 'Scan.pdf', 'notes.md', 'big.txt', 'plan.dwg'],
    );
    expect(
      [for (final a in note.attachments) a.computer],
      [false, true, false, true, false],
    );
    final lease = note.attachments.first;
    expect(lease.mediaType, 'application/pdf');
    expect((lease.size, lease.pages), (14, 2));
    expect(
      ann.current(note.id, NoteKeys.file(lease.hash)),
      '{"name":"Lease.pdf","pages":2,"size":14,"type":"application/pdf"}',
    );
    expect(notes.fileBytes(lease.hash), _b('%PDF-1.4 lease'));
    expect(ann.photo(lease.hash), isNull);
    String h(int i) => note.attachments[i].hash;
    expect(hashes(notes.unreadAttachments(computer: false)), [h(0), h(2)]);
    expect(hashes(notes.unreadAttachments(computer: true)), [
      h(0),
      h(1),
      h(2),
      h(3),
    ]);
    expect(
      notes.setAttachmentText(note.id, h(0), '  Rent \r\n\r\n\r\n due '),
      isTrue,
    );
    expect(notes.setAttachmentText(note.id, h(2), ''), isTrue);
    final read = notes.byId(note.id)!;
    expect(read.text, 'Papers\n\n${extracted('Rent\n\n due')}');
    expect(read.attachmentTexts, isEmpty);
    expect(read.removedAttachmentTexts, [h(0), h(2)]);
    expect(hashes(notes.unreadAttachments(computer: true)), [h(1), h(3)]);
    expect(
      () => notes.setAttachmentText(note.id, '0' * 64, 'x'),
      throwsArgumentError,
    );
    expect(
      () => notes.attachFile('note:none', _file('a.txt', 'a')),
      throwsArgumentError,
    );
    expect(read.aloneFile, isNull, reason: 'it has words and five files');
    notes.trash(note.id);
    expect(notes.unreadAttachments(computer: true), isEmpty);
  });

  test('a file kept from its path, in chunks, is attached by its hash as '
      'one attached from its bytes; kept twice, it is there once', () {
    final dir = Directory.systemTemp.createTempSync('kept_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final files = FileBlobs('${dir.path}/files');
    final bytes = Uint8List.fromList([
      for (var i = 0; i < (3 << 20) + 17; i++) i % 253,
    ]);
    final path = (File('${dir.path}/picked')..writeAsBytesSync(bytes)).path;
    final hash = files.putFrom(path);
    expect(hash, ann.putFile(bytes));
    expect(files.putFrom(path), hash);
    expect(files.has(hash), isTrue);
    expect(files.get(hash), bytes);
    // Nothing left beside it.
    expect(files.dir.listSync().map((f) => f.uri.pathSegments.last), [hash]);
    expect(files.has('a' * 64), isFalse);
    expect(files.has('../picked'), isFalse);
    // A file that cannot be read leaves nothing beside.
    expect(
      () => files.putFrom('${dir.path}/missing'),
      throwsA(isA<FileSystemException>()),
    );
    expect(files.dir.listSync().length, 1);

    final memory = MemoryBlobs();
    expect(memory.putFrom(path), hash);
    expect(memory.has(hash), isTrue);
    expect(ann.hasFile(hash), isTrue);
    final note = notes.capture(
      'Big',
      files: [NewFile.kept(name: 'Big.bin', hash: hash, size: bytes.length)],
    );
    expect(note.attachments.single.hash, hash);
    expect(note.attachments.single.size, bytes.length);
    final missing = NewFile.kept(name: 'Gone.pdf', hash: 'b' * 64, size: 1);
    expect(() => notes.attachFile(note.id, missing), throwsArgumentError);
    final huge = NewFile.kept(name: 'Film', hash: hash, size: maxFileBytes + 1);
    expect(() => notes.attachFile(note.id, huge), throwsArgumentError);
    expect(notes.byId(note.id)?.attachments.length, 1);
  });

  test('a Note made from a file alone shows the file', () {
    final letter = notes.capture('', files: [_file('Letter.odt', 'PK')]);
    expect(letter.aloneFile?.name, 'Letter.odt');
    final hash = notes.attachFile(letter.id, _file('Other.ods', 'PK2'));
    expect(notes.byId(letter.id)!.aloneFile, isNull);
    final withPhoto = notes.capture(
      '',
      photos: [photo(1)],
      files: [_file('a.zip', 'z')],
    );
    expect(withPhoto.aloneFile, isNull);
    final worded = notes.capture('About it', files: [_file('a.zip', 'z')]);
    expect(worded.aloneFile, isNull);
    expect(notes.byId(letter.id)!.attachments[1].hash, hash);
  });

  test('a file goes whether it was read or not; the text read out of it '
      'stays in the Note\'s text, and reading it again adds a block', () {
    final note = notes.capture(
      '',
      files: [
        _file('Lease.txt', 'lease'),
        _file('Bill.txt', 'bill'),
        _file('x.zip', 'zip'),
      ],
    );
    final [lease, bill, zip] = [for (final a in note.attachments) a.hash];
    notes.setAttachmentText(note.id, lease, 'Rent due');
    notes.setAttachmentText(note.id, bill, 'Power bill');
    final both = '${extracted('Rent due')}\n\n${extracted('Power bill')}';
    var read = notes.byId(note.id)!;
    expect(read.text, both);
    expect(read.attachmentTexts, isEmpty);
    expect(read.removedAttachmentTexts, [lease, bill]);
    expect(hashes(notes.unreadAttachments(computer: true)), isEmpty);
    expect(notes.mayRemoveAttachment(note.id, zip), isTrue);
    notes.removeAttachment(note.id, zip);
    final mark = ann.currentSeq();
    notes.removeAttachment(note.id, lease);
    expect(
      [for (final e in ann.entriesAfter(mark)) e.field],
      [NoteKeys.file(lease)],
      reason: 'the file\'s field alone',
    );
    read = notes.byId(note.id)!;
    expect([for (final a in read.attachments) a.hash], [bill]);
    expect(read.removedAttachments, isEmpty);
    expect(read.text, both);
    expect(notes.fileBytes(lease), isNull, reason: 'its bytes go');
    expect(ann.knowsBlob('file/$lease'), isFalse);
    expect(ann.missingBlobs(), isEmpty);
    expect(notes.mayRemoveAttachment(note.id, lease), isFalse);
    notes.setAttachmentText(note.id, bill, 'Power bill, March');
    expect(
      notes.byId(note.id)!.text,
      '$both\n\n${extracted('Power bill, March')}',
    );
  });

  test('what another Device wrote of a file is read as data only', () {
    final hash = 'a' * 64;
    Attachment read(String value) => Attachment.read(hash, value);
    final plain = read(
      '{"name":"../../.bashrc","size":5,"type":"Text/Plain; charset=utf-8"}',
    );
    expect((plain.name, plain.mediaType), ('.bashrc', 'text/plain'));
    expect((plain.size, plain.pages, plain.computer), (5, null, false));
    final crafted = read(
      r'{"computer":"yes","name":"inv\u202Efdp.exe\u0007","pages":1.0,'
      r'"size":-3,"type":"<script>"}',
    );
    expect(crafted.name, 'invfdp.exe');
    expect(crafted.mediaType, unknownType);
    expect((crafted.size, crafted.pages, crafted.computer), (0, null, false));
    final huge = read(
      '{"name":"..","pages":9007199254740993,"size":9007199254740992}',
    );
    expect((huge.name, huge.pages, huge.size), ('', null, 1 << 53));
    for (final garbled in ['', 'null', '[1]', '"name"', '{"name":3}']) {
      final a = read(garbled);
      expect((a.name, a.mediaType, a.size), ('', unknownType, 0));
    }
    expect(cleanName(r'C:\Users\ann\ Brief.pdf '), 'Brief.pdf');
    expect(cleanName('ä' * 300).runes, hasLength(255));
    expect(
      cleanType('application/vnd.oasis.opendocument.text'),
      'application/vnd.oasis.opendocument.text',
    );
    expect(cleanType('text'), unknownType);
    expect(cleanType('tëxt/plain'), unknownType);
  });

  test('the text read out of a file, one a version before kept beside it '
      'and file names are searched', () {
    final letter = notes.capture('', files: [_file('Lease.txt', 'lease')]);
    final hash = letter.attachments.single.hash;
    notes.setAttachmentText(letter.id, hash, 'Rent due on the first');
    final target = notes.capture('Papers');
    final merged = notes.capture('', files: [_file('plan.dwg', 'dwg')]);
    notes.merge(merged.id, target.id);
    final old = notes.capture('Water', files: [_file('Water.txt', 'water')]);
    ann.append(
      old.id,
      NoteKeys.fileText(old.attachments.single.hash),
      'Meter reading 4711',
    );
    expect(found(ann, 'RENT DUE'), [letter.id]);
    expect(found(ann, 'lease.t'), [letter.id]);
    expect(found(ann, 'plan.dwg'), [target.id]);
    expect(found(ann, 'meter'), [old.id]);
    notes.edit(letter.id, 'Lease');
    expect(found(ann, 'rent'), isEmpty);
    expect(found(ann, 'lease'), [letter.id]);
  });

  test('a file and its text travel to the other Device', () {
    final desk = Store.inMemory(clock: clock)
      ..applyProfileDefaults(name: 'Ann');
    addTearDown(desk.close);
    syncAll(desk, ann);
    final scan = notes.capture(
      '',
      files: [_file('Scan.pdf', '%PDF-1.4 thick', pages: 30)],
    );
    final hash = scan.attachments.single.hash;
    expect(
      notes.unreadAttachments(computer: false),
      isEmpty,
      reason: 'left to the computer',
    );
    syncAll(desk, ann);
    expect(desk.missingBlobs(), isEmpty);
    expect(Notes(desk).fileBytes(hash), _b('%PDF-1.4 thick'));
    expect(hashes(Notes(desk).unreadAttachments(computer: true)), [hash]);
    Notes(desk).setAttachmentText(scan.id, hash, 'Page one\n\nPage two');
    syncAll(desk, ann);
    expect(notes.byId(scan.id)!.text, extracted('Page one\n\nPage two'));
    expect(notes.unreadAttachments(computer: true), isEmpty);
  });

  test('a PDF whose pages nobody counted, as a Mail\'s, waits for its count '
      'and then for who reads one of so many pages', () {
    final mail = notes.capture(
      'Your invoice',
      files: [
        _file('Invoice.pdf', '%PDF-1.4 inv', type: 'application/pdf'),
        _file('Terms.pdf', '%PDF-1.4 terms', type: 'application/pdf'),
        _file('Read.pdf', '%PDF-1.4 read', type: 'application/pdf'),
        _file('Lease.pdf', '%PDF-1.4 lease', pages: 2),
        _file('notes.md', '# Notes'),
        _file('plan.dwg', 'dwg'),
      ],
    );
    final later = notes.capture('', files: [_file('Later.pdf', '%PDF later')]);
    final [invoice, terms, read, lease, md, _] = [
      for (final a in mail.attachments) a.hash,
    ];
    final newest = later.attachments.single.hash;
    expect(
      notes.setAttachmentText(mail.id, read, 'Read by a computer'),
      isTrue,
    );
    expect(
      ann.current(mail.id, NoteKeys.file(invoice)),
      '{"computer":true,"name":"Invoice.pdf","size":12,'
      '"type":"application/pdf"}',
    );
    expect(notes.uncountedPdfs(), [
      (noteId: later.id, hash: newest),
      (noteId: mail.id, hash: invoice),
      (noteId: mail.id, hash: terms),
    ]);
    expect(hashes(notes.unreadAttachments(computer: false)), [lease, md]);

    final mark = ann.currentSeq();
    expect(notes.setAttachmentPages(mail.id, invoice, 3), isTrue);
    expect(
      [for (final e in ann.entriesAfter(mark)) (e.entity, e.field, e.value)],
      [
        (
          mail.id,
          NoteKeys.file(invoice),
          '{"name":"Invoice.pdf","pages":3,"size":12,'
              '"type":"application/pdf"}',
        ),
      ],
    );
    expect(notes.setAttachmentPages(mail.id, terms, 11), isTrue);
    expect(
      ann.current(mail.id, NoteKeys.file(terms)),
      '{"computer":true,"name":"Terms.pdf","pages":11,"size":14,'
      '"type":"application/pdf"}',
    );
    final counted = notes.byId(mail.id)!.attachments;
    expect(
      [for (final a in counted.take(2)) (a.hash, a.pages, a.computer)],
      [(invoice, 3, false), (terms, 11, true)],
    );
    expect(hashes(notes.uncountedPdfs()), [newest]);
    expect(hashes(notes.unreadAttachments(computer: false)), [
      invoice,
      lease,
      md,
    ]);
    expect(hashes(notes.unreadAttachments(computer: true)), [
      newest,
      invoice,
      terms,
      lease,
      md,
    ]);

    // Counted already, no PDF, not there, or no count.
    final done = ann.currentSeq();
    expect(notes.setAttachmentPages(mail.id, invoice, 4), isFalse);
    expect(notes.setAttachmentPages(mail.id, md, 1), isFalse);
    expect(notes.setAttachmentPages(mail.id, '0' * 64, 1), isFalse);
    expect(notes.setAttachmentPages('note:none', invoice, 1), isFalse);
    expect(notes.setAttachmentPages(later.id, newest, -1), isFalse);
    expect(notes.setAttachmentPages(later.id, newest, (1 << 53) + 1), isFalse);
    expect(ann.entriesAfter(done), isEmpty);
    notes.trash(later.id);
    expect(notes.uncountedPdfs(), isEmpty);
  });

  test('a Member\'s Device counts no pages on another\'s Note', () {
    final ben = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ben');
    addTearDown(ben.close);
    final area = ann.share(Places(ann).addArea('Household').id);
    exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
    final bill = notes.capture(
      'Bill',
      place: area,
      files: [_file('Bill.pdf', '%PDF-1.4 bill')],
    );
    final hash = bill.attachments.single.hash;
    syncAll(ben, ann);
    expect(Notes(ben).byId(bill.id)?.attachments.single.hash, hash);
    final mark = ben.currentSeq();
    expect(Notes(ben).uncountedPdfs(), isEmpty);
    expect(Notes(ben).setAttachmentPages(bill.id, hash, 2), isFalse);
    expect(ben.entriesAfter(mark), isEmpty, reason: 'nothing written');
    expect(hashes(notes.uncountedPdfs()), [hash]);
    expect(notes.setAttachmentPages(bill.id, hash, 2), isTrue);
    syncAll(ben, ann);
    expect(Notes(ben).byId(bill.id)?.attachments.single.pages, 2);
  });

  test('a Member\'s machine leaves another\'s file to the owner\'s; a text '
      'of his beside it, as versions before wrote one, and a removal of it '
      'are ignored, so the owner\'s Device reads the file', () {
    final ben = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ben');
    addTearDown(ben.close);
    final area = ann.share(Places(ann).addArea('Household').id);
    exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
    final lease = notes.capture(
      'Lease',
      place: area,
      files: [_file('Lease.docx', 'PK lease'), _file('Bill.txt', 'bill')],
    );
    final [docx, bill] = [for (final a in lease.attachments) a.hash];
    notes.setAttachmentText(lease.id, bill, 'Power bill');
    final own = Notes(
      ben,
    ).capture('Receipt', place: area, files: [_file('Receipt.txt', 'receipt')]);
    final receipt = own.attachments.single.hash;
    syncAll(ben, ann);
    expect(hashes(Notes(ben).unreadAttachments(computer: true)), [receipt]);
    expect(hashes(notes.unreadAttachments(computer: true)), [receipt, docx]);
    final mark = ben.currentSeq();
    expect(Notes(ben).setAttachmentText(lease.id, docx, 'Rent due'), isFalse);
    expect(ben.entriesAfter(mark), isEmpty, reason: 'nothing written');
    expect(Notes(ben).setAttachmentText(own.id, receipt, 'Paid'), isTrue);
    // As a version before obf-1234 wrote it, then a modified app: a
    // removal, a text of his and a file of his.
    ben.append(lease.id, NoteKeys.fileText(docx), 'Rent due');
    ben.append(lease.id, NoteKeys.fileText(docx), null);
    ben.append(lease.id, NoteKeys.text, StoredText.plain('Gone').encode());
    ben.append(
      lease.id,
      NoteKeys.file('b' * 64),
      '{"name":"x.exe","size":1,"type":"application/x"}',
    );
    syncAll(ben, ann);
    final read = 'Lease\n\n${extracted('Power bill')}';
    for (final store in [ann, ben]) {
      final note = Notes(store).byId(lease.id)!;
      expect(note.text, read);
      expect(note.attachmentTexts, isEmpty, reason: 'his text is ignored');
      expect(note.attachments, hasLength(2), reason: 'his file is ignored');
    }
    expect(Notes(ben).moveExtractedTexts(_wall), 0, reason: 'not his');
    expect(notes.moveExtractedTexts(_wall), 0, reason: 'his is no text');
    expect(hashes(notes.unreadAttachments(computer: true)), [docx]);
    expect(notes.setAttachmentText(lease.id, docx, 'Rent'), isTrue);
    syncAll(ben, ann);
    for (final store in [ann, ben]) {
      final note = Notes(store).byId(lease.id)!;
      expect(note.text, '$read\n\n${extracted('Rent')}');
      expect(note.attachmentTexts, isEmpty);
      expect(note.removedAttachmentTexts, [docx, bill]);
    }
  });

  test('an attached file goes in a Pack with its name only when ticked and '
      'its text without it', () {
    final ben = device(clock, 'Ben');
    final papers = Places(ann).addArea('Papers').id;
    final lease = notes.capture(
      'Lease',
      place: papers,
      files: [
        _file(
          'Lease.pdf',
          '%PDF-1.4 lease',
          pages: 12,
          type: 'application/pdf',
        ),
        _file('plan.dwg', 'dwg'),
      ],
    );
    final pdf = lease.attachments.first.hash;
    // A text beside the file, as versions before obf-1234 kept one.
    ann.append(lease.id, NoteKeys.fileText(pdf), 'Rent due');
    final pack = ann.packOf(lease.id);
    expect(
      [for (final c in pack.tree().single.children.single.children) c.kind],
      [PackItemKind.file, PackItemKind.fileText, PackItemKind.file],
    );
    final ticks = pack.exportTicks();
    expect(ticks, contains(PackItemKeys.fileText(0, 0)));
    expect(ticks, isNot(contains(PackItemKeys.file(0, 0))));
    final opened = ben.openPack(ann.writePack(pack, ticks));
    final files = opened.pack.notes.single.attachments;
    expect(files, hasLength(1), reason: 'the file without a text stays out');
    expect(files.single.hasFile, isFalse);
    expect(files.single.text, 'Rent due');
    void add(OpenedPack opened) => ben.addPack(
      opened,
      opened.pack.allKeys(),
      claim: true,
      wallClock: _wall,
      suffix: 'Pack',
      noArea: 'From a Pack',
    );
    add(opened);
    final added = Notes(ben).all().single;
    expect(added.attachments, isEmpty);
    expect(added.removedAttachments, hasLength(1));
    expect(added.attachmentTexts.values, ['Rent due']);

    add(ben.openPack(ann.writePack(pack, pack.allKeys())));
    final second = Notes(ben).all().firstWhere((n) => n.attachments.isNotEmpty);
    expect(
      [for (final a in second.attachments) a.name],
      ['Lease.pdf', 'plan.dwg'],
    );
    expect(second.attachments.first.pages, 12);
    expect(second.attachments.first.computer, isTrue);
    expect(second.attachments[1].mediaType, 'application/octet-stream');
    expect(ben.file(pdf), _b('%PDF-1.4 lease'));
    expect(second.attachmentTexts[pdf], 'Rent due');
  });

  group(
    'a file moves to another Note or gets a Note of its own (obf-1404)',
    () {
      List<(String, String, String?)> after(Store store, int mark) => [
        for (final e in store.entriesAfter(mark)) (e.entity, e.field, e.value),
      ];
      Set<String> unread() => {
        for (final b in notes.unreadAttachments(computer: true))
          '${b.noteId} ${b.hash}',
      };

      test('moved it is held by the other Note before the first lets it go, as '
          'written down; the text read out stays and it is read again', () {
        final mail = notes.capture(
          'Your invoice',
          files: [
            _file('Scan.pdf', '%PDF-1.4 scan', pages: 40),
            _file('Bill.txt', 'bill'),
          ],
        );
        final [scan, bill] = [for (final a in mail.attachments) a];
        notes.setAttachmentText(mail.id, bill.hash, 'Power bill');
        final into = notes.capture('Tax');
        expect(notes.mayMoveAttachment(mail.id, scan.hash, into.id), isTrue);
        final mark = ann.currentSeq();
        notes.moveAttachment(mail.id, scan.hash, into.id);
        expect(after(ann, mark), [
          (
            into.id,
            NoteKeys.file(scan.hash),
            '{"computer":true,"name":"Scan.pdf","pages":40,"size":13,'
                '"type":"application/pdf"}',
          ),
          (mail.id, NoteKeys.file(scan.hash), null),
        ]);
        notes.moveAttachment(mail.id, bill.hash, into.id);
        final left = notes.byId(mail.id)!;
        expect(left.attachments, isEmpty);
        expect(left.removedAttachments, isEmpty);
        expect(left.text, 'Your invoice\n\n${extracted('Power bill')}');
        final got = notes.byId(into.id)!;
        expect(got.attachments, [scan, bill]);
        expect(got.text, 'Tax');
        expect(unread(), {
          '${into.id} ${scan.hash}',
          '${into.id} ${bill.hash}',
        });
        expect(ann.dropRemovedBlobs(), isEmpty);
        expect(notes.fileBytes(scan.hash), _b('%PDF-1.4 scan'));
        expect(notes.fileBytes(bill.hash), _b('bill'));

        // Back where its text still stands, it is not read a second time.
        notes.moveAttachment(into.id, bill.hash, mail.id);
        expect(notes.byId(mail.id)!.attachments, [bill]);
        expect(unread(), {'${into.id} ${scan.hash}'});
      });

      test('a Note that holds the file already keeps its own; the other only '
          'lets it go', () {
        final from = notes.capture('Mail', files: [_file('a.txt', 'same')]);
        final into = notes.capture('Tax', files: [_file('b.txt', 'same')]);
        final hash = from.attachments.single.hash;
        final mark = ann.currentSeq();
        notes.moveAttachment(from.id, hash, into.id);
        expect(after(ann, mark), [(from.id, NoteKeys.file(hash), null)]);
        expect(notes.byId(into.id)!.attachments.single.name, 'b.txt');
        expect(notes.fileBytes(hash), _b('same'));
      });

      test('a Note of it lies where its Note lies, without a text, and the '
          'text read out becomes its own', () {
        final places = Places(ann);
        final area = places.addArea('Papers').id;
        final topic = places.addTopic(area, 'Tax').id;
        final mail = notes.capture(
          'Your invoice',
          place: topic,
          files: [_file('Bill.txt', 'bill')],
        );
        final bill = mail.attachments.single;
        notes.setAttachmentText(mail.id, bill.hash, 'Power bill');
        final id = notes.noteOfAttachment(mail.id, bill.hash);
        final made = notes.byId(id)!;
        expect((made.text, made.place), ('', topic));
        expect(made.aloneFile, bill);
        expect(NoteKinds(ann).of(id), NoteKind.plain);
        expect(ann.isHiddenFromAi(id), isFalse);
        final left = notes.byId(mail.id)!;
        expect(left.attachments, isEmpty);
        expect(left.text, 'Your invoice\n\n${extracted('Power bill')}');
        expect(unread(), {'$id ${bill.hash}'});
        expect(ann.dropRemovedBlobs(), isEmpty);
        expect(notes.setAttachmentText(id, bill.hash, 'Power bill'), isTrue);
        expect(notes.byId(id)!.text, extracted('Power bill'));
      });

      test("a Section's file goes to its Note, to another and to one of its "
          'own', () {
        final area = Places(ann).addArea('Papers').id;
        final note = notes.capture('Lease', place: area);
        final merged = notes.capture(
          'Mail',
          files: [
            _file('a.txt', 'a'),
            _file('b.txt', 'b'),
            _file('c.txt', 'c'),
          ],
        );
        final other = notes.capture('Other');
        notes.merge(merged.id, note.id);
        final [a, b, c] = [for (final f in merged.attachments) f.hash];
        notes
          ..moveAttachment(merged.id, a, note.id)
          ..moveAttachment(merged.id, b, other.id);
        final id = notes.noteOfAttachment(merged.id, c);
        expect(notes.byId(note.id)!.attachments.single.hash, a);
        expect(notes.byId(other.id)!.attachments.single.hash, b);
        expect(notes.byId(id)!.attachments.single.hash, c);
        expect(notes.byId(id)!.place, area, reason: "the Section's Note's");
        expect(notes.sections(note.id).single.attachments, isEmpty);
      });

      test('refused, writing nothing: no such file or Note, the same Note, a '
          'Section to move to, and the trash at either end', () {
        final note = notes.capture('Lease', files: [_file('a.txt', 'a')]);
        final hash = note.attachments.single.hash;
        final into = notes.capture('Tax');
        final merged = notes.capture('Old', files: [_file('m.txt', 'm')]);
        final old = merged.attachments.single.hash;
        final gone = notes.capture('Gone', files: [_file('g.txt', 'g')]);
        final lost = gone.attachments.single.hash;
        final under = notes.capture('Under');
        notes
          ..merge(merged.id, under.id)
          ..trash(under.id)
          ..trash(gone.id);
        final section = notes.capture('Section');
        notes.merge(section.id, into.id);
        final mark = ann.currentSeq();
        for (final (from, file, to) in [
          (note.id, '0' * 64, into.id),
          ('note:none', hash, into.id),
          (note.id, hash, 'note:none'),
          (note.id, hash, note.id),
          (note.id, hash, section.id),
          (note.id, hash, gone.id),
          (gone.id, lost, into.id),
          (merged.id, old, into.id),
        ]) {
          expect(notes.mayMoveAttachment(from, file, to), isFalse);
          expect(
            () => notes.moveAttachment(from, file, to),
            throwsA(isA<Error>()),
          );
        }
        for (final (from, file) in [
          (note.id, '0' * 64),
          ('note:none', hash),
          (gone.id, lost),
          (merged.id, old),
        ]) {
          expect(
            () => notes.noteOfAttachment(from, file),
            throwsA(isA<Error>()),
          );
        }
        expect(ann.entriesAfter(mark), isEmpty);
      });

      test('Hidden from AI does not meet a Shared Area, and a Note made of a '
          "hidden Note's file is hidden", () {
        final area = ann.share(Places(ann).addArea('Household').id);
        final shared = notes.capture(
          'Shared',
          place: area,
          files: [_file('s.txt', 's')],
        );
        final hidden = notes.capture('Hidden', files: [_file('h.txt', 'h')]);
        ann.setHiddenFromAi(hidden.id, true);
        final mark = ann.currentSeq();
        for (final (from, to) in [(hidden, shared), (shared, hidden)]) {
          final hash = from.attachments.single.hash;
          expect(notes.mayMoveAttachment(from.id, hash, to.id), isFalse);
          expect(
            () => notes.moveAttachment(from.id, hash, to.id),
            throwsA(isA<HiddenFromAiRefused>()),
          );
        }
        expect(ann.entriesAfter(mark), isEmpty);
        final id = notes.noteOfAttachment(
          hidden.id,
          hidden.attachments.single.hash,
        );
        expect(ann.isMarkedHiddenFromAi(id), isTrue);
      });

      test("a Member moves no file from or to another's Note; one the owner "
          'moves is no longer shown as added by the Member', () {
        final ben = Store.inMemory(clock: clock)
          ..applyProfileDefaults(name: 'Ben');
        addTearDown(ben.close);
        final area = ann.share(Places(ann).addArea('Household').id);
        exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
        final hers = notes.capture(
          'Hers',
          place: area,
          files: [_file('hers.txt', 'hers')],
        );
        final his = Notes(ben)
            .capture('His', place: area, files: [_file('his.txt', 'his')]);
        syncAll(ben, ann);
        final (a, b) = (
          hers.attachments.single.hash,
          his.attachments.single.hash,
        );
        final mark = ben.currentSeq();
        for (final (from, hash, to) in [
          (hers.id, a, his.id),
          (his.id, b, hers.id),
        ]) {
          expect(Notes(ben).mayMoveAttachment(from, hash, to), isFalse);
          expect(
            () => Notes(ben).moveAttachment(from, hash, to),
            throwsStateError,
          );
        }
        expect(() => Notes(ben).noteOfAttachment(hers.id, a), throwsStateError);
        expect(ben.entriesAfter(mark), isEmpty, reason: 'nothing written');

        expect(ann.fileAddedBy(his.id, b)?.name, 'Ben');
        notes.moveAttachment(his.id, b, hers.id);
        expect(ann.fileAddedBy(hers.id, b), isNull);
        syncAll(ben, ann);
        expect(Notes(ben).byId(his.id)!.attachments, isEmpty);
        expect(
          [for (final f in Notes(ben).byId(hers.id)!.attachments) f.hash],
          [a, b],
        );
        expect(ben.file(b), _b('his'));
      });
    },
  );

  test('the local network carries a file as large as a bundle does', () {
    expect(maxBlobBytes, maxBundleBlobBytes);
    expect(maxBlobBytes, maxFileBytes);
  });
}
