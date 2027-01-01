import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'announcements.dart';
import 'app_lock.dart';
import 'browser.dart';
import 'calendar_mirror.dart';
import 'covered_text.dart';
import 'l10n.dart';
import 'look.dart';
import 'page_bar.dart';
import 'pairing_platform.dart';
import 'photo_platform.dart';
import 'pictograms.dart';
import 'place_names.dart';
import 'spotlight.dart';
import 'system_bars.dart';
import 'text_marks_view.dart';

/// What a copied secret of a Login does on the clipboard (obf-1195): it
/// is taken off again after [clearAfter] while the clipboard still holds
/// it, also when the page that copied it is gone. Flutter's clipboard
/// has no way to mark it sensitive, so Android 13 and later show it in
/// their copy preview.
abstract final class SecretClipboard {
  /// How long a copied secret stays, as on the desktop.
  static const clearAfter = Duration(seconds: 30);

  /// Whose secret waits to be taken off the clipboard, such as the id of
  /// the Login's Note; null while none does.
  static final pending = ValueNotifier<String?>(null);

  static Timer? _clear;

  /// Puts [secret] on the clipboard for [owner], and takes it off again
  /// after [clearAfter]. A later copy of a secret starts anew.
  static Future<void> copy(String secret, {required String owner}) async {
    _clear?.cancel();
    try {
      await Clipboard.setData(ClipboardData(text: secret));
    } on PlatformException {
      pending.value = null;
      return;
    }
    pending.value = owner;
    _clear = Timer(clearAfter, () => unawaited(_clearIfHeld(secret)));
  }

  /// Takes [secret] off the clipboard while it is there. Where the
  /// system refuses to say what it holds, as Android does for an app in
  /// the background, it is taken off too: a password left there is the
  /// worse loss.
  static Future<void> _clearIfHeld(String secret) async {
    _clear = null;
    pending.value = null;
    try {
      final held = await Clipboard.getData(Clipboard.kTextPlain);
      final text = held?.text;
      if (text == null || text == secret) {
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    } on PlatformException {
      // Nothing more can be done about it here.
    }
  }
}

/// The address [address] of a Login as it shows: an app's as its
/// package, any other as typed.
String loginAddressShown(String address) => isLoginApp(address)
    ? address.substring(LoginKeys.appScheme.length)
    : address;

/// Whether [address] is an Android app's ([LoginKeys.appScheme]).
bool isLoginApp(String address) =>
    address.toLowerCase().startsWith(LoginKeys.appScheme);

/// The web address [address] of a Login opens at: as it is with `http://`
/// or `https://`, a domain without a scheme on `https://`; null for an
/// app's, an e-mail address and any other, which open nowhere.
Uri? loginWebAddress(String address) {
  final lower = address.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    final uri = Uri.tryParse(address);
    return uri != null && uri.host.isNotEmpty ? uri : null;
  }
  // An e-mail address or anything with a scheme of its own opens nowhere.
  if (lower.contains('://') ||
      lower.contains(' ') ||
      lower.contains('@') ||
      !lower.contains('.')) {
    return null;
  }
  final uri = Uri.tryParse('https://$address');
  return uri != null && uri.host.contains('.') ? uri : null;
}

/// The code [code] of a one-time code as it shows (obf-1196): in two
/// halves, "123 456", "1234 5678".
String oneTimeCodeShown(String code) {
  final half = code.length ~/ 2;
  return '${code.substring(0, half)} ${code.substring(half)}';
}

/// What is wrong with a link or a secret that is no one-time code
/// ([OneTimeCodeRefused]), as a sentence.
String oneTimeCodeProblemText(AppLocalizations t, OneTimeCodeProblem problem) =>
    switch (problem) {
      OneTimeCodeProblem.notALink => t.loginCodeNotALink,
      OneTimeCodeProblem.counterBased => t.loginCodeCounterBased,
      OneTimeCodeProblem.unknownKind => t.loginCodeUnknownKind,
      OneTimeCodeProblem.secret => t.loginCodeSecret,
      OneTimeCodeProblem.algorithm => t.loginCodeAlgorithm,
      OneTimeCodeProblem.digits => t.loginCodeDigits,
      OneTimeCodeProblem.period => t.loginCodePeriod,
    };

/// What a card says of the Login [login] under its name (obf-1195): its
/// username and its first address, never a secret.
List<String> loginGlance(Login login) => [
  ?login.username,
  if (login.addresses.firstOrNull case final address?)
    loginAddressShown(address),
];

