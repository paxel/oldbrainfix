import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'area_keys.dart';
import 'backup.dart';
import 'box_keys.dart';
import 'profiles.dart';
import 'recovery_sheet.dart';
import 'signing.dart';
import 'store.dart';
import 'sync.dart';

/// Legacy Contacts (ADR 0066): people the user names to open their
/// Backups once they are gone, each with a Legacy Sheet of their own.
///
/// A Legacy Contact is one Device of another person, kept in the log as
/// the entity `legacy:<id>` outside every Area, so it goes to the user's
/// own Devices only and only what they wrote counts. Each holds a random
/// Legacy key, which the Legacy Sheet shows as the Recovery Sheet shows
/// the backup key, and the X25519 key of the contact's Device.
///
/// After each Backup, a Device seals that Backup once more into a Legacy
/// copy: the whole file in chunks under a data key of its own, with the
/// Backup's content key beside it, and the data key sealed once per
/// contact with a key both the Legacy key and the X25519 secret of the
/// contact's Device are needed for. Neither the Sheet nor the Device
/// alone opens it, and a contact removed has no stanza in the next copy.
/// The contact's Device keeps the newest copy of each person.

/// The file extension of a Legacy copy.
const legacyExtension = 'obflegacy';

/// What the header line says a Legacy copy is.
const legacyType = 'oldbrainfix-legacy';

/// The bytes of a Legacy key and of a copy's data key.
const legacyKeyBytes = 32;

/// The name of the one Legacy copy a Device keeps of its own newest
/// Backup.
const legacyCopyName = 'legacy.$legacyExtension';

/// The longest header line read: room for many contacts.
const _maxHeaderBytes = 65536;

/// Where Legacy Contacts lie in the log.
abstract final class LegacyKeys {
  /// The entity id's prefix, before an id of its own.
  static const prefix = 'legacy:';

  /// The device id of the contact's Device.
  static const device = 'legacyDevice';

  /// The X25519 key of the contact's Device (base64), as its key record
  /// signed it when the contact was named.
  static const box = 'legacyBox';

  /// The Profile id of the contact's person, when one was kept then.
  static const profile = 'legacyProfile';

  /// The Legacy key (base64) the Legacy Sheet shows; null once removed.
  static const key = 'legacyKey';

  /// When the contact was removed, in UTC; absent while named.
  static const removed = 'legacyRemoved';
}

/// What the parts of a Legacy copy and its notices are bound to.
abstract final class LegacyAs {
  /// The data key sealed for one contact, and the info of the key it is
  /// sealed with.
  static const key = 'oldbrainfix:legacy-key';

  /// The Backup's content key, sealed with the data key.
  static const content = 'oldbrainfix:legacy-content';

  /// What a notice's signature covers, before its fields.
  static const notice = 'oldbrainfix:legacy-notice:';

  /// Chunk [index] of the copy whose header line hashes to [header].
  static String chunk(String header, int index, {required bool last}) =>
      'oldbrainfix:legacy:$header:$index${last ? ':last' : ''}';
}

/// One Legacy Contact as the user's own Devices named them, and not
/// removed.
class LegacyContact {
  /// The entity id, `legacy:<id>`.
  final String id;

  /// The contact's Device.
  final String device;

  /// The contact's person, when their Profile was kept here when named.
  final String? profile;

  /// The X25519 key of the contact's Device.
  final Uint8List box;

  /// The Legacy key the Legacy Sheet shows.
  final Uint8List key;

  const LegacyContact({
    required this.id,
    required this.device,
    required this.profile,
    required this.box,
    required this.key,
  });

  /// The Legacy key as the Legacy Sheet shows it, in the Recovery
  /// Sheet's way ([encodeRecoveryCode]) and as a QR of the same text
  /// ([recoveryQr], [recoverySheetPdf]).
  String get sheetCode => encodeRecoveryCode(key);
}

/// Who a Legacy copy is sealed for: a Legacy key and the X25519 key of
/// the contact's Device.
typedef LegacyRecipient = ({List<int> key, List<int> box});

/// The key one contact's stanza is sealed with: HKDF over the X25519
/// secret and the Legacy key, bound to both public keys.
Uint8List legacyWrapKey(
  List<int> shared,
  List<int> legacyKey,
  List<int> ephemeral,
  List<int> to,
) => hkdfSha256(
  [...shared, ...legacyKey],
  salt: [...ephemeral, ...to],
  info: utf8.encode(LegacyAs.key),
);

