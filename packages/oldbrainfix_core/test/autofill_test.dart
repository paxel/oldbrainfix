import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'ask_tools_test.dart' show ticking;
import 'people_test.dart' show device;
import 'shared_areas_test.dart' as shared show exchange, ticking;

void main() {
  late Store store;
  late Notes notes;
  late Logins logins;
  final now = DateTime.utc(2026, 3, 1, 12);

  setUp(() {
    store = ticking();
    notes = Notes(store);
    logins = Logins(store);
  });

  /// A Login named [name] with [addresses], its username and password.
  String login(String name, List<String> addresses, {String? otp}) {
    final id = notes.capture(name).id;
    logins.make(id);
    final short = name.split('\n').first;
    logins.setUsername(id, '$short user');
    logins.setPassword(id, '$short pass');
    logins.setAddresses(id, addresses);
    if (otp != null) logins.setOneTimeCode(id, otp);
    return id;
  }

  List<String> offered(String package, [String? webDomain]) => [
    for (final match in Autofill.matches(
      store,
      package: package,
      webDomain: webDomain,
      now: now,
    ))
      match.noteId,
  ];

  test('an app is offered the Logins naming its package', () {
    final bank = login('Bank', ['androidapp://de.bank.app', 'bank.de']);
    login('Shop', ['androidapp://com.shop']);
    expect(offered('de.bank.app'), [bank]);
    expect(offered(' DE.Bank.App '), [bank]);
    expect(offered('de.bank'), isEmpty);
  });

  test('an app that is no browser is not believed with a web domain', () {
    login('Bank', ['https://bank.de/login']);
    expect(offered('com.evil.app', 'bank.de'), isEmpty);
  });

  test('a browser is offered the Logins of the page\'s domain and of the '
      'domains it lies under', () {
    final bank = login('Bank', ['https://www.bank.de/login']);
    final shop = login('Shop', ['shop.example.org']);
    login('Other', ['notbank.de']);
    expect(offered('com.android.chrome', 'bank.de'), [bank]);
    expect(offered('org.mozilla.firefox', 'online.bank.de'), [bank]);
    expect(offered('com.android.chrome', 'WWW.Bank.DE.'), [bank]);
    expect(offered('com.android.chrome', 'example.org'), isEmpty);
    expect(offered('com.android.chrome', 'shop.example.org'), [shop]);
    expect(offered('com.android.chrome'), isEmpty);
  });

  test('a browser\'s own package is no web page', () {
    login('Chrome', ['androidapp://com.android.chrome']);
    expect(offered('com.android.chrome'), isEmpty);
  });

  test('trashed Notes and Notes that are no Login are not offered', () {
    final gone = login('Old', ['androidapp://de.bank.app']);
    notes.trash(gone);
    notes.capture('androidapp://de.bank.app');
    expect(offered('de.bank.app'), isEmpty);
  });

  test('the name, username, password and one-time code are given', () {
    const link = 'otpauth://totp/Bank:%20emil?secret=JBSWY3DP';
    login('Bank\nCustomer 4711', ['androidapp://de.bank.app'], otp: link);
    final [match] = Autofill.matches(store, package: 'de.bank.app', now: now);
    expect(match.name, 'Bank');
    expect(match.username, 'Bank user');
    expect(match.password, 'Bank pass');
    expect(match.code, OneTimeCode.parse(link).code(now));
  });

  test('a one-time code this app computes none of is left out', () {
    login('Bank', [
      'androidapp://de.bank.app',
    ], otp: 'otpauth://hotp/B?secret=JBSWY3DP');
    final [match] = Autofill.matches(store, package: 'de.bank.app', now: now);
    expect(match.code, isNull);
    expect(match.password, 'Bank pass');
  });

  group('saving a form (obf-1263)', () {
    ({AutofillSaved saved, String? noteId}) save(
      String package, {
      String? webDomain,
      String? username,
      String password = 'new pass',
      String? appName,
      Store? on,
    }) => Autofill.save(
      on ?? store,
      package: package,
      webDomain: webDomain,
      username: username,
      password: password,
      appName: appName,
    );

    test('the Login of the page and username gets the new password', () {
      final bank = login('Bank', ['https://www.bank.de/login']);
      final result = save(
        'com.android.chrome',
        webDomain: 'online.bank.de',
        username: '  BANK user ',
      );
      expect(result, (saved: AutofillSaved.updated, noteId: bank));
      expect(logins.byNote(bank)!.password, 'new pass');
    });

    test('the same password again changes nothing', () {
      final bank = login('Bank', ['androidapp://de.bank.app']);
      final before = store.loggedHistory(bank).length;
      expect(
        save('de.bank.app', username: 'Bank user', password: 'Bank pass'),
        (saved: AutofillSaved.unchanged, noteId: bank),
      );
      expect(store.loggedHistory(bank).length, before);
    });

    test('of two Logins of one username the newest is changed', () {
      login('Old', ['androidapp://de.bank.app']);
      logins.setUsername(notes.all().single.id, 'emil');
      final newer = login('New', ['androidapp://de.bank.app']);
      logins.setUsername(newer, 'emil');
      expect(save('de.bank.app', username: 'emil').noteId, newer);
    });

    test('another username makes a new Login in Unsorted', () {
      final bank = login('Bank', ['https://bank.de']);
      final result = save(
        'org.mozilla.firefox',
        webDomain: 'WWW.Bank.DE',
        username: 'emil',
      );
      expect(result.saved, AutofillSaved.made);
      final made = result.noteId!;
      expect(made, isNot(bank));
      final note = notes.byId(made)!;
      expect(NoteKinds.name(note.text), 'bank.de');
      expect(note.isUnsorted, isTrue);
      final saved = logins.byNote(made)!;
      expect(saved.username, 'emil');
      expect(saved.password, 'new pass');
      expect(saved.addresses, ['https://bank.de']);
      expect(logins.byNote(bank)!.password, 'Bank pass');
    });

    test('an app\'s new Login is named after the app and names its '
        'package', () {
      final result = save('de.bank.app', username: 'emil', appName: ' Bank ');
      final made = result.noteId!;
      expect(NoteKinds.name(notes.byId(made)!.text), 'Bank');
      expect(logins.byNote(made)!.addresses, ['androidapp://de.bank.app']);
      final unnamed = save('com.shop', username: 'emil').noteId!;
      expect(NoteKinds.name(notes.byId(unnamed)!.text), 'com.shop');
    });

    test('without a username the only Login of the app is changed', () {
      final bank = login('Bank', ['androidapp://de.bank.app']);
      expect(save('de.bank.app'), (saved: AutofillSaved.updated, noteId: bank));
    });

    test('without a username and two Logins of the app a new Login '
        'without one is made', () {
      login('One', ['androidapp://de.bank.app']);
      login('Two', ['androidapp://de.bank.app']);
      final result = save('de.bank.app');
      expect(result.saved, AutofillSaved.made);
      expect(logins.byNote(result.noteId!)!.username, isNull);
    });

    test('a page is believed only from a browser', () {
      login('Bank', ['https://bank.de']);
      final result = save('com.evil.app', webDomain: 'bank.de', username: 'x');
      expect(result.saved, AutofillSaved.made);
      expect(logins.byNote(result.noteId!)!.addresses, [
        'androidapp://com.evil.app',
      ]);
      expect(
        save('com.android.chrome', username: 'x').saved,
        AutofillSaved.none,
      );
    });

    test('no password, or one of two lines, saves nothing', () {
      expect(save('de.bank.app', password: '').saved, AutofillSaved.none);
      expect(save('de.bank.app', password: 'a\nb').saved, AutofillSaved.none);
      expect(notes.all(), isEmpty);
    });

    test('a Login this Device may not change is refused', () {
      final clock = shared.ticking();
      final ann = device(clock, 'Ann');
      final ben = device(clock, 'Ben');
      final area = ann.share(Places(ann).addArea('Household').id);
      shared.exchange(ben, ann, inviting: Invite(area, role: AreaRole.member));
      final id = Notes(ann).capture('Bank', place: area).id;
      Logins(ann)
        ..make(id)
        ..setUsername(id, 'emil')
        ..setAddresses(id, ['androidapp://de.bank.app']);
      shared.exchange(ben, ann);
      expect(save('de.bank.app', username: 'emil', on: ben), (
        saved: AutofillSaved.refused,
        noteId: id,
      ));
      expect(Logins(ben).byNote(id)!.password, isNull);
    });

    test('the first Login a save makes is offered an Area for passwords '
        'once', () {
      final made = save('de.bank.app', username: 'emil').noteId!;
      expect(Autofill.takeFirstLogin(store), made);
      expect(Autofill.takeFirstLogin(store), isNull);
      save('com.shop', username: 'emil');
      expect(Autofill.takeFirstLogin(store), isNull);
    });
  });
}