/// A secret where it is read (obf-1195): covered by a bar of the same
/// width for any secret, so its length shows nothing either, until a tap
/// shows it; a tap on it covers it again. It is covered again when a page
/// opens on top, the page is left and the app goes into the background,
/// as covered text is (obf-1190).
class CoveredSecret extends StatefulWidget {
  final String secret;
  final TextStyle? style;

  const CoveredSecret({super.key, required this.secret, this.style});

  @override
  State<CoveredSecret> createState() => _CoveredSecretState();
}

class _CoveredSecretState extends State<CoveredSecret> {
  /// What the bar is as wide as, for any secret.
  static const _mask = '••••••••••••';

  var _shown = false;

  /// Hears the app go into the background once it was shown.
  AppLifecycleListener? _lifecycle;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Left for a page on top: it is covered again.
    if (_shown && ModalRoute.isCurrentOf(context) == false) _shown = false;
  }

  @override
  void didUpdateWidget(CoveredSecret old) {
    super.didUpdateWidget(old);
    if (old.secret != widget.secret) _shown = false;
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  void _show() {
    if (!mounted) return;
    // A page put on top of this one covers it: its route is heard from
    // now on.
    ModalRoute.isCurrentOf(context);
    _lifecycle ??= AppLifecycleListener(
      onStateChange: (state) {
        if (state != AppLifecycleState.resumed) _cover();
      },
    );
    setState(() => _shown = true);
  }

  void _cover() {
    if (!mounted || !_shown) return;
    setState(() => _shown = false);
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    if (!_shown) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: CoveredWords(
          words: TextSpan(text: _mask, style: style),
          onTap: _show,
        ),
      );
    }
    return Semantics(
      container: true,
      button: true,
      onTapHint: context.t.loginCover,
      onTap: _cover,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _cover,
        child: Text(widget.secret, style: style),
      ),
    );
  }
}

/// The fields of a Login in its Note's editor (obf-1195), between its
/// name and its description; nothing while the Note is no Login: its
/// addresses, a web address opening on a tap and an app's showing its
/// package; its username with Copy; its password covered until a tap
/// ([CoveredSecret]) with Copy, which takes it off the clipboard after
/// [SecretClipboard.clearAfter], and a generator; its one-time code
/// (obf-1196), the current code shown openly with the seconds it still
/// holds, a tap on it copying it (obf-1296), taken by scanning its QR
/// code or from a pasted link; whether it has a passkey. Who may change
/// the Note changes each field in a dialog of its own, one write each.
/// It follows the log.
class LoginSection extends StatefulWidget {
  final Notes notes;
  final String noteId;

  const LoginSection({super.key, required this.notes, required this.noteId});

  @override
  State<LoginSection> createState() => _LoginSectionState();
}

class _LoginSectionState extends State<LoginSection> with ReloadsOnLogChange {
  late final _logins = Logins(widget.notes.store);
  Login? _login;
  var _changes = false;

  /// The Login's one-time code; null while it holds none or a link no
  /// code is computed of.
  OneTimeCode? _otp;

  /// Why the link the Login holds gives no code, while it does not.
  OneTimeCodeProblem? _heldProblem;

  /// The code shown and the seconds it still holds, read by [_ticker].
  String? _code;
  var _left = 0;

  /// Reads the code anew each second while there is one.
  Timer? _ticker;

  /// What the last scan or the last link found wrong, under the field;
  /// null once one is taken or none was tried.
  String? _codeProblem;

  /// Whether a photo is read for its QR code.
  var _reading = false;

  String get _codeOwner => _codeOwnerOf(widget.noteId);

  @override
  Store get log => widget.notes.store;

