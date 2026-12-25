import 'account_notes.dart';
import 'logins.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'one_time_codes.dart';
import 'schedule.dart';
import 'store.dart';

/// A Login offered to fill a form of another app or a web page
/// (obf-1197): what the phone's Autofill service fills in.
class AutofillLogin {
  /// The Note that is the Login.
  final String noteId;

  /// Its name, the first line of its Note.
  final String name;
  final String? username;
  final String? password;

  /// Its one-time code at the time asked for; null for none, or for a
  /// link this app computes no code of.
  final String? code;

  const AutofillLogin({
    required this.noteId,
    required this.name,
    this.username,
    this.password,
    this.code,
  });
}

/// A payment card offered to fill a payment form of another app or a
/// web page (obf-1379, ADR 0093): what the phone's Autofill service fills
/// in.
class AutofillCard {
  /// The Note that is the Account keeping the card.
  final String noteId;

  /// The Account's name, the first line of its Note.
  final String name;

  /// Its digits ([AccountCards.numberOf]).
  final String number;

  /// The month it expires, 1 to 12; null without an expiry.
  final int? expiryMonth;

  /// The year it expires, of four digits; null without an expiry.
  final int? expiryYear;
  final String? nameOnCard;
  final String? code;

  /// Whether it has expired on the day asked for.
  final bool expired;

  const AutofillCard({
    required this.noteId,
    required this.name,
    required this.number,
    this.expiryMonth,
    this.expiryYear,
    this.nameOnCard,
    this.code,
    this.expired = false,
  });
}

/// What a save of a form of another app or a web page did (obf-1263).
enum AutofillSaved {
  /// A new Login was made in Unsorted.
  made,

  /// The password of a Login there was changed.
  updated,

  /// A Login there holds that password already.
  unchanged,

  /// The Login that matches may not be changed on this Device.
  refused,

  /// Nothing to save: no password, or no app or page to save it for.
  none,
}

/// Which Logins a form of another app or a web page is offered
/// (obf-1197). An app gets the Logins with its package as an address
/// ([LoginKeys.appScheme]); a browser of [browsers] showing a web page
/// gets the Logins of the page's domain or a domain it lies under. Any
/// other app's word for a web domain is not believed, so it cannot ask
/// for a bank's password by naming the bank's domain.
abstract final class Autofill {
  /// The Android browsers whose web domain is believed.
  static const browsers = {
    'app.vanadium.browser',
    'com.android.chrome',
    'com.brave.browser',
    'com.chrome.beta',
    'com.chrome.canary',
    'com.chrome.dev',
    'com.duckduckgo.mobile.android',
    'com.ecosia.android',
    'com.kiwibrowser.browser',
    'com.microsoft.emmx',
    'com.opera.browser',
    'com.opera.mini.native',
    'com.sec.android.app.sbrowser',
    'com.vivaldi.browser',
    'org.chromium.chrome',
    'org.mozilla.fenix',
    'org.mozilla.fennec_fdroid',
    'org.mozilla.firefox',
    'org.mozilla.firefox_beta',
    'org.mozilla.focus',
    'us.spotco.fennec_dos',
  };

  /// The Logins of [store] neither trashed nor merged that the app
  /// [package] is offered, showing the web page of [webDomain] when it
  /// is a browser; newest capture first, each with its one-time code at
  /// [now]. Locked Areas are not left out: the fill asks for the
  /// fingerprint or PIN before it asks this.
  static List<AutofillLogin> matches(
    Store store, {
    required String package,
    String? webDomain,
    required DateTime now,
  }) {
    final app = _lower(package.trim());
    if (app.isEmpty) return const [];
    final browser = browsers.contains(app);
    final domain = browser ? _host(webDomain ?? '') : '';
    if (browser && domain.isEmpty) return const [];
    final logins = Logins(store);
    return [
      for (final note in Notes(store).all())
        if (logins.byNote(note.id) case final login?
            when browser ? _forDomain(login, domain) : _forApp(login, app))
          AutofillLogin(
            noteId: note.id,
            name: NoteKinds.name(note.text).trim(),
            username: login.username,
            password: login.password,
            code: _code(login.oneTimeCode, now),
          ),
    ];
  }

  /// The payment cards of [store] a payment form is offered (obf-1379,
  /// ADR 0093): those of every Account neither trashed nor merged, Mine
  /// or not, that keeps a card number; those not expired on [today]
  /// first, then those expired, each newest capture first. Locked Areas
  /// are not left out: the fill asks for the fingerprint or PIN before
  /// it asks this, as for [matches].
  static List<AutofillCard> cards(Store store, {required Day today}) {
    final accounts = AccountNotes(store);
    final notes = Notes(store);
    final held = [for (final id in accounts.allAccounts()) ?notes.byId(id)]
      ..sort((a, b) {
        final by = b.captured.compareTo(a.captured);
        return by != 0 ? by : a.id.compareTo(b.id);
      });
    final valid = <AutofillCard>[];
    final expired = <AutofillCard>[];
    for (final note in held) {
      final card = accounts.byNote(note.id)?.card;
      final number = card?.number;
      if (card == null || number == null) continue;
      final expiry = card.expiry;
      final over = card.isExpired(today);
      (over ? expired : valid).add(
        AutofillCard(
          noteId: note.id,
          name: NoteKinds.name(note.text).trim(),
          number: number,
          expiryMonth: expiry == null ? null : int.parse(expiry.substring(5)),
          expiryYear: expiry == null ? null : int.parse(expiry.substring(0, 4)),
          nameOnCard: card.nameOnCard,
          code: card.code,
          expired: over,
        ),
      );
    }
    return [...valid, ...expired];
  }

