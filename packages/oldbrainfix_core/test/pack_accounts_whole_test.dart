import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'people_test.dart' show device;
import 'shared_areas_test.dart' show ticking;

DateTime _wall(DateTime utc) => utc;

/// The payload of the Pack file [bytes], as a text.
String _payloadOf(Uint8List bytes) =>
    (jsonDecode(utf8.decode(bytes)) as Map<String, Object?>)['pack']! as String;

/// The Pack file of the payload [json], unsigned, keys sorted as both
/// cores write them.
Uint8List _packOfJson(Map<String, Object?> json) => utf8.encode(
  jsonEncode({
    'pack': jsonEncode(sortedJson(json)),
    'type': 'oldbrainfix-pack',
  }),
);

/// What else an Account and the Notes beside it bring back whole from a
/// Backup and a Legacy space (obf-1391, ADR 0092): the columns its
/// statements are imported by, its removed Transactions as removed, the
/// note of the Relation "holds", the order of a Note's parts and the app
/// links in the texts, pointing at the copies; none of it in a Pack's
/// file.
void main() {
  const columns = ImportColumns(
    date: 'Buchungstag',
    amount: 'Betrag',
    payeeOut: 'Empfänger',
    payeeIn: 'Auftraggeber',
    text: ['Verwendungszweck', 'Info'],
    status: 'Status',
    reference: 'Kundenreferenz',
  );
  late DateTime Function() clock;
  late Store ann;
  late Store ben;
  late String area;
  late String anna;
  late String giro;
  late String visa;
  late String trip;
  late String one;
  late String two;
  late String three;
  late String gone;

  setUp(() {
    clock = ticking();
    ann = device(clock, 'Ann')..renameOwnProfile('Ann');
    ben = device(clock, 'Ben')..renameOwnProfile('Ben');
    final places = Places(ann);
    area = places.addArea('Money').id;
    final notes = Notes(ann);
    final accounts = AccountNotes(ann);
    // Anna holds the Giro, the Relation with a note.
    anna = PersonNotes(ann).add('Anna Weber', place: area);
    giro = accounts.addBankAccount(
      anna,
      name: 'Giro',
      iban: 'DE89370400440532013000',
    );
    final relations = Relations(ann);
    final holds = relations.heldBy(anna).single;
    relations.edit(
      anna,
      holds.id,
      RelationKinds.holds,
      note: 'Joint with Bert',
    );
    // Ann's Visa: a card, import columns, Transactions with the bank's
    // reference and details, and two removed.
    visa = notes.capture('Visa', place: area).id;
    accounts
      ..make(visa, 'EUR')
      ..setCard(
        visa,
        number: '4111 1111 1111 1111',
        expiry: '05/27',
        nameOnCard: 'ANN OWN',
        code: '737',
      )
      ..add(visa, date: Day(2026, 1, 2), amount: -1250, payee: 'Bakery');
    final booked = accounts.add(
      visa,
      date: Day(2026, 1, 3),
      amount: 250000,
      payee: 'Employer',
      category: AccountKeys.transferCategory,
      text: 'Salary',
    );
    ann
      ..append(booked.id, TransactionKeys.reference, 'REF-42')
      ..append(
        booked.id,
        TransactionKeys.details,
        AccountNotes.encodeDetails(const [('Info', 'January')]) ??
            fail('no details'),
      );
    final kiosk = accounts.add(
      visa,
      date: Day(2026, 1, 4),
      amount: -100,
      payee: 'Kiosk',
    );
    gone = kiosk.id;
    final also = accounts.add(
      visa,
      date: Day(2026, 1, 1),
      amount: -5000,
      text: 'Twice',
    );
    ann.append(also.id, TransactionKeys.reference, 'REF-7');
    accounts.trashTransaction(gone);
    accounts.trashTransaction(also.id);
    AccountStatements(ann).setImportColumns(visa, columns);
    // A Trip of three parts in an order set by hand, the third in another
    // Area; its text links to the first and the third, its Amend to the
    // second.
    trip = notes.capture('Trip', place: area).id;
    one = notes.capture('Day one', place: area).id;
    two = notes.capture('Day two', place: area).id;
    final other = places.addArea('Other').id;
    three = notes.capture('Day three', place: other).id;
    for (final part in [one, two, three]) {
      relations.relate(part, trip, RelationKinds.partOf);
    }
    relations.orderParts(trip, [two, three, one]);
    String link(String id) => AppLink(AppLinkKind.note, id).url;
    notes
      ..edit(
        trip,
        'Trip\nFirst [one](${link(one)}), last [three](${link(three)})',
        format: TextFormats.markdown,
      )
      ..amend(trip, 'Then [two](${link(two)})', format: TextFormats.markdown)
      ..capture('Plain ${link(one)}', place: area);
  });

  /// The Note of [pack] whose text starts with [text].
  int indexOf(Pack pack, String text) =>
      pack.notes.indexWhere((n) => n.text.startsWith(text));

  /// The Notes [added] made in [store], by their first lines.
  Map<String, String> copiesIn(Store store, PackAdded added) => {
    for (final a in added.areas)
      for (final n in Notes(store).inside(a)) n.text.split('\n').first: n.id,
  };

  /// The fields of the Account [id] of [store] as stored, its kind but
  /// for its making.
  Map<String, String?> accountFieldsOf(Store store, String id) => {
    for (final MapEntry(:key, :value) in store.currentFields(id).entries)
      if (key.startsWith('account:')) key: value,
  };

  /// Every Transaction of the Account [id] of [store], removed ones
  /// included, as rows of every stored field but the Account it names,
  /// with when it was written, sorted.
  List<String> transactionRowsOf(Store store, String id) {
    final accounts = AccountNotes(store);
    final all = [
      ...accounts.transactions(id),
      ...accounts.removedTransactions(id),
    ];
    String row(AccountTransaction t) {
      final fields = store.currentFields(t.id);
      final values = {
        for (final key in fields.keys)
          if (key != TransactionKeys.note) key: fields[key],
        'written': t.written.toIso8601String(),
      };
      return jsonEncode(sortedJson(values));
    }

    return [for (final t in all) row(t)]..sort();
  }

  /// The ids of the Notes of [copies] the text [text] links to, by their
  /// first lines; a link to a Note not among them as its id.
  List<String> linksIn(String text, Map<String, String> copies) {
    final names = {for (final c in copies.entries) c.value: c.key};
    final pattern = RegExp(r'oldbrainfix://note/[^)\s]+');
    return [
      for (final m in pattern.allMatches(text))
        if (AppLink.parse(m.group(0) ?? '')?.target case final id?)
          names[id] ?? id,
    ];
  }

  /// What the Notes of Ann's Money taken back or taken over into [store]
  /// as [copies] keep: every stored field compared with Ann's, Mine as
  /// [mine] says.
  void expectWhole(
    Store store,
    Map<String, String> copies, {
    required bool mine,
  }) {
    final (copy, held) = (copies['Visa'] ?? '', copies['Giro'] ?? '');
    final accounts = AccountNotes(store);
    // Its fields, Mine left out where it comes not Mine.
    expect(accountFieldsOf(store, copy), {
      ...accountFieldsOf(ann, visa),
      if (!mine) AccountKeys.mine: AccountKeys.notMine,
    });
    expect(accountFieldsOf(store, held), accountFieldsOf(ann, giro));
    // Every Transaction with every field, the removed ones removed as they
    // were, each written when it was.
    expect(transactionRowsOf(store, copy), transactionRowsOf(ann, visa));
    expect(transactionRowsOf(store, copy), hasLength(4));
    expect(accounts.transactions(copy), hasLength(2));
    expect(accounts.removedTransactions(copy), hasLength(2));
    expect(accounts.balance(copy), AccountNotes(ann).balance(visa));
    expect(transactionRowsOf(store, held), isEmpty);
    // A removed one can be put back.
    final removed = accounts.removedTransactions(copy);
    final kiosk = removed.firstWhere((t) => t.payee == 'Kiosk');
    accounts.restoreTransaction(kiosk.id);
    final payees = [for (final t in accounts.transactions(copy)) t.payee];
    expect(payees, contains('Kiosk'));
    // The import columns, as stored, for the copy alone.
    final statements = AccountStatements(store);
    expect(statements.importColumns(copy), columns);
    String? stored(Store s, String id) =>
        AccountCategories(s).ownLatest(AccountStatementKeys.importColumns(id));
    expect(stored(store, copy), stored(ann, visa));
    expect(statements.importColumns(held), isNull);
    // The Relation "holds" with its note.
    final holds = Relations(store).heldBy(copies['Anna Weber'] ?? '');
    expect(
      [for (final r in holds) '${r.kind} ${r.note} ${r.target}'],
      ['${RelationKinds.holds} Joint with Bert $held'],
    );
    // The parts in the order set, the one left behind left out.
    final copied = copies['Trip'] ?? '';
    final parts = Relations(store).partsOf(copied);
    final order = [copies['Day two'], copies['Day one']];
    expect(Relations(store).partsOrderOf(copied), order);
    expect([for (final p in parts) p.other.id], order);
    // The links to the Notes that came along point at the copies; the one
    // to the Note left behind as it was; a plain text keeps its link.
    final notes = Notes(store);
    final text = notes.byId(copied)?.text ?? '';
    expect(linksIn(text, copies), ['Day one', three]);
    expect(linksIn(notes.sections(copied).single.text, copies), ['Day two']);
    expect(notes.byId(copied)?.textFormat, TextFormats.markdown);
    final plain = copies.keys.firstWhere((k) => k.startsWith('Plain '));
    expect(linksIn(plain, copies), [one]);
  }

  test('a Backup\'s Account and Notes come back with their import columns, '
      'removed Transactions, holds note, parts\' order and links', () async {
    final dir = Directory.systemTemp.createTempSync('pack-accounts-whole');
    addTearDown(() => dir.deleteSync(recursive: true));
    await setUpBackups(
      ann,
      'correct horse battery',
      kdf: const BackupKdf(memory: 64, iterations: 1),
    );
    final path = '${dir.path}/ann.$backupExtension';
    await writeBackup(ann, path);
    final opened = await openBackupNotes(
      ann,
      path,
      ann.backupKey ?? fail('no Backup key'),
    );
    var ticks = opened.pack.backupTicks();
    const picked = ['Anna Weber', 'Giro', 'Visa', 'Trip', 'Day one'];
    for (final text in [...picked, 'Day two', 'Plain ']) {
      ticks = opened.pack.tick(
        ticks,
        PackItemKeys.note(indexOf(opened.pack, text)),
        true,
      );
    }
    final added = await addBackupNotes(
      ann,
      opened,
      ticks,
      wallClock: _wall,
      suffix: 'Backup',
      noArea: 'From a Backup',
    );
    expectWhole(ann, copiesIn(ann, added), mine: true);
  });

  test('an Account and Notes taken over from a Legacy space come so, the '
      'Account not Mine', () {
    ann.setLocalSetting(Store.legacySpaceKey, 'ann');
    final added = takeOverArea(
      ben,
      ann,
      area,
      wallClock: _wall,
      suffix: 'taken over',
      noArea: 'No Area',
    );
    expectWhole(ben, copiesIn(ben, added), mine: false);
  });

  test('a Pack written of a Backup\'s or a Legacy space\'s Notes carries '
      'nothing more than a Pack exported', () {
    final everything = ann.packOfEverything().pack;
    final taken = ann.packOfArea(area);
    for (final pack in [everything, taken]) {
      final whole = pack.notes[indexOf(pack, 'Visa')].whole;
      expect(whole?.removed, hasLength(2));
      expect(whole?.columns, columns);
      expect(pack.notes[indexOf(pack, 'Trip')].partsOrder, [two, three, one]);
      expect(pack.notes[indexOf(pack, 'Trip')].wholeId, trip);
      final notes = [for (final r in pack.wholeRelations) r.note];
      expect(notes, contains('Joint with Bert'));
      final file = ann.writePack(pack, pack.allKeys());
      final payload = _payloadOf(file);
      for (final leak in [
        'Buchungstag',
        'Kundenreferenz',
        'importColumns',
        'Kiosk',
        'Twice',
        'REF-7',
        TransactionKeys.trashed,
        'Joint with Bert',
        RelationKeys.partsOrder,
        'partsOrder',
        'wholeId',
        'removed',
        'columns',
      ]) {
        expect(payload, isNot(contains(leak)), reason: leak);
      }
      final read = ben.openPack(file).pack;
      expect(read.wholeRelations, isEmpty);
      expect(read.notes.map((n) => n.whole), everyElement(isNull));
      expect(read.notes.map((n) => n.wholeId), everyElement(isNull));
      expect(read.notes.map((n) => n.partsOrder), everyElement(isEmpty));
    }
    // The same bytes and size as the Area exported with its secrets.
    final exported = ann.packOf(area, secrets: true);
    expect(exported.notes.map((n) => n.wholeId), everyElement(isNull));
    expect(
      ann.writePack(taken, taken.allKeys()),
      ann.writePack(exported, exported.allKeys()),
    );
    expect(taken.size(taken.allKeys()), exported.size(exported.allKeys()));
  });

  test('a Pack\'s file brings no import columns, removed Transaction, holds '
      'note, parts\' order or relinked link, whatever it says', () {
    String link(String id) => AppLink(AppLinkKind.note, id).url;
    final opened = ben.openPack(
      _packOfJson({
        'areas': const [],
        'notes': [
          {
            'format': 'plain',
            'text': 'Anna',
            'wholeId': anna,
            'partsOrder': [giro],
          },
          {
            'account': {'iban': 'DE89370400440532013000'},
            'columns': columns.encode(),
            'format': 'markdown',
            'removed': [
              {'amount': '-100', 'date': '2026-01-01', 'trashed': 'now'},
            ],
            'text': 'Giro [Anna](${link(anna)})',
            'whole': {
              'columns': columns.encode(),
              'removed': [
                {'amount': '-100', 'date': '2026-01-01', 'trashed': 'now'},
              ],
            },
            'wholeId': giro,
          },
        ],
        'relations': [
          {
            'from': 0,
            'kind': RelationKinds.holds,
            'note': 'Joint with Bert',
            'to': 1,
          },
        ],
        'wholeRelations': [
          {
            'from': 0,
            'kind': RelationKinds.holds,
            'note': 'Joint with Bert',
            'to': 1,
          },
        ],
      }),
    );
    expect(opened.pack.notes.map((n) => n.wholeId), everyElement(isNull));
    expect(opened.pack.wholeRelations, isEmpty);
    final added = ben.addPack(
      opened,
      opened.pack.allKeys(),
      claim: true,
      wallClock: _wall,
      suffix: 'Pack',
      noArea: 'From a Pack',
    );
    final copies = copiesIn(ben, added);
    final person = copies['Anna'] ?? '';
    final copied = copies.keys.firstWhere((k) => k.startsWith('Giro'));
    final held = copies[copied] ?? '';
    final accounts = AccountNotes(ben);
    expect(accounts.byNote(held)?.iban, 'DE89370400440532013000');
    expect(accounts.removedTransactions(held), isEmpty);
    expect(accounts.transactions(held), isEmpty);
    expect(AccountStatements(ben).importColumns(held), isNull);
    expect([for (final r in Relations(ben).heldBy(person)) r.note], ['']);
    expect(Relations(ben).partsOrderOf(person), isEmpty);
    expect(copied, 'Giro [Anna](${link(anna)})');
  });
}