  @override
  void reloadLog() => setState(_load);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(LoginSection old) {
    super.didUpdateWidget(old);
    _load();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _load() {
    final login = _login = _logins.byNote(widget.noteId);
    _changes = login != null && _logins.mayChange(widget.noteId);
    final link = login?.oneTimeCode;
    _otp = link == null ? null : _logins.oneTimeCodeOf(widget.noteId);
    _heldProblem = null;
    if (link != null && _otp == null) {
      try {
        OneTimeCode.parse(link);
      } on OneTimeCodeRefused catch (refused) {
        _heldProblem = refused.problem;
      }
    }
    _readCode();
    if (_otp == null) {
      _ticker?.cancel();
      _ticker = null;
    } else {
      _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
  }

  /// The code and its seconds left at the store's clock.
  void _readCode() {
    final otp = _otp;
    if (otp == null) {
      _code = null;
      return;
    }
    final at = widget.notes.store.clock();
    _code = otp.code(at);
    _left = otp.secondsLeft(at);
  }

  void _tick() {
    if (!mounted) return;
    final before = (_code, _left);
    _readCode();
    if ((_code, _left) != before) setState(() {});
  }

  /// Writes [write] where this Device may still change the Login; a sync
  /// since the page was read may have taken that away.
  void _write(void Function(String noteId) write) {
    if (!_logins.mayChange(widget.noteId)) {
      setState(_load);
      return;
    }
    write(widget.noteId);
    setState(_load);
  }

  Future<void> _editAddresses(Login login) async {
    final t = context.t;
    final typed = await _askField(
      context,
      key: const ValueKey('login-addresses-field'),
      title: t.loginAddresses,
      initial: login.addresses.join('\n'),
      hint: t.loginAddressesHint,
      lines: true,
    );
    if (!mounted || typed == null) return;
    _write(
      (id) => _logins.setAddresses(id, [
        for (final line in typed.split('\n'))
          if (line.trim().isNotEmpty) line.trim(),
      ]),
    );
  }

  Future<void> _editUsername(Login login) async {
    final typed = await _askField(
      context,
      key: const ValueKey('login-username-field'),
      title: context.t.loginUsername,
      initial: login.username ?? '',
    );
    if (!mounted || typed == null) return;
    _write((id) => _logins.setUsername(id, typed));
  }

  Future<void> _editPassword(Login login) async {
    final typed = await _askField(
      context,
      key: const ValueKey('login-password-field'),
      title: context.t.loginPassword,
      initial: login.password ?? '',
      secret: true,
    );
    if (!mounted || typed == null) return;
    _write((id) => _logins.setPassword(id, typed));
  }

  Future<void> _generate() async {
    final made = await openPasswordGenerator(context);
    if (!mounted || made == null) return;
    _write((id) => _logins.setPassword(id, made));
  }

  /// The Login's name, which a secret alone is labelled with.
  String _name() =>
      NoteKinds.name(widget.notes.byId(widget.noteId)?.text ?? '');

  /// Takes [typed], a link or a secret alone, as the Login's one-time
  /// code; what is wrong with it shows under the field.
  void _takeCode(String typed) {
    final String link;
    try {
      link = OneTimeCode.linkOf(typed, label: _name());
    } on OneTimeCodeRefused catch (refused) {
      setState(
        () => _codeProblem = oneTimeCodeProblemText(context.t, refused.problem),
      );
      return;
    }
    _codeProblem = null;
    _write((id) => _logins.setOneTimeCode(id, link));
  }

  /// Reads the QR code in a photo taken with the camera, or with
  /// [camera] off in a picture the user picks, such as a screenshot.
  Future<void> _scan({required bool camera}) async {
    final photos = PhotoScope.of(context);
    final pairing = PairingScope.of(context);
    setState(() => _codeProblem = null);
    final picture = camera
        ? await photos.takePhoto()
        : (await photos.pickPhotos()).firstOrNull;
    if (!mounted || picture == null) return;
    setState(() => _reading = true);
    final text = await pairing.readQr(picture);
    if (!mounted) return;
    setState(() => _reading = false);
    if (text == null) {
      setState(() => _codeProblem = context.t.cardNoQr);
      return;
    }
    _takeCode(text);
  }

  Future<void> _pasteCode() async {
    final t = context.t;
    final label = _name();
    final typed = await _askField(
      context,
      key: const ValueKey('login-code-field'),
      title: t.loginOneTimeCode,
      initial: '',
      hint: t.loginCodeHint,
      check: (typed) {
        try {
          OneTimeCode.linkOf(typed, label: label);
          return null;
        } on OneTimeCodeRefused catch (refused) {
          return oneTimeCodeProblemText(t, refused.problem);
        }
      },
    );
    if (!mounted || typed == null) return;
    _takeCode(typed);
  }

  Future<void> _removeCode() async {
    final t = context.t;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('login-code-remove-ask'),
        title: Text(t.loginCodeRemoveTitle),
        content: Text(t.loginCodeRemoveText),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: ActionWords(Icons.close, Text(t.cancel)),
          ),
          DestructiveButton(
            key: const ValueKey('login-code-remove-yes'),
            onPressed: () => Navigator.of(context).pop(true),
            child: ActionWords(Icons.delete_outline, Text(t.remove)),
          ),
        ],
      ),
    );
    if (!mounted || sure != true) return;
    _codeProblem = null;
    _write((id) => _logins.setOneTimeCode(id, null));
  }

  /// Copies the code of now, not the one shown up to a second ago.
  void _copyCode() {
    final otp = _otp;
    if (otp == null) return;
    final code = otp.code(widget.notes.store.clock());
    unawaited(SecretClipboard.copy(code, owner: _codeOwner));
  }

  @override
  Widget build(BuildContext context) {
    final login = _login;
    if (login == null) return const SizedBox.shrink();
    final t = context.t;
    final theme = Theme.of(context);
    final weak = theme.colorScheme.onSurfaceVariant;
    final label = theme.textTheme.labelMedium?.copyWith(color: weak);
    final value = theme.textTheme.bodyLarge;
    final empty = value?.copyWith(color: weak);
    final small = theme.textTheme.bodySmall;
    final photos = PhotoScope.of(context);
    // Lesser actions in a row: text buttons with an icon, below what
    // they act on (UI laws, "The control goes below its text").
    Widget button(
      String key,
      IconData icon,
      String words,
      VoidCallback? onPressed,
    ) => TextButton.icon(
      key: ValueKey(key),
      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
      onPressed: onPressed,
      icon: besideWords(context, Icon(icon)),
      label: ActionWords(icon, Text(words)),
    );
    Widget field(
      String key,
      String name,
      Widget shown, {
      List<Widget> actions = const [],
      Widget? under,
    }) => Padding(
      key: ValueKey(key),
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: label),
          const SizedBox(height: 2),
          shown,
          ?under,
          if (actions.isNotEmpty) Wrap(spacing: 8, children: actions),
        ],
      ),
    );
    final username = login.username;
    final password = login.password;
    return Padding(
      key: const ValueKey('login-section'),
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          field(
            'login-addresses',
            t.loginAddresses,
            login.addresses.isEmpty
                ? Text(t.loginEmpty, style: empty)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, address) in login.addresses.indexed)
                        _Address(
                          key: ValueKey('login-address-$i'),
                          address: address,
                          style: value,
                        ),
                    ],
                  ),
            actions: [
              if (_changes)
                button(
                  'login-addresses-edit',
                  Icons.edit_outlined,
                  t.loginChange,
                  () => unawaited(_editAddresses(login)),
                ),
            ],
          ),
          field(
            'login-username',
            t.loginUsername,
            username == null
                ? Text(t.loginEmpty, style: empty)
                : Text(username, style: value),
            actions: [
              if (username != null)
                button(
                  'login-username-copy',
                  Icons.content_copy_outlined,
                  t.loginCopy,
                  // Copied says nothing: it is on the screen (UI laws).
                  () => unawaited(
                    Clipboard.setData(ClipboardData(text: username)),
                  ),
                ),
              if (_changes)
                button(
                  'login-username-edit',
                  Icons.edit_outlined,
                  t.loginChange,
                  () => unawaited(_editUsername(login)),
                ),
            ],
          ),
          field(
            'login-password',
            t.loginPassword,
            password == null
                ? Text(t.loginEmpty, style: empty)
                : CoveredSecret(
                    key: const ValueKey('login-password-covered'),
                    secret: password,
                    style: value,
                  ),
            actions: [
              if (password != null)
                button(
                  'login-password-copy',
                  Icons.content_copy_outlined,
                  t.loginCopy,
                  () => unawaited(
                    SecretClipboard.copy(password, owner: widget.noteId),
                  ),
                ),
              if (_changes) ...[
                button(
                  'login-password-edit',
                  Icons.edit_outlined,
                  t.loginChange,
                  () => unawaited(_editPassword(login)),
                ),
                button(
                  'login-generate',
                  Icons.casino_outlined,
                  t.loginGenerate,
                  () => unawaited(_generate()),
                ),
              ],
            ],
            // What the copy does shows under it while it waits, no
            // announcement (UI laws).
            under: ValueListenableBuilder(
              valueListenable: SecretClipboard.pending,
              builder: (context, owner, _) => owner != widget.noteId
                  ? const SizedBox.shrink()
                  : Text(
                      t.loginCopiedClears(SecretClipboard.clearAfter.inSeconds),
                      key: const ValueKey('login-copied'),
                      style: theme.textTheme.bodySmall?.copyWith(color: weak),
                    ),
            ),
          ),
          // Its tip says where the code comes from, for who may set it
          // (obf-1214).
          Spotlight(
            id: 'editor-login-code',
            on: _changes,
            child: field(
              'login-one-time-code',
              t.loginOneTimeCode,
              switch ((_otp, _code)) {
                (final otp?, final code?) => _CodeNow(
                  code: code,
                  left: _left,
                  period: otp.period,
                  style: value,
                  onCopy: _copyCode,
                ),
                _ when login.oneTimeCode == null => Text(
                  t.loginOneTimeCodeNotSet,
                  style: empty,
                ),
                _ => Text(t.loginCodeUnusable, style: value),
              },
              actions: [
                if (_changes) ...[
                  if (photos.available)
                    button(
                      'login-code-scan',
                      Icons.qr_code_scanner,
                      t.loginCodeScan,
                      _reading ? null : () => unawaited(_scan(camera: true)),
                    ),
                  if (photos.pickable)
                    button(
                      'login-code-picture',
                      Icons.image_outlined,
                      t.loginCodePicture,
                      _reading ? null : () => unawaited(_scan(camera: false)),
                    ),
                  button(
                    'login-code-paste',
                    Icons.link,
                    t.loginCodePaste,
                    () => unawaited(_pasteCode()),
                  ),
                  if (login.oneTimeCode != null)
                    button(
                      'login-code-remove',
                      Icons.delete_outline,
                      t.remove,
                      () => unawaited(_removeCode()),
                    ),
                ],
              ],
              under: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_heldProblem case final problem?)
                    Text(
                      oneTimeCodeProblemText(t, problem),
                      key: const ValueKey('login-code-held-problem'),
                      style: small?.copyWith(color: theme.colorScheme.error),
                    ),
                  if (_codeProblem case final problem?)
                    Text(
                      problem,
                      key: const ValueKey('login-code-problem'),
                      style: small?.copyWith(color: theme.colorScheme.error),
                    ),
                  ValueListenableBuilder(
                    valueListenable: SecretClipboard.pending,
                    builder: (context, owner, _) => owner != _codeOwner
                        ? const SizedBox.shrink()
                        : Text(
                            t.loginCopiedClears(
                              SecretClipboard.clearAfter.inSeconds,
                            ),
                            key: const ValueKey('login-code-copied'),
                            style: small?.copyWith(color: weak),
                          ),
                  ),
                ],
              ),
            ),
          ),
          if (login.passkeys.isNotEmpty)
            Padding(
              key: const ValueKey('login-passkey'),
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Icon(Icons.key_outlined, size: 20, color: weak),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t.loginHasPasskey, style: value)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Whose copied one-time code of the Login [noteId] [SecretClipboard]
/// waits to take off: not the Note's own, which is its password's. Its
/// page and its card copy it alike (obf-1296).
String _codeOwnerOf(String noteId) => '$noteId one-time code';

