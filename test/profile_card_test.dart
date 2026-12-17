import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/l10n/app_localizations.dart';
import 'package:oldbrainfix/src/announcements.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/axt_export.dart' show axtMimeType;
import 'package:oldbrainfix/src/axt_open_screen.dart';
import 'package:oldbrainfix/src/first_start_screen.dart';
import 'package:oldbrainfix/src/lock_platform.dart';
import 'package:oldbrainfix/src/pairing_platform.dart';
import 'package:oldbrainfix/src/person_screen.dart';
import 'package:oldbrainfix/src/profile_card.dart';
import 'package:oldbrainfix/src/profile_screen.dart';
import 'package:oldbrainfix/src/sent_item_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'bundle_test.dart' show FakeBundles;
import 'fake_alarms.dart';
import 'fake_lock.dart';
import 'fake_photos.dart';
import 'fake_profile.dart';
import 'open_settings.dart';

/// Reads the QR the test says is in any picture.
class FakePairing implements PairingPlatform {
  String? text;
  final read = <Uint8List>[];

  @override
  Future<String?> readQr(Uint8List photo) async {
    read.add(photo);
    return text;
  }

  @override
  Future<String> deviceName() async => 'Pixel';
}

/// Shows a code and tells the exchanges the test adds, as a phone
/// listening for an exchange of Profiles does.
class FakeShowing implements ProfileShowing {
  @override
  final String code;
  final controller = StreamController<ProfileExchanged>();
  var closed = false;

  FakeShowing([this.code = 'AXT:SHOWN']);

  @override
  Stream<ProfileExchanged> get exchanged => controller.stream;

  @override
  Future<void> close() async {
    closed = true;
    await controller.close();
  }
}

