import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

import 'ask_tools_test.dart' show ticking;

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
}
