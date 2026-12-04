import 'logins.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'one_time_codes.dart';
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