/// A Login's one-time code on its detailed card (obf-1294): "One-time
/// code" over the current code and the seconds it still holds, the next
/// code once they run out, as its page shows it; a tap on the code
/// copies it as there, the rest of the card keeping its own tap
/// (obf-1296); nothing while the Note is no Login or holds no code one
/// is computed of.
class CardLoginCode extends StatefulWidget {
  final Notes notes;
  final String noteId;

  /// The Note's kind as its list read it; read here when null.
  final NoteKind Function()? kind;

  const CardLoginCode({
    super.key,
    required this.notes,
    required this.noteId,
    this.kind,
  });

  @override
  State<CardLoginCode> createState() => _CardLoginCodeState();
}

class _CardLoginCodeState extends State<CardLoginCode> {
  OneTimeCode? _otp;
  String? _code;
  var _left = 0;

  /// Reads the code anew each second while there is one.
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CardLoginCode old) {
    super.didUpdateWidget(old);
    // Its code changes without its text, so this reads every time the
    // card is built anew.
    _load();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _load() {
    final store = widget.notes.store;
    final kind = widget.kind?.call() ?? NoteKinds(store).of(widget.noteId);
    _otp = kind == NoteKind.login
        ? Logins(store).oneTimeCodeOf(widget.noteId)
        : null;
    _readCode();
    if (_otp == null) {
      _ticker?.cancel();
      _ticker = null;
    } else {
      _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
  }

  void _readCode() {
    final otp = _otp;
    if (otp == null) {
      _code = null;
      return;
    }
    final at = widget.notes.store.clock();
    _code = otp.code(at);
    _left = otp.secondsLeft(at);
  }

  void _tick() {
    if (!mounted) return;
    final before = (_code, _left);
    _readCode();
    if ((_code, _left) != before) setState(() {});
  }

  /// Copies the code of now, as its page does.
  void _copy() {
    final otp = _otp;
    if (otp == null) return;
    final code = otp.code(widget.notes.store.clock());
    unawaited(SecretClipboard.copy(code, owner: _codeOwnerOf(widget.noteId)));
  }

  @override
  Widget build(BuildContext context) {
    final (otp, code) = (_otp, _code);
    if (otp == null || code == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final weak = theme.colorScheme.onSurfaceVariant;
    return Padding(
      key: const ValueKey('card-login-code'),
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.t.loginOneTimeCode,
            style: theme.textTheme.labelMedium?.copyWith(color: weak),
          ),
          const SizedBox(height: 2),
          _CodeNow(
            code: code,
            left: _left,
            period: otp.period,
            style: theme.textTheme.bodyMedium,
            onCopy: _copy,
          ),
          ValueListenableBuilder(
            valueListenable: SecretClipboard.pending,
            builder: (context, owner, _) => owner != _codeOwnerOf(widget.noteId)
                ? const SizedBox.shrink()
                : Text(
                    context.t.loginCopiedClears(
                      SecretClipboard.clearAfter.inSeconds,
                    ),
                    key: const ValueKey('card-login-code-copied'),
                    style: theme.textTheme.bodySmall?.copyWith(color: weak),
                  ),
          ),
        ],
      ),
    );
  }
}