void main() {
  late Store store;
  late Store ann;
  late FakeProfilePlatform platform;
  late FakePhotos photos;
  late FakePairing pairing;
  late Directory dir;
  late FakeBundles bundles;

  setUp(() {
    store = Store.inMemory()
      ..starterSetOffered = true
      ..alarmSetupDone = true
      ..applyProfileDefaults(name: 'Ben');
    ann = Store.inMemory()..applyProfileDefaults(name: 'Ann');
    platform = FakeProfilePlatform(name: 'Ben');
    photos = FakePhotos(
      nextPhoto: Uint8List.fromList([1]),
      nextPicked: [
        Uint8List.fromList([2]),
      ],
    );
    pairing = FakePairing();
    dir = Directory.systemTemp.createTempSync('profile_card_');
    bundles = FakeBundles(dir);
  });
  tearDown(() {
    store.close();
    ann.close();
    dir.deleteSync(recursive: true);
  });

  /// [bytes] as the copy the platform makes of a file opened with the
  /// app, which never keeps the file's own name.
  var copies = 0;
  String copyOf(List<int> bytes) {
    final path = '${dir.path}/in-${copies++}.obfsync';
    File(path).writeAsBytesSync(bytes);
    return path;
  }

  /// The bytes of the one file shared.
  List<int> sharedBytes() => File(bundles.shared.single).readAsBytesSync();

  String annId() => ann.ownProfile!.id;

  Future<void> start(WidgetTester tester, {LockPlatform? lock}) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      OldBrainFixApp(
        store: store,
        alarms: FakeAlarms(),
        profile: platform,
        photos: photos,
        pairing: pairing,
        bundles: bundles,
        lock: lock ?? const NoBiometrics(),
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

  /// Pushes [page] over the Agenda, as the app's own pushes do.
  Future<void> push(WidgetTester tester, Widget page) async {
    final context = tester.element(find.byType(Navigator).first);
    unawaited(
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)),
    );
    await tester.pumpAndSettle();
  }

  /// The one AXT file shared, read on [reader]'s store.
  Future<AxtFile> sharedAxt(WidgetTester tester, Store reader) async =>
      (await tester.runAsync(
        () => AxtFiles(reader)
            .read(Uint8List.fromList(sharedBytes()), wallClock: (utc) => utc),
      ))!;

  String benId() => store.ownProfile!.id;

  Future<void> openAddPerson(WidgetTester tester) async {
    await openProfilePage(tester);
    await tap(tester, find.byKey(const ValueKey('addPerson')));
    expect(find.byType(AddPersonScreen), findsOneWidget);
  }

  Future<void> paste(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const ValueKey('add-person-link')), text);
    await tap(tester, find.byKey(const ValueKey('add-person-open')));
  }

  /// Taps the failure announced as [announced] and expects its dialog to
  /// say [cause] and [fix], with Close and Report; closes it.
  Future<void> expectFailure(
    WidgetTester tester,
    String announced, {
    required String title,
    required String cause,
    required String fix,
  }) async {
    await tap(tester, find.text(announced));
    expect(find.text(title), findsOneWidget);
    expect(find.text('$cause $fix'), findsOneWidget);
    expect(find.byKey(const ValueKey('failureDetails')), findsOneWidget);
    expect(find.text('Report'), findsOneWidget);
    await tap(tester, find.text('Close'));
    expect(find.byType(AlertDialog), findsNothing);
  }

  /// The person page on top.
  PersonScreen shownPerson(WidgetTester tester) =>
      tester.widget<PersonScreen>(find.byType(PersonScreen));

  group('the own card', () {
    testWidgets('"Send my Profile" shares an AXT file of the Profile named '
        'after it, with the picture (obf-1332)', (tester) async {
      store.setOwnProfilePicture(squareProfilePicture(halvesPng)!);
      await start(tester);
      await openProfilePage(tester);
      await tap(tester, find.byKey(const ValueKey('sendProfile')));
      expect(bundles.shared.single, '${dir.path}/Ben.axt');
      expect(bundles.types.single, axtMimeType);
      expect(startsLikeAxt(sharedBytes()), isTrue);
      final file = await sharedAxt(tester, ann);
      expect(file.records, isEmpty);
      expect(file.profileCards, [store.profileCardText()]);
      final opened = AxtFiles(ann).openProfiles(file).single;
      expect(opened.taken, CardTaken.added);
      expect(opened.id, benId());
      expect(opened.offerBack, isTrue);
      expect(ann.personVerified(benId()), isFalse);
      expect(ann.personShown(benId()).picture, isNotNull);
      expect(find.text('Your Profile card was not sent.'), findsNothing);
    });

    testWidgets('no app to take it is announced, why and what to do '
        'behind the tap', (tester) async {
      bundles.shares = false;
      await start(tester);
      await openProfilePage(tester);
      await tap(tester, find.byKey(const ValueKey('sendProfile')));
      expect(find.text('No app here can take the file.'), findsNothing);
      await expectFailure(
        tester,
        'Your Profile card was not sent.',
        title: 'Profile card not sent',
        cause: 'No app here can take the file.',
        fix:
            'Show your QR for them to scan instead, or install a messenger '
            'and send it again.',
      );
    });

    testWidgets('the share sheet left without an app says nothing', (
      tester,
    ) async {
      bundles.dismisses = true;
      await start(tester);
      await openProfilePage(tester);
      await tap(tester, find.byKey(const ValueKey('sendProfile')));
      expect(bundles.shared, hasLength(1));
      expect(find.text('Your Profile card was not sent.'), findsNothing);
    });

    test('a card link fits a QR; a text too long for any version none', () {
      // At error correction L, a one-Device card is far from the limit.
      final modules = profileCardQr(ann.profileCard()!)!;
      expect(modules.length, lessThan(40 * 4 + 17));
      expect(modules.length, greaterThan(21));
      expect(profileCardQr('x' * 3000), isNull);
    });

    testWidgets('without a bound key there is no card yet: sync first', (
      tester,
    ) async {
      store.close();
      // A Device with no Profile of its own yet makes no card.
      store = Store.inMemory()
        ..starterSetOffered = true
        ..alarmSetupDone = true;
      final announcements = Announcements();
      addTearDown(announcements.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => AnnouncementStrip(
            announcements: announcements,
            child: AnnouncementsScope(
              announcements: announcements,
              child: child!,
            ),
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => sendProfileCard(context, store),
                child: const Text('send'),
              ),
            ),
          ),
        ),
      );
      expect(store.profileCardFile(), isNull);
      await tester.tap(find.text('send'));
      await tester.pumpAndSettle();
      expect(announcements.visible, 'Your Profile card could not be made.');
      await tester.tap(find.text('Your Profile card could not be made.'));
      await tester.pumpAndSettle();
      expect(find.text('No Profile card yet'), findsOneWidget);
      expect(
        find.text(
          'This Device joins your Profile only once it has synced with '
          'another of your Devices. Sync with your other Device first, '
          'then try again.',
        ),
        findsOneWidget,
      );
      expect(find.text('Report'), findsOneWidget);
    });
  });

  group('adding a person', () {
    testWidgets('a pasted link adds them, not verified, and offers "Send '
        'yours back", which shares the answer as a file', (tester) async {
      await start(tester);
      await openAddPerson(tester);
      await paste(tester, 'Here: ${ann.profileCard()!}');
      expect(find.byType(AddPersonScreen), findsNothing);
      expect(shownPerson(tester).id, annId());
      expect(shownPerson(tester).offerBack, isTrue);
      expect(store.personVerified(annId()), isFalse);
      expect(
        find.text('Not verified: compare codes in person to be sure.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('compare-codes')), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('send-back')));
      expect(bundles.shared.single, '${dir.path}/Ben.axt');
      expect(bundles.types.single, axtMimeType);
      expect(find.byKey(const ValueKey('send-back')), findsNothing);
      // The answer adds Ben on Ann's side and asks nothing back.
      final file = await sharedAxt(tester, ann);
      expect(file.profileCards, [store.profileCardText(back: true)]);
      final back = AxtFiles(ann).openProfiles(file).single;
      expect(back.taken, CardTaken.added);
      expect(back.offerBack, isFalse);
    });

    testWidgets('"Send yours back" stays offered while no app took it', (
      tester,
    ) async {
      bundles.dismisses = true;
      await start(tester);
      await openAddPerson(tester);
      await paste(tester, ann.profileCard()!);
      await tap(tester, find.byKey(const ValueKey('send-back')));
      expect(bundles.shared, hasLength(1));
      expect(find.byKey(const ValueKey('send-back')), findsOneWidget);
    });

    testWidgets('a QR scanned with the camera adds them verified', (
      tester,
    ) async {
      pairing.text = ann.profileCard();
      await start(tester);
      await openAddPerson(tester);
      await tap(tester, find.byKey(const ValueKey('add-person-scan')));
      expect(photos.taken, 1);
      expect(shownPerson(tester).id, annId());
      expect(store.personVerified(annId()), isTrue);
      expect(find.byKey(const ValueKey('compare-codes')), findsNothing);
    });

    testWidgets('Add is the one filled button; Scan their QR is outlined '
        '(obf-1100)', (tester) async {
      await start(tester);
      await openAddPerson(tester);
      expect(
        tester.widget(find.byKey(const ValueKey('add-person-scan'))),
        isA<OutlinedButton>(),
      );
      expect(find.byWidgetPredicate((w) => w is FilledButton), findsOneWidget);
      expect(
        tester.widget(find.byKey(const ValueKey('add-person-open'))),
        isA<FilledButton>(),
      );
    });

    testWidgets('a QR in a picture adds them, not verified', (tester) async {
      pairing.text = ann.profileCard();
      await start(tester);
      await openAddPerson(tester);
      await tap(tester, find.byKey(const ValueKey('add-person-picture')));
      expect(photos.picks, 1);
      expect(shownPerson(tester).id, annId());
      expect(store.personVerified(annId()), isFalse);
    });

    testWidgets('a picture with no QR says so and stays', (tester) async {
      await start(tester);
      await openAddPerson(tester);
      await tap(tester, find.byKey(const ValueKey('add-person-scan')));
      await expectFailure(
        tester,
        'The picture could not be read.',
        title: 'No QR code found',
        cause: 'No QR code was found in the picture.',
        fix:
            'Try a picture taken a little closer, or ask the person to send '
            'their Profile.',
      );
      expect(find.byType(AddPersonScreen), findsOneWidget);
    });

    testWidgets('a card opened again changes nothing and offers nothing', (
      tester,
    ) async {
      store.openProfileCard(ann.profileCard()!);
      await start(tester);
      await openAddPerson(tester);
      await paste(tester, ann.profileCard()!);
      expect(shownPerson(tester).id, annId());
      expect(shownPerson(tester).offerBack, isFalse);
      expect(find.byKey(const ValueKey('send-back')), findsNothing);
    });

    testWidgets('a newer card brings the new name', (tester) async {
      store.openProfileCard(ann.profileCard()!);
      ann.renameOwnProfile('Annie');
      await start(tester);
      await openAddPerson(tester);
      await paste(tester, ann.profileCard()!);
      expect(shownPerson(tester).id, annId());
      expect(find.byKey(const ValueKey('personName')), findsOneWidget);
      expect(find.text('Annie'), findsWidgets);
      expect(shownPerson(tester).offerBack, isFalse);
    });

    testWidgets('the own card adds nothing and says so', (tester) async {
      await start(tester);
      await openAddPerson(tester);
      await paste(tester, store.profileCard()!);
      await expectFailure(
        tester,
        'Nobody was added from the card.',
        title: 'Nobody added',
        cause: 'This is your own Profile card.',
        fix: 'To add someone, open their card, not yours.',
      );
      expect(find.byType(PersonScreen), findsNothing);
      expect(store.peopleShown, isEmpty);
    });

    testWidgets('a blocked person\'s card adds nothing and says so', (
      tester,
    ) async {
      store.openProfileCard(ann.profileCard()!);
      store.blockPerson(annId(), leaveAreas: false);
      await start(tester);
      await openAddPerson(tester);
      await paste(tester, ann.profileCard()!);
      await expectFailure(
        tester,
        'Nobody was added from the card.',
        title: 'Nobody added',
        cause: 'This card is from a person you blocked.',
        fix:
            'To take what they send, unblock them on their Profile under '
            'People, then ask them to send it again.',
      );
      expect(find.byType(PersonScreen), findsNothing);
    });

    testWidgets('a card that is somebody else\'s says so', (tester) async {
      await start(tester);
      await openAddPerson(tester);
      final context = tester.element(find.byType(AddPersonScreen));
      await showCardOpened(context, (
        taken: CardTaken.refused,
        id: annId(),
        offerBack: false,
      ), replace: true);
      await tester.pumpAndSettle();
      await expectFailure(
        tester,
        'Nobody was added from the card.',
        title: 'Nobody added',
        cause: 'This card names a person in People but was not made by them.',
        fix: 'Ask the person for their card again, in person if you can.',
      );
      expect(find.byType(PersonScreen), findsNothing);
    });

    testWidgets('pasted text that is no card is the field\'s error', (
      tester,
    ) async {
      await start(tester);
      await openAddPerson(tester);
      final link = ann.profileCard()!;
      await paste(tester, '${link.substring(0, link.length - 4)}AAAA');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('add-person-link')),
          matching: find.text(
            'This is not a Profile card, or it was changed on the way. Ask '
            'for the link again.',
          ),
        ),
        findsOneWidget,
      );
      expect(find.byType(PersonScreen), findsNothing);
      expect(store.peopleShown, isEmpty);
    });
  });

  group('a card file opened from another app', () {
    testWidgets('opens the person\'s Profile, not verified, with the '
        'picture, and the copy goes', (tester) async {
      ann.setOwnProfilePicture(squareProfilePicture(halvesPng)!);
      await start(tester);
      final path = copyOf(ann.profileCardFile()!);
      bundles.open(path);
      await tester.pumpAndSettle();
      expect(shownPerson(tester).id, annId());
      expect(shownPerson(tester).offerBack, isTrue);
      expect(store.personVerified(annId()), isFalse);
      expect(store.personShown(annId()).picture, isNotNull);
      expect(File(path).existsSync(), isFalse);
    });

    testWidgets('is asked for before a Sent Item and a bundle', (tester) async {
      final bytes = ann.profileCardFile()!;
      // A card file is JSON as a Sent Item is.
      expect(looksLikeSentItem(bytes), isTrue);
      await start(tester);
      bundles.open(copyOf(bytes));
      await tester.pumpAndSettle();
      expect(find.byType(PersonScreen), findsOneWidget);
      expect(find.byType(SentItemScreen), findsNothing);
      expect(find.byType(HeldSentItemScreen), findsNothing);
      expect(find.text('The bundle was not imported.'), findsNothing);
      expect(find.text('Nobody was added from the card.'), findsNothing);
    });

    testWidgets('that started the app opens once it shows', (tester) async {
      bundles.waiting.add(copyOf(ann.profileCardFile()!));
      await start(tester);
      expect(shownPerson(tester).id, annId());
    });

    testWidgets('one of a newer version says to update', (tester) async {
      await start(tester);
      bundles.open(
        copyOf(
          utf8.encode('{"card":"x.y","format":2,"type":"oldbrainfix-card"}'),
        ),
      );
      await tester.pumpAndSettle();
      await expectFailure(
        tester,
        'Nobody was added from the card.',
        title: 'Nobody added',
        cause: 'This file comes from a newer Old Brain Fix.',
        fix: 'Update Old Brain Fix on this Device, then open it again.',
      );
      expect(find.byType(PersonScreen), findsNothing);
    });

    testWidgets('one that is no card says so', (tester) async {
      await start(tester);
      final card = utf8.decode(ann.profileCardFile()!);
      bundles.open(copyOf(utf8.encode(card.replaceFirst('.', '.AAAA'))));
      await tester.pumpAndSettle();
      await expectFailure(
        tester,
        'Nobody was added from the card.',
        title: 'Nobody added',
        cause: 'This is not a Profile card, or it was changed on the way.',
        fix: 'Ask the person to send their Profile again.',
      );
      expect(store.peopleShown, isEmpty);
    });

    testWidgets('the own one adds nothing and says so', (tester) async {
      await start(tester);
      bundles.open(copyOf(store.profileCardFile()!));
      await tester.pumpAndSettle();
      await expectFailure(
        tester,
        'Nobody was added from the card.',
        title: 'Nobody added',
        cause: 'This is your own Profile card.',
        fix: 'To add someone, open their card, not yours.',
      );
      expect(find.byType(PersonScreen), findsNothing);
      expect(store.peopleShown, isEmpty);
    });

    testWidgets('waits for the first start to make the own Profile', (
      tester,
    ) async {
      store.close();
      store = Store.inMemory();
      bundles.waiting.add(copyOf(ann.profileCardFile()!));
      await start(tester);
      expect(find.byType(FirstStartScreen), findsOneWidget);
      expect(find.byType(PersonScreen), findsNothing);
      expect(store.currentSeq(), 0, reason: 'nothing kept before the choice');

      await tap(tester, find.byKey(const ValueKey('first-new')));
      await tap(tester, find.text('Start'));
      expect(store.ownProfile, isNotNull);
      expect(shownPerson(tester).id, annId());
    });

    testWidgets('waits behind the App Lock, then opens', (tester) async {
      store
        ..setPin('2468', iterations: 10)
        ..appLockOn = true;
      await start(tester, lock: FakeBiometrics(can: false));
      bundles.open(copyOf(ann.profileCardFile()!));
      await tester.pumpAndSettle();
      expect(find.byType(PersonScreen), findsNothing);
      expect(store.peopleShown, isEmpty);

      await tester.enterText(find.byKey(const ValueKey('lockPin')), '2468');
      await tap(tester, find.byKey(const ValueKey('unlockPin')));
      expect(shownPerson(tester).id, annId());
    });
  });

  group('a Profile as an AXT file opened from another app (obf-1332)', () {
    /// Ann's Profile as the AXT file "Send my Profile" writes.
    Future<Uint8List> annsFile(WidgetTester tester) async =>
        (await tester.runAsync(() => AxtFiles(ann).writeProfile()))!;

    testWidgets('opens the person\'s Profile, not verified, with the '
        'picture and "Send yours back", never the page of records', (
      tester,
    ) async {
      ann.setOwnProfilePicture(squareProfilePicture(halvesPng)!);
      final bytes = await annsFile(tester);
      await start(tester);
      final path = copyOf(bytes);
      bundles.open(path);
      await tester.pumpAndSettle();
      expect(find.byType(AxtOpenScreen), findsNothing);
      expect(shownPerson(tester).id, annId());
      expect(shownPerson(tester).offerBack, isTrue);
      expect(store.personVerified(annId()), isFalse);
      expect(store.personShown(annId()).picture, isNotNull);
      expect(File(path).existsSync(), isFalse);

      // "Send yours back" answers with an AXT file too.
      await tap(tester, find.byKey(const ValueKey('send-back')));
      expect(bundles.shared.single, '${dir.path}/Ben.axt');
      final back = AxtFiles(ann).openProfiles(await sharedAxt(tester, ann));
      expect(
        [for (final o in back) (o.taken, o.offerBack)],
        [(CardTaken.added, false)],
      );
    });

    testWidgets('the own one adds nothing and says so', (tester) async {
      final bytes = (await tester.runAsync(
        () => AxtFiles(store).writeProfile(),
      ))!;
      await start(tester);
      bundles.open(copyOf(bytes));
      await tester.pumpAndSettle();
      expect(find.byType(AxtOpenScreen), findsNothing);
      await expectFailure(
        tester,
        'Nobody was added from the card.',
        title: 'Nobody added',
        cause: 'This is your own Profile card.',
        fix: 'To add someone, open their card, not yours.',
      );
      expect(store.peopleShown, isEmpty);
    });

    testWidgets('an old card file still opens as before', (tester) async {
      await start(tester);
      bundles.open(copyOf(ann.profileCardFile()!));
      await tester.pumpAndSettle();
      expect(shownPerson(tester).id, annId());
      expect(store.personVerified(annId()), isFalse);
    });
  });

  group('the own Profile\'s code for an exchange nearby (obf-1332)', () {
    testWidgets('shows the small code and that both Devices need the same '
        'network; the person who scanned it opens, not verified, and the '
        'page stops listening', (tester) async {
      final showing = FakeShowing();
      await start(tester);
      await push(
        tester,
        ProfileQrScreen(store: store, open: (_) async => showing),
      );
      expect(find.byKey(const ValueKey('profile-qr')), findsOneWidget);
      expect(
        find.text(
          'Both Devices need the same network, such as the same Wi-Fi.',
        ),
        findsOneWidget,
      );
      expect(showing.closed, isFalse);

      final taken = store.openProfileCardText(ann.profileCardText()!);
      showing.controller.add(
        ProfileExchanged(
          ProfileExchangeEnd.exchanged,
          taken: (taken: taken.taken, id: taken.id, offerBack: false),
          sent: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ProfileQrScreen), findsNothing);
      expect(shownPerson(tester).id, annId());
      expect(shownPerson(tester).offerBack, isFalse);
      expect(store.personVerified(annId()), isFalse);
      expect(
        find.text('The other person has your Profile now too.'),
        findsOneWidget,
      );
      expect(showing.closed, isTrue);
    });

    testWidgets('a connection that brought nothing says so and the page '
        'stays', (tester) async {
      final showing = FakeShowing();
      await start(tester);
      await push(
        tester,
        ProfileQrScreen(store: store, open: (_) async => showing),
      );
      showing.controller.add(
        const ProfileExchanged(ProfileExchangeEnd.exchanged),
      );
      await tester.pumpAndSettle();
      await expectFailure(
        tester,
        'The Profiles were not exchanged.',
        title: 'Profiles not exchanged',
        cause: 'The other Device\'s Profile did not come.',
        fix: 'Put both Devices on the same network, then scan the code again.',
      );
      expect(find.byType(ProfileQrScreen), findsOneWidget);
    });

    testWidgets('one of the user\'s own Devices says so', (tester) async {
      final showing = FakeShowing();
      await start(tester);
      await push(
        tester,
        ProfileQrScreen(store: store, open: (_) async => showing),
      );
      showing.controller.add(
        const ProfileExchanged(ProfileExchangeEnd.ownDevice),
      );
      await tester.pumpAndSettle();
      await expectFailure(
        tester,
        'The Profiles were not exchanged.',
        title: 'Profiles not exchanged',
        cause: 'The other side is one of your own Devices.',
        fix: 'Exchange with the other person\'s Device instead.',
      );
      expect(find.byType(ProfileQrScreen), findsOneWidget);
    });

    testWidgets('no card here closes the page and says why', (tester) async {
      await start(tester);
      await push(
        tester,
        ProfileQrScreen(store: store, open: (_) async => null),
      );
      expect(find.byType(ProfileQrScreen), findsNothing);
      expect(find.text('Your Profile card could not be made.'), findsOneWidget);
    });

    testWidgets('no listening on the network closes the page and says why', (
      tester,
    ) async {
      await start(tester);
      await push(
        tester,
        ProfileQrScreen(
          store: store,
          open: (_) async => throw const SocketException('no network'),
        ),
      );
      expect(find.byType(ProfileQrScreen), findsNothing);
      await expectFailure(
        tester,
        'Your Profile\'s code cannot be shown now.',
        title: 'Not listening',
        cause: 'This phone could not listen on its local network.',
        fix: 'Connect to a Wi-Fi network and open the page again.',
      );
    });

    testWidgets('live on the loopback: a scan takes the shower verified, '
        'the shower takes the scanner not verified', (tester) async {
      // The exchange runs outside the widget test's fake time, both ends
      // on the loopback; the page then shows the shower's outcome as it
      // shows its own listening's.
      final (code, scanned, listened) = (await tester.runAsync(() async {
        final live = (await listenForProfiles(
          store,
          address: InternetAddress.loopbackIPv4,
        ))!;
        final listened = live.exchanged.first.timeout(
          const Duration(seconds: 30),
        );
        final scanned = await ProfileExchange.scan(ann, live.code);
        final outcome = await listened;
        await live.close();
        return (live.code, scanned, outcome);
      }))!;
      expect(code, isNotEmpty);
      expect(scanned.end, ProfileExchangeEnd.exchanged);
      expect(scanned.sent, isTrue);
      expect(ann.personVerified(benId()), isTrue);
      expect(listened.end, ProfileExchangeEnd.exchanged);
      expect(listened.taken?.taken, CardTaken.added);

      final showing = FakeShowing(code);
      await start(tester);
      await push(
        tester,
        ProfileQrScreen(store: store, open: (_) async => showing),
      );
      expect(find.byKey(const ValueKey('profile-qr')), findsOneWidget);
      showing.controller.add(listened);
      await tester.pumpAndSettle();
      expect(shownPerson(tester).id, annId());
      expect(store.personVerified(annId()), isFalse);
      expect(
        find.text('The other person has your Profile now too.'),
        findsOneWidget,
      );
      expect(showing.closed, isTrue);
    });
  });

  group('a scanned code for an exchange nearby (obf-1332)', () {
    testWidgets('exchanges both Profiles: theirs opens verified, and the top '
        'says that yours went too', (tester) async {
      pairing.text = 'AXT:EXCHANGE';
      final scans = <String>[];
      await start(tester);
      await push(
        tester,
        AddPersonScreen(
          store: store,
          scan: (s, code) async {
            scans.add(code);
            final taken = s.openProfileCardText(
              ann.profileCardText()!,
              inPerson: true,
            );
            return ProfileExchanged(
              ProfileExchangeEnd.exchanged,
              taken: (taken: taken.taken, id: taken.id, offerBack: false),
              sent: true,
            );
          },
        ),
      );
      await tap(tester, find.byKey(const ValueKey('add-person-scan')));
      expect(scans, ['AXT:EXCHANGE']);
      expect(find.byType(AddPersonScreen), findsNothing);
      expect(shownPerson(tester).id, annId());
      expect(shownPerson(tester).offerBack, isFalse);
      expect(store.personVerified(annId()), isTrue);
      expect(
        find.text('The other person has your Profile now too.'),
        findsOneWidget,
      );
    });

    testWidgets('says while it runs, and when theirs came but yours did not', (
      tester,
    ) async {
      pairing.text = 'AXT:EXCHANGE';
      final gate = Completer<ProfileExchanged>();
      await start(tester);
      await push(
        tester,
        AddPersonScreen(store: store, scan: (_, _) => gate.future),
      );
      await tester.tap(find.byKey(const ValueKey('add-person-scan')));
      await tester.pump();
      await tester.pump();
      expect(find.text('Exchanging Profiles…'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('add-person-open')))
            .onPressed,
        isNull,
      );
      final taken = store.openProfileCardText(
        ann.profileCardText()!,
        inPerson: true,
      );
      gate.complete(
        ProfileExchanged(
          ProfileExchangeEnd.exchanged,
          taken: (taken: taken.taken, id: taken.id, offerBack: false),
        ),
      );
      await tester.pumpAndSettle();
      expect(shownPerson(tester).id, annId());
      expect(
        find.text('Your Profile did not reach the other person.'),
        findsOneWidget,
      );
    });

    for (final (end, cause, fix) in [
      (
        ProfileExchangeEnd.notConnected,
        'The other Device could not be reached.',
        'Put both Devices on the same network, then scan the code again.',
      ),
      (
        ProfileExchangeEnd.ownDevice,
        'The other side is one of your own Devices.',
        'Exchange with the other person\'s Device instead.',
      ),
      (
        ProfileExchangeEnd.noCode,
        'This QR code holds no Profile, or it was changed on the way.',
        'Scan the QR code under Show my QR on the other person\'s Profile '
            'page.',
      ),
    ]) {
      testWidgets('${end.name} says why and the page stays', (tester) async {
        pairing.text = 'AXT:EXCHANGE';
        await start(tester);
        await push(
          tester,
          AddPersonScreen(
            store: store,
            scan: (_, _) async => ProfileExchanged(end),
          ),
        );
        await tap(tester, find.byKey(const ValueKey('add-person-scan')));
        await expectFailure(
          tester,
          'The Profiles were not exchanged.',
          title: 'Profiles not exchanged',
          cause: cause,
          fix: fix,
        );
        expect(find.byType(AddPersonScreen), findsOneWidget);
        expect(store.peopleShown, isEmpty);
      });
    }

    testWidgets('a scan that breaks off says why and the page stays', (
      tester,
    ) async {
      pairing.text = 'AXT:EXCHANGE';
      await start(tester);
      await push(
        tester,
        AddPersonScreen(
          store: store,
          scan: (_, _) async => throw StateError('broke off'),
        ),
      );
      await tap(tester, find.byKey(const ValueKey('add-person-scan')));
      expect(find.text('Exchanging Profiles…'), findsNothing);
      await expectFailure(
        tester,
        'The Profiles were not exchanged.',
        title: 'Profiles not exchanged',
        cause: 'The other Device could not be reached.',
        fix: 'Put both Devices on the same network, then scan the code again.',
      );
      expect(find.byType(AddPersonScreen), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const ValueKey('add-person-scan')),
            )
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('a code in a picture exchanges nothing: it would verify '
        'without the person there', (tester) async {
      pairing.text = 'AXT:EXCHANGE';
      final scans = <String>[];
      await start(tester);
      await push(
        tester,
        AddPersonScreen(
          store: store,
          scan: (_, code) async {
            scans.add(code);
            return const ProfileExchanged(ProfileExchangeEnd.notConnected);
          },
        ),
      );
      await tap(tester, find.byKey(const ValueKey('add-person-picture')));
      expect(scans, isEmpty);
      await expectFailure(
        tester,
        'The Profiles were not exchanged.',
        title: 'Profiles not exchanged',
        cause: 'This QR code holds no Profile, or it was changed on the way.',
        fix:
            'Scan the QR code under Show my QR on the other person\'s Profile '
            'page.',
      );
      expect(store.peopleShown, isEmpty);
    });

    testWidgets('no card here says why', (tester) async {
      pairing.text = 'AXT:EXCHANGE';
      await start(tester);
      await push(
        tester,
        AddPersonScreen(
          store: store,
          scan: (_, _) async =>
              const ProfileExchanged(ProfileExchangeEnd.noCard),
        ),
      );
      await tap(tester, find.byKey(const ValueKey('add-person-scan')));
      expect(find.text('Your Profile card could not be made.'), findsOneWidget);
      expect(find.byType(AddPersonScreen), findsOneWidget);
    });

    testWidgets('an old card QR goes the old way, no exchange', (tester) async {
      pairing.text = ann.profileCard();
      final scans = <String>[];
      await start(tester);
      await push(
        tester,
        AddPersonScreen(
          store: store,
          scan: (_, code) async {
            scans.add(code);
            return const ProfileExchanged(ProfileExchangeEnd.noCode);
          },
        ),
      );
      await tap(tester, find.byKey(const ValueKey('add-person-scan')));
      expect(scans, isEmpty);
      expect(shownPerson(tester).id, annId());
      expect(store.personVerified(annId()), isTrue);
    });

    testWidgets('live on the loopback: the scanned phone\'s code exchanges '
        'both Profiles, pictures included', (tester) async {
      ann.setOwnProfilePicture(squareProfilePicture(halvesPng)!);
      store.setOwnProfilePicture(squareProfilePicture(halvesPng)!);
      final shower = (await tester.runAsync(
        () =>
            ProfileExchange.listen(ann, address: InternetAddress.loopbackIPv4),
      ))!;
      pairing.text = shower.code;
      final shown = <ProfileExchanged>[];
      // The live scan runs outside the widget test's fake time; the page
      // then shows its outcome as its own scan does.
      final outcome = (await tester.runAsync(() async {
        final listened = shower.exchanged.first;
        final scanned = await scanProfileCode(store, shower.code);
        shown.add(await listened.timeout(const Duration(seconds: 30)));
        await shower.close();
        return scanned;
      }))!;
      final scans = <String>[];
      await start(tester);
      await push(
        tester,
        AddPersonScreen(
          store: store,
          scan: (_, code) async {
            scans.add(code);
            return outcome;
          },
        ),
      );
      await tap(tester, find.byKey(const ValueKey('add-person-scan')));
      expect(scans, [shower.code]);
      expect(outcome.end, ProfileExchangeEnd.exchanged);
      expect(outcome.sent, isTrue);
      expect(shownPerson(tester).id, annId());
      expect(store.personVerified(annId()), isTrue);
      expect(store.personShown(annId()).picture, isNotNull);
      expect(
        find.text('The other person has your Profile now too.'),
        findsOneWidget,
      );
      expect(shown.single.taken?.taken, CardTaken.added);
      expect(ann.personVerified(benId()), isFalse);
      expect(ann.personShown(benId()).picture, isNotNull);
    });
  });

  testWidgets('the Profile page lists the card actions under the code', (
    tester,
  ) async {
    await start(tester);
    await openProfilePage(tester);
    expect(find.byType(ProfileScreen), findsOneWidget);
    final code = tester.getTopLeft(find.byKey(const ValueKey('profileCode')));
    final send = tester.getTopLeft(find.byKey(const ValueKey('sendProfile')));
    final qr = tester.getTopLeft(find.byKey(const ValueKey('showProfileQr')));
    expect(code.dy, lessThan(send.dy));
    expect(send.dy, lessThan(qr.dy));
  });
}
