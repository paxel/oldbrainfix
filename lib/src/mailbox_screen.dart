import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'auto_sync.dart';
import 'l10n.dart';
import 'look.dart';
import 'mail_fetch.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'schedule_text.dart';
import 'secret_field.dart';
import 'system_bars.dart';
import 'tap_mark.dart';

/// Opens the Mailbox page on top, from the Imports' Mail and the Area
/// "Mail"'s Mailbox… (obf-1323).
Future<void> openMailbox(BuildContext context, Store store) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => MailboxScreen(store: store)));

/// Whether [areaId] is the Area "Mail" of the Mailbox set up, whose ⋮
/// offers Mailbox… (obf-1323).
bool isMailArea(Store store, String areaId) =>
    Mail(store).setup?.area == areaId;

/// The Mailbox (obf-1323, ADR 0089): IMAP or POP3 (obf-1372), the
/// server, the port (993, or 995 for POP3), the username and the password
/// of the mailbox the user forwards Mails to, and for IMAP whether a Mail
/// fetched moves into "Old Brain Fix" or is deleted, set up for all of
/// their own Devices. The password field starts empty
/// and never shows the one kept: left empty, Save keeps it. Save, Fetch
/// now, which saves first what was typed, and Remove, which asks first;
/// under them how the last fetch while the app runs went, in words.
class MailboxScreen extends StatefulWidget {
  final Store store;

  /// The app's fetches; read from [MailFetchScope] where none is given,
  /// and without either there is no Fetch now.
  final MailFetcher? fetcher;

  const MailboxScreen({super.key, required this.store, this.fetcher});

  @override
  State<MailboxScreen> createState() => _MailboxScreenState();
}

class _MailboxScreenState extends State<MailboxScreen> {
  final _host = TextEditingController();
  final _port = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();

  /// The Mailbox as set up; null while none is.
  MailboxSetup? _setup;
  MailFetcher? _fetcher;

  /// IMAP or POP3, and what follows a fetch over IMAP, as chosen
  /// (obf-1372).
  var _protocol = MailProtocol.imap;
  var _after = MailAfterFetch.move;

  /// Whether the fields held what Save refused, or Save just kept them.
  var _refused = false;
  var _saved = false;

