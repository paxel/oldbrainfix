import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// The platform seam for the shared folder (android/…/FolderChannel.kt):
/// picking it, its name for people, and the folder itself; the Backup
/// folder; the files of a folder or a zip to import (ADR 0036); and the directory
/// Auto Backup takes the newest Backup from (android/…/AutoBackup.kt).
/// Widget tests hand in a fake.
abstract interface class FolderPlatform {
  /// Whether a folder can be picked here.
  bool get available;

  /// Opens the system's folder picker, at the folder [start] where the
  /// platform can (a restored one, obf-1169); the folder as it is kept,
  /// or null when the user backed out.
  Future<String?> pick({String? start});

  /// The folder's own name, for the screen.
  Future<String> displayName(String folder);

  /// The [folder] kept by [pick], as the sync reads and writes it.
  SyncFolder open(String folder);

  /// The [folder] kept by [pick], as Backups go into it (ADR 0016).
  BackupFolder openBackups(String folder);

  /// Every file of the [folder] picked by [pick] and of its folders, but
  /// not of hidden ones (`.git`, `.obsidian`), for an Import.
  Future<List<FolderFile>> files(String folder);

  /// The bytes of [file], or null when it holds more than [limit] bytes;
  /// such a file is not read whole.
  Future<Uint8List?> readFile(FolderFile file, int limit);

  /// Gives up the lasting access [pick] took to the imported [folder],
  /// unless it is one of the folders the app keeps, in [keep] (the sync
  /// and the Backup folder). Never fails.
  Future<void> release(String folder, List<String> keep);

  /// Opens the system's file picker for a zip to import, such as a
  /// Google Takeout export; the zip, or null when the user backed out.
  /// No lasting access to it is taken.
  Future<String?> pickZip();

  /// The paths of the files inside the [zip] picked by [pickZip], folders
  /// separated by `/`.
  Future<List<String>> zipEntries(String zip);

  /// Copies the files of [zip] that [wanted] names by their paths aside
  /// for [readFile], each at most its limit there and one byte more, so a
  /// larger one is never copied whole; the copies stay until
  /// [dropUnzipped].
  Future<List<FolderFile>> unzip(String zip, Map<String, int> wanted);

  /// Deletes the copies [unzip] made. Never fails.
  Future<void> dropUnzipped();

  /// The app's own directory the platform's backup (Android's Auto
  /// Backup to the user's Google account, ADR 0010) takes the newest
  /// Backup from, and where one lies after a restore from there; null
  /// where there is none.
  Future<String?> autoBackupDir();

  /// Tells the platform's backup whether the user opted in; until then
  /// it takes nothing at all.
  Future<void> setAutoBackup(bool on);

  /// The app that opens the file at [path] inside the shared [folder],
  /// folders separated by `/` (#261): its name, '' when the system does
  /// not tell (always on the iPhone), or null when the folder holds no
  /// such file. Never fails.
  Future<String?> fileApp(String folder, String path);

  /// Opens the file at [path] inside the shared [folder] with the app
  /// the system has for its type; whether one took it. Never fails.
  Future<bool> openFile(String folder, String path);
}

/// One file of a folder to import: its [path] inside the folder,
/// folders separated by `/`; when it was last changed, null when the
/// platform cannot tell; its [size] in bytes, -1 when unknown; and the
/// platform's own [ref] to read it by.
class FolderFile {
  final String path;
  final DateTime? modified;
  final int size;
  final String ref;

  const FolderFile({
    required this.path,
    required this.modified,
    required this.size,
    required this.ref,
  });
}

/// The directory of [folders]'s Auto Backup as Backups go into it; null
/// where there is none.
Future<BackupFolder?> openAutoBackup(FolderPlatform folders) async =>
    switch (await folders.autoBackupDir()) {
      final dir? => LocalBackupFolder(dir),
      null => null,
    };

/// No shared folder: the default where none is handed in.
class NoFolders implements FolderPlatform {
  const NoFolders();

  @override
  bool get available => false;

  @override
  Future<String?> pick({String? start}) async => null;

  @override
  Future<String> displayName(String folder) async => folder;

  @override
  SyncFolder open(String folder) => LocalSyncFolder(folder);

  @override
  BackupFolder openBackups(String folder) => LocalBackupFolder(folder);

  @override
  Future<List<FolderFile>> files(String folder) async => const [];

