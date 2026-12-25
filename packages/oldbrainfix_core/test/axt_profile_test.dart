import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:axt_protocol/axt_protocol.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:oldbrainfix_core/src/axt_types.dart';
import 'package:test/test.dart';

import 'axt_types_test.dart' show Memory;
import 'people_test.dart' show device;
import 'profiles_test.dart' show halves;
import 'shared_areas_test.dart' show exchange, ticking;

DateTime _utc(DateTime utc) => utc;

const _wait = Duration(seconds: 30);

/// This machine's address on its network: a code never names the
/// loopback, so these tests need a network.
Future<InternetAddress> _lan() async {
  final found = await NetworkInterface.list(type: InternetAddressType.IPv4);
  return found.expand((i) => i.addresses).firstWhere((a) => !a.isLoopback);
}

/// `oldbrainfix.v1.ProfileCard` as another app reads it.
final TypeDescription _profileType = TypeDescription.fromJson(
  jsonDecode(axtProfileCardDescription),
);

/// The rows of the library's state of [store], their values in hex.
List<(String, String)> _rows(Store store) => [
  for (final row in store.database.select(
    'SELECT key, value FROM axt_state ORDER BY key',
  ))
    (row['key'] as String, hex(row['value'] as List<int>)),
];

/// Another app with the key [seed] and the manifest [manifest] that
/// connects to the code [code], offers [records] of [type], sends them
/// once accepted and closes once they are answered or declined; whether
/// the other end accepted the type.
Future<bool> _offerFrom(
  Uint8List seed,
  String code,
  TypeDescription type,
  List<OutgoingRecord> records, {
  Map<String, Object?>? manifest,
}) async {
  final node = await AxtNode.open(
    store: Memory(),
    signingSeed: seed,
    manifest:
        manifest ??
        {
          'app_name': 'cat-a-log',
          'app_url': null,
          'formats': [1],
          'takes': <Object?>[],
          'any_type': null,
          'sends': null,
          'encryption_key': null,
          'relay': null,
        },
    clock: () => DateTime.utc(2026, 12, 17),
  );
  final connection = await node.connectToCode(
    await QrPayload.parse(code),
    handlers: (onRecord: (_) async {}, currentValue: (_, _) async => null),
  );
  final ended = Completer<void>();
  var accepted = false;
  connection.events.listen((event) async {
    switch (event) {
      case PeerConnected(:final firstContact) when firstContact:
        await connection.acceptPeer();
      case ManifestReceived():
        try {
          await connection.offer([(type: type, count: records.length)]);
        } on StateError {
          await connection.close();
        }
      case OfferAnswered(accepted: final types):
        accepted = types.contains(type.name);
        if (accepted) {
          await connection.send(records);
        } else {
          await connection.close();
        }
      case RecordsAcknowledged():
        await connection.close();
      case ConnectionEnded():
        if (!ended.isCompleted) ended.complete();
      default:
        break;
    }
  });
  await ended.future.timeout(_wait);
  return accepted;
}

