import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'account_note_view.dart';
import 'app_links.dart';
import 'app_lock.dart';
import 'browser.dart';
import 'l10n.dart';
import 'look.dart';
import 'pictograms.dart';
import 'spotlight.dart';

/// The locked Areas whose Notes stay out of sight now (obf-1363): those
/// [lock] has closed; without an App Lock to ask, every locked Area.
Set<String> closedAreasNow(Store store, AppLock? lock) =>
    lock?.closedAreas ??
    {
      for (final area in Places(store).areas())
        if (store.isAreaLocked(area.id)) area.id,
    };

/// "Held by Anna Weber" of the [holders] of an Account (obf-1363), their
/// names joined by commas; null while none has a name.
String? accountHeldBy(AppLocalizations t, List<AccountHolder> holders) {
  final names = [
    for (final holder in holders)
      if (holder.name.isNotEmpty) holder.name,
  ];
  return names.isEmpty ? null : t.bankAccountHeldBy(names.join(', '));
}

/// What the dialog of a bank account holds as typed (obf-1363).
typedef BankAccountTyped = ({
  String name,
  String iban,
  String bic,
  String holder,
});

/// Add bank account… of the Person [personId] (obf-1363, ADR 0092): asks
/// "New bank account", its holder ready with the Person's name, and
/// makes the Account the Person holds in the Person's place. The new
/// Note's id, or null when cancelled or no longer allowed.
Future<String?> addBankAccount(
  BuildContext context,
  Notes notes,
  String personId,
) async {
  final accounts = AccountNotes(notes.store);
  final person = notes.byId(personId);
  if (person == null || !accounts.mayAddBankAccount(personId)) return null;
  final typed = await showDialog<BankAccountTyped>(
    context: context,
    builder: (_) => BankAccountDialog(
      title: context.t.bankAccountNew,
      action: context.t.create,
      bank: true,
      holder: AccountNotes.holderName(person),
    ),
  );
  // A sync may have taken the right away while the dialog was open.
  if (typed == null || !accounts.mayAddBankAccount(personId)) return null;
  try {
    return accounts.addBankAccount(
      personId,
      name: typed.name,
      iban: typed.iban,
      bic: typed.bic,
      holder: typed.holder,
    );
  } on ArgumentError {
    return null;
  } on StateError {
    return null;
  }
}

/// The dialog of a bank account (obf-1363): with [bank] the bank's name
/// first, then its IBAN, BIC and holder, filled with what is given. An
/// IBAN whose check fails is marked as typed and saved all the same.
/// With [bank], [action] refuses only while every field is empty, as
/// nothing could be made of it. Pops with what is typed.
class BankAccountDialog extends StatefulWidget {
  final String title;
  final String action;
  final bool bank;
  final String iban;
  final String bic;
  final String holder;

  const BankAccountDialog({
    super.key,
    required this.title,
    required this.action,
    this.bank = false,
    this.iban = '',
    this.bic = '',
    this.holder = '',
  });

  @override
  State<BankAccountDialog> createState() => _BankAccountDialogState();
}

class _BankAccountDialogState extends State<BankAccountDialog> {
  final _name = TextEditingController();
  late final _iban = TextEditingController(
    text: AccountIbans.grouped(widget.iban),
  );
  late final _bic = TextEditingController(text: widget.bic);
  late final _holder = TextEditingController(text: widget.holder);

  /// Whether the last tap on [BankAccountDialog.action] found every
  /// field empty.
  var _nothing = false;

  @override
  void dispose() {
    for (final c in [_name, _iban, _bic, _holder]) {
      c.dispose();
    }
    super.dispose();
  }

  void _done() {
    final typed = (
      name: _name.text.trim(),
      iban: _iban.text,
      bic: _bic.text,
      holder: _holder.text.replaceAll(RegExp('[\r\n]'), ' ').trim(),
    );
    if (widget.bank &&
        typed.name.isEmpty &&
        AccountIbans.compact(typed.iban).isEmpty &&
        AccountIbans.compact(typed.bic).isEmpty &&
        typed.holder.isEmpty) {
      setState(() => _nothing = true);
      return;
    }
    Navigator.of(context).pop(typed);
  }