  @override
  Future<Uint8List?> readFile(FolderFile file, int limit) async => null;

  @override
  Future<void> release(String folder, List<String> keep) async {}

  @override
  Future<String?> pickZip() async => null;

  @override
  Future<List<String>> zipEntries(String zip) async => const [];

  @override
  Future<List<FolderFile>> unzip(String zip, Map<String, int> wanted) async =>
      const [];

  @override
  Future<void> dropUnzipped() async {}

  @override
  Future<String?> autoBackupDir() async => null;

  @override
  Future<void> setAutoBackup(bool on) async {}

  @override
  Future<String?> fileApp(String folder, String path) async => null;

  @override
  Future<bool> openFile(String folder, String path) async => false;
}

/// Android's folder picker and the document tree it grants (Storage
/// Access Framework), in Kotlin behind the app's method channel: good for
/// shared storage, a USB stick and cloud providers alike, none of which
/// is a path an app may read.
/// The shared folder [setting] as Android's folder channel reads and
/// writes it: what the automatic sync's isolate opens (#225).
SyncFolder openSafFolder(String setting) => SafSyncFolder(setting);

/// The iPhone's ios/Runner/FolderChannel.swift answers the same calls
/// (#240): the Files app's folder picker, the folder kept as a
/// security-scoped bookmark, so iCloud Drive and other file providers
/// work; the folder as kept is the bookmark's key there, not a URI.
class AndroidFolders implements FolderPlatform {
  static const channel = MethodChannel('io.github.paxel.oldbrainfix/folder');

  const AndroidFolders();

  @override
  bool get available => true;

