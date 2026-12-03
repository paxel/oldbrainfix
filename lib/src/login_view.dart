import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'announcements.dart';
import 'app_lock.dart';
import 'browser.dart';
import 'calendar_mirror.dart';
import 'covered_text.dart';
import 'l10n.dart';
import 'look.dart';
import 'page_bar.dart';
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
/// [SecretClipboard.clearAfter], and a generator; whether it has a
/// one-time code and a passkey. Who may change the Note changes each
/// field in a dialog of its own, one write each. It follows the log.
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

  void _load() {
    _login = _logins.byNote(widget.noteId);
    _changes = _login != null && _logins.mayChange(widget.noteId);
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
    // Lesser actions in a row: text buttons with an icon, below what
    // they act on (UI laws, "The control goes below its text").
    Widget button(
      String key,
      IconData icon,
      String words,
      VoidCallback onPressed,
    ) => TextButton.icon(
      key: ValueKey(key),
      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(words),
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
                  Icons.copy,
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
                  Icons.copy,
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
                  Icons.password,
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
          field(
            'login-one-time-code',
            t.loginOneTimeCode,
            Text(
              login.oneTimeCode == null
                  ? t.loginOneTimeCodeNotSet
                  : t.loginOneTimeCodeSet,
              style: login.oneTimeCode == null ? empty : value,
            ),
          ),
          if (login.passkeys.isNotEmpty)
            Padding(
              key: const ValueKey('login-passkey'),
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Icon(Icons.key, size: 20, color: weak),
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
/// until its eye shows it.
Future<String?> _askField(
  BuildContext context, {
  required Key key,
  required String title,
  required String initial,
  String? hint,
  bool lines = false,
  bool secret = false,
}) => showDialog<String>(
  context: context,
  builder: (_) => _FieldDialog(
    fieldKey: key,
    title: title,
    initial: initial,
    hint: hint,
    lines: lines,
    secret: secret,
  ),
);

class _FieldDialog extends StatefulWidget {
  final Key fieldKey;
  final String title;
  final String initial;
  final String? hint;
  final bool lines;
  final bool secret;

  const _FieldDialog({
    required this.fieldKey,
    required this.title,
    required this.initial,
    required this.hint,
    required this.lines,
    required this.secret,
  });

  @override
  State<_FieldDialog> createState() => _FieldDialogState();
}

class _FieldDialogState extends State<_FieldDialog> {
  late final _typed = TextEditingController(text: widget.initial);
  late var _hidden = widget.secret;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_typed.text);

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
        decoration: InputDecoration(
          helperText: widget.hint,
          helperMaxLines: 3,
          suffixIcon: widget.secret
              ? IconButton(
                  key: const ValueKey('login-field-eye'),
                  tooltip: _hidden ? t.loginShowPassword : t.loginHidePassword,
                  onPressed: () => setState(() => _hidden = !_hidden),
                  icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off),
                )
              : null,
        ),
        onSubmitted: widget.lines ? null : (_) => _done(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.cancel),
        ),
        FilledButton(
          key: const ValueKey('login-field-save'),
          onPressed: _done,
          child: Text(t.save),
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
                child: Text(t.loginGenerateAgain),
              ),
              FilledButton(
                key: const ValueKey('generate-use'),
                onPressed: () => Navigator.of(context).pop(_made),
                child: Text(t.loginGenerateUse),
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
          child: Text(t.notNow),
        ),
        FilledButton(
          key: const ValueKey('passwords-area-make'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(t.passwordsAreaMake),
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
          child: Text(t.close),
        ),
      ],
    ),
  );
  return true;
}