/// The current one-time code ([oneTimeCodeShown]), shown openly as it
/// holds for seconds only, a tap on it calling [onCopy] (obf-1296), and
/// beside it a ring that empties as its seconds run out and the seconds
/// left.
class _CodeNow extends StatelessWidget {
  final String code;
  final int left;
  final int period;
  final TextStyle? style;

  /// Puts the code of now on the clipboard.
  final VoidCallback onCopy;

  const _CodeNow({
    required this.code,
    required this.left,
    required this.period,
    required this.onCopy,
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final weak = theme.colorScheme.onSurfaceVariant;
    // The time left goes under the code where the row has no room.
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Its own tap, not the card's around it; no long-press, which
        // stays the card's.
        Semantics(
          container: true,
          button: true,
          onTapHint: context.t.loginCopy,
          onTap: onCopy,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onCopy,
            child: Text(
              oneTimeCodeShown(code),
              key: const ValueKey('login-code'),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  value: left / period,
                  strokeWidth: 3,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              context.t.loginCodeLeft(left),
              key: const ValueKey('login-code-left'),
              style: style?.copyWith(color: weak),
            ),
          ],
        ),
      ],
    );
  }
}

/// One address of a Login: a web address opens on a tap, an app's shows
/// its package beside the Android icon, any other only shows.
class _Address extends StatelessWidget {
  final String address;
  final TextStyle? style;

