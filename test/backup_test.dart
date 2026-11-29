import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/announcements.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/app_lock.dart';
import 'package:oldbrainfix/src/backup_notes_screen.dart';
import 'package:oldbrainfix/src/backup_screen.dart';
import 'package:oldbrainfix/src/bundle_platform.dart';
import 'package:oldbrainfix/src/folder_platform.dart';
import 'package:oldbrainfix/src/pairing_platform.dart';
import 'package:oldbrainfix/src/photo_platform.dart';
import 'package:oldbrainfix/src/restore_screen.dart';
import 'package:oldbrainfix/src/speech_offer_screen.dart';
import 'package:oldbrainfix/src/speech_platform.dart';
import 'package:oldbrainfix/src/spotlight.dart';
import 'package:oldbrainfix/src/voice_platform.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'announced.dart';
import 'bundle_test.dart' show FakeBundles;
import 'fake_photos.dart';
import 'fake_profile.dart';
import 'fake_speech.dart';

/// A stand-in for Argon2id, quick in a widget test: the real one is the
/// core's to test.
Future<Uint8List> quickKey(
  String passphrase,
  BackupKdf kdf,
  List<int> salt,
) async {
  final seed = utf8
      .encode(passphrase.trim())
      .fold(7, (a, b) => (a * 31 + b) & 0xffffff);
  return Uint8List.fromList([
    for (var i = 0; i < 32; i++)
      (seed >> (i % 3 * 8)) + salt[i % salt.length] + i & 0xff,
  ]);
}

/// Backups go into a directory the test made; the picker answers it.
/// With [auto], Auto Backup takes the newest from there.
class DirFolders implements FolderPlatform {
  final String path;
  final String? auto;
  var picked = 0;

  /// What the agent was told last, if anything.
  bool? optedIn;

  DirFolders(this.path, {this.auto});

  @override
  bool get available => true;

  @override
  Future<String?> pick({String? start}) async {
    picked++;
    return path;
  }

  @override
  Future<String> displayName(String folder) async => 'Backups';

  @override
  SyncFolder open(String folder) => LocalSyncFolder(folder);

  @override
  BackupFolder openBackups(String folder) => LocalBackupFolder(folder);

  @override
  Future<List<FolderFile>> files(String folder) async => [
    for (final file in Directory(folder).listSync(recursive: true))
      if (file is File)
        FolderFile(
          path: file.path.substring(folder.length + 1),
          modified: file.lastModifiedSync().toUtc(),
          size: file.lengthSync(),
          ref: file.path,
        ),
  ];

  @override
  Future<Uint8List?> readFile(FolderFile file, int limit) async {
    final bytes = File(file.ref).readAsBytesSync();
    return bytes.length > limit ? null : bytes;
  }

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
  Future<String?> autoBackupDir() async => auto;

  @override
  Future<void> setAutoBackup(bool on) async => optedIn = on;

  @override
  Future<String?> fileApp(String folder, String path) async => null;

  @override
  Future<bool> openFile(String folder, String path) async => false;
}

/// The picker answers each pick with the next of [answers], and notes
/// where it was asked to start.
class StartFolders extends DirFolders {
  final List<String?> answers;
  final starts = <String?>[];

  StartFolders(super.path, this.answers);

  @override
  Future<String?> pick({String? start}) async {
    starts.add(start);
    return answers.isEmpty ? null : answers.removeAt(0);
  }
}

/// Reads the QR the test says is in the photo.
class FakePairing implements PairingPlatform {
  String? code;

  @override
  Future<String?> readQr(Uint8List photo) async => code;

  @override
  Future<String> deviceName() async => 'Pixel';
}

