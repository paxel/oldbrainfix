import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// Whether Old Brain Fix is Android's Autofill service (obf-1197);
/// [unavailable] where this Device cannot fill, before Android 10 or
/// without Autofill.
enum AutofillServiceState { on, off, unavailable }

/// The platform seam for filling Logins into other apps (obf-1197): the
/// app as Android's Autofill service (android/…/LoginFill.kt), whether
/// it is the one picked, and Android's screen to pick it. Widget tests
/// hand in a fake or mock the channel.
abstract interface class AutofillPlatform {
  /// Whether this Device may have the service; Settings shows the row
  /// only where it may, so never on the iPhone.
  bool get available;

  /// Whether the app is the Autofill service now.
  Future<AutofillServiceState> serviceState();

  /// Opens Android's screen to make the app the Autofill service;
  /// whether it opened.
  Future<bool> openSettings();

  /// Stops the app being the Autofill service (obf-1215), for a Device
  /// before Android 14, which has no list of providers; whether it was.
  Future<bool> turnOff();
}

/// No Autofill service: the default where none is handed in, and the
/// iPhone's.
class NoAutofill implements AutofillPlatform {
  const NoAutofill();

  @override
  bool get available => false;

  @override
  Future<AutofillServiceState> serviceState() async =>
      AutofillServiceState.unavailable;

  @override
  Future<bool> openSettings() async => false;

  @override
  Future<bool> turnOff() async => false;
}

/// The channel of Settings' row in the app and of the fill's own engine.
const autofillChannel = MethodChannel('io.github.paxel.oldbrainfix/autofill');

/// The app's own channel to its Autofill service on Android.
class AndroidAutofill implements AutofillPlatform {
  const AndroidAutofill();

  @override
  bool get available => true;

  @override
  Future<AutofillServiceState> serviceState() async {
    final String? state;
    try {
      state = await autofillChannel.invokeMethod<String>('state');
    } on PlatformException {
      return AutofillServiceState.unavailable;
    } on MissingPluginException {
      return AutofillServiceState.unavailable;
    }
    return switch (state) {
      'on' => AutofillServiceState.on,
      'off' => AutofillServiceState.off,
      _ => AutofillServiceState.unavailable,
    };
  }

  @override
  Future<bool> openSettings() async {
    try {
      return await autofillChannel.invokeMethod<bool>('openSettings') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> turnOff() async {
    try {
      return await autofillChannel.invokeMethod<bool>('turnOff') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

/// Hands the app's [AutofillPlatform] down to Settings.
class AutofillScope extends InheritedWidget {
  final AutofillPlatform autofill;

  const AutofillScope({
    super.key,
    required this.autofill,
    required super.child,
  });

  /// The app's [AutofillPlatform]; read once, so it does not listen.
  static AutofillPlatform of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AutofillScope>()?.autofill ??
      const NoAutofill();

  @override
  bool updateShouldNotify(AutofillScope oldWidget) =>
      autofill != oldWidget.autofill;
}

/// One fill in the engine the fill starts after the fingerprint or PIN
/// (`autofillMain`, android/…/LoginFill.kt): asks [channel] for the
/// form's app and web page, and answers with the Logins of the store
/// [open] gives for them, locked Areas too, each with its name,
/// username, password and one-time code at [now]. Where the form has
/// fields of a payment card, the cards of [Autofill.cards] go first, by
/// `cards` ([autofillCardValues]), on their own so a card that fails
/// leaves the Logins be (obf-1379). Without a store, a request or a
/// Login, or when anything fails, it answers with none, so the fill never
/// waits for nothing.
Future<void> answerAutofill({
  required Future<Store?> Function() open,
  DateTime Function() now = DateTime.now,
  MethodChannel channel = autofillChannel,
}) async {
  var matches = const <Map<String, Object?>>[];
  var cards = const <Map<String, Object?>>[];
  var wantsCards = false;
  try {
    final request = await channel.invokeMapMethod<String, Object?>('request');
    final package = request?['package'];
    wantsCards = request?['cards'] == true;
    if (package is String) {
      final webDomain = request?['webDomain'];
      final store = await open();
      if (store != null) {
        try {
          final at = now();
          if (wantsCards) {
            try {
              cards = [
                for (final card in Autofill.cards(
                  store,
                  today: Day.of(at.toLocal()),
                ))
                  autofillCardValues(card),
              ];
            } catch (_) {
              // No card to fill; the Logins still are.
              cards = const [];
            }
          }
          matches = [
            for (final login in Autofill.matches(
              store,
              package: package,
              webDomain: webDomain is String ? webDomain : null,
              now: at,
            ))
              {
                'name': login.name,
                'username': login.username,
                'password': login.password,
                'code': login.code,
              },
          ];
        } finally {
          store.close();
        }
      }
    }
  } catch (_) {
    // Nothing to fill; the fill ends all the same.
    matches = const [];
  }
  try {
    if (wantsCards) await channel.invokeMethod<void>('cards', cards);
    await channel.invokeMethod<void>('matches', matches);
  } on PlatformException {
    // The fill gave up already.
  } on MissingPluginException {
    // As above.
  }
}

/// What the fill puts into a payment form of [card] (obf-1379): its row,
/// `title` its Account's name and `detail` its number masked with its
/// expiry, or the number masked as the title where the Account has no
/// other name; and the values of its fields, `number` as digits,
/// `expiry` as `MM/YY`, `month` as `MM`, `year` of four digits,
/// `nameOnCard` and `code`, each null for none.
Map<String, Object?> autofillCardValues(AutofillCard card) {
  final masked = AccountCards.masked(card.number);
  final month = card.expiryMonth;
  final year = card.expiryYear;
  final mm = month?.toString().padLeft(2, '0');
  final expiry = mm == null || year == null
      ? null
      : '$mm/${(year % 100).toString().padLeft(2, '0')}';
  final named = card.name.isNotEmpty && card.name != masked;
  return {
    'title': named ? card.name : masked,
    'detail': [?(named ? masked : null), ?expiry].join(' · '),
    'number': card.number,
    'expiry': expiry,
    'month': mm,
    'year': year?.toString(),
    'nameOnCard': card.nameOnCard,
    'code': card.code,
  };
}

/// One save in the engine a save starts after the fingerprint or PIN
/// (`autofillSaveMain`, android/…/LoginFill.kt, obf-1263): asks
/// [channel] for what the form of another app or a web page sent, saves
/// its password into the store [open] gives ([Autofill.save]), and
/// answers with what was done, the name of an [AutofillSaved]. Without a
/// store or a request, or when anything fails, it answers `none`, so the
/// save never waits for nothing.
Future<void> answerAutofillSave({
  required Future<Store?> Function() open,
  MethodChannel channel = autofillChannel,
}) async {
  var saved = AutofillSaved.none;
  try {
    final request = await channel.invokeMapMethod<String, Object?>(
      'saveRequest',
    );
    final package = request?['package'];
    final password = request?['password'];
    if (package is String && password is String) {
      final store = await open();
      if (store != null) {
        try {
          String? text(String key) => switch (request?[key]) {
            final String value => value,
            _ => null,
          };
          saved = Autofill.save(
            store,
            package: package,
            webDomain: text('webDomain'),
            username: text('username'),
            password: password,
            appName: text('appName'),
          ).saved;
        } finally {
          store.close();
        }
      }
    }
  } catch (_) {
    // Nothing saved; the save ends all the same.
    saved = AutofillSaved.none;
  }
  try {
    await channel.invokeMethod<void>('saved', saved.name);
  } on PlatformException {
    // The save gave up already.
  } on MissingPluginException {
    // As above.
  }
}
