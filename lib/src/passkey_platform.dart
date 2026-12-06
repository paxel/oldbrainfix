import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'autofill_platform.dart';

/// The platform seam for the phone as a passkey provider (obf-1198):
/// whether this Device has Android's providers, whether the app's is on
/// (obf-1215), and Android's screen to turn it on and off
/// (android/…/PasskeyProvider.kt). Widget tests hand in a fake or mock
/// the channel.
abstract interface class PasskeyPlatform {
  /// Whether this platform may have the provider at all; never on the
  /// iPhone.
  bool get available;

  /// Whether this Device has Android's providers: Android 14 on.
  Future<bool> supported();

  /// Whether Android has the app's provider turned on (obf-1215);
  /// unavailable before Android 14.
  Future<AutofillServiceState> state();

  /// Opens Android's screen of providers, else its settings; whether one
  /// opened.
  Future<bool> openSettings();
}

/// No passkey provider: the default where none is handed in, and the
/// iPhone's.
class NoPasskeys implements PasskeyPlatform {
  const NoPasskeys();

  @override
  bool get available => false;

  @override
  Future<bool> supported() async => false;

  @override
  Future<AutofillServiceState> state() async =>
      AutofillServiceState.unavailable;

  @override
  Future<bool> openSettings() async => false;
}

/// The channel of Settings' row in the app and of the passkey's own
/// engine.
const passkeyChannel = MethodChannel('io.github.paxel.oldbrainfix/passkeys');

/// The app's own channel to its passkey provider on Android.
class AndroidPasskeys implements PasskeyPlatform {
  const AndroidPasskeys();

  @override
  bool get available => true;

  @override
  Future<bool> supported() async {
    try {
      return await passkeyChannel.invokeMethod<bool>('available') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<AutofillServiceState> state() async {
    final String? state;
    try {
      state = await passkeyChannel.invokeMethod<String>('state');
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
      return await passkeyChannel.invokeMethod<bool>('openSettings') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

/// Hands the app's [PasskeyPlatform] down to Settings.
class PasskeyScope extends InheritedWidget {
  final PasskeyPlatform passkeys;

  const PasskeyScope({super.key, required this.passkeys, required super.child});

  /// The app's [PasskeyPlatform]; read once, so it does not listen.
  static PasskeyPlatform of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PasskeyScope>()?.passkeys ??
      const NoPasskeys();

  @override
  bool updateShouldNotify(PasskeyScope oldWidget) =>
      passkeys != oldWidget.passkeys;
}

/// Whether the [origin] a listed browser named may speak for the site
/// [rpId]: a web address of `https` whose host is the site or ends with
/// `.` and the site, in any case.
bool passkeyOriginFits(String origin, String rpId) {
  final Uri uri;
  try {
    uri = Uri.parse(origin);
  } on FormatException {
    return false;
  }
  final host = uri.host.toLowerCase();
  final site = rpId.trim().toLowerCase();
  return uri.scheme == 'https' &&
      site.isNotEmpty &&
      (host == site || host.endsWith('.$site'));
}

/// The answer to one step of the provider ([answerPasskey]) on [store]:
///
/// - `offers`: the passkeys of the site the options in `json` ask for,
///   those of their `allowCredentials` alone when they name any, as
///   `{"offers": [{credentialId, name, userName, userDisplayName}]}`;
/// - `sign`: the sign-in with the passkey `credentialId`, as
///   `{"response": …}`;
/// - `create`: the passkey made into a Login, as `{"response": …}`.
///
/// An `origin` given must fit the site ([passkeyOriginFits]); signing and
/// making need it, and the browser's `clientDataHash` of 32 bytes. What
/// is refused answers `{"refused": …}`: `excluded` when the site holds a
/// passkey here already, `readOnly` when the Login that matches may not
/// be changed here, `origin`, `none` without a passkey to sign with, and
/// `failed` for anything else.
Map<String, Object?> passkeyAnswer(Store store, Map<String, Object?> request) {
  const failed = {'refused': 'failed'};
  final step = request['step'];
  final json = request['json'];
  final from = request['origin'];
  final hash = request['clientDataHash'];
  if (json is! String || (from != null && from is! String)) return failed;
  final origin = from as String?;
  final passkeys = Passkeys(store);
  try {
    switch (step) {
      case 'offers':
        final options = PasskeyRequestOptions.parse(json, origin: origin);
        if (origin != null && !passkeyOriginFits(origin, options.rpId)) {
          return const {'refused': 'origin'};
        }
        return {
          'offers': [
            for (final offer in passkeys.forRp(
              options.rpId,
              allowCredentials: options.allowCredentials,
            ))
              {
                'credentialId': offer.credentialId,
                'name': offer.name,
                'userName': offer.userName,
                'userDisplayName': offer.userDisplayName,
              },
          ],
        };
      case 'sign' || 'create':
        if (origin == null) return const {'refused': 'origin'};
        if (hash is! Uint8List || hash.length != 32) return failed;
        if (step == 'sign') {
          final credential = request['credentialId'];
          if (credential is! String) return failed;
          final options = PasskeyRequestOptions.parse(json, origin: origin);
          if (!passkeyOriginFits(origin, options.rpId)) {
            return const {'refused': 'origin'};
          }
          final assertion = passkeys.assertionFor(
            options,
            credential,
            origin: origin,
            clientDataHash: hash,
          );
          if (assertion == null) return const {'refused': 'none'};
          return {'response': assertion.responseJson};
        }
        final options = PasskeyCreationOptions.parse(json, origin: origin);
        if (!passkeyOriginFits(origin, options.rpId)) {
          return const {'refused': 'origin'};
        }
        final PasskeyRegistration made;
        try {
          made = passkeys.createFor(
            options,
            origin: origin,
            clientDataHash: hash,
          );
        } on StateError {
          return const {'refused': 'readOnly'};
        }
        return {'response': made.responseJson};
    }
  } on PasskeyRefused catch (e) {
    if (e.problem == PasskeyProblem.excluded) {
      return const {'refused': 'excluded'};
    }
  }
  return failed;
}

/// One step of the passkey provider in the engine it starts
/// (`passkeyMain`, android/…/PasskeyProvider.kt): asks [channel] for the
/// step, answers it on the store [open] gives ([passkeyAnswer]) and
/// closes the store. Without a store or a request, or when anything
/// fails, it answers with a refusal, so the step never waits for
/// nothing.
Future<void> answerPasskey({
  required Future<Store?> Function() open,
  MethodChannel channel = passkeyChannel,
}) async {
  Map<String, Object?> answer = const {'refused': 'failed'};
  try {
    final request = await channel.invokeMapMethod<String, Object?>('request');
    if (request != null) {
      final store = await open();
      if (store != null) {
        try {
          answer = passkeyAnswer(store, request);
        } finally {
          store.close();
        }
      }
    }
  } catch (_) {
    // Refused; the step ends all the same.
    answer = const {'refused': 'failed'};
  }
  try {
    await channel.invokeMethod<void>('answer', answer);
  } on PlatformException {
    // The step gave up already.
  } on MissingPluginException {
    // As above.
  }
}