void main() {
  late DateTime Function() clock;
  late Store ann;
  late Store ben;

  setUp(() {
    clock = ticking();
    ann = device(clock, 'Ann')..renameOwnProfile('Ann');
    ben = device(clock, 'Ben')..renameOwnProfile('Ben');
    ann.setOwnProfilePicture(squareProfilePicture(halves(64, 64))!);
    ben.setOwnProfilePicture(squareProfilePicture(halves(48, 48))!);
  });

  String idOf(Store store) => store.ownProfile!.id;

  group('a Profile as an AXT file', () {
    test('is one ProfileCard record whose card adds the person with the '
        'picture, not verified', () async {
      final bytes = (await AxtFiles(ann).writeProfile())!;
      expect(profileAxtFileName('Ann'), 'Ann.axt');
      expect(profileAxtFileName('con'), '_con.axt');
      final file = await AxtFiles(ben).read(bytes, wallClock: _utc);
      expect(file.sender, hex(ann.axtPublicKey!));
      expect(file.records, isEmpty);
      expect(file.asks, isTrue);
      expect(file.profileCards, [ann.profileCardText()]);
      final opened = AxtFiles(ben).openProfiles(file);
      expect(
        [for (final o in opened) (o.taken, o.id, o.offerBack)],
        [(CardTaken.added, idOf(ann), true)],
      );
      expect(ben.personVerified(idOf(ann)), isFalse);
      expect(ben.personShown(idOf(ann)).picture, isNotNull);
      expect(Notes(ben).all(), isEmpty);

      // His answer offers none; her own file keeps nothing.
      final back = (await AxtFiles(ben).writeProfile(back: true))!;
      final answer = await AxtFiles(ann).read(back, wallClock: _utc);
      expect(
        [
          for (final o in AxtFiles(ann).openProfiles(answer))
            (o.taken, o.offerBack),
        ],
        [(CardTaken.added, false)],
      );
      final own = await AxtFiles(ann).read(bytes, wallClock: _utc);
      expect(
        [for (final o in AxtFiles(ann).openProfiles(own)) o.taken],
        [CardTaken.own],
      );
    });

    test('holds the card\'s bytes and nothing else', () {
      final card = ann.profileCardText()!;
      final bytes = axtProfileCardBytes(card);
      expect(_profileType.decode(bytes)['card'], utf8.encode(card));
      expect(axtProfileCardFingerprint, hasLength(16));
      expect(axtTypeFingerprints, isNot(contains(AxtTypes.profileCard)));
    });

    test('a ProfileCard record never becomes a Note, and the library\'s '
        'state stays as it was', () async {
      // Ben knows the library's state already from a file he wrote.
      final milk = Notes(ben).capture('Milk').id;
      await AxtFiles(ben).write([milk]);
      final before = _rows(ben);
      expect(before, isNotEmpty);
      final bytes = (await AxtFiles(ann).writeProfile())!;
      expect(_rows(ann), isEmpty);
      final file = await AxtFiles(ben).read(bytes, wallClock: _utc);
      final cardId = axtRecordId(idOf(ann), AxtTypes.profileCard);
      expect(AxtFiles(ben).take(file, [cardId]), isEmpty);
      expect(
        await AxtFiles(ben).takeWith(file, [cardId], remember: true),
        isEmpty,
      );
      expect([for (final n in Notes(ben).all()) n.id], [milk]);
      expect(_rows(ben), before);
      // Not remembered: the next file asks again.
      final again = await AxtFiles(ben).read(bytes, wallClock: _utc);
      expect(again.asks, isTrue);
    });

    test('old card files and links are still read', () {
      final opened = ben.openProfileCardFile(ann.profileCardFile()!);
      expect(opened.taken, CardTaken.added);
      expect(ben.personShown(idOf(ann)).picture, isNotNull);
      expect(
        ben.openProfileCard(ann.profileCard()!).taken,
        CardTaken.unchanged,
      );
    });
  });

  group('an exchange of Profiles nearby', () {
    test('goes both ways in one connection: the scanner takes the shower '
        'verified, the shower the scanner not verified, pictures '
        'included', () async {
      final shower = (await ProfileExchange.listen(
        ann,
        address: await _lan(),
      ))!;
      final shown = shower.exchanged.first.timeout(_wait);
      final scanned = await ProfileExchange.scan(ben, shower.code);
      final listened = await shown;
      await shower.close();

      expect(scanned.end, ProfileExchangeEnd.exchanged);
      expect(scanned.sent, isTrue);
      expect(scanned.taken?.taken, CardTaken.added);
      expect(scanned.taken?.id, idOf(ann));
      expect(scanned.taken?.offerBack, isFalse);
      expect(ben.personVerified(idOf(ann)), isTrue);
      expect(ben.personShown(idOf(ann)).picture, isNotNull);

      expect(listened.end, ProfileExchangeEnd.exchanged);
      expect(listened.sent, isTrue);
      expect(listened.taken?.taken, CardTaken.added);
      expect(listened.taken?.id, idOf(ben));
      expect(ann.personVerified(idOf(ben)), isFalse);
      expect(ann.personShown(idOf(ben)).picture, isNotNull);

      // Nothing kept but the Profiles: no sender, no Note.
      expect(_rows(ann), isEmpty);
      expect(_rows(ben), isEmpty);
      expect(Notes(ann).all(), isEmpty);
      expect(Notes(ben).all(), isEmpty);
    });

    test('takes nothing from a key of the user\'s own, and scans no code '
        'of it', () async {
      final shower = (await ProfileExchange.listen(
        ann,
        address: await _lan(),
      ))!;
      expect(
        (await ProfileExchange.scan(ann, shower.code)).end,
        ProfileExchangeEnd.ownDevice,
      );
      expect(
        (await ProfileExchange.scan(ben, 'AXT:NOCODE')).end,
        ProfileExchangeEnd.noCode,
      );
      // An app signing with Ann's Device key, as an older file of hers
      // did (ADR 0084), offers Ben's card.
      final shown = shower.exchanged.first.timeout(_wait);
      final bens = ben.profileCardText()!;
      await _offerFrom(ann.signingKey.seed, shower.code, _profileType, [
        OutgoingRecord(
          axtRecordId(idOf(ben), AxtTypes.profileCard),
          _profileType,
          {'card': Uint8List.fromList(utf8.encode(bens))},
        ),
      ], manifest: axtProfileManifest);
      final outcome = await shown;
      await shower.close();
      expect(outcome.end, ProfileExchangeEnd.ownDevice);
      expect(outcome.taken, isNull);
      expect(ann.personCode(idOf(ben)), isNull);
    });

    test('a ProfileCard sent to Take from an app nearby is declined and '
        'never a Note', () async {
      final take = await AxtNearbyTake.open(
        ben,
        wallClock: _utc,
        address: await _lan(),
      );
      take.events.listen((event) async {
        if (event case AxtNearbyKeyUnknown(:final connection)) {
          await take.accept(connection);
        }
      });
      final accepted = await _offerFrom(
        ann.makeAxtKey()!,
        take.code,
        _profileType,
        [
          OutgoingRecord(
            axtRecordId(idOf(ann), AxtTypes.profileCard),
            _profileType,
            {'card': Uint8List.fromList(utf8.encode(ann.profileCardText()!))},
          ),
        ],
      );
      await take.close();
      expect(accepted, isFalse);
      expect(take.taken, 0);
      expect(Notes(ben).all(), isEmpty);
      expect(ben.personCode(idOf(ann)), isNull);
    });
  });

  // obf-1330: the code of an exchange holds the AXT key and where it
  // listens, nothing of the Profile, so a long name and more Devices
  // leave its length as it was.
  test('obf-1330: the code of an exchange does not grow with the '
      'Profile\'s name or its Devices', () async {
    Future<(String, QrPayload)> code() async {
      final shower = (await ProfileExchange.listen(
        ann,
        address: await _lan(),
      ))!;
      final text = shower.code;
      await shower.close();
      final payload = await QrPayload.parse(text);
      expect(payload.signingKey, ann.axtPublicKey);
      return (text, payload);
    }

    // Each code with the same port, as the system picks another each time.
    Future<int> length(QrPayload p) async => (await QrPayload(
      signingKey: p.signingKey,
      local: QrLocal(p.local!.addresses, 40000),
    ).text()).length;

    final (short, shortPayload) = await code();
    final shortCard = ann.profileCard()!;
    final desk = device(clock, 'Ann at the desk');
    final laptop = device(clock, 'Ann on the go');
    exchange(desk, ann);
    exchange(laptop, ann);
    exchange(desk, ann);
    // As long as a name may be.
    final longName = '\u{1F600}' * 40;
    ann.renameOwnProfile(longName);
    exchange(desk, ann);
    final (long, longPayload) = await code();
    // What grew: the name kept, and the card as the QR of old held it.
    expect(ann.ownProfile?.name, longName);
    expect(ann.profileCard()!.length, greaterThan(shortCard.length + 150));
    for (final p in [shortPayload, longPayload]) {
      expect(p.encryptionKey, isNull);
      expect(p.relay, isNull);
      expect(p.join, isFalse);
      expect(p.local!.addresses, [(await _lan()).rawAddress]);
    }
    expect(await length(longPayload), await length(shortPayload));
    expect(long.length, short.length);
    expect(long.length, lessThanOrEqualTo(696));
  });
}