  @override
  Future<String?> pick({String? start}) async {
    try {
      return await channel.invokeMethod<String>('pickTree', {'start': ?start});
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<String> displayName(String folder) async {
    try {
      final name = await channel.invokeMethod<String>('name', {'tree': folder});
      if (name != null && name.isNotEmpty) return name;
    } on PlatformException {
      // Named from the URI below.
    } on MissingPluginException {
      // Named from the URI below.
    }
    // The last segment reads `primary:Sync`; the part after the colon is
    // the folder.
    final last = Uri.decodeComponent(folder.split('/').last);
    return last.contains(':') ? last.substring(last.indexOf(':') + 1) : last;
  }

  @override
  SyncFolder open(String folder) => SafSyncFolder(folder);

  @override
  BackupFolder openBackups(String folder) => SafBackupFolder(folder);

  @override
  Future<List<FolderFile>> files(String folder) async {
    final found = await _call<List<Object?>>('files', {'tree': folder}, folder);
    return [
      for (final f in found ?? const [])
        if (f case {
          'path': final String path,
          'doc': final String doc,
          'modified': final int modified,
          'size': final int size,
        })
          FolderFile(
            path: path,
            // 0 is what Android says for a time it does not know.
            modified: modified > 0
                ? DateTime.fromMillisecondsSinceEpoch(modified, isUtc: true)
                : null,
            size: size,
            ref: doc,
          ),
    ];
  }

  @override
  Future<Uint8List?> readFile(FolderFile file, int limit) =>
      _call<Uint8List>('readDoc', {'doc': file.ref, 'limit': limit}, file.path);

  @override
  Future<void> release(String folder, List<String> keep) async {
    try {
      await channel.invokeMethod<void>('release', {
        'tree': folder,
        'keep': keep,
      });
    } on PlatformException {
      // The grant stays; it gives no access beyond the folder picked.
    } on MissingPluginException {
      // No grants here.
    }
  }

  @override
  Future<String?> pickZip() async {
    try {
      return await channel.invokeMethod<String>('pickZip');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<List<String>> zipEntries(String zip) async {
    final names = await _call<List<Object?>>('zipNames', {'zip': zip}, zip);
    return [...?names?.whereType<String>()];
  }

  @override
  Future<List<FolderFile>> unzip(String zip, Map<String, int> wanted) async {
    final copied = await _call<List<Object?>>('unzip', {
      'zip': zip,
      'wanted': wanted,
    }, zip);
    return [
      for (final f in copied ?? const [])
        if (f case {
          'path': final String path,
          'doc': final String doc,
          'size': final int size,
        })
          FolderFile(path: path, modified: null, size: size, ref: doc),
    ];
  }

  @override
  Future<void> dropUnzipped() async {
    try {
      await channel.invokeMethod<void>('dropUnzipped');
    } on PlatformException {
      // The cache is the system's to clear as well.
    } on MissingPluginException {
      // Nothing was copied here.
    }
  }

  /// [method] on the folder channel; a platform error becomes a
  /// [FileSystemException] about [path].
  static Future<T?> _call<T>(
    String method,
    Map<String, Object> args,
    String path,
  ) async {
    try {
      return await channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw FileSystemException(e.message ?? method, path);
    } on MissingPluginException {
      throw FileSystemException('No folder access here', path);
    }
  }

  @override
  Future<String?> autoBackupDir() async {
    try {
      return await channel.invokeMethod<String>('autoBackupDir');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<void> setAutoBackup(bool on) async {
    try {
      await channel.invokeMethod<void>('autoBackup', {'on': on});
    } on PlatformException {
      // The agent keeps what it had; the switch is tried again at start.
    } on MissingPluginException {
      // No agent here.
    }
  }

  @override
  Future<String?> fileApp(String folder, String path) async {
    try {
      return await channel.invokeMethod<String>('fileApp', {
        'tree': folder,
        'path': path,
      });
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<bool> openFile(String folder, String path) async {
    try {
      return await channel.invokeMethod<bool>('openFile', {
            'tree': folder,
            'path': path,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

/// The Backup folder through the document tree the picker granted:
/// Backups lie in the folder itself, and each goes in from the app's
/// own file, streamed by the platform, never through the channel whole.
class SafBackupFolder implements BackupFolder {
  /// The tree URI the picker returned.
  final String tree;

  const SafBackupFolder(this.tree);

  Map<String, Object> _args([String? name]) => {
    'tree': tree,
    'root': '',
    'dir': '',
    'name': ?name,
  };

  Future<T?> _call<T>(String method, Map<String, Object> args) async {
    try {
      return await AndroidFolders.channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw FileSystemException(e.message ?? method, tree);
    } on MissingPluginException {
      throw FileSystemException('No folder access here', tree);
    }
  }

  @override
  Future<List<String>> list() async {
    final names = await _call<List<Object?>>('list', _args());
    return [
      for (final n in names ?? const [])
        if (n is String) n,
    ]..sort();
  }

  @override
  Future<void> put(String name, String path) =>
      _call<void>('put', {..._args(name), 'path': path});

  @override
  Future<void> delete(String name) => _call<void>('delete', _args(name));
}

/// The shared folder through the document tree the picker granted: every
/// call goes to the platform, which lists, reads and writes the documents
/// by name inside `oldbrainfix-sync`. A platform error becomes a
/// [FileSystemException], what a vanished drive raises elsewhere.
class SafSyncFolder implements SyncFolder {
  /// The tree URI the picker returned.
  final String tree;

  const SafSyncFolder(this.tree);

  Map<String, Object> _args(String dir, [String? name]) => {
    'tree': tree,
    'root': syncFolderRoot,
    'dir': dir,
    'name': ?name,
  };

  Future<T?> _call<T>(String method, Map<String, Object> args) async {
    try {
      return await AndroidFolders.channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw FileSystemException(e.message ?? method, tree);
    } on MissingPluginException {
      throw FileSystemException('No folder access here', tree);
    }
  }

  @override
  Future<List<String>> list(String dir) async {
    final names = await _call<List<Object?>>('list', _args(dir));
    return [
      for (final n in names ?? const [])
        if (n is String) n,
    ]..sort();
  }

  @override
  Future<Uint8List?> read(String dir, String name) =>
      _call<Uint8List>('read', _args(dir, name));

  @override
  Future<void> write(String dir, String name, List<int> bytes) => _call<void>(
    'write',
    {..._args(dir, name), 'bytes': Uint8List.fromList(bytes)},
  );

  @override
  Future<void> delete(String dir, String name) =>
      _call<void>('delete', _args(dir, name));

  @override
  Future<void> ensure(String dir) => _call<void>('ensure', _args(dir));
}

/// Hands the app's [FolderPlatform] down to the Sync page.
class FolderScope extends InheritedWidget {
  final FolderPlatform folders;

  const FolderScope({super.key, required this.folders, required super.child});

  /// The app's [FolderPlatform]; read once, so it does not listen.
  static FolderPlatform of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<FolderScope>()?.folders ??
      const NoFolders();

  @override
  bool updateShouldNotify(FolderScope oldWidget) =>
      folders != oldWidget.folders;
}
