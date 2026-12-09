import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'remove_media_test.dart' show syncAll;
import 'shared_areas_test.dart' show exchange, ticking;

/// An `.m4a` as a sound of one's own holds it: `ftyp` at byte 4, then
/// [tail] to tell them apart (obf-1258).
Uint8List m4a(String tail) => Uint8List.fromList([
  0,
  0,
  0,
  0x18,
  ...utf8.encode('ftypM4A '),
  0,
  0,
  0,
  0,
  ...utf8.encode(tail),
]);

String hashOf(Uint8List bytes) => sha256.convert(bytes).toString();

DateTime _utc(DateTime utc) => utc;

void main() {
  late Store store;
  late Routines routines;

  setUp(() {
    store = Store.inMemory(clock: ticking());
    routines = Routines(store);
  });
  tearDown(() => store.close());

  Schedule daily(List<ClockTime> times) => Schedule(
    start: Day(2026, 1, 1),
    times: times,
    rule: Recurrence.parse('FREQ=DAILY'),
  );

  String pills() => routines.create('pills', daily([ClockTime(8, 0)])).id;

  Routine read(String id) => routines.byId(id)!;

  test('a Routine rings with a sound of one\'s own and lets the one before '
      'go', () {
    final id = pills();
    final (one, two) = (m4a('1'), m4a('2'));
    final (h1, h2) = (hashOf(one), hashOf(two));
    routines.setOwnSound(id, one, name: 'C:\\x\\Pills\u202E.m4a', ms: 4000);
    expect(read(id).sound, 'own:$h1');
    expect(read(id).ringNewer, isFalse);
    expect(read(id).ownSound, OwnSound(hash: h1, name: 'Pills.m4a', ms: 4000));
    expect(
      store.current(id, RoutineKeys.soundFile(h1)),
      '{"ms":4000,"name":"Pills.m4a"}',
    );
    expect(store.sound(h1), one);
    expect(store.blob(ownSoundKind, h1), one);
    // The same sound again writes nothing, under any name.
    final entries = store.allEntries().length;
    routines.setOwnSound(id, one, ms: 10);
    expect(store.allEntries(), hasLength(entries));
    // A recording in its place: no name, and the first one goes.
    routines.setOwnSound(id, two, ms: 29999);
    expect(read(id).sound, 'own:$h2');
    expect(read(id).ownSound?.name, isNull);
    expect(store.current(id, RoutineKeys.soundFile(h2)), '{"ms":29999}');
    expect(store.current(id, RoutineKeys.soundFile(h1)), isNull);
    expect(store.sound(h1), isNull);
    expect(store.allEntries(), hasLength(entries + 3));
    // A shipped one lets the own sound go, and so does none.
    routines.setSound(id, 'bell');
    expect((read(id).sound, read(id).ownSound), ('bell', null));
    expect(store.current(id, RoutineKeys.soundFile(h2)), isNull);
    expect(store.sound(h2), isNull);
    expect(store.missingBlobs(), isEmpty);
    routines.setOwnSound(id, one, name: 'Pills.m4a', ms: 4000);
    routines.setSound(id, null);
    expect(read(id).sound, isNull);
    expect(store.sound(h1), isNull);
  });

  test('a sound of one\'s own is refused past its limits and on a later '
      'Ring', () {
    final id = pills();
    final entries = store.allEntries().length;
    final big = Uint8List(ownSoundMaxBytes + 1)..setAll(0, m4a(''));
    for (final (bytes, ms) in [
      (m4a('1'), ownSoundMaxMs),
      (m4a('1'), -1),
      (big, 1000),
      (Uint8List.fromList(utf8.encode('RIFF\x00\x00\x00\x00WAVE')), 1000),
      (Uint8List.fromList([0, 0, 0, 0x18, ...utf8.encode('fty')]), 1000),
    ]) {
      expect(
        () => routines.setOwnSound(id, bytes, ms: ms),
        throwsArgumentError,
      );
    }
    expect(store.allEntries(), hasLength(entries));
    final atMost = Uint8List(ownSoundMaxBytes)..setAll(0, m4a(''));
    routines.setOwnSound(id, atMost, ms: ownSoundMaxMs - 1);
    store.append(id, RoutineKeys.ringVersion, '2');
    final before = store.history(id).length;
    expect(
      () => routines.setOwnSound(id, m4a('2'), ms: 1000),
      throwsStateError,
    );
    expect(store.history(id), hasLength(before));
  });

  test('a sound of one\'s own reads as data', () {
    final hash = 'a' * 64;
    OwnSound read(String? value) => OwnSound.read(hash, value);
    OwnSound sound(String? name, int? ms) =>
        OwnSound(hash: hash, name: name, ms: ms);
    expect(read(null), sound(null, null));
    expect(read('not json'), sound(null, null));
    expect(read('[1]'), sound(null, null));
    expect(read('{"ms":4000}'), sound(null, 4000));
    for (final ms in [
      '-1',
      '3.5',
      '4e3',
      '"4000"',
      '9007199254740993',
      'true',
    ]) {
      expect(
        read('{"ms":$ms,"name":"a.m4a"}'),
        sound('a.m4a', null),
        reason: ms,
      );
    }
    expect(
      read(r'{"ms":9007199254740992,"name":"/x/../y\u0007z.m4a "}'),
      sound('yz.m4a', 9007199254740992),
    );
    for (final name in ['""', '".."', '" "', '7', 'null']) {
      expect(read('{"name":$name}'), sound(null, null), reason: name);
    }
    expect(sound('a.m4a', 5).value, '{"ms":5,"name":"a.m4a"}');
    expect(sound(null, null).value, '{}');
  });

  test('a Ring with a sound of one\'s own is newer only when malformed', () {
    final hash = '0123456789abcdef' * 4;
    Map<String, String?> ring(String sound) => {RoutineKeys.sound: sound};
    expect(Routines.ringIsNewer(ring('own:$hash')), isFalse);
    expect(ownSoundOf('own:$hash'), hash);
    for (final later in [
      'own:',
      'own:${hash.toUpperCase()}',
      'own:${hash.substring(1)}',
      'own:${hash}0',
      'own:${hash.substring(1)}g',
      'Own:$hash',
      ' own:$hash',
      'shipped:$hash',
    ]) {
      expect(Routines.ringIsNewer(ring(later)), isTrue, reason: later);
      expect(ownSoundOf(later), isNull, reason: later);
    }
    expect(ownSoundOf(null), isNull);
    expect(ownSoundOf('bell'), isNull);
  });

  test('a sound of one\'s own a concurrent edit left behind goes at the next '
      'change', () {
    final id = pills();
    final (one, two) = (m4a('1'), m4a('2'));
    routines.setOwnSound(id, one, ms: 1000);
    // Another Device chose a shipped sound meanwhile and won.
    store.append(id, RoutineKeys.sound, 'bell');
    final h1 = hashOf(one);
    expect(store.current(id, RoutineKeys.soundFile(h1)), isNotNull);
    expect(store.missingBlobs(), isEmpty);
    final entries = store.allEntries().length;
    routines.setSound(id, 'bell');
    expect(store.allEntries(), hasLength(entries), reason: 'the same');
    routines.setOwnSound(id, two, ms: 1000);
    expect(store.current(id, RoutineKeys.soundFile(h1)), isNull);
    expect(store.sound(h1), isNull);
    expect(store.sound(hashOf(two)), isNotNull);
  });

  test('a purged Routine lets its sound of one\'s own go', () {
    final gone = pills();
    final kept = routines.create('drops', daily([ClockTime(8, 0)])).id;
    final (one, two) = (m4a('1'), m4a('2'));
    routines.setOwnSound(gone, one, ms: 1000);
    routines.setOwnSound(gone, two, ms: 1000);
    routines.setOwnSound(kept, two, ms: 1000);
    routines.setOwnSound(gone, one, ms: 1000);
    routines.trash(gone);
    final emptied = Trash(store).empty();
    expect(emptied.routines, [gone]);
    final (h1, h2) = (hashOf(one), hashOf(two));
    expect(emptied.blobs, ['sound/$h1']);
    expect(store.sound(h1), isNull);
    // The other Routine still rings the second one.
    expect(store.sound(h2), isNotNull);
    expect(store.missingBlobs(), isEmpty);
    expect(store.knowsBlob('sound/$h1'), isFalse);
    expect(store.knowsBlob('sound/$h2'), isTrue);
  });

  test('the plan names a sound of one\'s own while its bytes are here, else '
      'the chime', () {
    final now = DateTime.utc(2026, 10, 24, 7);
    final at = Store.inMemory(clock: () => now);
    addTearDown(at.close);
    final id = Routines(at)
        .create('pills', daily([ClockTime(8, 0), ClockTime(20, 0)]))
        .id;
    final bytes = m4a('pills');
    Routines(at).setOwnSound(id, bytes, name: 'Pills.m4a', ms: 3000);
    final hash = hashOf(bytes);
    at.alarmSound = 'content://media/42';
    Set<String?> named() => {for (final a in Alarms(at).plan(_utc)) a.sound};
    expect(named(), {'own:$hash'});
    expect(ownSoundOf('own:$hash'), hash);
    // Not here (yet), as on a Device the bytes have not reached: the
    // app's own chime rings instead.
    expect(at.dropBlob(ownSoundKind, hash), isTrue);
    expect(named(), {ownSoundMissing});
    expect(shippedSoundOf(ownSoundMissing), 'chime');
  });

  test('Ask reads that a Routine has a sound of one\'s own, never which', () {
    final id = pills();
    final bytes = m4a('pills');
    routines.setOwnSound(id, bytes, name: 'Pills.m4a', ms: 4000);
    final out = store.askTool('list_routines', const {}, _utc);
    expect(out.isError, isFalse);
    final listed = jsonDecode(out.text) as List<Object?>;
    expect((listed.single as Map)['sound'], 'own');
    expect(out.text, isNot(contains(hashOf(bytes))));
    expect(out.text, isNot(contains('Pills.m4a')));
  });

  test('a Member\'s sound of one\'s own on a shared Routine is ignored and '
      'the bytes stay', () {
    final clock = ticking();
    final ann = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ann');
    final ben = Store.inMemory(clock: clock)..applyProfileDefaults(name: 'Ben');
    addTearDown(ann.close);
    addTearDown(ben.close);
    final area = ann.share(Places(ann).addArea('Household').id);
    exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
    final note = Notes(ann).capture('Pills', place: area).id;
    final routine = Routines(ann).spawn(note, daily([ClockTime(8, 0)])).id;
    final ours = m4a('ann');
    Routines(ann).setOwnSound(routine, ours, name: 'Pills.m4a', ms: 2000);
    final x = hashOf(ours);
    expect(ann.blobIn('sound/$x', {area}), isTrue);
    syncAll(ben, ann);
    expect(ben.sound(x), ours, reason: 'it went to the Member');
    // As a modified app would write it: Ben's own sound in its place,
    // Ann's let go.
    final y = ben.putSound(m4a('ben'));
    ben.append(routine, RoutineKeys.soundFile(y), '{"ms":1}');
    ben.append(routine, RoutineKeys.sound, 'own:$y');
    ben.append(routine, RoutineKeys.soundFile(x), null);
    ben.dropRemovedBlobs();
    syncAll(ben, ann);
    for (final s in [ann, ben]) {
      expect(Routines(s).byId(routine)!.ownSound?.hash, x);
      expect(s.sound(x), ours);
      expect(s.removedBlobs(), isEmpty);
      expect(s.missingBlobs(), isEmpty);
      expect(s.knowsBlob('sound/$y'), isFalse);
    }
    expect(ann.sound(y), isNull, reason: 'never taken in');
  });
}
