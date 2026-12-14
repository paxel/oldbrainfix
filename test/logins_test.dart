import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oldbrainfix/src/agenda_screen.dart';
import 'package:oldbrainfix/src/app.dart';
import 'package:oldbrainfix/src/covered_text.dart';
import 'package:oldbrainfix/src/login_view.dart';
import 'package:oldbrainfix/src/note_editor_screen.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'editor_actions.dart';
import 'reveal.dart';
import 'open_settings.dart';

/// A Login on the phone (obf-1195, ADR 0064): the kind badge makes one of
/// a Plain Note and back; its page shows its addresses, its username and
/// its password covered until a tap; Copy takes the password off the
/// clipboard after 30 seconds; the generator makes one of 20 characters;
/// the first Login offers the Area for passwords; a card never shows the
/// password.
void main() {
  late Store store;
  late Notes notes;
  late Places places;
  late Logins logins;
  var now = DateTime.utc(2026, 12, 3, 8);

  const text =
      'Mail\nuser: emil\npass: geheim1\nhttps://mail.example.com\n'
      'The old account';

  setUp(() {
    now = DateTime.utc(2026, 12, 3, 8);
    store = Store.inMemory(clock: () => now)
      ..starterSetOffered = true
      ..alarmSetupDone = true;
    // Every group of the editor's bar open, as left (obf-1239).
    openEditorGroups(store);
    notes = Notes(store);
    places = Places(store);
    logins = Logins(store);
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

  /// Opens the editor of the Note [id] from the Agenda, on a phone-tall
  /// page.
  Future<void> edit(WidgetTester tester, String id) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    final agenda = tester.element(find.byType(AgendaScreen));
    unawaited(openNote(agenda, notes, places, notes.byId(id)!));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditorScreen), findsOneWidget);
  }

  /// Picks [kind] in the kind badge.
  Future<void> pickKind(WidgetTester tester, NoteKind kind) async {
    await tap(tester, key('badge-kind'));
    await tap(tester, key('kind-${kind.name}'));
  }

  /// A Login made of [text], as the badge makes it, without the offer.
  String login() {
    final id = notes.capture(text).id;
    logins.make(id);
    return id;
  }

  /// The clipboard of the platform, as [held] says.
  void clipboard(WidgetTester tester, List<String?> held) {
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
  }

  Finder coverOf(String covered) =>
      find.descendant(of: key(covered), matching: find.byType(CoveredWords));

  testWidgets('the kind badge makes a Plain Note a Login: its user, pass '
      'and address lines fill the fields, the rest stays its name and '
      'description; the password shows only while tapped', (tester) async {
    final id = notes.capture(text).id;
    await edit(tester, id);
    await pickKind(tester, NoteKind.login);
    // The first Login offers the Area; Not now leaves it where it is.
    expect(key('passwords-area-offer'), findsOneWidget);
    await tap(tester, key('passwords-area-not-now'));
    expect(logins.isLogin(id), isTrue);
    final made = logins.byNote(id)!;
    expect(made.username, 'emil');
    expect(made.password, 'geheim1');
    expect(made.addresses, ['https://mail.example.com']);
    expect(notes.byId(id)!.text, 'Mail\nThe old account');
    expect(store.areaOf(id), isNull);

    expect(key('login-section'), findsOneWidget);
    expect(
      find.descendant(of: key('login-username'), matching: find.text('emil')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: key('login-address-0'),
        matching: find.text('https://mail.example.com'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: key('login-one-time-code'),
        matching: find.text('Not set up'),
      ),
      findsOneWidget,
    );
    // The fields come before the description.
    expect(
      tester.getTopLeft(key('note-description-folded')).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(key('login-section')).dy),
    );
    // Nowhere as words until its bar is tapped.
    expect(find.text('geheim1'), findsNothing);
    expect(find.textContaining('geheim1', findRichText: true), findsNothing);
    await tap(tester, coverOf('login-password-covered'));
    expect(find.text('geheim1'), findsOneWidget);
    // A tap on it covers it again.
    await tap(tester, find.text('geheim1'));
    expect(find.text('geheim1'), findsNothing);
    // So does the app going into the background.
    await tap(tester, coverOf('login-password-covered'));
    expect(find.text('geheim1'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('geheim1'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  /// The text the combo box [name] of "Make a Login" holds (obf-1287).
  String boxText(WidgetTester tester, String name) => tester
      .widget<TextField>(
        find.descendant(
          of: key('make-login-$name'),
          matching: find.byType(TextField),
        ),
      )
      .controller!
      .text;

  testWidgets('Make a Login offers every line of the Note in each box, '
      'starts on what the Kind badge fills, and makes the Login of what is '
      'picked and typed (obf-1287)', (tester) async {
    final id = notes.capture(text).id;
    await edit(tester, id);
    await tap(tester, key('editor-make-login'));
    expect(find.text('Make a Login'), findsOneWidget);
    expect(boxText(tester, 'address'), 'https://mail.example.com');
    expect(boxText(tester, 'username'), 'emil');
    expect(boxText(tester, 'password'), 'geheim1');

    // Its list offers every line, the name and the description's too,
    // though the box holds a value already.
    // Typed in place of a line.
    await tester.enterText(
      find.descendant(
        of: key('make-login-username'),
        matching: find.byType(TextField),
      ),
      'typed 2',
    );
    await tester.pumpAndSettle();
    // A tap beside the boxes closes the list typing opened.
    await tap(tester, find.text('Make a Login'));
    await tap(
      tester,
      find.descendant(
        of: key('make-login-password'),
        matching: find.byType(TextField),
      ),
    );
    for (final line in [
      'Mail',
      'user: emil',
      'pass: geheim1',
      'https://mail.example.com',
      'The old account',
    ]) {
      expect(
        find.widgetWithText(MenuItemButton, line),
        findsWidgets,
        reason: line,
      );
    }
    await tap(
      tester,
      find.widgetWithText(MenuItemButton, 'The old account').last,
    );
    expect(boxText(tester, 'password'), 'The old account');
    await tap(tester, key('make-login-create'));
    // The first Login offers the Area, as the Kind badge's does.
    expect(key('passwords-area-offer'), findsOneWidget);
    await tap(tester, key('passwords-area-not-now'));
    final made = logins.byNote(id)!;
    expect(made.username, 'typed 2');
    expect(made.password, 'The old account');
    expect(made.addresses, ['https://mail.example.com']);
    // The password's line left the text (ADR 0064).
    expect(notes.byId(id)!.text, 'Mail');
    expect(key('login-section'), findsOneWidget);
    // A Login is offered no Make a Login.
    expect(key('editor-make-login'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Make a Login left by Cancel leaves the Note plain '
      '(obf-1287)', (tester) async {
    final id = notes.capture('Shop').id;
    await edit(tester, id);
    await tap(tester, key('editor-make-login'));
    expect(boxText(tester, 'address'), '');
    expect(boxText(tester, 'username'), '');
    expect(boxText(tester, 'password'), '');
    await tap(tester, find.text('Cancel'));
    expect(logins.isLogin(id), isFalse);
    expect(key('editor-make-login'), findsOneWidget);
  });

  testWidgets('Copy puts the password on the clipboard and takes it off '
      'after 30 seconds, unless something else was copied since', (
    tester,
  ) async {
    final held = <String?>[null];
    clipboard(tester, held);
    final id = login();
    await edit(tester, id);
    await tap(tester, key('login-password-copy'));
    expect(held.last, 'geheim1');
    expect(key('login-copied'), findsOneWidget);
    await tester.pump(const Duration(seconds: 29));
    expect(held.last, 'geheim1');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(held.last, '');
    expect(key('login-copied'), findsNothing);

    // Something copied in between stays.
    await tap(tester, key('login-password-copy'));
    expect(held.last, 'geheim1');
    held.add('a recipe');
    await tester.pump(SecretClipboard.clearAfter);
    await tester.pump();
    expect(held.last, 'a recipe');
    expect(key('login-copied'), findsNothing);
  });

  testWidgets('the generator makes a password of 20 characters, the kinds '
      'switched off left out, and Use sets it', (tester) async {
    final id = login();
    await edit(tester, id);
    await tap(tester, key('login-generate'));
    expect(find.byType(PasswordGeneratorScreen), findsOneWidget);
    String shown() =>
        tester.widget<SelectableText>(key('generated-password')).data!;
    expect(shown().length, 20);
    await tap(tester, key('generate-signs'));
    final made = shown();
    expect(made.length, 20);
    expect(made.split('').where(PasswordRules.signChars.contains), isEmpty);
    await tap(tester, key('generate-use'));
    expect(find.byType(PasswordGeneratorScreen), findsNothing);
    expect(logins.byNote(id)!.password, made);
    // Covered as the one before.
    expect(find.text(made), findsNothing);
  });

  testWidgets('the kind badge makes a Login a Plain Note again, its fields '
      'lines of its text', (tester) async {
    final id = login();
    await edit(tester, id);
    await pickKind(tester, NoteKind.plain);
    expect(logins.isLogin(id), isFalse);
    expect(
      notes.byId(id)!.text,
      'Mail\nuser: emil\npass: geheim1\nhttps://mail.example.com\n'
      'The old account',
    );
    expect(key('login-section'), findsNothing);
    // Up from the badges to the text, now a plain field.
    await tester.scrollUntilVisible(
      key('note-text'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(key('note-text'), findsOneWidget);
  });

  testWidgets('the first Login offers the Area Passwords: made, it is '
      'hidden from AI with the Login in it, and without a PIN it says it '
      'is not locked; the next Login offers it no more', (tester) async {
    final id = notes.capture(text).id;
    await edit(tester, id);
    await pickKind(tester, NoteKind.login);
    await tap(tester, key('passwords-area-make'));
    // No PIN here: not locked, and how to lock it.
    expect(key('passwords-area-not-locked'), findsOneWidget);
    await tap(tester, key('passwords-area-ok'));
    final area = places.areas().singleWhere((a) => a.name == 'Passwords');
    expect(area.icon, 'key');
    expect(store.areaOf(id), area.id);
    expect(store.isHiddenFromAi(area.id), isTrue);
    expect(store.isAreaLocked(area.id), isFalse);

    await tester.pageBack();
    await tester.pumpAndSettle();
    final next = notes.capture('Bank\nuser: anna').id;
    final agenda = tester.element(find.byType(AgendaScreen));
    unawaited(openNote(agenda, notes, places, notes.byId(next)!));
    await tester.pumpAndSettle();
    await pickKind(tester, NoteKind.login);
    expect(logins.isLogin(next), isTrue);
    expect(key('passwords-area-offer'), findsNothing);
  });

  testWidgets('a card shows the Login\'s name, username and first address, '
      'never its password', (tester) async {
    login();
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(OldBrainFixApp(store: store));
    await tester.pumpAndSettle();
    await swipeToAreas(tester);
    await tap(tester, find.byTooltip('All Notes'));
    expect(find.text('emil'), findsOneWidget);
    expect(find.text('https://mail.example.com'), findsOneWidget);
    expect(find.textContaining('geheim1', findRichText: true), findsNothing);
  });
}
