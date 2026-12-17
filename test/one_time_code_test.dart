import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/login_view.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix/src/pairing_platform.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'fake_photos.dart';
import 'open_settings.dart';
import 'reveal.dart';

/// Reads the QR code the test says, of any photo.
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

/// A Login's one-time code on the phone (obf-1196, ADR 0064): taken by
/// a pasted link, a secret alone or a scanned QR code, it shows the
/// current code openly with the seconds left and the next code when the
/// period is over; what is wrong with a link shows under the field;
/// a tap on the code copies it, with no Copy button, and takes it off
/// the clipboard after 30 seconds (obf-1296); Remove asks first.
void main() {
  late Store store;
  late Notes notes;
  late Places places;
  late Logins logins;
  late FakePhotos photos;
  late FakePairing pairing;
  var now = DateTime.utc(2026, 12, 3, 8, 0, 10);

  // RFC 6238's secret, "12345678901234567890" in base32.
  const secret = 'GEZDGNBVGY3DQOJQGEZDGNBVGY3DQOJQ';
  const link = 'otpauth://totp/Mail:emil?secret=$secret&issuer=Mail';

  setUp(() {
    now = DateTime.utc(2026, 12, 3, 8, 0, 10);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    notes = Notes(store);
    places = Places(store);
    logins = Logins(store);
    photos = FakePhotos(nextPhoto: onePixelPng);
    pairing = FakePairing();
  });
  tearDown(() => store.close());

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) await reveal(tester, finder);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// A Login named Mail, as the badge makes it, without the offer.
  String login() {
    final id = notes.capture('Mail\nuser: emil').id;
    logins.make(id);
    return id;
  }

  /// Opens the editor of the Note [id] from the Agenda, on a phone-tall
  /// page.
  Future<void> edit(WidgetTester tester, String id) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      OldBrainFixApp(store: store, photos: photos, pairing: pairing),
    );
    await tester.pumpAndSettle();
    final agenda = tester.element(find.byType(AgendaScreen));
    unawaited(openNote(agenda, notes, places, notes.byId(id)!));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  }

  /// Pastes [typed] into the field of Paste link and saves.
  Future<void> paste(WidgetTester tester, String typed) async {
    await tap(tester, key('login-code-paste'));
    await tester.enterText(key('login-code-field'), typed);
    await tester.pump();
    await tap(tester, key('login-field-save'));
  }

  final cancel = find.descendant(
    of: find.byType(AlertDialog),
    matching: find.text('Cancel'),
  );

  String shown(WidgetTester tester) =>
      tester.widget<Text>(key('login-code')).data!;

  String codeAt(DateTime at) => OneTimeCode.parse(link).code(at);

  testWidgets('a pasted link shows the code with the seconds left, and '
      'the next code once the period is over', (tester) async {
    final id = login();
    await edit(tester, id);
    expect(
      find.descendant(
        of: key('login-one-time-code'),
        matching: find.text('Not set up'),
      ),
      findsOneWidget,
    );
    await paste(tester, link);
    expect(key('login-code-field'), findsNothing);
    expect(logins.byNote(id)!.oneTimeCode, link);

    final first = codeAt(now);
    expect(shown(tester), oneTimeCodeShown(first));
    expect(shown(tester), matches(RegExp(r'^\d{3} \d{3}$')));
    expect(find.text('20 s left'), findsOneWidget);
    // Shown openly: no cover over it.
    expect(find.text(oneTimeCodeShown(first)), findsOneWidget);

    now = now.add(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('15 s left'), findsOneWidget);
    expect(shown(tester), oneTimeCodeShown(first));

    now = now.add(const Duration(seconds: 15));
    await tester.pump(const Duration(seconds: 1));
    final next = codeAt(now);
    expect(next, isNot(first));
    expect(shown(tester), oneTimeCodeShown(next));
    expect(find.text('30 s left'), findsOneWidget);
  });

  testWidgets('a secret alone becomes a link under the Login\'s name', (
    tester,
  ) async {
    final id = login();
    await edit(tester, id);
    await paste(tester, 'gezd gnbv gy3d qojq gezd gnbv gy3d qojq');
    expect(
      logins.byNote(id)!.oneTimeCode,
      'otpauth://totp/Mail?secret=$secret',
    );
    expect(shown(tester), oneTimeCodeShown(codeAt(now)));
  });

  testWidgets('a link no code is computed of shows why under the field and '
      'is not saved', (tester) async {
    final id = login();
    await edit(tester, id);
    await paste(tester, 'otpauth://hotp/Mail?secret=$secret&counter=1');
    expect(key('login-code-field'), findsOneWidget);
    expect(
      find.text(
        'This is a counter-based code (HOTP). Only codes that change with '
        'the time (TOTP) are supported.',
      ),
      findsOneWidget,
    );
    // Typing again takes the message away.
    await tester.enterText(key('login-code-field'), 'https://example.com');
    // The message fades out.
    await tester.pumpAndSettle();
    expect(find.textContaining('counter-based'), findsNothing);
    await tap(tester, key('login-field-save'));
    expect(
      find.text('This is neither an otpauth:// link nor a secret.'),
      findsOneWidget,
    );
    await tap(tester, cancel);
    expect(logins.byNote(id)!.oneTimeCode, isNull);
    expect(key('login-code'), findsNothing);
  });

  testWidgets('a link held that no code is computed of says so and why', (
    tester,
  ) async {
    final id = login();
    logins.setOneTimeCode(id, 'otpauth://totp/Mail?secret=$secret&digits=7');
    await edit(tester, id);
    expect(key('login-code'), findsNothing);
    expect(
      find.text('Set up, but no code can be computed from it.'),
      findsOneWidget,
    );
    expect(
      find.text('The link asks for codes of other than 6 or 8 digits.'),
      findsOneWidget,
    );
    expect(key('login-code-remove'), findsOneWidget);
  });

  /// The texts put on the faked clipboard, the last at the end.
  List<String?> fakeClipboard(WidgetTester tester) {
    final held = <String?>[null];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => switch (call.method) {
        'Clipboard.hasStrings' => {'value': held.last != null},
        'Clipboard.getData' => held.last == null ? null : {'text': held.last},
        'Clipboard.setData' => () {
          held.add((call.arguments as Map)['text'] as String?);
          return null;
        }(),
        _ => null,
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    return held;
  }

  testWidgets('a tap on the code puts it without its space on the '
      'clipboard and takes it off after 30 seconds; no Copy button '
      '(obf-1296)', (tester) async {
    final held = fakeClipboard(tester);
    final id = login();
    logins.setOneTimeCode(id, link);
    await edit(tester, id);
    expect(
      find.descendant(
        of: key('login-one-time-code'),
        matching: find.text('Copy'),
      ),
      findsNothing,
    );
    await tap(tester, key('login-code'));
    expect(held.last, codeAt(now));
    expect(key('login-code-copied'), findsOneWidget);
    // The password's line says nothing of it.
    expect(key('login-copied'), findsNothing);
    await tester.pump(const Duration(seconds: 29));
    expect(held.last, codeAt(now));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(held.last, '');
    expect(key('login-code-copied'), findsNothing);
  });

  testWidgets('Remove asks first; Cancel keeps the code, Remove takes it '
      'off', (tester) async {
    final id = login();
    logins.setOneTimeCode(id, link);
    await edit(tester, id);
    await tap(tester, key('login-code-remove'));
    expect(key('login-code-remove-ask'), findsOneWidget);
    await tap(tester, cancel);
    expect(logins.byNote(id)!.oneTimeCode, link);
    expect(key('login-code'), findsOneWidget);

    await tap(tester, key('login-code-remove'));
    await tap(tester, key('login-code-remove-yes'));
    expect(logins.byNote(id)!.oneTimeCode, isNull);
    expect(key('login-code'), findsNothing);
    expect(key('login-code-remove'), findsNothing);
    await tester.scrollUntilVisible(
      key('login-one-time-code'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.descendant(
        of: key('login-one-time-code'),
        matching: find.text('Not set up'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a scanned QR code sets the code; one that holds no '
      'one-time code or a photo without one says so under the field', (
    tester,
  ) async {
    final id = login();
    await edit(tester, id);

    pairing.text = null;
    await tap(tester, key('login-code-scan'));
    expect(photos.taken, 1);
    expect(
      find.descendant(
        of: key('login-code-problem'),
        matchRoot: true,
        matching: find.text('No QR code was found in the picture.'),
      ),
      findsOneWidget,
    );

    pairing.text = 'obf:pair:something';
    await tap(tester, key('login-code-scan'));
    expect(
      find.descendant(
        of: key('login-code-problem'),
        matchRoot: true,
        matching: find.text('This is neither an otpauth:// link nor a secret.'),
      ),
      findsOneWidget,
    );
    expect(logins.byNote(id)!.oneTimeCode, isNull);

    // The camera closed without a photo: nothing changes.
    photos.nextPhoto = null;
    await tap(tester, key('login-code-scan'));
    expect(pairing.read, hasLength(2));

    photos.nextPhoto = onePixelPng;
    pairing.text = link;
    await tap(tester, key('login-code-scan'));
    expect(logins.byNote(id)!.oneTimeCode, link);
    expect(shown(tester), oneTimeCodeShown(codeAt(now)));
    expect(key('login-code-problem'), findsNothing);

    // A QR code in a picture, such as a screenshot, is read as well.
    const other = 'otpauth://totp/Mail?secret=JBSWY3DPEHPK3PXP&digits=8';
    photos.nextPicked = [onePixelPng];
    pairing.text = other;
    await tap(tester, key('login-code-picture'));
    expect(photos.picks, 1);
    expect(logins.byNote(id)!.oneTimeCode, other);
    expect(shown(tester), matches(RegExp(r'^\d{4} \d{4}$')));
  });

  testWidgets('a Login opened on its detailed card, not edited, shows its '
      'one-time code with the seconds left, and the next code once the '
      'period is over; the compact card shows it too (obf-1294, obf-1322)', (
    tester,
  ) async {
    final id = login();
    logins.setPassword(id, 'geheim1');
    // As a scanned QR code sets it.
    logins.setOneTimeCode(id, link);
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));
    expect(find.byType(NoteEditorScreen), findsNothing);

    final row = key('card-login-code');
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.text('One-time code')),
      findsOneWidget,
    );
    final first = codeAt(now);
    expect(
      find.descendant(of: row, matching: find.text(oneTimeCodeShown(first))),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('20 s left')),
      findsOneWidget,
    );
    expect(find.textContaining('geheim1', findRichText: true), findsNothing);

    now = now.add(const Duration(seconds: 20));
    await tester.pump(const Duration(seconds: 1));
    final next = codeAt(now);
    expect(next, isNot(first));
    expect(
      find.descendant(of: row, matching: find.text(oneTimeCodeShown(next))),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('30 s left')),
      findsOneWidget,
    );

    // A tap switches the card to its compact view: its glance, and the
    // code with the seconds left as on the detailed card (obf-1322).
    await tap(tester, find.text('Mail'));
    expect(find.text('emil'), findsOneWidget);
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.text(oneTimeCodeShown(next))),
      findsOneWidget,
    );
    expect(find.textContaining('geheim1', findRichText: true), findsNothing);
  });

  testWidgets('a tap on the code of the detailed card copies it and says '
      'so, the card staying detailed; a tap beside it still switches the '
      'view (obf-1296)', (tester) async {
    final held = fakeClipboard(tester);
    final id = login();
    logins.setOneTimeCode(id, link);
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));

    final row = key('card-login-code');
    expect(find.descendant(of: row, matching: find.text('Copy')), findsNothing);
    await tap(tester, find.descendant(of: row, matching: key('login-code')));
    expect(held.last, codeAt(now));
    expect(key('card-login-code-copied'), findsOneWidget);
    expect(row, findsOneWidget);
    expect(find.byType(NoteEditorScreen), findsNothing);

    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(held.last, '');
    expect(key('card-login-code-copied'), findsNothing);

    // The compact card keeps the code (obf-1322).
    await tap(tester, find.text('Mail'));
    expect(row, findsOneWidget);
  });
}
