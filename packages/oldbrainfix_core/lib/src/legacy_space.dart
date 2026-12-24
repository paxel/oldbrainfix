import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'backup.dart';
import 'legacy.dart';
import 'packs.dart';
import 'profiles.dart';
import 'routines.dart' show ownSoundKind;
import 'schedule.dart';
import 'signing.dart';
import 'store.dart';

/// Legacy spaces (obf-1202, ADR 0066): a Legacy copy opened with its
/// Legacy Sheet becomes a space of its own on the contact's Device, the
/// owner's Backup restored into a store beside the contact's own, with
/// full rights and every lock open.
///
/// A space is a store of its own under `legacy-open/` beside the
/// database, read and written here alone ([Store.isLegacySpace]): it
/// syncs and pairs with nobody, sends nothing in its owner's name, makes
/// no Backups, and its Routines and Reminders do not ring. It stays apart
/// from the contact's own Areas until one of its Areas is taken over
/// ([takeOverArea]), and is gone once closed ([closeLegacySpace]).

/// The file name of a space's database in its directory.
const legacySpaceDatabase = 'space.db';

/// The local setting of the contact's store that lists a space, before
/// its id.
const _openPrefix = 'legacyOpen:';

/// Where the spaces lie beside the database in [appDir], made when
/// missing.
String legacySpacesIn(String appDir) {
  final dir = '$appDir/legacy-open';
  Directory(dir).createSync(recursive: true);
  return dir;
}

/// A Legacy copy opened into a space of its own.
class LegacySpace {
  /// Its directory's name under `legacy-open/`: one per copy, the same
  /// for the same copy opened again.
  final String id;

  /// The Profile id of the person whose Backup it is.
  final String owner;

  /// Their name, as their own Profile in the Backup had it: the space
  /// shows as "Legacy of" and it.
  final String name;

  /// When the Backup in it was made.
  final DateTime created;

  /// When it was opened here.
  final DateTime opened;

  /// Where its database lies ([openLegacySpaceStore]).
  final String path;

  const LegacySpace({
    required this.id,
    required this.owner,
    required this.name,
    required this.created,
    required this.opened,
    required this.path,
  });
}

/// The id of the space of [owner]'s copy made [created].
String _spaceId(String owner, DateTime created) => sha256
    .convert(utf8.encode('$owner\n${created.toUtc().toIso8601String()}'))
    .toString()
    .substring(0, 16);

/// The space [id] opened here, when its database is in [dir].
LegacySpace? legacySpace(Store store, String id, String dir) {
  final raw = store.localSetting('$_openPrefix$id');
  if (raw == null) return null;
  try {
    if (jsonDecode(raw) case {
      'created': final String created,
      'name': final String name,
      'opened': final String opened,
      'owner': final String owner,
    }) {
      final made = DateTime.tryParse(created);
      final at = DateTime.tryParse(opened);
      final path = '$dir/$id/$legacySpaceDatabase';
      if (made == null || at == null || !File(path).existsSync()) return null;
      return LegacySpace(
        id: id,
        owner: owner,
        name: name,
        created: made.toUtc(),
        opened: at.toUtc(),
        path: path,
      );
    }
  } on FormatException {
    return null;
  }
  return null;
}

/// Every space opened here whose database is in [dir], by id.
List<LegacySpace> legacySpaces(Store store, String dir) => [
  for (final (key, _) in store.localSettingsWithPrefix(_openPrefix))
    ?legacySpace(store, key.substring(_openPrefix.length), dir),
];

