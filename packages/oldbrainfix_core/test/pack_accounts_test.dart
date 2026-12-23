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

/// The Pack file of [payload], unsigned.
Uint8List _packOf(String payload) =>
    utf8.encode(jsonEncode({'pack': payload, 'type': 'oldbrainfix-pack'}));

/// The Pack file of the payload [json], keys sorted as both cores write
/// them.
Uint8List _packOfJson(Map<String, Object?> json) =>
    _packOf(jsonEncode(sortedJson(json)));

/// Accounts in Packs (obf-1363, ADR 0092): an Account travels with its
/// IBAN, BIC, holder and currency, never Mine, its card or its
/// Transactions, and a Relation "holds" between two of the Pack's Notes
/// goes along.
void main() {
  const iban = 'DE89370400440532013000';
  const ownIban = 'GB82WEST12345698765432';
  late DateTime Function() clock;
  late Store ann;
  late Store ben;
  late String area;
  late String anna;
  late String sparkasse;
  late String visa;

  setUp(() {
    clock = ticking();
    ann = device(clock, 'Ann')..renameOwnProfile('Ann');
    ben = device(clock, 'Ben')..renameOwnProfile('Ben');
    final accounts = AccountNotes(ann);
    area = Places(ann).addArea('People').id;
    anna = PersonNotes(ann).add('Anna Weber', place: area);
    sparkasse = accounts.addBankAccount(
      anna,
      name: 'Sparkasse',
      iban: 'de89 3704 0044 0532 0130 00',
      bic: 'cobadeffxxx',
      holder: 'Anna M. Weber',
    );
    accounts.setCurrency(sparkasse, 'EUR');
    // Ann's own card Account: its card, Mine and a Transaction stay home.
    visa = Notes(ann).capture('Visa', place: area).id;
    accounts
      ..make(visa, 'EUR')
      ..setDetails(visa, iban: ownIban, bic: null, holder: 'Ann Own')
      ..setCard(
        visa,
        number: '4111 1111 1111 1111',
        expiry: '05/27',
        nameOnCard: 'ADA LOVELACE',
        code: '737',
      )
      ..add(visa, date: Day(2026, 1, 1), amount: -7777, payee: 'Secret payee');
  });

  /// The Note of [pack] whose text starts with [text].
  int indexOf(Pack pack, String text) =>
      pack.notes.indexWhere((n) => n.text.startsWith(text));

  /// The Note of [store] whose text is [text], the newest when there are
  /// more.
  String noteOf(Store store, String text) =>
      Notes(store)
          .all()
          .where((n) => n.text == text)
          .map((n) => n.id)
          .reduce((a, b) => a.compareTo(b) > 0 ? a : b);

  PackAdded add(Store store, OpenedPack opened, Set<String> ticks) =>
      store.addPack(
        opened,
        ticks,
        claim: true,
        wallClock: _wall,
        suffix: 'Pack',
        noArea: 'From a Pack',
      );

  group('going out', () {
    test('an Account carries its bank details and currency, the Relation '
        '"holds" its Person; never Mine, its card or its Transactions', () {
      final pack = ann.packOf(area);
      final (a, s, v) = (
        indexOf(pack, 'Anna Weber'),
        indexOf(pack, 'Sparkasse'),
        indexOf(pack, 'Visa'),
      );
      expect(pack.notes[a].kind, NoteKind.plain);
      expect(pack.notes[s].kind, NoteKind.account);
      expect(pack.notes[v].kind, NoteKind.account);
      expect([for (final r in pack.relations) (r.from, r.to)], [(a, s)]);
      final payload = _payloadOf(ann.writePack(pack, pack.exportTicks()));
      expect(
        payload,
        contains(
          '{"account":{"bic":"COBADEFFXXX","currency":"EUR",'
          '"holder":"Anna M. Weber","iban":"$iban"},"area":0,',
        ),
      );
      expect(
        payload,
        contains(
          '{"account":{"currency":"EUR","holder":"Ann Own",'
          '"iban":"$ownIban"},"area":0,',
        ),
      );
      expect(
        payload,
        endsWith(
          '"relations":[{"from":$a,"kind":"oldbrainfix.holds","to":$s}]}',
        ),
      );
      for (final leak in [
        '4111',
        '1111',
        'ADA LOVELACE',
        '737',
        '2027-05',
        '7777',
        'Secret payee',
        '"mine"',
        'card',
        AccountKeys.mine,
        TransactionKeys.prefix,
      ]) {
        expect(payload, isNot(contains(leak)), reason: leak);
      }
    });

    test('the size counts the bank details', () {
      final pack = ann.packOf(sparkasse);
      final plain = Pack(
        areas: pack.areas,
        notes: [
          for (final n in pack.notes)
            PackNote(
              area: n.area,
              topic: n.topic,
              text: n.text,
              format: n.format,
              version: n.version,
            ),
        ],
      );
      expect(
        pack.size(pack.allKeys()) - plain.size(plain.allKeys()),
        utf8
            .encode(
              '"account":{"bic":"COBADEFFXXX","currency":"EUR",'
              '"holder":"Anna M. Weber","iban":"$iban"},',
            )
            .length,
      );
    });

    test('a Relation goes only with both of its Notes, renumbered', () {
      final pack = ann.packOf(area);
      final (a, s) = (indexOf(pack, 'Anna Weber'), indexOf(pack, 'Sparkasse'));
      final v = indexOf(pack, 'Visa');
      List<(int, int)> pairs(Pack p) => [
        for (final r in p.relations) (r.from, r.to),
      ];
      final all = pack.allKeys();
      final withoutVisa = pack.picked(
        pack.tick(all, PackItemKeys.note(v), false),
      );
      final a2 = indexOf(withoutVisa, 'Anna Weber');
      final s2 = indexOf(withoutVisa, 'Sparkasse');
      expect(pairs(withoutVisa), [(a2, s2)]);
      for (final left in [a, s]) {
        final picked = pack.picked(
          pack.tick(all, PackItemKeys.note(left), false),
        );
        expect(picked.relations, isEmpty);
        expect(
          _payloadOf(ann.writePack(picked, picked.allKeys())),
          isNot(contains('"relations"')),
        );
      }
      // A Pack of one of the two carries no Relation at all.
      expect(ann.packOf(anna).relations, isEmpty);
      expect(ann.packOf(sparkasse).relations, isEmpty);
      expect(ann.packOf(sparkasse).notes.single.account?.iban, iban);
    });

    test('no other kind of Relation goes along', () {
      Relations(ann).relate(anna, visa, RelationKinds.related);
      Relations(ann).relate(sparkasse, anna, RelationKinds.about);
      final pack = ann.packOf(area);
      expect(
        [for (final r in pack.relations) (r.from, r.to)],
        [(indexOf(pack, 'Anna Weber'), indexOf(pack, 'Sparkasse'))],
      );
    });

    test('an Account Hidden from AI is refused, and left out of feedback '
        'with its Relation', () {
      ann.setHiddenFromAi(sparkasse, true);
      expect(() => ann.packOf(area), throwsA(isA<HiddenFromAiRefused>()));
      final feedback = ann.packOfAll();
      expect(feedback.notes.map((n) => n.text), isNot(contains('Sparkasse')));
      expect(feedback.notes.any((n) => n.account?.iban == iban), isFalse);
      expect(feedback.relations, isEmpty);
      final payload = _payloadOf(ann.writePack(feedback, feedback.allKeys()));
      expect(payload, isNot(contains(iban)));
      expect(payload, isNot(contains('"relations"')));
    });

    test('feedback carries an Account as a Plain Note, its bank details '
        'staying home', () {
      final feedback = ann.packOfAll();
      expect(feedback.notes.map((n) => n.text), contains('Sparkasse'));
      expect(feedback.notes.every((n) => n.account == null), isTrue);
      final payload = _payloadOf(ann.writePack(feedback, feedback.allKeys()));
      expect(payload, isNot(contains(iban)));
      expect(payload, isNot(contains('"account"')));
    });

    test('a Sent Item still carries an Account as a Plain Note', () {
      final item = sentItemOf(ann, sparkasse).encode();
      expect(item, isNot(contains(iban)));
      expect(item, isNot(contains('COBADEFFXXX')));
      expect(item, isNot(contains('Anna M. Weber')));
    });
  });

  group('coming in', () {
    test('lands as an Account not Mine with its bank details, held by the '
        'Person\'s copy; Search finds it by its IBAN', () {
      final opened = ben.openPack(
        ann.writePack(ann.packOf(area), ann.packOf(area).allKeys()),
      );
      add(ben, opened, opened.pack.allKeys());
      final accounts = AccountNotes(ben);
      final (person, held, own) = (
        noteOf(ben, 'Anna Weber'),
        noteOf(ben, 'Sparkasse'),
        noteOf(ben, 'Visa'),
      );
      expect(NoteKinds(ben).of(person), NoteKind.plain);
      final got = accounts.byNote(held);
      expect(got?.iban, iban);
      expect(got?.ibanValid, isTrue);
      expect(got?.bic, 'COBADEFFXXX');
      expect(got?.holder, 'Anna M. Weber');
      expect(got?.currency, 'EUR');
      expect(got?.isMine, isFalse);
      expect(got?.card, isNull);
      final card = accounts.byNote(own);
      expect(card?.iban, ownIban);
      expect(card?.isMine, isFalse);
      expect(card?.card, isNull);
      expect(accounts.transactions(own), isEmpty);
      expect(accounts.accounts(), isEmpty);
      expect(
        [for (final r in Relations(ben).heldBy(person)) (r.kind, r.target)],
        [(RelationKinds.holds, held)],
      );
      for (final search in [Search(ben), Search.scanning(ben)]) {
        for (final query in [iban, 'de89 3704 0044', '05320130']) {
          expect(
            [for (final n in search.notes(query)) n.id],
            [held],
            reason: query,
          );
        }
      }
    });

    test('an IBAN whose check fails is kept and marked; a currency that is '
        'no code, and empty fields, read as none; other keys are left', () {
      final opened = ben.openPack(
        _packOfJson({
          'areas': const [],
          'notes': [
            {
              'account': {
                'bic': ' ',
                'currency': 'eur',
                'holder': '  Bo  ',
                'iban': 'de88 3704 0044 0532 0130 00',
                'later': 1,
              },
              'format': 'plain',
              'text': 'Old',
            },
            {'account': <String, Object?>{}, 'format': 'plain', 'text': 'Bare'},
          ],
        }),
      );
      final [old, bare] = opened.pack.notes;
      expect(old.account?.iban, 'DE88370400440532013000');
      expect(old.account?.bic, isNull);
      expect(old.account?.currency, isNull);
      expect(old.account?.holder, 'Bo');
      expect(bare.kind, NoteKind.account);
      add(ben, opened, opened.pack.allKeys());
      final accounts = AccountNotes(ben);
      final got = accounts.byNote(noteOf(ben, 'Old'));
      expect(got?.iban, 'DE88370400440532013000');
      expect(got?.ibanValid, isFalse);
      expect(got?.currency, isNull);
      expect(got?.isMine, isFalse);
      final none = noteOf(ben, 'Bare');
      expect(accounts.isAccount(none), isTrue);
      expect(accounts.byNote(none)?.iban, isNull);
      expect(accounts.maySetCurrency(none, currency: 'EUR'), isTrue);
    });

    test('an Account that is no object of texts, or a Login, a list, a '
        'Tally or a Session too, is no Pack', () {
      String note(String extra) =>
          '{"areas":[],"notes":[{"format":"plain","text":"x"$extra}]}';
      expect(ben.openPack(_packOf(note(''))).pack.notes, hasLength(1));
      expect(
        ben.openPack(_packOf(note(',"account":null'))).pack.notes.single.kind,
        NoteKind.plain,
      );
      expect(
        ben
            .openPack(_packOf(note(',"account":{"iban":null}')))
            .pack
            .notes
            .single
            .kind,
        NoteKind.account,
      );
      for (final bad in [
        ',"account":"DE89"',
        ',"account":[]',
        ',"account":5',
        ',"account":{"iban":5}',
        ',"account":{"bic":true}',
        ',"account":{"holder":["Bo"]}',
        ',"account":{"currency":1}',
        ',"account":{},"login":{"username":"bo"}',
        ',"account":{},"lines":[],"list":"checklist"',
        ',"account":{},"fields":[{"name":"Laps","rule":"sum"}]',
      ]) {
        expect(
          () => ben.openPack(_packOf(note(bad))),
          throwsA(isA<NotAPack>()),
          reason: bad,
        );
      }
    });

    test('a Relation "holds" that names no Note of the Pack, or the same '
        'twice, is no Pack; another kind is left; each comes once', () {
      String pack(String relations) =>
          '{"areas":[],"notes":[{"format":"plain","text":"Anna"},'
          '{"account":{},"format":"plain","text":"Giro"}],'
          '"relations":$relations}';
      List<(int, int)> read(String relations) => [
        for (final r in ben.openPack(_packOf(pack(relations))).pack.relations)
          (r.from, r.to),
      ];
      const holds = '"kind":"oldbrainfix.holds"';
      expect(read('[]'), isEmpty);
      expect(read('null'), isEmpty);
      expect(read('[{"from":0,$holds,"to":1}]'), [(0, 1)]);
      expect(read('[{"from":1,$holds,"to":0},{"from":0,$holds,"to":1}]'), [
        (0, 1),
        (1, 0),
      ]);
      expect(read('[{"from":0,$holds,"to":1},{"from":0,$holds,"to":1}]'), [
        (0, 1),
      ]);
      expect(read('[{"from":0,$holds,"later":true,"to":1}]'), [(0, 1)]);
      for (final other in [
        '[{"from":0,"kind":"axt.related","to":1}]',
        '[{"from":0,"to":1}]',
        '[{"from":"x","kind":5,"to":9}]',
      ]) {
        expect(read(other), isEmpty, reason: other);
      }
      for (final bad in [
        '{}',
        '"holds"',
        '[5]',
        '[null]',
        '[{"from":0,$holds}]',
        '[{"from":0,$holds,"to":"1"}]',
        '[{"from":0,$holds,"to":1.0}]',
        '[{"from":0,$holds,"to":2}]',
        '[{"from":-1,$holds,"to":1}]',
        '[{"from":1,$holds,"to":1}]',
      ]) {
        expect(
          () => ben.openPack(_packOf(pack(bad))),
          throwsA(isA<NotAPack>()),
          reason: bad,
        );
      }
    });

    test('ticks on the way in drop a Relation with either Note', () {
      final opened = ben.openPack(
        ann.writePack(ann.packOf(area), ann.packOf(area).allKeys()),
      );
      final p = opened.pack;
      final person = PackItemKeys.note(indexOf(p, 'Anna Weber'));
      add(ben, opened, p.tick(p.allKeys(), person, false));
      final held = noteOf(ben, 'Sparkasse');
      expect(AccountNotes(ben).byNote(held)?.iban, iban);
      expect(Relations(ben).pointingAt(held), isEmpty);
    });

    test('a Pack with its Accounts and Relations read by a version before '
        'them: without the two keys it still reads, as Plain Notes', () {
      final payload = _payloadOf(
        ann.writePack(ann.packOf(area), ann.packOf(area).allKeys()),
      );
      final json = jsonDecode(payload) as Map<String, Object?>;
      expect(json, contains('relations'));
      final older = {
        for (final MapEntry(:key, :value) in json.entries)
          if (key != 'relations') key: value,
      };
      older['notes'] = [
        for (final n in json['notes']! as List<Object?>)
          {
            for (final MapEntry(:key, :value)
                in (n! as Map<String, Object?>).entries)
              if (key != 'account') key: value,
          },
      ];
      final opened = ben.openPack(_packOfJson(older));
      expect(opened.pack.relations, isEmpty);
      expect(
        opened.pack.notes.map((n) => n.kind),
        everyElement(NoteKind.plain),
      );
      expect(opened.pack.notes, hasLength(3));
    });
  });

  group('the Pack read here', () {
    test('keeps a Relation through ticks, renumbered, and only with both '
        'Notes', () {
      const pack = Pack(
        notes: [
          PackNote(text: 'Milk'),
          PackNote(text: 'Anna'),
          PackNote(
            text: 'Giro',
            account: AccountFields(iban: iban),
          ),
        ],
        relations: [PackRelation(1, 2)],
      );
      List<(int, int)> kept(Set<String> ticks) => [
        for (final r in pack.picked(ticks).relations) (r.from, r.to),
      ];
      final all = pack.allKeys();
      expect(kept(all), [(1, 2)]);
      expect(kept(pack.tick(all, PackItemKeys.note(0), false)), [(0, 1)]);
      expect(kept(pack.tick(all, PackItemKeys.note(1), false)), isEmpty);
      expect(kept(pack.tick(all, PackItemKeys.note(2), false)), isEmpty);
      expect(
        pack
            .picked(pack.tick(all, PackItemKeys.note(0), false))
            .notes
            .last
            .account
            ?.iban,
        iban,
      );
    });
  });

  group('taken back from a Backup or taken over from a Legacy space', () {
    // Ann's book holds more: a transfer, one removed, and the Sparkasse
    // she keeps for Anna holds a refund (obf-1383).
    setUp(() {
      final accounts = AccountNotes(ann);
      accounts.add(
        visa,
        date: Day(2026, 1, 2),
        amount: 250000,
        payee: 'Employer',
        category: AccountKeys.transferCategory,
        text: 'Salary',
      );
      accounts.add(visa, date: Day(2026, 1, 2), amount: -1250, payee: 'Bakery');
      final gone = accounts.add(visa, date: Day(2026, 1, 3), amount: -100);
      accounts
        ..trashTransaction(gone.id)
        ..add(sparkasse, date: Day(2026, 1, 4), amount: 5000, payee: 'Refund');
    });

    /// The Transactions of the Account [id] of [store] as rows to compare,
    /// in the order they list.
    List<String> rows(Store store, String id) => [
      for (final t in AccountNotes(store).transactions(id))
        '${t.date} ${t.amount} ${t.payee} ${t.category} ${t.text}',
    ];

    /// The Notes of the Area [area] of [store] by their texts.
    Map<String, String> copiesIn(Store store, String area) => {
      for (final n in Notes(store).inside(area)) n.text: n.id,
    };

    test('a Backup\'s Account comes back as it was: Mine as before, its '
        'card and its Transactions', () async {
      final dir = Directory.systemTemp.createTempSync('pack-accounts');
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
      for (final text in ['Sparkasse', 'Visa']) {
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

      final copies = copiesIn(ann, added.areas.single);
      final (own, held) = (copies['Visa'] ?? '', copies['Sparkasse'] ?? '');
      final accounts = AccountNotes(ann);
      final got = accounts.byNote(own);
      expect(got?.isMine, isTrue);
      expect(got?.iban, ownIban);
      expect(got?.card?.number, '4111111111111111');
      expect(got?.card?.expiry, '2027-05');
      expect(got?.card?.nameOnCard, 'ADA LOVELACE');
      expect(got?.card?.code, '737');
      expect(rows(ann, own), hasLength(3));
      expect(rows(ann, own), rows(ann, visa));
      expect(accounts.balance(own), accounts.balance(visa));
      expect(accounts.byNote(held)?.isMine, isFalse);
      expect(accounts.byNote(held)?.iban, iban);
      expect(rows(ann, held), rows(ann, sparkasse));
      expect(accounts.accounts(), containsAll([visa, own]));
      expect(accounts.accounts(), isNot(contains(held)));
    });

    test('an Account taken over from a Legacy space comes with its card and '
        'its Transactions, and not Mine', () {
      ann.setLocalSetting(Store.legacySpaceKey, 'ann');
      final added = takeOverArea(
        ben,
        ann,
        area,
        wallClock: _wall,
        suffix: 'taken over',
        noArea: 'No Area',
      );

      final copies = copiesIn(ben, added.areas.single);
      final (own, held) = (copies['Visa'] ?? '', copies['Sparkasse'] ?? '');
      final accounts = AccountNotes(ben);
      final got = accounts.byNote(own);
      expect(got?.isMine, isFalse);
      expect(got?.card?.number, '4111111111111111');
      expect(got?.card?.code, '737');
      expect(rows(ben, own), rows(ann, visa));
      expect(rows(ben, held), rows(ann, sparkasse));
      expect(accounts.byNote(held)?.isMine, isFalse);
      expect(accounts.accounts(), isEmpty);
      expect(accounts.allAccounts(), containsAll([own, held]));
    });

    test('a Pack written of a Backup\'s or a Legacy space\'s Notes carries '
        'nothing more than a Pack exported', () {
      final everything = ann.packOfEverything().pack;
      final taken = ann.packOfArea(area);
      for (final pack in [everything, taken]) {
        final whole = pack.notes[indexOf(pack, 'Visa')].whole;
        expect(whole?.transactions, hasLength(3));
        final file = ann.writePack(pack, pack.allKeys());
        final payload = _payloadOf(file);
        for (final leak in [
          '4111',
          'ADA LOVELACE',
          '737',
          '2027-05',
          '7777',
          'Secret payee',
          'Salary',
          'Refund',
          '"mine"',
          'card',
          'whole',
          TransactionKeys.prefix,
        ]) {
          expect(payload, isNot(contains(leak)), reason: leak);
        }
        expect(
          ben.openPack(file).pack.notes.map((n) => n.whole),
          everyElement(isNull),
        );
      }
      // The same bytes and size as the Area exported with its secrets.
      final exported = ann.packOf(area, secrets: true);
      expect(
        ann.writePack(taken, taken.allKeys()),
        ann.writePack(exported, exported.allKeys()),
      );
      expect(taken.size(taken.allKeys()), exported.size(exported.allKeys()));
    });

    test('a Pack\'s file makes no Account Mine and brings no card or '
        'Transactions, whatever it says', () {
      final opened = ben.openPack(
        _packOfJson({
          'areas': const [],
          'notes': [
            {
              'account': {
                'card_number': '4111111111111111',
                'iban': iban,
                'mine': true,
                'transactions': [
                  {'amount': '-100', 'date': '2026-01-01'},
                ],
              },
              'format': 'plain',
              'text': 'Giro',
              'whole': {
                'card': {'code': '737', 'number': '4111111111111111'},
                'mine': true,
                'transactions': [
                  {'amount': '-100', 'date': '2026-01-01'},
                ],
              },
            },
          ],
        }),
      );
      expect(opened.pack.notes.single.whole, isNull);
      add(ben, opened, opened.pack.allKeys());
      final accounts = AccountNotes(ben);
      final giro = noteOf(ben, 'Giro');
      expect(accounts.byNote(giro)?.iban, iban);
      expect(accounts.byNote(giro)?.isMine, isFalse);
      expect(accounts.byNote(giro)?.card, isNull);
      expect(accounts.transactions(giro), isEmpty);
      expect(accounts.accounts(), isEmpty);
    });

    test('an Account unticked brings nothing of it', () {
      final pack = ann.packOfEverything().pack;
      final ticks = pack.tick(
        pack.allKeys(),
        PackItemKeys.note(indexOf(pack, 'Visa')),
        false,
      );
      expect(indexOf(pack.picked(ticks), 'Visa'), -1);
      ann.addPack(
        OpenedPack(pack: pack),
        ticks,
        claim: true,
        wallClock: _wall,
        suffix: 'Backup',
        noArea: 'From a Backup',
      );
      final accounts = AccountNotes(ann);
      expect([
        for (final id in accounts.allAccounts()) Notes(ann).byId(id)?.text,
      ], unorderedEquals(['Sparkasse', 'Sparkasse', 'Visa']));
      expect(rows(ann, visa), hasLength(3));
    });
  });
}
