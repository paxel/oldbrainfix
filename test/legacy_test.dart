import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/app_lock.dart';
import 'package:oldbrainfix/src/announcements.dart';
import 'package:oldbrainfix/src/backup_screen.dart';
import 'package:oldbrainfix/src/bundle_platform.dart';
import 'package:oldbrainfix/src/folder_platform.dart';
import 'package:oldbrainfix/src/legacy_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'announced.dart';
import 'backup_test.dart' show DirFolders, quickKey;
import 'bundle_test.dart' show FakeBundles;

Map<String, Object?> wire(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

void main() {
  final now = DateTime.utc(2026, 12, 3, 9);
  late Directory dir;
  late FakeBundles bundles;
  late Announcements announcements;
  late Store ann;
  late Store ben;

  /// Ann's phone, the one tested, and Ben's, a Member of her Household
  /// by invite as a LAN session makes him: his Device's key is pinned on
  /// hers with its X25519 key, and his Profile kept, so his Device can be
  /// named; the pairing remembers it as "Pixel".
  setUp(() {
    dir = Directory.systemTemp.createTempSync('legacy_widget_');
    bundles = FakeBundles(dir);
    announcements = Announcements();
    ann = Store.inMemory(clock: () => now)
      ..applyProfileDefaults(name: 'Desk')
      ..renameOwnProfile('Ann');
    ben = Store.inMemory(clock: () => now)
      ..applyProfileDefaults(name: 'Pixel')
      ..renameOwnProfile('Ben');
    final area = ann.share(Places(ann).addArea('Household').id);
    final done = answerSync(
      ann,
      wire(
        syncRequest(
          ben,
          ann.versionVector(),
          name: 'Pixel',
          hostDevice: ann.deviceId,
          invited: true,
        ),
      ),
      name: 'Desk',
      inviting: Invite(area, role: AreaRole.member),
    )!;
    applyAnswer(ben, wire(done.answer), shared: true);
    ann.rememberDevice(
      PairedDevice(
        id: ben.deviceId,
        name: 'Pixel',
        fingerprint: '',
        host: null,
        port: null,
        lastSync: now,
        shared: true,
      ),
    );
  });
  tearDown(() {
    ann.close();
    ben.close();
    announcements.dispose();
    dir.deleteSync(recursive: true);
  });

  Future<void> page(
    WidgetTester tester,
    Widget home, {
    FolderPlatform folders = const NoFolders(),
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
          child: FolderScope(
            folders: folders,
            child: BundleScope(
              bundles: bundles,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
        home: home,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder key(String value) => find.byKey(ValueKey(value));

  testWidgets('a Legacy Contact is named from the Devices that can be named '
      'and listed with its Device', (tester) async {
    await setUpBackups(ann, 'correct horse', derive: quickKey);
    await page(tester, BackupScreen(store: ann, derive: quickKey));
    expect(find.text('No Legacy Contact named yet.'), findsOneWidget);

    await tap(tester, key('legacy-open'));
    expect(find.byType(LegacyContactsScreen), findsOneWidget);
    expect(key('legacy-no-candidates'), findsNothing);

    await tap(tester, key('legacy-name'));
    expect(find.byType(AlertDialog), findsOneWidget);
    // Back or Cancel names nobody.
    await tap(tester, find.text('Cancel'));
    expect(ann.legacyContacts, isEmpty);

    await tap(tester, key('legacy-name'));
    expect(find.text('Ben'), findsOneWidget);
    expect(find.text('Device: Pixel'), findsOneWidget);
    await tap(tester, key('legacy-candidate-${ben.deviceId}'));
    final contact = ann.legacyContacts.single;
    expect(contact.device, ben.deviceId);
    expect(contact.profile, ben.ownProfile?.id);

    expect(key('legacy-contact-${contact.id}'), findsOneWidget);
    expect(find.text('Ben'), findsOneWidget);
    expect(find.text('Device: Pixel'), findsOneWidget);
    expect(find.text('Waiting for the next Backup.'), findsOneWidget);
    // His was the one Device to name.
    expect(key('legacy-name'), findsNothing);
    expect(
      find.text(
        'Only the Devices of people you share an Area with can be named.',
      ),
      findsOneWidget,
    );
    // No copy is for him yet; this Device writes no Backups to offer.
    expect(key('legacy-stale'), findsOneWidget);
    expect(key('legacy-backup-now'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('1 Legacy Contact named.'), findsOneWidget);
  });

  testWidgets('naming a Legacy Contact and handing out the Legacy Sheet ask '
      'for the PIN, as both open locked Areas', (tester) async {
    await setUpBackups(ann, 'correct horse', derive: quickKey);
    ann.setPin('1357');
    final lock = AppLock(store: ann);
    addTearDown(lock.dispose);
    await page(
      tester,
      LockScope(
        lock: lock,
        child: LegacyContactsScreen(store: ann),
      ),
    );
    await tap(tester, key('legacy-name'));
    await tap(tester, key('legacy-candidate-${ben.deviceId}'));
    expect(key('pinField'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(ann.legacyContacts, isEmpty);

    ann.nameLegacyContact(ben.deviceId);
    await tester.pumpAndSettle();
    final id = ann.legacyContacts.single.id;
    await tap(tester, key('legacy-sheet-share-$id'));
    expect(key('pinField'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(bundles.shared, isEmpty);
  });

  testWidgets('the Legacy Sheet is printed and shared as a PDF with the '
      'contact\'s key', (tester) async {
    await setUpBackups(ann, 'correct horse', derive: quickKey);
    final contact = ann.nameLegacyContact(ben.deviceId);
    await page(tester, LegacyContactsScreen(store: ann));

    await tap(tester, key('legacy-sheet-print-${contact.id}'));
    final path = bundles.printed.single;
    expect(path, endsWith(legacySheetName));
    final sheet = File(path).readAsStringSync();
    expect(sheet, startsWith('%PDF-1.4'));
    final groups = contact.sheetCode.split('-');
    expect(sheet, contains('(${groups.take(7).join('-')}) Tj'));
    expect(sheet, contains('Old Brain Fix: Legacy Sheet'));
    expect(sheet, contains('From: Ann'));
    expect(sheet, contains('For: Ben, Device Pixel'));

    await tap(tester, key('legacy-sheet-share-${contact.id}'));
    expect(bundles.types.single, 'application/pdf');
    expect(bundles.shared.single, endsWith(legacySheetName));
    expect(announcements.visible, isNull);

    // No app takes it: said at the top.
    bundles.shares = false;
    await tap(tester, key('legacy-sheet-print-${contact.id}'));
    await expectFailureAnnounced(
      tester,
      announcements,
      'The Legacy Sheet was not printed or shared.',
      title: 'Legacy Sheet not handed over',
      cause: 'No app here can take the Legacy Sheet.',
      fix: 'Install an app that prints or opens PDF files, then try again.',
    );
  });

  testWidgets('Remove asks first, then removes the contact', (tester) async {
    await setUpBackups(ann, 'correct horse', derive: quickKey);
    final contact = ann.nameLegacyContact(ben.deviceId);
    await page(tester, LegacyContactsScreen(store: ann));

    await tap(tester, key('legacy-remove-${contact.id}'));
    expect(find.text('Remove Ben as a Legacy Contact?'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(ann.legacyContacts.single.id, contact.id);
    expect(key('legacy-contact-${contact.id}'), findsOneWidget);

    await tap(tester, key('legacy-remove-${contact.id}'));
    await tap(tester, key('legacy-remove-confirm'));
    expect(ann.legacyContacts, isEmpty);
    expect(ann.legacyContact(contact.id), isNull);
    expect(key('legacy-contact-${contact.id}'), findsNothing);
    // His Device can be named again.
    expect(key('legacy-name'), findsOneWidget);
  });

  testWidgets('without Backups it says a Legacy copy needs them and leads '
      'back to setting them up', (tester) async {
    await page(tester, BackupScreen(store: ann, derive: quickKey));
    expect(key('passphrase'), findsOneWidget);

    await tap(tester, key('legacy-open'));
    expect(
      find.text(
        'A Legacy copy is made with each Backup, and Backups are not set '
        'up yet. Without them, a Legacy Contact receives nothing.',
      ),
      findsOneWidget,
    );
    await tap(tester, key('legacy-set-up-backups'));
    expect(find.byType(LegacyContactsScreen), findsNothing);
    expect(key('passphrase'), findsOneWidget);
  });

  testWidgets('with no Device of another person it says which can be '
      'named', (tester) async {
    final alone = Store.inMemory(clock: () => now)
      ..applyProfileDefaults(name: 'Pixel');
    addTearDown(alone.close);
    await setUpBackups(alone, 'correct horse', derive: quickKey);
    await page(tester, LegacyContactsScreen(store: alone));
    expect(
      find.text(
        'Only the Devices of people you share an Area with can be named.',
      ),
      findsOneWidget,
    );
    expect(key('legacy-name'), findsNothing);
    expect(key('legacy-no-backups'), findsNothing);
  });

  testWidgets('after naming, Back up now makes the Legacy copy, and one '
      'handed over says of which Backup', (tester) async {
    await setUpBackups(ann, 'correct horse', derive: quickKey);
    final folder = Directory('${dir.path}/backups')..createSync();
    final legacy = Directory('${dir.path}/legacy')..createSync();
    ann.backupFolder = folder.path;
    await page(
      tester,
      BackupScreen(store: ann, derive: quickKey, legacyDir: legacy.path),
      folders: DirFolders(folder.path),
    );
    await tap(tester, key('legacy-open'));
    await tap(tester, key('legacy-name'));
    await tap(tester, key('legacy-candidate-${ben.deviceId}'));
    expect(key('legacy-stale'), findsOneWidget);

    await tap(tester, key('legacy-backup-now'));
    expect(ann.legacyCopy?.contacts, [ann.legacyContacts.single.id]);
    expect(File('${legacy.path}/$legacyCopyName').existsSync(), isTrue);
    expect(key('legacy-stale'), findsNothing);
    expect(
      find.text(
        'Waiting to meet: the copy goes over at the next sync with their '
        'Device.',
      ),
      findsOneWidget,
    );

    // His Device took it at a sync.
    legacyOfferSent(ann, ben.deviceId, ann.legacyCopy!.hash);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, key('legacy-open'));
    expect(find.textContaining('Copy sent: the Backup of '), findsOneWidget);
  });
}