  void _typed() {
    // The IBAN's mark follows what is typed; an answer about nothing
    // typed goes once something is.
    setState(() => _nothing = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final iban = AccountIbans.compact(_iban.text);
    InputDecoration named(String words, {String? error}) =>
        InputDecoration(labelText: words, errorText: error, errorMaxLines: 3);
    Widget field(
      String key,
      TextEditingController controller,
      InputDecoration decoration, {
      bool capitals = false,
      bool focus = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        key: ValueKey(key),
        controller: controller,
        autofocus: focus,
        autocorrect: !capitals,
        enableSuggestions: !capitals,
        textCapitalization: capitals
            ? TextCapitalization.characters
            : TextCapitalization.words,
        onChanged: (_) => _typed(),
        decoration: decoration,
      ),
    );
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.bank)
              field(
                'bank-account-bank',
                _name,
                named(t.bankAccountBank),
                focus: true,
              ),
            field(
              'bank-account-iban',
              _iban,
              named(
                t.bankAccountIban,
                error: _nothing
                    ? t.bankAccountNothing
                    : iban.isNotEmpty && !AccountIbans.isValid(iban)
                    ? t.bankAccountIbanInvalid
                    : null,
              ),
              capitals: true,
              focus: !widget.bank,
            ),
            field(
              'bank-account-bic',
              _bic,
              named(t.bankAccountBic),
              capitals: true,
            ),
            field('bank-account-holder', _holder, named(t.bankAccountHolder)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: ActionWords(Icons.close, Text(t.cancel)),
        ),
        FilledButton(
          key: const ValueKey('bank-account-save'),
          onPressed: _done,
          child: ActionWords(Icons.save_outlined, Text(widget.action)),
        ),
      ],
    );
  }
}

/// An IBAN as shown (obf-1363): in groups of four, under it a mark where
/// its check fails, and beside it a button copying it without spaces.
/// Copied says nothing at the top (UI laws, "Announcements"): the button
/// turns into a tick, "IBAN copied" its tooltip, until the IBAN changes.
class IbanText extends StatefulWidget {
  /// The IBAN, [AccountIbans.compact].
  final String iban;

  /// Starts the keys of its parts: `<keys>-iban`, `<keys>-iban-copy`.
  final String keys;

  const IbanText({super.key, required this.iban, required this.keys});

  @override
  State<IbanText> createState() => _IbanTextState();
}

class _IbanTextState extends State<IbanText> {
  var _copied = false;

  @override
  void didUpdateWidget(IbanText old) {
    super.didUpdateWidget(old);
    if (old.iban != widget.iban) _copied = false;
  }

  Future<void> _copy() async {
    await Clipboard.setData(
      ClipboardData(text: AccountIbans.compact(widget.iban)),
    );
    if (!mounted) return;
    setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AccountIbans.grouped(widget.iban),
                key: ValueKey('${widget.keys}-iban'),
              ),
              if (!AccountIbans.isValid(widget.iban))
                Text(
                  t.bankAccountIbanInvalid,
                  key: ValueKey('${widget.keys}-iban-invalid'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          key: ValueKey('${widget.keys}-iban-copy'),
          tooltip: _copied ? t.bankAccountIbanCopied : t.bankAccountCopyIban,
          icon: ActionIcon(
            Icon(_copied ? Icons.check : Icons.content_copy_outlined),
            _copied ? t.bankAccountIbanCopied : t.bankAccountCopyIban,
          ),
          onPressed: () => unawaited(_copy()),
        ),
      ],
    );
  }
}