/// Opens the copy [held] with the Legacy Sheet's [sheetCode], as typed
/// or scanned, into a space of its own in [dir] ([legacySpacesIn]): the
/// Backup in it restored by its content key ([restoreBackupContent])
/// into a new store under a new key of its own from [newKey], marked as
/// a Legacy space before it is put in place. The refusals of
/// [openLegacy]; nothing is left in [dir] then. The same copy opened
/// again is the space opened before, as it is now.
Future<LegacySpace> openLegacySpace(
  Store store,
  HeldLegacy held,
  String sheetCode,
  String dir, {
  SigningKey Function() newKey = SigningKey.generate,
}) async {
  final id = _spaceId(held.owner, held.created);
  final backup = '$dir/$id.$backupExtension';
  final opened = await openLegacy(store, held, sheetCode, backup);
  try {
    if (legacySpace(store, id, dir) case final open?) return open;
    final building = Directory('$dir/$id.part');
    if (building.existsSync()) building.deleteSync(recursive: true);
    building.createSync(recursive: true);
    var name = '';
    try {
      final space = Store.open(
        '${building.path}/$legacySpaceDatabase',
        clock: store.clock,
        newKey: newKey,
      );
      try {
        await restoreBackupContent(space, backup, opened.contentKey);
        name = space.ownProfile?.name ?? '';
        space.setLocalSetting(
          Store.legacySpaceKey,
          jsonEncode({
            'created': held.created.toUtc().toIso8601String(),
            'owner': held.owner,
          }),
        );
      } finally {
        space.close();
      }
      // A space whose listing was lost goes, as it was never opened.
      final target = Directory('$dir/$id');
      if (target.existsSync()) target.deleteSync(recursive: true);
      building.renameSync(target.path);
    } on Object {
      if (building.existsSync()) building.deleteSync(recursive: true);
      rethrow;
    }
    final at = store.clock().toUtc();
    store.setLocalSetting(
      '$_openPrefix$id',
      jsonEncode({
        'created': held.created.toUtc().toIso8601String(),
        'name': name,
        'opened': at.toIso8601String(),
        'owner': held.owner,
      }),
    );
    return LegacySpace(
      id: id,
      owner: held.owner,
      name: name,
      created: held.created.toUtc(),
      opened: at,
      path: '$dir/$id/$legacySpaceDatabase',
    );
  } finally {
    final file = File(backup);
    if (file.existsSync()) file.deleteSync();
  }
}

/// The store of [space], to browse and change as any store; the app
/// starts no sync, pairing or alarms from it, and the core refuses them
/// ([Store.isLegacySpace]). A [StateError] for a database that is no
/// Legacy space.
Store openLegacySpaceStore(
  LegacySpace space, {
  DateTime Function() clock = DateTime.now,
}) {
  final store = Store.open(space.path, clock: clock);
  if (!store.isLegacySpace) {
    store.close();
    throw StateError('${space.path} is no Legacy space');
  }
  return store;
}

/// Closes [space] for good: its files are deleted and it is listed no
/// more. Its store must be closed first. The copy it was opened from
/// stays held, and opens again with the Sheet.
void closeLegacySpace(Store store, LegacySpace space) {
  final dir = File(space.path).parent;
  if (dir.existsSync()) dir.deleteSync(recursive: true);
  store.removeLocalSetting('$_openPrefix${space.id}');
}

/// Takes the Area [areaId] of the Legacy space [space] over into [own],
/// the contact's own store, as a new Area of its name, as a Pack is
/// added and claimed ([PackImport.addPack]): its Notes and its Topics'
/// Notes ([PackExport.packOfArea]) as new Notes of [own], Logins with
/// their passwords and one-time codes, with their photos, recordings and
/// attached files, which are copied over first, each checked against its
/// hash. Its Routines, Reminders and Frogs stay in the space: they are
/// the owner's days, and would ring in [own]. A birthday Routine comes
/// with its Note, its mark and its sound of one's own (obf-1390, ADR
/// 0076): the birthday is the Person's, not the owner's day.
/// [wallClock], [suffix] and [noArea] as for [PackImport.addPack]. The
/// space stays as it was.
PackAdded takeOverArea(
  Store own,
  Store space,
  String areaId, {
  required WallClock wallClock,
  required String suffix,
  required String noArea,
}) {
  if (!space.isLegacySpace || own.isLegacySpace) {
    throw ArgumentError('an Area is taken over from a Legacy space');
  }
  final pack = space.packOfArea(areaId);
  final ticks = pack.allKeys()
    ..removeAll({
      for (final (i, note) in pack.notes.indexed) ...[
        for (final (j, routine) in note.routines.indexed)
          if (routine.birthday == null) PackItemKeys.routine(i, j),
        PackItemKeys.frog(i),
      ],
    });
  for (final note in pack.picked(ticks).notes) {
    for (final (kind, files) in [
      ('photo', note.photos),
      ('audio', note.recordings),
      ('file', note.attachments),
    ]) {
      for (final file in files) {
        if (!file.hasFile) continue;
        final bytes = space.blob(kind, file.hash);
        if (bytes == null || !own.putBlob(kind, file.hash, bytes)) {
          throw StateError('$kind/${file.hash} is not in the space');
        }
      }
    }
    for (final routine in note.routines) {
      final sound = routine.ring?.own;
      if (sound == null) continue;
      final bytes = space.blob(ownSoundKind, sound.hash);
      if (bytes == null || !own.putBlob(ownSoundKind, sound.hash, bytes)) {
        throw StateError('$ownSoundKind/${sound.hash} is not in the space');
      }
    }
  }
  return own.addPack(
    OpenedPack(pack: pack),
    ticks,
    claim: true,
    wallClock: wallClock,
    suffix: suffix,
    noArea: noArea,
  );
}
