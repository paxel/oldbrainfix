import 'dart:typed_data';

import 'package:axt_protocol/axt_protocol.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'axt_types_test.dart'
    show App, Memory, bareVisit, note, noteType, visit, visitText, visitType;
import 'people_test.dart' show device;
import 'shared_areas_test.dart' show ticking;

DateTime _utc(DateTime utc) => utc;

const _milk = '3c4d5e6f-7a8b-4c9d-8e0f-1a2b3c4d5e6f';
const _bread = '4d5e6f7a-8b9c-4d0e-9f1a-2b3c4d5e6f7a';
const _visit = '5e6f7a8b-9c0d-4e1f-8a2b-3c4d5e6f7a8b';
// In upper case, as a sender may write it.
const _tea = '6F7A8B9C-0D1E-4F2A-9B3C-4D5E6F7A8B9C';

void main() {
  late Store ben;

  setUp(() => ben = device(ticking(), 'Ben'));

  Future<AxtFile> read(List<int> bytes) =>
      AxtFiles(ben).read(Uint8List.fromList(bytes), wallClock: _utc);

  /// Every row of the library's state here, by key.
  List<(String, String)> rows() => [
    for (final row in ben.database.select(
      'SELECT key, value FROM axt_state ORDER BY key',
    ))
      (row['key'] as String, hex(row['value'] as List<int>)),
  ];

  List<String> ids(AxtFile file) => [for (final r in file.records) r.id];

  test('a first file asks, a remembered sender does not, and an own file '
      'always asks', () async {
    final app = App(150);
    final first = await read(
      await app.write(0, [OutgoingRecord(_milk, noteType, note('Milk'))]),
    );
    expect(first.asks, isTrue);
    expect(first.fromOwnDevice, isFalse);
    await AxtFiles(ben).takeWith(first, ids(first), remember: true);
    expect(rows(), isNotEmpty);
    final second = await read(
      await app.write(1, [OutgoingRecord(_bread, noteType, note('Bread'))]),
    );
    expect(second.asks, isFalse);
    // Another app is asked about.
    final theirs = await read(
      await App(90).write(0, [OutgoingRecord(_tea, noteType, note('Tea'))]),
    );
    expect(theirs.asks, isTrue);

    // A file of the user's own always asks, and never goes through the
    // library, even when it is to be remembered.
    final id = Notes(ben).capture('Shopping').id;
    final own = await read(await AxtFiles(ben).write([id]));
    expect(own.fromOwnDevice, isTrue);
    expect(own.asks, isTrue);
    final before = rows();
    await AxtFiles(ben).takeWith(own, ids(own), remember: true);
    expect(rows(), before);
    expect((await read(await AxtFiles(ben).write([]))).asks, isTrue);
    // Even a file of one of the user's own Devices' keys, written before
    // the AXT key (ADR 0084), that the library here took as a sender.
    final older = await AxtNode.open(
      store: Memory(),
      signingSeed: ben.signingKey.seed,
      manifest: axtManifest,
      clock: ben.clock,
    );
    final bytes = await older.writeFile([
      OutgoingRecord(_tea, noteType, note('Tea')),
    ]);
    final state = AxtState.load(ben);
    final node = await AxtNode.open(
      store: state,
      signingSeed: ben.axtKey!,
      manifest: axtManifest,
      clock: ben.clock,
    );
    final preview = await node.inspect(bytes);
    expect(preview.firstContact, isTrue);
    await node.apply(
      preview,
      acceptSender: true,
      onRecord: (_) async {},
      currentValue: (_, _) async => null,
    );
    state.commit(ben);
    expect((await node.inspect(bytes)).firstContact, isFalse);
    final file = await read(bytes);
    expect(file.fromOwnDevice, isTrue);
    expect(file.asks, isTrue);
  });

  test('a remembered sender brings only what the library hands on', () async {
    final app = App(150);
    final first = await read(
      await app.write(0, [
        OutgoingRecord(_milk, noteType, note('Milk')),
        OutgoingRecord(_bread, noteType, note('Bread')),
        OutgoingRecord(_visit, visitType, visit('Vet visit')),
      ]),
    );
    // Bread is not chosen; the sender is remembered.
    final [milk, visitNote] = await AxtFiles(ben)
        .takeWith(first, [_milk, _visit], remember: true);
    // Milk changes, Bread and the visit stay as they were, Tea is new.
    final second = await read(
      await app.write(1, [
        OutgoingRecord(_milk, noteType, note('Milk and eggs')),
        OutgoingRecord(_bread, noteType, note('Bread')),
        OutgoingRecord(_visit, visitType, visit('Vet visit')),
        OutgoingRecord(_tea, noteType, note('Tea')),
      ]),
    );
    expect(second.asks, isFalse);
    expect(
      [for (final r in second.records) r.kind],
      [
        AxtRecordKind.update,
        AxtRecordKind.newRecord,
        AxtRecordKind.stale,
        AxtRecordKind.newRecord,
      ],
    );
    // Bread, unchanged since the file the person took, is not offered
    // again; Tea is.
    final [tea] = await AxtFiles(ben).takeWith(second, ids(second));
    String text(String id) => Notes(ben).byId(id)!.text;
    expect(text(tea), 'Tea');
    expect(text(milk), 'Milk and eggs');
    expect(text(visitNote), visitText);
    // A later file with the visit changed updates it through the
    // library.
    final third = await read(
      await app.write(2, [OutgoingRecord(_visit, visitType, bareVisit())]),
    );
    await AxtFiles(ben).takeWith(third, ids(third));
    expect(text(visitNote), startsWith('Visit\nKind: SHOT'));
  });

  test("unticked, the library's state stays and the next file asks "
      'again', () async {
    final app = App(150);
    final file = await read(
      await app.write(0, [OutgoingRecord(_milk, noteType, note('Milk'))]),
    );
    final before = rows();
    expect(await AxtFiles(ben).takeWith(file, ids(file)), hasLength(1));
    expect(rows(), before);
    final later = await read(
      await app.write(1, [OutgoingRecord(_bread, noteType, note('Bread'))]),
    );
    expect(later.asks, isTrue);
  });

  test("a take refused writes neither Notes nor the library's state", () async {
    final app = App(150);
    final file = await read(
      await app.write(0, [OutgoingRecord(_milk, noteType, note('Milk'))]),
    );
    final rowsBefore = rows();
    final entriesBefore = ben.allEntries().length;
    await expectLater(
      AxtFiles(ben).takeWith(file, ids(file), place: 'area:x', remember: true),
      throwsArgumentError,
    );
    expect(rows(), rowsBefore);
    expect(ben.allEntries().length, entriesBefore);
    expect((await read(await app.write(1, []))).asks, isTrue);
  });
}