  const _Address({super.key, required this.address, this.style});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final app = isLoginApp(address);
    final web = app ? null : loginWebAddress(address);
    final shown = Row(
      children: [
        Icon(
          app ? Icons.android : Icons.public,
          size: 20,
          color: scheme.onSurfaceVariant,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            loginAddressShown(address),
            style: web == null
                ? style
                : style?.copyWith(
                    color: scheme.primary,
                    decoration: TextDecoration.underline,
                  ),
          ),
        ),
      ],
    );
    if (web == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: shown,
      );
    }
    return Semantics(
      link: true,
      child: InkWell(
        onTap: () => unawaited(LinkOpenScope.of(context)(web)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: shown,
        ),
      ),
    );
  }
}

/// Asks for a field of a Login, [initial] filled in; null when
/// cancelled. [lines] takes several lines, [secret] hides what is typed
/// until its eye shows it. [check] says what is wrong with what is
/// typed, which then shows under the field and is not saved; null when
/// nothing is.
Future<String?> _askField(
  BuildContext context, {
  required Key key,
  required String title,
  required String initial,
  String? hint,
  bool lines = false,
  bool secret = false,
  String? Function(String typed)? check,
}) => showDialog<String>(
  context: context,
  builder: (_) => _FieldDialog(
    fieldKey: key,
    title: title,
    initial: initial,
    hint: hint,
    lines: lines,
    secret: secret,
    check: check,
  ),
);

class _FieldDialog extends StatefulWidget {
  final Key fieldKey;
  final String title;
  final String initial;
  final String? hint;
  final bool lines;
  final bool secret;
  final String? Function(String typed)? check;

  const _FieldDialog({
    required this.fieldKey,
    required this.title,
    required this.initial,
    required this.hint,
    required this.lines,
    required this.secret,
    required this.check,
  });

  @override
  State<_FieldDialog> createState() => _FieldDialogState();
}

class _FieldDialogState extends State<_FieldDialog> {
  late final _typed = TextEditingController(text: widget.initial);
  late var _hidden = widget.secret;