void main() {
  final now = DateTime.utc(2026, 10, 24, 9);
  late Directory dir;
  late FakeBundles bundles;
  late Announcements announcements;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('backup_widget_');
    bundles = FakeBundles(dir);
    announcements = Announcements();
  });
  tearDown(() {
    announcements.dispose();
    dir.deleteSync(recursive: true);
  });

  /// A Backup of a Device with a Note in an Area, and its recovery key;
  /// [settings] sets that Device's settings first.
  Future<(String, String)> backup({void Function(Store old)? settings}) async {
    final old = Store.inMemory(clock: () => now)
      ..applyProfileDefaults(name: 'Pixel')
      ..renameOwnProfile('Ada')
      ..playbackSpeed = 1.5;
    addTearDown(old.close);
    settings?.call(old);
    final area = Places(old).addArea('Doctor');
    Notes(old).capture('Pills at eight', place: area.id);
    final code = await setUpBackups(old, 'correct horse', derive: quickKey);
    final path = '${dir.path}/old.$backupExtension';
    await writeBackup(old, path);
    return (path, code);
  }

  /// A copy of [path], as the platform hands over what was picked.
  String copy(String path) {
    final to = '${dir.path}/picked-${DateTime.now().microsecondsSinceEpoch}';
    File(path).copySync(to);
    return to;
  }

  Future<void> page(
    WidgetTester tester,
    Widget home, {
    FolderPlatform folders = const NoFolders(),
    PhotoPlatform? photos,
    PairingPlatform? pairing,
    AppLock? lock,
  }) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => AnnouncementsScope(
          announcements: announcements,
          child: PhotoScope(
            photos: photos ?? FakePhotos(),
            bytes: (_) => null,
            child: PairingScope(
              pairing: pairing ?? FakePairing(),
              child: FolderScope(
                folders: folders,
                child: BundleScope(
                  bundles: bundles,
                  child: lock == null
                      ? child ?? const SizedBox.shrink()
                      : LockScope(
                          lock: lock,
                          child: child ?? const SizedBox.shrink(),
                        ),
                ),
              ),
            ),
          ),
        ),
        home: home,
      ),
    );
    await tester.pumpAndSettle();
  }

  group('the Backups page', () {
    testWidgets('sets Backups up with a passphrase typed twice and offers '
        'the Recovery Sheet at once', (tester) async {
      final store = Store.inMemory(clock: () => now)
        ..applyProfileDefaults(name: 'Pixel')
        ..renameOwnProfile('Ada');
      addTearDown(store.close);
      await page(tester, BackupScreen(store: store, derive: quickKey));
      expect(
        find.text(
          'Set up already on another of your Devices? Sync with it, and this '
          'Device takes the same passphrase and recovery key.',
        ),
        findsOneWidget,
      );

      await tester.enterText(find.byKey(const ValueKey('passphrase')), 'short');
      await tester.tap(find.byKey(const ValueKey('set-up')));
      await tester.pumpAndSettle();
      expect(find.text('At least 8 characters, please.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('passphrase')),
        'correct horse',
      );
      await tester.enterText(
        find.byKey(const ValueKey('passphrase-again')),
        'correct hose',
      );
      await tester.tap(find.byKey(const ValueKey('set-up')));
      await tester.pumpAndSettle();
      expect(find.text('The two do not match.'), findsOneWidget);
      expect(store.backupsSetUp, isFalse);

      await tester.enterText(
        find.byKey(const ValueKey('passphrase-again')),
        'correct horse',
      );
      await tester.tap(find.byKey(const ValueKey('set-up')));
      await tester.pumpAndSettle();
      expect(store.backupsSetUp, isTrue);
      expect(find.text('Recovery Sheet'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('sheet-print')));
      await tester.pumpAndSettle();
      final sheet = File(bundles.printed.single).readAsStringSync();
      expect(sheet, startsWith('%PDF-1.4'));
      final groups = store.recoveryCode!.split('-');
      expect(sheet, contains('(${groups.take(7).join('-')}) Tj'));
      expect(sheet, contains('Profile: Ada'));

      await tester.tap(find.byKey(const ValueKey('sheet-share')));
      await tester.pumpAndSettle();
      expect(bundles.types.single, 'application/pdf');
      expect(bundles.shared.single, endsWith(recoverySheetName));
    });

    testWidgets('a chosen folder gets a Backup at once, then weekly', (
      tester,
    ) async {
      final store = Store.inMemory(clock: () => now);
      addTearDown(store.close);
      await setUpBackups(store, 'correct horse', derive: quickKey);
      final folder = Directory('${dir.path}/backups')..createSync();
      await page(
        tester,
        BackupScreen(store: store, derive: quickKey),
        folders: DirFolders(folder.path),
      );
      expect(find.textContaining('No folder chosen yet'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('backup-folder')));
      await tester.pumpAndSettle();
      expect(store.backupFolder, folder.path);
      expect(find.text('Backups go into Backups.'), findsOneWidget);
      // Shown below as the last Backup: no announcement.
      expect(announcements.visible, isNull);
      final written = folder.listSync().whereType<File>().single;
      expect(written.path, endsWith('.$backupExtension'));
      expect(readBackupHeader(written.path)?.created, now);
      expect(find.textContaining('Last Backup:'), findsOneWidget);
      expect(store.backupsScheduled, isTrue);

      await tester.tap(find.byKey(const ValueKey('backup-weekly')));
      await tester.pumpAndSettle();
      expect(store.backupsWeekly, isFalse);

      // A folder gone: the failure shows.
      folder.deleteSync(recursive: true);
      announcements.dismiss();
      await tester.tap(find.byKey(const ValueKey('backup-now')));
      await tester.pumpAndSettle();
      expect(find.textContaining('could not be written'), findsWidgets);
      await expectFailureAnnounced(
        tester,
        announcements,
        'The Backup was not written.',
        title: 'Backup not written',
        cause: 'The Backup could not be written into its folder.',
        fix:
            'Check that the folder is still there, or choose it again, then '
            'back up again.',
      );
    });

    testWidgets('keeps the newest Backup for Google only once opted in', (
      tester,
    ) async {
      final store = Store.inMemory(clock: () => now);
      addTearDown(store.close);
      await setUpBackups(store, 'correct horse', derive: quickKey);
      final folder = Directory('${dir.path}/backups')..createSync();
      final auto = Directory('${dir.path}/google-backup')..createSync();
      final folders = DirFolders(folder.path, auto: auto.path);
      await page(
        tester,
        BackupScreen(store: store, derive: quickKey),
        folders: folders,
      );
      expect(find.text('Google backup'), findsOneWidget);
      expect(store.autoBackupOn, isFalse);
      expect(auto.listSync(), isEmpty);
      expect(find.byKey(const ValueKey('backup-now')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('backup-auto')));
      await tester.pumpAndSettle();
      expect(store.autoBackupOn, isTrue);
      expect(folders.optedIn, isTrue);
      expect(announcements.visible, isNull);
      final kept = auto.listSync().whereType<File>().single;
      expect(readBackupHeader(kept.path)?.created, now);
      // No folder needed: nothing went there, and the weekly one is on.
      expect(folder.listSync(), isEmpty);
      expect(store.backupsScheduled, isTrue);
      expect(find.byKey(const ValueKey('backup-now')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('backup-auto')));
      await tester.pumpAndSettle();
      expect(store.autoBackupOn, isFalse);
      expect(folders.optedIn, isFalse);
      expect(auto.listSync(), isEmpty);
      expect(store.backupsScheduled, isFalse);
    });

    testWidgets('offers no Google backup where the platform has none', (
      tester,
    ) async {
      final store = Store.inMemory(clock: () => now);
      addTearDown(store.close);
      await setUpBackups(store, 'correct horse', derive: quickKey);
      await page(
        tester,
        BackupScreen(store: store, derive: quickKey),
        folders: DirFolders(dir.path),
      );
      expect(find.text('Google backup'), findsNothing);
    });
  });

  group('one backup key per Profile', () {
    testWidgets('a Device paired as one\'s own shows the Backups set up '
        'elsewhere, with the same Recovery Sheet', (tester) async {
      final phone = Store.inMemory(clock: () => now)
        ..applyProfileDefaults(name: 'Pixel')
        ..renameOwnProfile('Ada');
      final desk = Store.inMemory(clock: () => now)
        ..applyProfileDefaults(name: 'Desk');
      addTearDown(phone.close);
      addTearDown(desk.close);
      void meet() {
        final done = answerSync(
          desk,
          syncRequest(phone, desk.versionVector(), name: 'Pixel'),
          name: 'Desk',
        )!;
        applyAnswer(phone, done.answer);
      }

      meet();
      final code = await setUpBackups(phone, 'correct horse', derive: quickKey);
      meet();
      expect(desk.recoveryCode, code);

      await page(tester, BackupScreen(store: desk, derive: quickKey));
      expect(find.byKey(const ValueKey('passphrase')), findsNothing);
      expect(find.text('Recovery Sheet'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sheet-print')));
      await tester.pumpAndSettle();
      final sheet = File(bundles.printed.single).readAsStringSync();
      final groups = code.split('-');
      expect(sheet, contains('(${groups.take(7).join('-')}) Tj'));
      expect(sheet, contains('Profile: Ada'));
    });
  });

  group('restoring', () {
    testWidgets('a wrong passphrase opens nothing, the right one restores', (
      tester,
    ) async {
      final (path, _) = await backup();
      final store = Store.inMemory(clock: () => now);
      addTearDown(store.close);
      RestoreResult? popped;
      await page(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              popped = await Navigator.of(context).push<RestoreResult>(
                MaterialPageRoute(
                  builder: (_) => RestoreScreen(store: store, derive: quickKey),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // A file that is no Backup.
      bundles.picks = copy('${Directory.current.path}/pubspec.yaml');
      await tester.tap(find.byKey(const ValueKey('restore-pick')));
      await tester.pumpAndSettle();
      await expectFailureAnnounced(
        tester,
        announcements,
        'The Backup was not restored.',
        title: 'Backup not restored',
        cause: 'This file is not a Backup of Old Brain Fix.',
        fix: 'Pick the Backup file again.',
      );
      expect(find.byKey(const ValueKey('restore')), findsNothing);

      // A Backup of a later format.
      final later = '${dir.path}/later.$backupExtension';
      File(later).writeAsStringSync('{"format":2,"type":"$backupType"}\n');
      bundles.picks = copy(later);
      await tester.tap(find.byKey(const ValueKey('restore-pick')));
      await tester.pumpAndSettle();
      await expectFailureAnnounced(
        tester,
        announcements,
        'The Backup was not restored.',
        title: 'Backup not restored',
        cause: 'This Backup was made by a newer Old Brain Fix.',
        fix: 'Update Old Brain Fix on this Device, then open it again.',
      );
      expect(find.byKey(const ValueKey('restore')), findsNothing);

      bundles.picks = copy(path);
      await tester.tap(find.byKey(const ValueKey('restore-pick')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Backup of October 24, 2026'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('restore-passphrase')),
        'wrong horse',
      );
      await tester.tap(find.byKey(const ValueKey('restore')));
      await tester.pumpAndSettle();
      await expectFailureAnnounced(
        tester,
        announcements,
        'The Backup was not restored.',
        cause: 'This passphrase or recovery key does not open the Backup.',
        fix:
            'Type the passphrase again, or use the recovery key on the '
            'Recovery Sheet.',
      );
      expect(store.currentSeq(), 0);

      await tester.enterText(
        find.byKey(const ValueKey('restore-passphrase')),
        'correct horse',
      );
      await tester.tap(find.byKey(const ValueKey('restore')));
      await tester.pumpAndSettle();
      expect(popped?.entries, greaterThan(0));
      expect(Notes(store).all().single.text, 'Pills at eight');
      // The Profile came back with it.
      expect(store.ownProfile?.name, 'Ada');
    });

    /// Restores [path] on a [RestoreScreen] picking with [folders], up to
    /// the step after it; returns the store and what was popped.
    Future<(Store, RestoreResult? Function())> restoreWith(
      WidgetTester tester,
      String path,
      FolderPlatform folders,
    ) async {
      final store = Store.inMemory(clock: () => now);
      addTearDown(store.close);
      RestoreResult? popped;
      await page(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              popped = await Navigator.of(context).push<RestoreResult>(
                MaterialPageRoute(
                  builder: (_) => RestoreScreen(
                    store: store,
                    folders: folders,
                    derive: quickKey,
                  ),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      bundles.picks = copy(path);
      await tester.tap(find.byKey(const ValueKey('restore-pick')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('restore-passphrase')),
        'correct horse',
      );
      await tester.tap(find.byKey(const ValueKey('restore')));
      await tester.pumpAndSettle();
      return (store, () => popped);
    }

    void folders(Store old) {
      old
        ..chooseSyncFolder('content://tree/sync')
        ..backupFolder = 'content://tree/backups'
        ..setPin('1234', iterations: 1)
        ..appLockOn = true;
    }

    testWidgets('a Backup file that brought the folders back asks for them '
        'again, the picker at each one; one backed out of is forgotten '
        '(obf-1169)', (tester) async {
      final (path, _) = await backup(settings: folders);
      final picker = StartFolders(dir.path, ['content://tree/sync', null]);
      final (store, popped) = await restoreWith(tester, path, picker);

      expect(find.text('Choose the folders again'), findsOneWidget);
      expect(popped(), isNull);
      // The rest came back already, the locks among it.
      expect(store.appLockOn, isTrue);
      expect(store.checkPin('1234'), isTrue);
      await tester.tap(find.byKey(const ValueKey('restore-folders-choose')));
      await tester.pumpAndSettle();
      expect(picker.starts, ['content://tree/sync', 'content://tree/backups']);
      expect(store.syncFolder, 'content://tree/sync');
      expect(store.backupFolder, isNull);
      expect(popped()?.complete, isTrue);
      await expectDoneAnnounced(
        tester,
        announcements,
        'Backup restored.',
        'The App Lock and the Area Locks came back with their PIN. The '
            'folders came back.',
      );
    });

    testWidgets('one folder for both is asked for once, and Later forgets '
        'the folders', (tester) async {
      final (path, _) = await backup(
        settings: (old) {
          folders(old);
          old.backupFolder = 'content://tree/sync';
        },
      );
      final picker = StartFolders(dir.path, ['content://tree/other']);
      var (store, popped) = await restoreWith(tester, path, picker);
      await tester.tap(find.byKey(const ValueKey('restore-folders-choose')));
      await tester.pumpAndSettle();
      expect(picker.starts, ['content://tree/sync']);
      expect(store.syncFolder, 'content://tree/other');
      expect(store.backupFolder, 'content://tree/other');
      expect(popped(), isNotNull);
      await expectDoneAnnounced(
        tester,
        announcements,
        'Backup restored.',
        'The folders came back.',
      );

      await tester.pumpWidget(const SizedBox());
      (store, popped) = await restoreWith(tester, path, picker);
      await tester.tap(find.byKey(const ValueKey('restore-folders-later')));
      await tester.pumpAndSettle();
      // Forgotten, the folders are not said to be back.
      expect(announcements.visible, 'Backup restored.');
      await tapVisible(tester, announcements);
      expect(find.textContaining('with the settings'), findsOneWidget);
      expect(find.textContaining('The folders came back.'), findsNothing);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(picker.starts, hasLength(1));
      expect(store.syncFolder, isNull);
      expect(store.backupFolder, isNull);
      expect(popped()?.complete, isTrue);
    });

    testWidgets('on first start, before the Starter Set, with the recovery '
        'key scanned from the sheet', (tester) async {
      final (path, code) = await backup();
      final store = Store.inMemory(clock: () => now);
      addTearDown(store.close);
      bundles.picks = copy(path);
      final pairing = FakePairing()..code = 'not a key';
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        OldBrainFixApp(
          store: store,
          announcements: announcements,
          bundles: bundles,
          photos: FakePhotos(nextPhoto: onePixelPng),
          pairing: pairing,
          profile: FakeProfilePlatform(name: 'Pixel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Welcome to Old Brain Fix'), findsOneWidget);
      Playback? playback() =>
          VoiceScope.playbackOf(tester.element(find.byType(Navigator).first));
      expect(playback()?.speed.value, 1);
      await tester.tap(find.byKey(const ValueKey('restore-offer')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('restore-pick')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('restore-scan')));
      await tester.pumpAndSettle();
      await expectFailureAnnounced(
        tester,
        announcements,
        'The photo could not be read.',
        title: 'No code found',
        cause: 'No recovery key was found in the photo.',
        fix: 'Try again a little closer, or type the key.',
      );

      // What is no key is said under the field; nothing is tried.
      const invalid =
          'That is not a recovery key. Check it against the Recovery Sheet.';
      await tester.enterText(
        find.byKey(const ValueKey('restore-code')),
        'nonsense',
      );
      await tester.tap(find.byKey(const ValueKey('restore')));
      await tester.pumpAndSettle();
      expect(find.text(invalid), findsOneWidget);
      expect(announcements.visible, isNull);
      expect(store.currentSeq(), 0);

      pairing.code = code;
      await tester.tap(find.byKey(const ValueKey('restore-scan')));
      await tester.pumpAndSettle();
      expect(find.text(invalid), findsNothing, reason: 'the scan took it');
      await tester.tap(find.byKey(const ValueKey('restore')));
      await tester.pumpAndSettle();

      // That it was restored; how much and what to set again behind the
      // tap.
      await expectDoneAnnounced(
        tester,
        announcements,
        'Backup restored.',
        'Set the App Lock, the Area Locks and the alarm sound again',
      );
      expect(find.text('Welcome to Old Brain Fix'), findsNothing);
      expect(find.text('Pick your Areas'), findsNothing);
      expect(store.starterSetOffered, isTrue);
      expect(Places(store).areas().single.name, 'Doctor');
      expect(store.recoveryCode, code);
      // The Profile came with it; the phone's name does not replace it.
      expect(store.ownProfile?.name, 'Ada');
      // The playback speed came with it, for every play button.
      expect(store.playbackSpeed, 1.5);
      expect(playback()?.speed.value, 1.5);
    });

    testWidgets('a Backup that came back from Google is opened at once on '
        'first start, and kept until it is restored', (tester) async {
      final (path, code) = await backup();
      final store = Store.inMemory(clock: () => now);
      addTearDown(store.close);
      final auto = Directory('${dir.path}/google-backup')..createSync();
      final found =
          '${auto.path}/oldbrainfix-20261024-090000-abcdef01.'
          '$backupExtension';
      File(path).copySync(found);
      final folders = DirFolders(dir.path, auto: auto.path);
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        OldBrainFixApp(
          store: store,
          announcements: announcements,
          bundles: bundles,
          folders: folders,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('A Backup came back'), findsOneWidget);
      expect(find.textContaining('Backup of October 24, 2026'), findsOneWidget);
      expect(find.byKey(const ValueKey('restore-passphrase')), findsOneWidget);
      expect(find.byKey(const ValueKey('restore-code')), findsOneWidget);
      // The opt-in stays off on the new phone: its agent is told so.
      expect(folders.optedIn, isFalse);

      // Not now: back to the first screen, the file kept.
      await tester.tap(find.byKey(const ValueKey('restore-skip')));
      await tester.pumpAndSettle();
      expect(find.text('Welcome to Old Brain Fix'), findsOneWidget);
      expect(File(found).existsSync(), isTrue);

      await tester.tap(find.byKey(const ValueKey('restore-offer')));
      await tester.pumpAndSettle();
      expect(find.text('A Backup came back'), findsOneWidget);
      // Another Device's key: no Argon2id here, the app's runs in an
      // isolate.
      await tester.enterText(
        find.byKey(const ValueKey('restore-code')),
        encodeRecoveryCode(Uint8List(backupKeyBytes)),
      );
      await tester.tap(find.byKey(const ValueKey('restore')));
      await tester.pumpAndSettle();
      expect(announcements.visible, 'The Backup was not restored.');
      expect(File(found).existsSync(), isTrue);

      announcements.dismiss();
      await tester.enterText(find.byKey(const ValueKey('restore-code')), code);
      await tester.tap(find.byKey(const ValueKey('restore')));
      await tester.pumpAndSettle();
      expect(announcements.visible, 'Backup restored.');
      expect(Places(store).areas().single.name, 'Doctor');
      expect(File(found).existsSync(), isFalse);
      expect(store.autoBackupOn, isFalse);
    });

    group("the Device's settings (obf-1098)", () {
      /// Restores a Backup of a Device with [settings] on a first start
      /// with [speech]; the restore announcement is closed.
      Future<Store> restore(
        WidgetTester tester, {
        required void Function(Store old) settings,
        required FakeSpeech speech,
      }) async {
        final (path, code) = await backup(settings: settings);
        final store = Store.inMemory(clock: () => now);
        addTearDown(store.close);
        // The tips switch is there before, as the Spotlights make it.
        expect(TipsSwitch.of(store).value, isTrue);
        bundles.picks = copy(path);
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          OldBrainFixApp(
            store: store,
            announcements: announcements,
            bundles: bundles,
            speech: speech,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('restore-offer')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('restore-pick')));
        await tester.pumpAndSettle();
        // The recovery key: no Argon2id here, the app's runs in an
        // isolate.
        await tester.enterText(
          find.byKey(const ValueKey('restore-code')),
          code,
        );
        await tester.tap(find.byKey(const ValueKey('restore')));
        await tester.pumpAndSettle();
        expect(announcements.visible, 'Backup restored.');
        announcements.dismiss();
        await tester.pumpAndSettle();
        return store;
      }

      testWidgets('come back at once, and one tap downloads the speech model '
          'the Backup names', (tester) async {
        final speech = FakeSpeech();
        final store = await restore(
          tester,
          settings: (old) => old
            ..themeChoice = ThemeChoice.dark
            ..setLocalSetting('tipsOff', 'true')
            ..speechModelChoice = (
              name: 'small',
              source: SpeechModelSource.download,
            ),
          speech: speech,
        );
        // The look and the tips show them without a restart.
        expect(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
          ThemeMode.dark,
        );
        expect(TipsSwitch.of(store).value, isFalse);

        // The offer names the small model, as the Backup's Device used.
        expect(find.byType(SpeechOfferScreen), findsOneWidget);
        expect(find.textContaining('Small, 488 MB'), findsOneWidget);
        await tester.tap(find.text('Download (488 MB)'));
        await tester.pump();
        await tester.pump();
        expect(speech.downloads, [WhisperModel.small.url]);
        expect(find.byType(SpeechOfferScreen), findsNothing);
        // Kept until it is in use, then dropped and noted as downloaded.
        expect(store.speechModelOffer?.name, 'small');
        speech.bring(WhisperModel.small.sha256);
        await tester.pumpAndSettle();
        expect(store.speechModelOffer, isNull);
        expect(store.speechModelChoice, (
          name: 'small',
          source: SpeechModelSource.download,
        ));
      });

      testWidgets('a model taken from a file asks for the file again; Not now '
          'drops the offer', (tester) async {
        final speech = FakeSpeech();
        final store = await restore(
          tester,
          settings: (old) => old.speechModelChoice = (
            name: 'base',
            source: SpeechModelSource.file,
          ),
          speech: speech,
        );
        expect(find.byType(SpeechOfferScreen), findsOneWidget);
        expect(find.textContaining('pick that file again'), findsOneWidget);
        expect(find.byKey(const ValueKey('speech-offer-pick')), findsOneWidget);
        expect(find.text('Download (148 MB)'), findsNothing);

        await tester.tap(find.text('Not now'));
        await tester.pumpAndSettle();
        expect(find.byType(SpeechOfferScreen), findsNothing);
        expect(store.speechModelOffer, isNull);
        expect(speech.picks, 0);
      });

      testWidgets('Pick the file again takes the model from a file', (
        tester,
      ) async {
        final speech = FakeSpeech();
        final store = await restore(
          tester,
          settings: (old) => old.speechModelChoice = (
            name: 'base',
            source: SpeechModelSource.file,
          ),
          speech: speech,
        );
        await tester.tap(find.byKey(const ValueKey('speech-offer-pick')));
        await tester.pump();
        await tester.pump();
        expect(speech.picks, 1);
        speech.bring(WhisperModel.base.sha256);
        await tester.pumpAndSettle();
        expect(store.speechModelOffer, isNull);
        expect(store.speechModelChoice, (
          name: 'base',
          source: SpeechModelSource.file,
        ));
      });

      testWidgets('another model in use here: the one the Backup names is '
          'offered to take its place', (tester) async {
        final speech = FakeSpeech(installed: WhisperModel.base.sha256);
        final store = await restore(
          tester,
          settings: (old) => old.speechModelChoice = (
            name: 'small',
            source: SpeechModelSource.download,
          ),
          speech: speech,
        );
        expect(find.byType(SpeechOfferScreen), findsOneWidget);
        await tester.tap(find.text('Download (488 MB)'));
        await tester.pump();
        await tester.pump();
        expect(speech.downloads, [WhisperModel.small.url]);
        speech.bring(WhisperModel.small.sha256);
        await tester.pumpAndSettle();
        expect(store.speechModelOffer, isNull);
        expect(store.speechModelChoice?.name, 'small');
      });

      testWidgets('the model in use here already is not offered', (
        tester,
      ) async {
        final speech = FakeSpeech(installed: WhisperModel.base.sha256);
        final store = await restore(
          tester,
          settings: (old) => old.speechModelChoice = (
            name: 'base',
            source: SpeechModelSource.download,
          ),
          speech: speech,
        );
        expect(find.byType(SpeechOfferScreen), findsNothing);
        expect(store.speechModelOffer, isNull);
        expect(speech.downloads, isEmpty);
      });
    });

    testWidgets('is not offered once the log holds anything', (tester) async {
      final store = Store.inMemory(clock: () => now);
      addTearDown(store.close);
      Notes(store).capture('Captured before');
      await tester.pumpWidget(OldBrainFixApp(store: store, bundles: bundles));
      await tester.pumpAndSettle();
      expect(find.text('Welcome to Old Brain Fix'), findsOneWidget);
      expect(find.byKey(const ValueKey('restore-offer')), findsNothing);
    });
  });

  group('taking Notes back', () {
    /// A Backup of a Device with a Note and its photo in an Area, a Note
    /// in its Trash and one filed nowhere, and its recovery key.
    Future<(String, String)> withNotes() async {
      final old = Store.inMemory(clock: () => now)
        ..applyProfileDefaults(name: 'Pixel');
      addTearDown(old.close);
      final notes = Notes(old);
      final area = Places(old).addArea('Doctor');
      notes.capture(
        'Pills at eight',
        place: area.id,
        photos: [
          Uint8List.fromList(List.generate(9000, (i) => (i * 7 + 3) & 0xff)),
        ],
      );
      notes.trash(notes.capture('Old list', place: area.id).id);
      notes.capture('Call the vet');
      final code = await setUpBackups(old, 'correct horse', derive: quickKey);
      final path = '${dir.path}/notes.$backupExtension';
      await writeBackup(old, path);
      return (path, code);
    }

    /// This Device, with an Area of the Backup's name and a Note of its
    /// own, its Backups going into a folder.
    Store device() {
      final store = Store.inMemory(clock: () => now)
        ..applyProfileDefaults(name: 'Phone');
      addTearDown(store.close);
      final area = Places(store).addArea('Doctor');
      Notes(store).capture('Already here', place: area.id);
      store.backupFolder = 'content://folders/tree/primary%3ABackups';
      return store;
    }

    Future<void> openPicked(WidgetTester tester, String picked) async {
      bundles.picks = picked;
      await tester.tap(find.byKey(const ValueKey('backup-open')));
      await tester.pumpAndSettle();
    }

    FilledButton add(WidgetTester tester) => tester.widget<FilledButton>(
      find.byKey(const ValueKey('backup-notes-add')),
    );

    testWidgets('opens a Backup from the Backups folder and takes the Notes '
        'ticked back as copies in new Areas', (tester) async {
      final (path, _) = await withNotes();
      final store = device();
      final seq = store.currentSeq();
      await page(tester, BackupScreen(store: store, derive: quickKey));

      final picked = copy(path);
      await openPicked(tester, picked);
      expect(bundles.pickedFrom, [store.backupFolder]);
      expect(find.byType(BackupNotesScreen), findsOneWidget);
      expect(find.textContaining('Backup of October 24, 2026'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('restore-passphrase')),
        'wrong horse',
      );
      await tester.tap(find.byKey(const ValueKey('restore')));
      await tester.pumpAndSettle();
      await expectFailureAnnounced(
        tester,
        announcements,
        'The Backup was not opened.',
        title: 'Backup not opened',
        cause: 'This passphrase or recovery key does not open the Backup.',
        fix:
            'Type the passphrase again, or use the recovery key on the '
            'Recovery Sheet.',
      );
      announcements.dismiss();

      await tester.enterText(
        find.byKey(const ValueKey('restore-passphrase')),
        'correct horse',
      );
      await tester.tap(find.byKey(const ValueKey('restore')));
      await tester.pumpAndSettle();
      // The tree under the Backup's date, the Note from its Trash said
      // to be there, nothing ticked yet.
      expect(find.byKey(const ValueKey('backup-notes-when')), findsOneWidget);
      expect(find.text('Old list'), findsOneWidget);
      expect(find.text('In the Trash'), findsOneWidget);
      expect(find.text('Call the vet'), findsOneWidget);
      expect(add(tester).onPressed, isNull);
      expect(store.currentSeq(), seq);
      // "Untick all" goes back to that start: a Note ticked after it
      // still comes back with its photo.
      await tester.tap(find.byKey(const ValueKey('pack-tick-all')));
      await tester.pumpAndSettle();
      expect(add(tester).onPressed, isNotNull);
      await tester.tap(find.byKey(const ValueKey('pack-untick-all')));
      await tester.pumpAndSettle();
      expect(add(tester).onPressed, isNull);

      await tester.tap(find.text('Pills at eight'));
      await tester.tap(find.text('Old list'));
      await tester.tap(find.text('Call the vet'));
      await tester.pumpAndSettle();
      expect(add(tester).onPressed, isNotNull);
      await tester.tap(find.byKey(const ValueKey('backup-notes-add')));
      await tester.pumpAndSettle();

      expect(announcements.visible, '3 Notes added');
      expect(find.byType(BackupNotesScreen), findsNothing);
      expect(find.byType(BackupScreen), findsOneWidget);
      final places = Places(store);
      expect(
        places.areas().map((a) => a.name),
        containsAll(['Doctor', 'Doctor (Backup)', 'From a Backup']),
      );
      final copied = places.areas().firstWhere(
        (a) => a.name == 'Doctor (Backup)',
      );
      final texts = {for (final n in Notes(store).all()) n.text: n};
      expect(texts.keys, containsAll(['Already here', 'Pills at eight']));
      // Out of the Trash, filed where it was.
      expect(texts['Old list']?.place, copied.id);
      expect(texts['Old list']?.trashed, isNull);
      expect(texts['Pills at eight']?.place, copied.id);
      expect(texts['Pills at eight']?.photos, hasLength(1));
      expect(store.photo(texts['Pills at eight']!.photos.single), isNotNull);
      expect(File(picked).existsSync(), isFalse);
    });

    testWidgets('refuses what is no Backup, a later one, a mistyped recovery '
        'key and a damaged one, as restoring does', (tester) async {
      final (path, code) = await withNotes();
      final store = device();
      final seq = store.currentSeq();
      await page(tester, BackupScreen(store: store, derive: quickKey));

      final notOne = copy('${Directory.current.path}/pubspec.yaml');
      await openPicked(tester, notOne);
      expect(find.byType(BackupNotesScreen), findsNothing);
      await expectFailureAnnounced(
        tester,
        announcements,
        'The Backup was not opened.',
        title: 'Backup not opened',
        cause: 'This file is not a Backup of Old Brain Fix.',
        fix: 'Pick the Backup file again.',
      );
      expect(File(notOne).existsSync(), isFalse);

      final later = '${dir.path}/later.$backupExtension';
      File(later).writeAsStringSync('{"format":2,"type":"$backupType"}\n');
      await openPicked(tester, copy(later));
      expect(find.byType(BackupNotesScreen), findsNothing);
      await expectFailureAnnounced(
        tester,
        announcements,
        'The Backup was not opened.',
        cause: 'This Backup was made by a newer Old Brain Fix.',
        fix: 'Update Old Brain Fix on this Device, then open it again.',
      );

      // Cut off: it opens with the key, then reads as damaged.
      final bytes = File(path).readAsBytesSync();
      final cut = '${dir.path}/cut.$backupExtension';
      File(cut).writeAsBytesSync(bytes.sublist(0, bytes.length - 3));
      final picked = copy(cut);
      await openPicked(tester, picked);
      await tester.enterText(
        find.byKey(const ValueKey('restore-code')),
        'not a key',
      );
      await tester.tap(find.byKey(const ValueKey('restore')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'That is not a recovery key. Check it against the Recovery Sheet.',
        ),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(const ValueKey('restore-code')), code);
      await tester.tap(find.byKey(const ValueKey('restore')));
      await tester.pumpAndSettle();
      await expectFailureAnnounced(
        tester,
        announcements,
        'The Backup was not opened.',
        cause: 'The Backup is damaged or incomplete.',
        fix: 'Nothing was changed; try an older Backup.',
      );
      expect(find.byKey(const ValueKey('backup-notes-when')), findsNothing);
      expect(store.currentSeq(), seq);

      // Leaving takes the copy away.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(BackupScreen), findsOneWidget);
      expect(File(picked).existsSync(), isFalse);
    });

    testWidgets('leaves out the Notes of a locked Area closed now and shows '
        'them once it is unlocked', (tester) async {
      // A Backup of this very Device, its Diary locked since.
      final store = device();
      final diary = Places(store).addArea('Diary');
      Notes(store).capture('Dear diary', place: diary.id);
      await setUpBackups(store, 'correct horse', derive: quickKey);
      final path = '${dir.path}/own.$backupExtension';
      await writeBackup(store, path);
      store
        ..setPin('1357', iterations: 10)
        ..setAreaLocked(diary.id, true);
      final lock = AppLock(store: store);
      addTearDown(lock.dispose);
      await page(
        tester,
        BackupScreen(store: store, derive: quickKey),
        lock: lock,
      );
      await openPicked(tester, copy(path));
      await tester.enterText(
        find.byKey(const ValueKey('restore-passphrase')),
        'correct horse',
      );
      await tester.tap(find.byKey(const ValueKey('restore')));
      await tester.pumpAndSettle();
      expect(find.text('Already here'), findsOneWidget);
      expect(find.text('Dear diary'), findsNothing);
      expect(find.text('Diary'), findsNothing);
      expect(
        find.text(
          'The Notes of a locked Area are left out until you unlock '
          'it.',
        ),
        findsOneWidget,
      );

      // A wrong PIN shows nothing more.
      final unlock = find.byKey(const ValueKey('backup-notes-unlock'));
      await tester.tap(unlock);
      await tester.pumpAndSettle();
      expect(find.text('Show the Notes of locked Areas'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('pinField')), '0000');
      await tester.tap(find.widgetWithText(TextButton, 'Unlock'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Dear diary'), findsNothing);
      expect(lock.isAreaClosed(diary.id), isTrue);

      await tester.tap(unlock);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('pinField')), '1357');
      await tester.tap(find.widgetWithText(TextButton, 'Unlock'));
      await tester.pumpAndSettle();
      expect(find.text('Dear diary'), findsOneWidget);
      expect(find.text('Already here'), findsOneWidget);
      expect(unlock, findsNothing);
      // Open on this page only: everywhere else it stays closed.
      expect(lock.isAreaClosed(diary.id), isTrue);
    });

    testWidgets('a file changed after it was opened adds nothing and says '
        'so', (tester) async {
      final (path, code) = await withNotes();
      final store = device();
      final seq = store.currentSeq();
      await page(tester, BackupScreen(store: store, derive: quickKey));
      final picked = copy(path);
      await openPicked(tester, picked);
      await tester.enterText(find.byKey(const ValueKey('restore-code')), code);
      await tester.tap(find.byKey(const ValueKey('restore')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pills at eight'));
      await tester.pumpAndSettle();

      final bytes = File(picked).readAsBytesSync();
      File(picked).writeAsBytesSync(bytes.sublist(0, bytes.length - 3));
      await tester.tap(find.byKey(const ValueKey('backup-notes-add')));
      await tester.pumpAndSettle();
      await expectFailureAnnounced(
        tester,
        announcements,
        'The Notes were not added.',
        title: 'Notes not added',
        cause:
            'The Backup file changed or could not be read again since it '
            'was opened.',
        fix: 'Nothing was added; open the Backup again.',
      );
      expect(store.currentSeq(), seq);
      expect(find.byType(BackupNotesScreen), findsOneWidget);
    });
  });
}