  /// The local setting that holds a Login a save made as the first
  /// Login, for the app to offer the Area for passwords the next time
  /// it opens ([takeFirstLogin]).
  static const firstLoginSetting = 'autofill.firstLogin';

  /// Saves the [password] the app [package] sent in a form, with the
  /// [username] of it or of the page before, for the web page of
  /// [webDomain] when the app is a browser, as [matches] reads them
  /// (obf-1263). The newest Login of that app or page with that username
  /// (trimmed, ASCII letters in any case), one this Device may change
  /// first, gets the password; without a username, the only Login of
  /// that app or page does. Refused when that Login may not be changed
  /// here. Else a new Login in Unsorted, named after the page's host or
  /// [appName] (the package without one), with the username, the
  /// password and the page or app as its address. A new Login that is
  /// the first is noted for the offer of the Area for passwords.
  static ({AutofillSaved saved, String? noteId}) save(
    Store store, {
    required String package,
    String? webDomain,
    String? username,
    required String password,
    String? appName,
  }) {
    const nothing = (saved: AutofillSaved.none, noteId: null);
    final app = _lower(package.trim());
    if (app.isEmpty || password.isEmpty || _breaks(password)) return nothing;
    final browser = browsers.contains(app);
    final domain = browser ? _host(webDomain ?? '') : '';
    if (browser && domain.isEmpty) return nothing;
    var user = username?.trim() ?? '';
    if (_breaks(user)) user = '';
    final logins = Logins(store);
    final site = [
      for (final note in Notes(store).all())
        if (logins.byNote(note.id) case final login?
            when browser ? _forDomain(login, domain) : _forApp(login, app))
          (note: note, login: login),
    ];
    final found = user.isEmpty
        ? (site.length == 1 ? site : const <({Note note, Login login})>[])
        : [
            for (final held in site)
              if (_lower((held.login.username ?? '').trim()) == _lower(user))
                held,
          ];
    if (found.isNotEmpty) {
      int rank(bool b) => b ? 0 : 1;
      found.sort((a, b) {
        for (final by in [
          rank(logins.mayChange(a.note.id))
              .compareTo(rank(logins.mayChange(b.note.id))),
          b.note.captured.compareTo(a.note.captured),
          a.note.id.compareTo(b.note.id),
        ]) {
          if (by != 0) return by;
        }
        return 0;
      });
      final first = found.first;
      final id = first.note.id;
      if (!logins.mayChange(id)) {
        return (saved: AutofillSaved.refused, noteId: id);
      }
      if (first.login.password == password) {
        return (saved: AutofillSaved.unchanged, noteId: id);
      }
      logins.setPassword(id, password);
      return (saved: AutofillSaved.updated, noteId: id);
    }
    final label = appName?.trim() ?? '';
    final name = browser
        ? domain
        : (label.isEmpty || _breaks(label) ? app : label);
    final id = store.batch(() {
      final id = Notes(store).capture(name).id;
      LoginFields(
        username: user.isEmpty ? null : user,
        password: password,
        addresses: [browser ? 'https://$domain' : '${LoginKeys.appScheme}$app'],
      ).writeTo(store, id);
      return id;
    });
    if (logins.offersPasswordsArea(id)) {
      store.setLocalSetting(firstLoginSetting, id);
    }
    return (saved: AutofillSaved.made, noteId: id);
  }

  /// The Login a save made as the first Login ([save]), once: the note of
  /// it is gone after this. Null when there is none, or when the Area for
  /// passwords is no longer to be offered for it.
  static String? takeFirstLogin(Store store) {
    final id = store.localSetting(firstLoginSetting);
    if (id == null) return null;
    store.removeLocalSetting(firstLoginSetting);
    return Logins(store).offersPasswordsArea(id) ? id : null;
  }

  /// Whether [text] runs over more than one line, which no field of a
  /// Login holds.
  static bool _breaks(String text) =>
      text.contains('\n') || text.contains('\r');

  /// Whether [login] names the app [package] as an address.
  static bool _forApp(Login login, String package) {
    const scheme = LoginKeys.appScheme;
    for (final address in login.addresses) {
      final at = address.trim();
      if (at.length <= scheme.length) continue;
      if (_lower(at.substring(0, scheme.length)) != scheme) continue;
      if (_lower(at.substring(scheme.length).trim()) == package) return true;
    }
    return false;
  }

  /// Whether a web address of [login] has the host [domain] or one
  /// [domain] lies under.
  static bool _forDomain(Login login, String domain) {
    for (final address in login.addresses) {
      final host = _host(address);
      if (host.isEmpty) continue;
      if (domain == host || domain.endsWith('.$host')) return true;
    }
    return false;
  }

  /// The host of the web [address] in lower case, without `www.` and a
  /// dot at its end; empty for an app's or none.
  static String _host(String address) {
    var host = _lower(hostOfAddresses([address.trim()]));
    while (host.endsWith('.')) {
      host = host.substring(0, host.length - 1);
    }
    return host;
  }

  /// The code of the `otpauth://` [link] at [now]; null for none.
  static String? _code(String? link, DateTime now) {
    if (link == null) return null;
    try {
      return OneTimeCode.parse(link).code(now);
    } on OneTimeCodeRefused {
      return null;
    }
  }

  /// [text] with its ASCII capitals in lower case.
  static String _lower(String text) => String.fromCharCodes([
    for (final unit in text.codeUnits)
      unit >= 0x41 && unit <= 0x5a ? unit + 0x20 : unit,
  ]);
}