/// The bank accounts a Person holds, in its Note's editor under its
/// fields (obf-1363, ADR 0092), headed "Bank accounts": each Account by
/// its name with its IBAN ([IbanText]), a tap opening it; then "Add bank
/// account…" for who may add one. Nothing while there is neither. It
/// follows the log; those of a closed locked Area stay out.
class PersonBankAccounts extends StatefulWidget {
  final Notes notes;
  final String noteId;

  const PersonBankAccounts({
    super.key,
    required this.notes,
    required this.noteId,
  });

  @override
  State<PersonBankAccounts> createState() => _PersonBankAccountsState();
}

class _PersonBankAccountsState extends State<PersonBankAccounts>
    with ReloadsOnLogChange {
  late final _accounts = AccountNotes(widget.notes.store);
  List<HeldAccount> _held = const [];
  var _mayAdd = false;
  AppLock? _lock;

  @override
  Store get log => widget.notes.store;

  @override
  void reloadLog() => setState(_load);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _lock = LockScope.of(context);
    _load();
  }

  @override
  void didUpdateWidget(PersonBankAccounts old) {
    super.didUpdateWidget(old);
    if (old.noteId != widget.noteId || old.notes != widget.notes) _load();
  }

  void _load() {
    _held = _accounts.accountsHeldBy(
      widget.noteId,
      closed: closedAreasNow(widget.notes.store, _lock),
    );
    _mayAdd = _accounts.mayAddBankAccount(widget.noteId);
  }

  Future<void> _add() async {
    await addBankAccount(context, widget.notes, widget.noteId);
    if (!mounted) return;
    setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    if (_held.isEmpty && !_mayAdd) return const SizedBox.shrink();
    final t = context.t;
    final weak = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      key: const ValueKey('person-bank-accounts'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(t.bankAccounts, style: sectionHeading(context)),
        ),
        for (final held in _held)
          // Its own Material: the editor's page lies coloured behind it.
          Material(
            type: MaterialType.transparency,
            child: ListTile(
              key: ValueKey('bank-account-${held.note.id}'),
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.account_balance_outlined, color: weak),
              title: Text(
                LinkedFrom.nameOf(held.note),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: switch (held.account.iban) {
                final iban? => IbanText(
                  iban: iban,
                  keys: 'bank-account-${held.note.id}',
                ),
                null => null,
              },
              onTap: () => followAppLink(
                context,
                AppLink(AppLinkKind.note, held.note.id),
              ),
            ),
          ),
        if (_mayAdd)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Spotlight(
              id: 'editor-bank-accounts',
              child: TextButton.icon(
                key: const ValueKey('person-add-bank-account'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => unawaited(_add()),
                icon: besideWords(context, const Icon(Icons.add)),
                label: ActionWords(Icons.add, Text(t.bankAccountAdd)),
              ),
            ),
          ),
      ],
    );
  }
}

/// An Account's bank details in its Note's editor (obf-1363, ADR 0092),
/// headed "Account details": its IBAN ([IbanText]), BIC and holder as they
/// are, the pencil changing them in [BankAccountDialog] for who may; the
/// switch Mine; and, while it has no currency, "Currency" giving it one
/// once. Nothing while the Note is no Account. It follows the log.
class AccountBankDetails extends StatefulWidget {
  final Notes notes;
  final String noteId;

  const AccountBankDetails({
    super.key,
    required this.notes,
    required this.noteId,
  });

  @override
  State<AccountBankDetails> createState() => _AccountBankDetailsState();
}