  @override
  void initState() {
    super.initState();
    _setup = Mail(widget.store).setup;
    _fill();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _fetcher = widget.fetcher ?? MailFetchScope.of(context);
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  /// The fields as [_setup] has them, the password's empty.
  void _fill() {
    final setup = _setup;
    _host.text = setup?.host ?? '';
    _port.text = '${setup?.port ?? MailKeys.imapsPort}';
    _username.text = setup?.username ?? '';
    _password.clear();
    _protocol = setup?.protocol ?? MailProtocol.imap;
    _after = setup?.afterFetch ?? MailAfterFetch.move;
  }

  /// IMAP or POP3 picked: the port follows where it still held the
  /// other's.
  void _pickProtocol(MailProtocol picked) {
    setState(() {
      if (_port.text.trim() == '${_protocol.port}') {
        _port.text = '${picked.port}';
      }
      _protocol = picked;
      _refused = false;
      _saved = false;
    });
  }

  void _typed() {
    if (!_refused && !_saved) return;
    setState(() {
      _refused = false;
      _saved = false;
    });
  }

  /// Whether the fields differ from the Mailbox set up, a password typed
  /// counting.
  bool get _changed {
    final setup = _setup;
    return setup == null ||
        _host.text.trim() != setup.host ||
        _port.text.trim() != '${setup.port}' ||
        _username.text.trim() != setup.username ||
        _protocol != setup.protocol ||
        _after != setup.afterFetch ||
        _password.text.isNotEmpty;
  }

  /// Keeps what was typed for all of the user's own Devices; an empty
  /// password keeps the one there. Whether it is kept: what the core
  /// refuses is said under the fields.
  bool _save() {
    final port = int.tryParse(_port.text.trim());
    final MailboxSetup setup;
    try {
      if (port == null) throw ArgumentError('a port from 1 to 65535');
      setup = Mail(widget.store).setUp(
        host: _host.text,
        port: port,
        username: _username.text,
        password: _password.text.isEmpty ? null : _password.text,
        protocol: _protocol,
        afterFetch: _after,
      );
    } on ArgumentError {
      setState(() {
        _refused = true;
        _saved = false;
      });
      return false;
    }
    setState(() {
      _setup = setup;
      _refused = false;
      _saved = true;
      _fill();
    });
    // The periodic work runs while a Mailbox with its password is set up.
    AutoSyncScope.of(context)?.devicesChanged();
    return true;
  }

  /// Saves first what was typed, then fetches at once, by hand.
  Future<void> _fetchNow() async {
    final fetcher = _fetcher;
    if (fetcher == null) return;
    if (_changed && !_save()) return;
    await fetcher.fetch(byHand: true);
  }

  Future<void> _remove() async {
    final t = context.t;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.mailboxRemoveTitle),
        content: Text(t.mailboxRemoveAsk),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: ActionWords(Icons.close, Text(t.cancel)),
          ),
          DestructiveButton(
            key: const ValueKey('mailbox-remove-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: ActionWords(Icons.delete_outline, Text(t.remove)),
          ),
        ],
      ),
    );
    if (!mounted || sure != true) return;
    Mail(widget.store).clear();
    setState(() {
      _setup = null;
      _refused = false;
      _saved = false;
      _fill();
    });
    AutoSyncScope.of(context)?.devicesChanged();
  }

  Widget _field(
    String key,
    TextEditingController controller,
    String label, {
    String? hint,
    String? helper,
    TextInputType? keyboard,
    bool obscure = false,
  }) {
    final decoration = InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helper,
      helperMaxLines: 4,
      border: const OutlineInputBorder(),
    );
    // A hidden one has the eye that shows it (obf-1398).
    if (obscure) {
      return SecretField(
        name: key,
        controller: controller,
        keyboardType: keyboard,
        onChanged: (_) => _typed(),
        decoration: decoration,
      );
    }
    return TextField(
      key: ValueKey(key),
      controller: controller,
      keyboardType: keyboard,
      autocorrect: false,
      enableSuggestions: false,
      onChanged: (_) => _typed(),
      decoration: decoration,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final weak = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final setup = _setup;
    final fetcher = _fetcher;
    return Scaffold(
      appBar: pageBar(context, title: t.mailboxTitle),
      body: ListView(
        key: const ValueKey('mailbox'),
        padding: clearOfSystemBars(context, const EdgeInsets.all(16)),
        children: [
          Text(t.mailboxIntro),
          const SizedBox(height: 16),
          Text(t.mailboxProtocol, style: theme.textTheme.titleSmall),
          RadioColumn<MailProtocol>(
            key: const ValueKey('mailbox-protocol'),
            value: _protocol,
            onChanged: _pickProtocol,
            options: [
              RadioOption(
                key: const ValueKey('mailbox-imap'),
                value: MailProtocol.imap,
                title: Text(t.mailboxImap),
              ),
              RadioOption(
                key: const ValueKey('mailbox-pop3'),
                value: MailProtocol.pop3,
                title: Text(t.mailboxPop3),
                subtitle: Text(t.mailboxPop3Deletes),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _field(
            'mailbox-host',
            _host,
            t.mailboxHost,
            hint: t.mailboxHostHint,
            keyboard: TextInputType.url,
          ),
          const SizedBox(height: 16),
          _field(
            'mailbox-port',
            _port,
            t.mailboxPort,
            keyboard: TextInputType.number,
          ),
          const SizedBox(height: 16),
          _field(
            'mailbox-username',
            _username,
            t.mailboxUsername,
            keyboard: TextInputType.emailAddress,
          ),
          const SizedBox(height: 16),
          _field(
            'mailbox-password',
            _password,
            t.mailboxPassword,
            // Never the password kept: only that there is one.
            helper: (setup?.hasPassword ?? false)
                ? t.mailboxPasswordKept
                : t.mailboxPasswordHelp,
            keyboard: TextInputType.visiblePassword,
            obscure: true,
          ),
          if (_protocol == MailProtocol.imap) ...[
            const SizedBox(height: 16),
            Text(t.mailboxAfterFetch, style: theme.textTheme.titleSmall),
            RadioColumn<MailAfterFetch>(
              key: const ValueKey('mailbox-after'),
              value: _after,
              onChanged: (picked) => setState(() {
                _after = picked;
                _refused = false;
                _saved = false;
              }),
              options: [
                RadioOption(
                  key: const ValueKey('mailbox-after-move'),
                  value: MailAfterFetch.move,
                  title: Text(t.mailboxAfterMove),
                ),
                RadioOption(
                  key: const ValueKey('mailbox-after-delete'),
                  value: MailAfterFetch.delete,
                  title: Text(t.mailboxAfterDelete),
                ),
              ],
            ),
          ],
          if (_refused) ...[
            const SizedBox(height: 8),
            Text(
              t.mailboxRefused,
              key: const ValueKey('mailbox-refused'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                key: const ValueKey('mailbox-save'),
                onPressed: _save,
                child: ActionWords(Icons.save_outlined, Text(t.save)),
              ),
              if (fetcher != null)
                ListenableBuilder(
                  listenable: fetcher,
                  builder: (context, _) => OutlinedButton(
                    key: const ValueKey('mailbox-fetch'),
                    onPressed: fetcher.running
                        ? null
                        : () => unawaited(TapMarks.track(context, _fetchNow())),
                    child: ActionWords(
                      Icons.cloud_download_outlined,
                      Text(
                        fetcher.running ? t.mailboxFetching : t.mailboxFetchNow,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (_saved) ...[
            const SizedBox(height: 8),
            Text(t.mailboxSaved, key: const ValueKey('mailbox-saved')),
          ],
          if (fetcher != null)
            ListenableBuilder(
              listenable: fetcher,
              builder: (context, _) {
                final last = fetcher.last;
                if (last == null) return const SizedBox.shrink();
                final locale = Localizations.localeOf(context).toString();
                final at = last.at;
                return Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Column(
                    key: const ValueKey('mailbox-result'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.mailboxLast(
                          clockText(locale, ClockTime(at.hour, at.minute)),
                        ),
                        style: weak,
                      ),
                      const SizedBox(height: 4),
                      for (final line in mailFetchLines(t, last.summary))
                        Text(line),
                    ],
                  ),
                );
              },
            ),
          if (setup != null) ...[
            const SizedBox(height: 32),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton(
                key: const ValueKey('mailbox-remove'),
                onPressed: () => unawaited(_remove()),
                child: ActionWords(Icons.delete_outline, Text(t.mailboxRemove)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// How a fetch went, in plain words, a line each (obf-1323): why it did
/// not run or ended early, what the server answered when it refused
/// (obf-1399), then the Mails taken, those already Notes,
/// too large, unread and left for the next one; "No new Mails." for
/// none. Without a [summary] the fetch itself failed.
List<String> mailFetchLines(AppLocalizations t, MailFetchSummary? summary) {
  if (summary == null) return [t.mailFetchFailed];
  final problem = switch (summary.problem) {
    null => null,
    MailProblem.notSetUp => t.mailProblemNotSetUp,
    MailProblem.area => t.mailProblemArea,
    MailProblem.unreachable => t.mailProblemUnreachable,
    MailProblem.certificate => t.mailProblemCertificate,
    MailProblem.login => t.mailProblemLogin,
    MailProblem.server => t.mailProblemServer,
  };
  final lines = [
    ?problem,
    // The server's own answer to a refusal (obf-1399).
    if (summary.said case final said?) t.mailServerSaid(said),
    if (summary.taken > 0) t.mailFetchedTaken(summary.taken),
    if (summary.held > 0) t.mailFetchedHeld(summary.held),
    if (summary.tooLarge > 0) t.mailFetchedTooLarge(summary.tooLarge),
    if (summary.failed > 0) t.mailFetchedFailed(summary.failed),
    if (summary.left > 0) t.mailFetchedLeft(summary.left),
  ];
  return lines.isEmpty ? [t.mailFetchedNone] : lines;
}