  /// What [_FieldDialog.check] found wrong at the last Save.
  String? _problem;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  void _done() {
    final problem = widget.check?.call(_typed.text);
    if (problem != null) {
      setState(() => _problem = problem);
      return;
    }
    Navigator.of(context).pop(_typed.text);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: widget.fieldKey,
        controller: _typed,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        obscureText: _hidden,
        keyboardType: widget.lines
            ? TextInputType.multiline
            : widget.secret
            ? TextInputType.visiblePassword
            : TextInputType.text,
        minLines: widget.lines ? 3 : 1,
        maxLines: widget.lines ? 8 : 1,
        onChanged: (_) {
          if (_problem != null) setState(() => _problem = null);
        },
        decoration: InputDecoration(
          helperText: widget.hint,
          helperMaxLines: 3,
          errorText: _problem,
          errorMaxLines: 4,
          suffixIcon: widget.secret
              ? IconButton(
                  key: const ValueKey('login-field-eye'),
                  tooltip: _hidden ? t.loginShowPassword : t.loginHidePassword,
                  onPressed: () => setState(() => _hidden = !_hidden),
                  icon: ActionIcon(
                    Icon(
                      _hidden
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    _hidden ? t.loginShowPassword : t.loginHidePassword,
                  ),
                )
              : null,
        ),
        onSubmitted: widget.lines ? null : (_) => _done(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: ActionWords(Icons.close, Text(t.cancel)),
        ),
        FilledButton(
          key: const ValueKey('login-field-save'),
          onPressed: _done,
          child: ActionWords(Icons.save_outlined, Text(t.save)),
        ),
      ],
    );
  }
}

/// Opens the password generator (obf-1195), a small page of its own;
/// the password the person took, or null.
Future<String?> openPasswordGenerator(BuildContext context) =>
    Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => const PasswordGeneratorScreen(),
      ),
    );

/// Makes a password ([generatePassword]): of [PasswordRules.defaultLength]
/// characters at first, letters, digits and symbols each switched on or
/// off, at least one kind always on. "Make another" draws anew, "Use this
/// password" takes it; the old one stays in the Note's History.
class PasswordGeneratorScreen extends StatefulWidget {
  const PasswordGeneratorScreen({super.key});

  @override
  State<PasswordGeneratorScreen> createState() =>
      _PasswordGeneratorScreenState();
}

class _PasswordGeneratorScreenState extends State<PasswordGeneratorScreen> {
  var _rules = const PasswordRules();
  late var _made = generatePassword(_rules);

  void _change(PasswordRules rules) {
    // At least one kind stays on: the last one's switch is greyed.
    if (rules.kinds.isEmpty) return;
    setState(() {
      _rules = rules;
      _made = generatePassword(rules);
    });
  }