class _AccountBankDetailsState extends State<AccountBankDetails>
    with ReloadsOnLogChange {
  late final _accounts = AccountNotes(widget.notes.store);
  AccountNote? _account;
  var _changes = false;
  var _givesCurrency = false;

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
  void didUpdateWidget(AccountBankDetails old) {
    super.didUpdateWidget(old);
    if (old.noteId != widget.noteId || old.notes != widget.notes) _load();
  }

  void _load() {
    final account = _account = _accounts.byNote(widget.noteId);
    _changes = account != null && _accounts.mayChangeDetails(widget.noteId);
    _givesCurrency = account != null && _accounts.maySetCurrency(widget.noteId);
  }

  Future<void> _edit(AccountNote account) async {
    final t = context.t;
    final typed = await showDialog<BankAccountTyped>(
      context: context,
      builder: (_) => BankAccountDialog(
        title: t.accountDetails,
        action: t.save,
        iban: account.iban ?? '',
        bic: account.bic ?? '',
        holder: account.holder ?? '',
      ),
    );
    if (typed == null || !mounted) return;
    if (_accounts.mayChangeDetails(widget.noteId)) {
      try {
        _accounts.setDetails(
          widget.noteId,
          iban: typed.iban,
          bic: typed.bic,
          holder: typed.holder,
        );
      } on ArgumentError {
        // A holder of two lines the field could not have taken.
      }
    }
    setState(_load);
  }

  Future<void> _mine(bool mine) async {
    if (!_accounts.mayChangeDetails(widget.noteId)) {
      setState(_load);
      return;
    }
    _accounts.setMine(widget.noteId, mine);
    setState(_load);
    // Its money counts in Finances now: in which currency is asked
    // there (ADR 0092).
    if (mine && _givesCurrency) await _currency();
  }

  Future<void> _currency() async {
    await giveAccountCurrency(context, widget.notes.store, widget.noteId);
    if (!mounted) return;
    setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    final account = _account;
    if (account == null) return const SizedBox.shrink();
    final t = context.t;
    final theme = Theme.of(context);
    final weak = theme.colorScheme.onSurfaceVariant;
    final label = theme.textTheme.labelMedium?.copyWith(color: weak);
    Widget value(String key, String words, String? value) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(words, style: label),
          Text(value ?? '—', key: ValueKey(key)),
        ],
      ),
    );
    return Column(
      key: const ValueKey('account-details'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(t.accountDetails, style: sectionHeading(context)),
            ),
            if (_changes)
              IconButton(
                key: const ValueKey('account-details-edit'),
                tooltip: t.edit,
                icon: ActionIcon(Icon(Icons.edit_outlined), t.edit),
                onPressed: () => unawaited(_edit(account)),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.bankAccountIban, style: label),
              switch (account.iban) {
                final iban? => IbanText(iban: iban, keys: 'account'),
                null => const Text('—', key: ValueKey('account-iban')),
              },
            ],
          ),
        ),
        value('account-bic', t.bankAccountBic, account.bic),
        value('account-holder', t.bankAccountHolder, account.holder),
        SwitchBelow(
          switchKey: const ValueKey('account-mine'),
          padding: EdgeInsets.zero,
          title: Text(t.accountMine),
          subtitle: Text(t.accountMineDetail),
          value: account.isMine,
          onChanged: _changes ? (on) => unawaited(_mine(on)) : null,
        ),
        if (_givesCurrency)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('account-set-currency'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () => unawaited(_currency()),
              icon: besideWords(context, const Icon(Icons.euro_outlined)),
              label: ActionWords(Icons.euro_outlined, Text(t.accountCurrency)),
            ),
          ),
      ],
    );
  }
}

/// Gives the Account [noteId], which has none, its currency once
/// (obf-1363, ADR 0092): asks it as a new Account does, the field holding
/// the one of this Device's region, and keeps it where the core still
/// takes it. Whether it did.
Future<bool> giveAccountCurrency(
  BuildContext context,
  Store store,
  String noteId,
) async {
  final accounts = AccountNotes(store);
  if (!accounts.maySetCurrency(noteId)) return false;
  final code = await askAccountCurrency(
    context,
    WidgetsBinding.instance.platformDispatcher.locale.countryCode,
    action: context.t.save,
  );
  // A sync may have given it one meanwhile; once it holds Transactions
  // only a currency of two decimals is taken.
  if (code == null || !accounts.maySetCurrency(noteId, currency: code)) {
    return false;
  }
  accounts.setCurrency(noteId, code);
  return true;
}