/// The plain first line of a Legacy copy: when the Backup in it was
/// made, the chunk size, the Backup's content key sealed with the data
/// key and the data key sealed for each contact.
class LegacyHeader {
  final DateTime created;
  final int chunk;
  final Uint8List sealedKey;
  final List<({Uint8List eph, Uint8List key})> to;

  /// The line's bytes, without its line break: what every chunk is
  /// bound to.
  final Uint8List line;

  LegacyHeader._(this.created, this.chunk, this.sealedKey, this.to, this.line);

  /// The SHA-256 of [line], hex.
  String get hash => sha256.convert(line).toString();

  /// The header line, keys sorted, no spaces.
  static Uint8List encode({
    required DateTime created,
    required List<int> sealedKey,
    required List<Map<String, String>> to,
    int chunk = backupChunkBytes,
  }) => utf8.encode(
    jsonEncode({
      'chunk': chunk,
      'created': created.toUtc().toIso8601String(),
      'key': base64.encode(sealedKey),
      'to': to,
      'type': legacyType,
    }),
  );

  /// The header in [line], or null when it is none this format reads.
  static LegacyHeader? parse(List<int> line) {
    try {
      final json = jsonDecode(utf8.decode(line));
      if (json
          case {
            'chunk': final int chunk,
            'created': final String created,
            'key': final String key,
            'to': final List<Object?> to,
            'type': legacyType,
          }
          when chunk >= 1024 && chunk <= (1 << 20) && !_later(json)) {
        final at = DateTime.tryParse(created);
        if (at == null) return null;
        final stanzas = <({Uint8List eph, Uint8List key})>[];
        for (final stanza in to) {
          if (stanza case {
            'eph': final String eph,
            'key': final String sealed,
          }) {
            stanzas.add((eph: base64.decode(eph), key: base64.decode(sealed)));
          } else {
            return null;
          }
        }
        return LegacyHeader._(
          at.toUtc(),
          chunk,
          base64.decode(key),
          stanzas,
          Uint8List.fromList(line),
        );
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}

/// Whether [json] says a format this version does not read (ADR 0034):
/// only an absent `format` and the whole number 1 are known.
bool _later(Object? json) =>
    json is Map &&
    json.containsKey('format') &&
    !(json['format'] is int && json['format'] == 1);

/// The header of the Legacy copy at [path], or null when it is none.
/// Throws a [BackupException] of [BackupProblem.needsUpdate] for a copy
/// of a later format.
LegacyHeader? readLegacyHeader(String path) {
  final file = File(path);
  if (!file.existsSync()) return null;
  final raf = file.openSync();
  try {
    final head = raf.readSync(_maxHeaderBytes);
    final end = head.indexOf(0x0a);
    if (end < 0) return null;
    final line = head.sublist(0, end);
    final header = LegacyHeader.parse(line);
    if (header == null) {
      try {
        final json = jsonDecode(utf8.decode(line));
        if (json is Map && json['type'] == legacyType && _later(json)) {
          throw const BackupException(BackupProblem.needsUpdate);
        }
      } on FormatException {
        return null;
      }
    }
    return header;
  } finally {
    raf.closeSync();
  }
}

/// The SHA-256 of the file at [path], hex, read a piece at a time.
String _fileHash(String path) {
  Digest? digest;
  final hasher = sha256.startChunkedConversion(
    ChunkedConversionSink<Digest>.withCallback((d) => digest = d.single),
  );
  final raf = File(path).openSync();
  try {
    while (true) {
      final piece = raf.readSync(backupChunkBytes);
      if (piece.isEmpty) break;
      hasher.add(piece);
    }
  } finally {
    raf.closeSync();
  }
  hasher.close();
  return digest.toString();
}

/// Seals the Backup at [backupPath], whose content key is [contentKey],
/// into a Legacy copy at [outPath] for [to], each in its own stanza, in
/// this order; returns the copy's SHA-256, hex. The bytes come from
/// [random] in this order: the data key, the nonce of the content key
/// sealed with it, per recipient its ephemeral X25519 secret and the
/// nonce of its stanza, then the nonce of each chunk; the fixture
/// generator hands in a counter.
Future<String> sealLegacyCopy({
  required String backupPath,
  required List<int> contentKey,
  required List<LegacyRecipient> to,
  required DateTime created,
  required String outPath,
  int chunk = backupChunkBytes,
  Uint8List Function(int length)? random,
}) async {
  if (to.isEmpty) throw ArgumentError.value(to, 'to', 'nobody to seal for');
  final bytesOf = random ?? secretBytes;
  final dataKey = bytesOf(legacyKeyBytes);
  final sealedKey = seal(
    dataKey,
    contentKey,
    aad: LegacyAs.content,
    nonce: bytesOf(sealNonceBytes),
  );
  final stanzas = <Map<String, String>>[];
  for (final recipient in to) {
    final ephemeral = bytesOf(boxKeyBytes);
    final public = boxPublicOf(ephemeral);
    final shared = x25519(ephemeral, recipient.box);
    if (shared == null || recipient.key.length != legacyKeyBytes) {
      throw ArgumentError('not a Legacy Contact to seal for', 'to');
    }
    stanzas.add({
      'eph': base64.encode(public),
      'key': base64.encode(
        seal(
          legacyWrapKey(shared, recipient.key, public, recipient.box),
          dataKey,
          aad: LegacyAs.key,
          nonce: bytesOf(sealNonceBytes),
        ),
      ),
    });
  }
  final line = LegacyHeader.encode(
    created: created,
    sealedKey: sealedKey,
    to: stanzas,
    chunk: chunk,
  );
  final header = sha256.convert(line).toString();
  Digest? digest;
  final hasher = sha256.startChunkedConversion(
    ChunkedConversionSink<Digest>.withCallback((d) => digest = d.single),
  );
  final input = File(backupPath).openSync();
  final out = File(outPath).openSync(mode: FileMode.write);
  try {
    out
      ..writeFromSync(line)
      ..writeByteSync(0x0a);
    hasher
      ..add(line)
      ..add(const [0x0a]);
    // A whole chunk at a time; the first one shorter, maybe empty, is
    // the last.
    for (var index = 0; ; index++) {
      final plain = input.readSync(chunk);
      final last = plain.length < chunk;
      final sealed = seal(
        dataKey,
        plain,
        aad: LegacyAs.chunk(header, index, last: last),
        nonce: bytesOf(sealNonceBytes),
      );
      out.writeFromSync(sealed);
      hasher.add(sealed);
      if (last) break;
      // The screen gets a turn between chunks.
      await Future<void>.delayed(Duration.zero);
    }
    out.flushSync();
  } finally {
    input.closeSync();
    out.closeSync();
  }
  hasher.close();
  return digest.toString();
}

/// The data key of [header] that [legacyKey] and the Device of
/// [boxSecret] open together; null when no stanza opens.
Uint8List? _dataKey(
  LegacyHeader header,
  List<int> legacyKey,
  List<int> boxSecret,
) {
  if (legacyKey.length != legacyKeyBytes) return null;
  final mine = boxPublicOf(boxSecret);
  for (final (:eph, :key) in header.to) {
    final shared = x25519(boxSecret, eph);
    if (shared == null) continue;
    final data = unseal(
      legacyWrapKey(shared, legacyKey, eph, mine),
      key,
      aad: LegacyAs.key,
    );
    if (data != null && data.length == legacyKeyBytes) return data;
  }
  return null;
}

/// Opens the Legacy copy at [path] with the [legacyKey] of a Legacy
/// Sheet and the X25519 secret [boxSecret] of the contact's Device,
/// writes the Backup in it to [outPath] and returns the Backup's content
/// key. [BackupProblem.notABackup] for a file that is no Legacy copy,
/// [BackupProblem.needsUpdate] for one of a later format,
/// [BackupProblem.wrongSecret] when the two open no stanza, and
/// [BackupProblem.damaged] for one changed, moved or cut off anywhere;
/// nothing is left at [outPath] then.
Future<Uint8List> openLegacyCopy(
  String path,
  List<int> legacyKey,
  List<int> boxSecret,
  String outPath,
) async {
  const damaged = BackupException(BackupProblem.damaged);
  final header = readLegacyHeader(path);
  if (header == null) throw const BackupException(BackupProblem.notABackup);
  final dataKey = _dataKey(header, legacyKey, boxSecret);
  if (dataKey == null) throw const BackupException(BackupProblem.wrongSecret);
  final contentKey = unseal(dataKey, header.sealedKey, aad: LegacyAs.content);
  if (contentKey == null || contentKey.length != backupKeyBytes) throw damaged;
  final hash = header.hash;
  final whole = header.chunk + sealNonceBytes + sealTagBytes;
  final input = File(path).openSync();
  final out = File(outPath).openSync(mode: FileMode.write);
  var done = false;
  try {
    input.setPositionSync(header.line.length + 1);
    for (var index = 0; ; index++) {
      final sealed = input.readSync(whole);
      final last = sealed.length < whole;
      final plain = unseal(
        dataKey,
        sealed,
        aad: LegacyAs.chunk(hash, index, last: last),
      );
      if (plain == null) throw damaged;
      out.writeFromSync(plain);
      if (last) break;
      await Future<void>.delayed(Duration.zero);
    }
    out.flushSync();
    done = true;
  } finally {
    input.closeSync();
    out.closeSync();
    if (!done) File(outPath).deleteSync();
  }
  return contentKey;
}

// ------------------------------------------------------------- contacts

/// The copy a Device made last, as it keeps it.
const _copySetting = 'legacy:copy';

/// The hash of the copy last handed to a contact's Device, by device.
const _sentPrefix = 'legacy:sent:';

/// A removal told to the removed contact's Device, by contact.
const _toldPrefix = 'legacy:told:';

/// A copy this Device holds as a Legacy Contact, by the owner's Profile.
const _heldPrefix = 'legacyHeld:';

/// The Legacy copy a Device made last.
class LegacyCopy {
  /// When the Backup in it was made.
  final DateTime created;

  /// The Legacy Contacts it is sealed for, by id, sorted.
  final List<String> contacts;

  /// The SHA-256 of the file, hex.
  final String hash;

  const LegacyCopy({
    required this.created,
    required this.contacts,
    required this.hash,
  });

  /// As the Device keeps it: keys sorted.
  Map<String, Object> toJson() => {
    'created': created.toUtc().toIso8601String(),
    'for': contacts,
    'hash': hash,
  };

  static LegacyCopy? fromJson(Object? json) {
    if (json case {
      'created': final String created,
      'for': final List<Object?> contacts,
      'hash': final String hash,
    }) {
      final at = DateTime.tryParse(created);
      if (at == null) return null;
      return LegacyCopy(
        created: at.toUtc(),
        contacts: [...contacts.whereType<String>()],
        hash: hash,
      );
    }
    return null;
  }
}

/// [raw] as base64 of [length] bytes; null when it is none.
Uint8List? _bytesOf(String? raw, int length) {
  if (raw == null) return null;
  try {
    final bytes = base64.decode(raw);
    return bytes.length == length ? bytes : null;
  } on FormatException {
    return null;
  }
}

extension LegacyContacts on Store {
  /// The Legacy Contacts named and not removed, as the user's own
  /// Devices wrote them; by id. What another person's Device wrote counts
  /// for nothing: it would have the user's Backups sealed for itself.
  List<LegacyContact> get legacyContacts {
    final own = <String, bool>{};
    return [
      for (final id in [...entitiesWithPrefix(LegacyKeys.prefix)]..sort())
        ?_legacyContact(id, own),
    ];
  }

  /// The Legacy Contact [id], unless removed or not one.
  LegacyContact? legacyContact(String id) =>
      id.startsWith(LegacyKeys.prefix) ? _legacyContact(id, {}) : null;

  LegacyContact? _legacyContact(String id, Map<String, bool> own) {
    final logged = loggedHistory(id);
    String? read(String field) => latestByOwn(logged, field, own);
    final device = read(LegacyKeys.device);
    final box = _bytesOf(read(LegacyKeys.box), boxKeyBytes);
    final key = _bytesOf(read(LegacyKeys.key), legacyKeyBytes);
    if (device == null || box == null || key == null) return null;
    if (read(LegacyKeys.removed) != null) return null;
    return LegacyContact(
      id: id,
      device: device,
      profile: read(LegacyKeys.profile),
      box: box,
      key: key,
    );
  }

  /// The contacts the user's own Devices removed, by id: their Devices
  /// and when they were removed, as logged.
  Map<String, ({String device, DateTime removed})> _removedLegacyContacts() {
    final own = <String, bool>{};
    final out = <String, ({String device, DateTime removed})>{};
    for (final id in [...entitiesWithPrefix(LegacyKeys.prefix)]..sort()) {
      final logged = loggedHistory(id);
      final device = latestByOwn(logged, LegacyKeys.device, own);
      final removed = DateTime.tryParse(
        latestByOwn(logged, LegacyKeys.removed, own) ?? '',
      );
      if (device == null || removed == null) continue;
      out[id] = (device: device, removed: removed.toUtc());
    }
    return out;
  }

  /// The X25519 key a Legacy Contact on [device] is named with: of
  /// another person's Device whose key is pinned here with one; null for
  /// this Device and the user's own, which hold everything anyway.
  Uint8List? legacyBoxOf(String device) {
    if (device == deviceId || writtenByOwn(device)) return null;
    return pinnedKey(device)?.record.boxKey;
  }

  /// The Devices a Legacy Contact can be named on ([legacyBoxOf]), not
  /// named yet; sorted.
  List<String> get legacyCandidates {
    final named = {for (final c in legacyContacts) c.device};
    return [
      for (final k in pinnedKeys())
        if (!named.contains(k.record.device) &&
            legacyBoxOf(k.record.device) != null)
          k.record.device,
    ]..sort();
  }

  /// The person whose Profile kept here binds the key of [device]; null
  /// when none does.
  String? legacyPersonOf(String device) {
    for (final person in keptPeople) {
      if (pinnedDevicesOf(person.id).contains(device)) {
        return resolvePerson(person.id);
      }
    }
    return null;
  }

  /// Names the Device [device] a Legacy Contact for all of the user's own
  /// Devices, with a new Legacy key from [random]; the contact already
  /// named on it, when there is one. Throws an [ArgumentError] for a
  /// Device that is not another person's with a key to seal for
  /// ([legacyBoxOf]).
  LegacyContact nameLegacyContact(
    String device, {
    Uint8List Function(int length)? random,
  }) {
    for (final c in legacyContacts) {
      if (c.device == device) return c;
    }
    final box = legacyBoxOf(device);
    if (box == null) {
      throw ArgumentError.value(device, 'device', 'no Legacy Contact here');
    }
    final id = '${LegacyKeys.prefix}${Store.newId()}';
    final key = (random ?? secretBytes)(legacyKeyBytes);
    final profile = legacyPersonOf(device);
    batch(() {
      append(id, LegacyKeys.device, device);
      append(id, LegacyKeys.box, base64.encode(box));
      if (profile != null) append(id, LegacyKeys.profile, profile);
      append(id, LegacyKeys.key, base64.encode(key));
    });
    return LegacyContact(
      id: id,
      device: device,
      profile: profile,
      box: box,
      key: key,
    );
  }

  /// Removes the Legacy Contact [id] on all of the user's own Devices: no
  /// copy after this is sealed for them, and their Device is told to
  /// delete the one it holds. Returns whether it was named.
  bool removeLegacyContact(String id) {
    if (legacyContact(id) == null) return false;
    batch(() {
      append(id, LegacyKeys.removed, clock().toUtc().toIso8601String());
      append(id, LegacyKeys.key, null);
    });
    return true;
  }

  /// The Legacy copy this Device made last; null before any.
  LegacyCopy? get legacyCopy {
    final raw = localSetting(_copySetting);
    if (raw == null) return null;
    try {
      return LegacyCopy.fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  /// Whether the copy made last is sealed for other contacts than those
  /// named now: a Backup now makes one for those.
  bool get legacyCopyStale {
    final named = [for (final c in legacyContacts) c.id];
    final made = legacyCopy?.contacts ?? const [];
    return named.join(',') != made.join(',');
  }
}

/// Makes the Legacy copy of the Backup at [backupPath], which this
/// Device just wrote, in [legacyDir] for the Legacy Contacts named now,
/// in place of the one made before; with none named, deletes that one.
/// The bytes come from [random] as [sealLegacyCopy] draws them.
Future<LegacyCopy?> makeLegacyCopy(
  Store store,
  String backupPath,
  String legacyDir, {
  Uint8List Function(int length)? random,
}) async {
  final file = File('$legacyDir/$legacyCopyName');
  final contacts = store.legacyContacts;
  if (contacts.isEmpty) {
    if (file.existsSync()) file.deleteSync();
    store.removeLocalSetting(_copySetting);
    return null;
  }
  final header = readBackupHeader(backupPath);
  final backupKey = store.backupKey;
  final contentKey = header == null || backupKey == null
      ? null
      : unseal(backupKey, header.sealedKey, aad: SealedAs.backupKey);
  if (header == null || contentKey == null) {
    throw StateError('not a Backup this Device opens');
  }
  // Beside, then renamed: a contact's Device must never be handed half
  // a copy.
  final tmp = File('${file.path}.tmp');
  final hash = await sealLegacyCopy(
    backupPath: backupPath,
    contentKey: contentKey,
    to: [for (final c in contacts) (key: c.key, box: c.box)],
    created: header.created,
    outPath: tmp.path,
    random: random,
  );
  tmp.renameSync(file.path);
  final copy = LegacyCopy(
    created: header.created,
    contacts: [for (final c in contacts) c.id],
    hash: hash,
  );
  store.setLocalSetting(_copySetting, jsonEncode(copy.toJson()));
  return copy;
}

/// The bytes a notice's signature covers: its kind, the Device that
/// signs, the Device it is for and its fields, as a JSON list.
Uint8List legacyNoticeBytes(List<String> fields) =>
    utf8.encode('${LegacyAs.notice}${jsonEncode(fields)}');

/// What goes to a Legacy Contact's Device: the copy's file, and the
/// notice this Device signs that says whose it is, when it was made and
/// its hash.
class LegacyOffer {
  final String path;

  /// `{"created":…,"device":…,"hash":…,"legacy":"copy","sig":…,"to":…}`.
  final Map<String, Object?> notice;

  const LegacyOffer(this.path, this.notice);
}

/// The copy in [legacyDir] to hand to the Device [peer] when it meets
/// this one: only to the Device of a Legacy Contact named now that the
/// copy is sealed for, and only once; null otherwise.
LegacyOffer? legacyOfferFor(Store store, String peer, String legacyDir) {
  final copy = store.legacyCopy;
  if (copy == null || store.localSetting('$_sentPrefix$peer') == copy.hash) {
    return null;
  }
  final named = store.legacyContacts.any(
    (c) => c.device == peer && copy.contacts.contains(c.id),
  );
  final file = File('$legacyDir/$legacyCopyName');
  if (!named || !file.existsSync()) return null;
  final device = store.deviceId;
  final created = copy.created.toUtc().toIso8601String();
  return LegacyOffer(file.path, {
    'created': created,
    'device': device,
    'hash': copy.hash,
    'legacy': 'copy',
    'sig': store.signingKey.sign(
      legacyNoticeBytes(['copy', device, peer, created, copy.hash]),
    ),
    'to': peer,
  });
}

/// Notes that the copy of [hash] reached the Device [peer].
void legacyOfferSent(Store store, String peer, String hash) =>
    store.setLocalSetting('$_sentPrefix$peer', hash);

/// The notice this Device signs that tells the Device [peer] to delete
/// the copy it holds of the user: once a Legacy Contact on it was
/// removed and none is named on it now, until [legacyRemovalSent];
/// `{"at":…,"device":…,"legacy":"removed","sig":…,"to":…}`, `at` the
/// latest removal as logged, never the time the notice is made: a Device
/// that has not learnt of a naming since must not delete the copy it
/// brought.
Map<String, Object?>? legacyRemovalFor(Store store, String peer) {
  if (store.legacyContacts.any((c) => c.device == peer)) return null;
  DateTime? latest;
  for (final MapEntry(key: id, value: (:device, :removed))
      in store._removedLegacyContacts().entries) {
    if (device != peer || store.localSetting('$_toldPrefix$id') != null) {
      continue;
    }
    if (latest == null || removed.isAfter(latest)) latest = removed;
  }
  if (latest == null) return null;
  final device = store.deviceId;
  final at = latest.toIso8601String();
  return {
    'at': at,
    'device': device,
    'legacy': 'removed',
    'sig': store.signingKey.sign(
      legacyNoticeBytes(['removed', device, peer, at]),
    ),
    'to': peer,
  };
}

/// Notes that the Device [peer] was told of its removals.
void legacyRemovalSent(Store store, String peer) {
  for (final MapEntry(key: id, value: (:device, removed: _))
      in store._removedLegacyContacts().entries) {
    if (device == peer) store.setLocalSetting('$_toldPrefix$id', '1');
  }
  store.removeLocalSetting('$_sentPrefix$peer');
}

// ------------------------------------------------------ the contact's side

/// A Legacy copy this Device holds as someone's Legacy Contact.
class HeldLegacy {
  /// The Profile id of the person whose Backup it is.
  final String owner;

  /// When the Backup in it was made.
  final DateTime created;

  /// The Device of theirs it came from.
  final String device;

  /// Where the file lies.
  final String path;

  const HeldLegacy({
    required this.owner,
    required this.created,
    required this.device,
    required this.path,
  });
}

/// The person whose Device [device] is, when it is another person's whose
/// Profile kept here binds its key; null otherwise.
String? _ownerOf(Store store, String device) {
  if (device == store.deviceId || store.writtenByOwn(device)) return null;
  return store.legacyPersonOf(device);
}

/// Whether [sig] is [device]'s, pinned here, over [fields].
bool _signedBy(Store store, String device, List<String> fields, String sig) {
  final key = store.pinnedKey(device)?.record;
  return key != null &&
      key.valid &&
      verifySignature(key.publicKey, legacyNoticeBytes(fields), sig);
}

/// The file name a copy of [owner]'s is held under.
String _heldName(String owner) =>
    'legacy-${sha256.convert(utf8.encode(owner)).toString().substring(0, 16)}'
    '.$legacyExtension';

/// The copy of [owner]'s held here, when its file is in [dir].
HeldLegacy? heldLegacy(Store store, String owner, String dir) {
  final raw = store.localSetting('$_heldPrefix$owner');
  if (raw == null) return null;
  try {
    if (jsonDecode(raw)
        case {
          'created': final String created,
          'device': final String device,
          'file': final String name,
        }
        when name == _heldName(owner)) {
      final at = DateTime.tryParse(created);
      final path = '$dir/$name';
      if (at == null || !File(path).existsSync()) return null;
      return HeldLegacy(
        owner: owner,
        created: at.toUtc(),
        device: device,
        path: path,
      );
    }
  } on FormatException {
    return null;
  }
  return null;
}

/// Every copy this Device holds as a Legacy Contact, by owner.
List<HeldLegacy> heldLegacies(Store store, String dir) => [
  for (final (key, _) in store.localSettingsWithPrefix(_heldPrefix))
    ?heldLegacy(store, key.substring(_heldPrefix.length), dir),
];

/// What a copy [notice] says, when this Device takes such a copy into
/// [dir]: for this Device, signed by another person's Device whose
/// Profile kept here binds it, of a person not blocked here (ADR 0021),
/// and newer than the copy held of them.
({String owner, String device, String hash, DateTime at})? _wanted(
  Store store,
  Object? notice,
  String dir,
) {
  if (notice case {
    'created': final String created,
    'device': final String device,
    'hash': final String hash,
    'legacy': 'copy',
    'sig': final String sig,
    'to': final String to,
  }) {
    if (to != store.deviceId) return null;
    final owner = _ownerOf(store, device);
    if (owner == null ||
        !_signedBy(store, device, ['copy', device, to, created, hash], sig)) {
      return null;
    }
    // Nothing a blocked person wrote reaches this Device's storage.
    if (store.isBlocked(owner) || store.blockedDevices().contains(device)) {
      return null;
    }
    final at = DateTime.tryParse(created)?.toUtc();
    if (at == null) return null;
    final held = heldLegacy(store, owner, dir);
    if (held != null && !held.created.isBefore(at)) return null;
    return (owner: owner, device: device, hash: hash, at: at);
  }
  return null;
}

/// Whether this Device takes the copy [notice] announces into [dir]
/// ([takeLegacyCopy]), asked before its file travels: the notice alone
/// says all but the file's hash and header.
bool legacyCopyWanted(Store store, Object? notice, String dir) =>
    _wanted(store, notice, dir) != null;

/// Takes the copy at [path] that came with [notice] ([legacyOfferFor])
/// into [dir], in place of the one held of the same person: only from
/// another person's Device that signed the notice for this one, whose
/// Profile kept here binds it and who is not blocked here, of the hash
/// and time the notice names, and newer than the one held. Returns what
/// is held now; null when it was not taken. The file at [path] stays for
/// the caller to delete.
HeldLegacy? takeLegacyCopy(
  Store store,
  Object? notice,
  String path,
  String dir,
) {
  if (_wanted(store, notice, dir) case (
    :final owner,
    :final device,
    :final hash,
    :final at,
  )) {
    if (!File(path).existsSync() || _fileHash(path) != hash) return null;
    final LegacyHeader? header;
    try {
      header = readLegacyHeader(path);
    } on BackupException {
      return null;
    }
    if (header == null || !header.created.isAtSameMomentAs(at)) return null;
    final name = _heldName(owner);
    final target = File('$dir/$name');
    final tmp = File('${target.path}.tmp');
    File(path).copySync(tmp.path);
    tmp.renameSync(target.path);
    store.setLocalSetting(
      '$_heldPrefix$owner',
      jsonEncode({
        'created': at.toIso8601String(),
        'device': device,
        'file': name,
      }),
    );
    return HeldLegacy(
      owner: owner,
      created: at,
      device: device,
      path: target.path,
    );
  }
  return null;
}

/// Takes the removal [notice] ([legacyRemovalFor]): deletes the copy held
/// of the person whose Device signed it for this one, when it was made
/// before the removal. Returns whether one was deleted.
bool takeLegacyRemoval(Store store, Object? notice, String dir) {
  if (notice case {
    'at': final String at,
    'device': final String device,
    'legacy': 'removed',
    'sig': final String sig,
    'to': final String to,
  }) {
    if (to != store.deviceId) return false;
    final owner = _ownerOf(store, device);
    final when = DateTime.tryParse(at)?.toUtc();
    if (owner == null ||
        when == null ||
        !_signedBy(store, device, ['removed', device, to, at], sig)) {
      return false;
    }
    final held = heldLegacy(store, owner, dir);
    if (held == null || !held.created.isBefore(when)) return false;
    File(held.path).deleteSync();
    store.removeLocalSetting('$_heldPrefix$owner');
    return true;
  }
  return false;
}

/// A Legacy copy opened with its Legacy Sheet: the Backup in it, written
/// out, and the content key that reads it.
class OpenedLegacy {
  /// The Profile id of the person whose Backup it is.
  final String owner;

  /// When the Backup was made.
  final DateTime created;

  /// Where the Backup lies, still sealed with [contentKey].
  final String backupPath;

  final Uint8List contentKey;

  const OpenedLegacy({
    required this.owner,
    required this.created,
    required this.backupPath,
    required this.contentKey,
  });
}

/// Opens the copy [held] with the Legacy Sheet's [sheetCode], as typed
/// or scanned, and this Device's own X25519 secret: both are needed.
/// Writes the Backup in it to [outPath] and checks every chunk of it
/// with its content key. The refusals of [openLegacyCopy], and
/// [BackupProblem.wrongSecret] for a code that is no Legacy key;
/// nothing is left at [outPath] then.
Future<OpenedLegacy> openLegacy(
  Store store,
  HeldLegacy held,
  String sheetCode,
  String outPath,
) async {
  const damaged = BackupException(BackupProblem.damaged);
  final legacyKey = decodeRecoveryCode(sheetCode);
  if (legacyKey == null) {
    throw const BackupException(BackupProblem.wrongSecret);
  }
  final contentKey = await openLegacyCopy(
    held.path,
    legacyKey,
    boxSecretOf(store.signingKey.seed),
    outPath,
  );
  try {
    final header = readBackupHeader(outPath);
    if (header == null) throw damaged;
    await _checkChunks(outPath, header, contentKey);
  } on Object catch (e) {
    File(outPath).deleteSync();
    if (e is BackupException && e.problem == BackupProblem.needsUpdate) {
      rethrow;
    }
    throw damaged;
  }
  return OpenedLegacy(
    owner: held.owner,
    created: held.created,
    backupPath: outPath,
    contentKey: contentKey,
  );
}

/// Opens every chunk of the Backup at [path] with [contentKey], to its
/// last one; [BackupProblem.damaged] for one that does not open.
Future<void> _checkChunks(
  String path,
  BackupHeader header,
  Uint8List contentKey,
) async {
  final hash = header.hash;
  final whole = header.chunk + sealNonceBytes + sealTagBytes;
  final raf = File(path).openSync();
  try {
    raf.setPositionSync(header.line.length + 1);
    for (var index = 0; ; index++) {
      final sealed = raf.readSync(whole);
      final last = sealed.length < whole;
      final plain = unseal(
        contentKey,
        sealed,
        aad: SealedAs.backupChunk(hash, index, last: last),
      );
      if (plain == null) throw const BackupException(BackupProblem.damaged);
      if (last) return;
      await Future<void>.delayed(Duration.zero);
    }
  } finally {
    raf.closeSync();
  }
}