  PasswordRules _with({
    int? length,
    bool? letters,
    bool? digits,
    bool? signs,
  }) => PasswordRules(
    length: length ?? _rules.length,
    letters: letters ?? _rules.letters,
    digits: digits ?? _rules.digits,
    signs: signs ?? _rules.signs,
  );

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final last = _rules.kinds.length == 1;
    return Scaffold(
      appBar: pageBar(context, title: t.loginGenerate),
      body: ListView(
        padding: clearOfSystemBars(context, const EdgeInsets.all(16)),
        children: [
          SelectableText(
            _made,
            key: const ValueKey('generated-password'),
            style: theme.textTheme.titleLarge?.copyWith(
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 16),
          Text(t.loginGenerateLength, style: sectionHeading(context)),
          CountStepper(
            key: const ValueKey('generate-length'),
            value: _rules.length,
            min: PasswordRules.minLength,
            max: PasswordRules.maxLength,
            onChanged: (length) => _change(_with(length: length)),
          ),
          SwitchBelow(
            switchKey: const ValueKey('generate-letters'),
            padding: EdgeInsets.zero,
            title: Text(t.loginGenerateLetters),
            value: _rules.letters,
            onChanged: last && _rules.letters
                ? null
                : (on) => _change(_with(letters: on)),
          ),
          SwitchBelow(
            switchKey: const ValueKey('generate-digits'),
            padding: EdgeInsets.zero,
            title: Text(t.loginGenerateDigits),
            value: _rules.digits,
            onChanged: last && _rules.digits
                ? null
                : (on) => _change(_with(digits: on)),
          ),
          SwitchBelow(
            switchKey: const ValueKey('generate-signs'),
            padding: EdgeInsets.zero,
            title: Text(t.loginGenerateSigns),
            subtitle: const Text(PasswordRules.signChars),
            value: _rules.signs,
            onChanged: last && _rules.signs
                ? null
                : (on) => _change(_with(signs: on)),
          ),
          const SizedBox(height: 16),
          Text(t.loginGenerateKept),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                key: const ValueKey('generate-again'),
                onPressed: () => _change(_rules),
                child: ActionWords(Icons.refresh, Text(t.loginGenerateAgain)),
              ),
              FilledButton(
                key: const ValueKey('generate-use'),
                onPressed: () => Navigator.of(context).pop(_made),
                child: ActionWords(Icons.check, Text(t.loginGenerateUse)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Offers the Area for passwords after the Login [noteId] was made
/// (obf-1195), when it is the first ([Logins.offersPasswordsArea]):
/// "Make Passwords Area" makes it, Hidden from AI with the Login in it,
/// locked with the Area Lock when a PIN is set, and opened for now so
/// the Login stays in sight; "Not now" leaves all as it is. Locked, the
/// top says so; without a PIN a dialog says it is not locked and how to
/// lock it. Whether the Area was made.
Future<bool> offerPasswordsArea(
  BuildContext context,
  Store store,
  String noteId,
) async {
  final logins = Logins(store);
  if (!logins.offersPasswordsArea(noteId)) return false;
  final t = context.t;
  final take = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('passwords-area-offer'),
      title: Text(t.passwordsAreaOfferTitle),
      content: Text(t.passwordsAreaOfferText),
      actions: [
        TextButton(
          key: const ValueKey('passwords-area-not-now'),
          onPressed: () => Navigator.of(context).pop(false),
          child: ActionWords(Icons.snooze, Text(t.notNow)),
        ),
        FilledButton(
          key: const ValueKey('passwords-area-make'),
          onPressed: () => Navigator.of(context).pop(true),
          child: ActionWords(Icons.add, Text(t.passwordsAreaMake)),
        ),
      ],
    ),
  );
  if (!context.mounted || take != true) return false;
  // A sync while it asked may have made another first.
  if (!logins.offersPasswordsArea(noteId)) return false;
  final made = logins.makePasswordsArea(t.passwordsAreaName, noteId: noteId);
  if (made.locked) {
    LockScope.of(context)?.openArea(made.area.id);
    // Masked in the calendar as the Area Locks page does; the alarms
    // are armed anew when the app goes into the background.
    final mirror = CalendarMirrorScope.of(context);
    if (mirror != null) unawaited(mirror.sync());
    AnnouncementsScope.of(context)?.announce(t.passwordsAreaLocked);
    return true;
  }
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('passwords-area-not-locked'),
      title: Text(t.passwordsAreaMadeTitle),
      content: Text(t.passwordsAreaNotLocked),
      actions: [
        TextButton(
          key: const ValueKey('passwords-area-ok'),
          onPressed: () => Navigator.of(context).pop(),
          child: ActionWords(Icons.close, Text(t.close)),
        ),
      ],
    ),
  );
  return true;
}

/// Offers the Area [area] an Import of passwords made just now
/// (obf-1199) as an Area for passwords, as [offerPasswordsArea] offers
/// one after the first Login ([Logins.offersPasswordsAreaFor]): "Lock and
/// hide" hides it from AI with the icon `key` and locks it with the Area
/// Lock when a PIN is set, opened for now so its Logins stay in sight;
/// "Not now" leaves all as it is. Locked, the top says so; without a PIN
/// a dialog says it is not locked and how to lock it. Whether it was
/// made one.
Future<bool> offerPasswordsAreaOf(
  BuildContext context,
  Store store,
  Area area,
) async {
  final logins = Logins(store);
  if (!logins.offersPasswordsAreaFor(area.id)) return false;
  final t = context.t;
  final take = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('passwords-import-offer'),
      title: Text(t.passwordsImportOfferTitle),
      content: Text(t.passwordsImportOfferText(areaName(t, area))),
      actions: [
        TextButton(
          key: const ValueKey('passwords-import-not-now'),
          onPressed: () => Navigator.of(context).pop(false),
          child: ActionWords(Icons.snooze, Text(t.notNow)),
        ),
        FilledButton(
          key: const ValueKey('passwords-import-make'),
          onPressed: () => Navigator.of(context).pop(true),
          child: ActionWords(Icons.add, Text(t.passwordsImportOfferMake)),
        ),
      ],
    ),
  );
  if (!context.mounted || take != true) return false;
  // A sync while it asked may have shared it meanwhile.
  if (!logins.offersPasswordsAreaFor(area.id)) return false;
  final made = logins.makePasswordsAreaOf(area.id);
  if (made.locked) {
    LockScope.of(context)?.openArea(area.id);
    // Masked in the calendar as the Area Locks page does; the alarms
    // are armed anew when the app goes into the background.
    final mirror = CalendarMirrorScope.of(context);
    if (mirror != null) unawaited(mirror.sync());
    AnnouncementsScope.of(context)?.announce(t.passwordsImportLocked);
    return true;
  }
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('passwords-import-not-locked'),
      title: Text(t.passwordsImportHiddenTitle),
      content: Text(t.passwordsAreaNotLocked),
      actions: [
        TextButton(
          key: const ValueKey('passwords-import-ok'),
          onPressed: () => Navigator.of(context).pop(),
          child: ActionWords(Icons.close, Text(t.close)),
        ),
      ],
    ),
  );
  return true;
}
