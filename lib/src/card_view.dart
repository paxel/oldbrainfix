import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'browser.dart';
import 'l10n.dart';
import 'login_view.dart';
import 'look.dart';
import 'pictograms.dart';
import 'routine_editor_screen.dart' show deviceWallClock;

/// What a compact card says of the payment card of [account] (obf-1379,
/// ADR 0093): its number masked, `•••• 4821`, and "Expired" beside it
/// once it is past its month on [today]; null without a number. No
/// secret ever shows on a card.
String? accountCardGlance(AppLocalizations t, AccountNote account, Day today) {
  final card = account.card;
  final masked = card?.masked;
  if (card == null || masked == null) return null;
  return card.isExpired(today) ? '$masked · ${t.cardExpired}' : masked;
}

/// What the dialog of a payment card holds as typed (obf-1379); [name]
/// and [currency] only from "Add card…".
typedef CardTyped = ({
  String name,
  String currency,
  String number,
  String expiry,
  String nameOnCard,
  String code,
});

/// "Add card…" in Finances (obf-1379, ADR 0093): asks "New card", its
/// currency ready with the one of this Device's [region], and makes the
/// person's own Account holding the card in Unsorted. The new Note's id,
/// or null when cancelled.
Future<String?> addCardAccount(
  BuildContext context,
  Store store,
  String? region,
) async {
  final t = context.t;
  final typed = await showDialog<CardTyped>(
    context: context,
    builder: (_) => CardDialog(
      title: t.cardNew,
      action: t.create,
      create: true,
      currency: switch (region) {
        final region? => AccountCurrencies.forRegion(region) ?? '',
        null => '',
      },
    ),
  );
  if (typed == null) return null;
  try {
    return AccountNotes(store).addCard(
      typed.name,
      typed.currency,
      number: typed.number,
      expiry: typed.expiry,
      nameOnCard: typed.nameOnCard,
      code: typed.code,
    );
  } on ArgumentError {
    // The dialog let through only what the core takes.
    return null;
  }
}

/// The dialog of a payment card (obf-1379): with [create] a name and a
/// currency first, then the card's number, expiry, name on card and
/// security code, filled with what is given, the code covered until its
/// eye is tapped. A number whose check digit does not match is marked as
/// typed and saved all the same; a number that is no card number, an
/// expiry that is no month and year and, with [create], a currency that
/// is no code or nothing to name the card by keep it open, saying why
/// under the field. Pops with what is typed.
class CardDialog extends StatefulWidget {
  final String title;
  final String action;
  final bool create;
  final String currency;
  final String number;
  final String expiry;
  final String nameOnCard;
  final String code;

  const CardDialog({
    super.key,
    required this.title,
    required this.action,
    this.create = false,
    this.currency = '',
    this.number = '',
    this.expiry = '',
    this.nameOnCard = '',
    this.code = '',
  });

  @override
  State<CardDialog> createState() => _CardDialogState();
}

class _CardDialogState extends State<CardDialog> {
  final _name = TextEditingController();
  late final _currency = TextEditingController(text: widget.currency);
  late final _number = TextEditingController(
    text: switch (AccountCards.numberOf(widget.number)) {
      final digits? => AccountCards.grouped(digits),
      null => widget.number,
    },
  );
  late final _expiry = TextEditingController(
    text: widget.expiry.isEmpty ? '' : AccountCards.shownExpiry(widget.expiry),
  );
  late final _nameOnCard = TextEditingController(text: widget.nameOnCard);
  late final _code = TextEditingController(text: widget.code);

  /// Whether the security code shows as typed.
  var _codeShown = false;

  /// What the last tap on [CardDialog.action] found wrong; all false
  /// once it is typed into again.
  var _badCurrency = false;
  var _badNumber = false;
  var _badExpiry = false;
  var _nothing = false;

  @override
  void dispose() {
    for (final c in [_name, _currency, _number, _expiry, _nameOnCard, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _oneLine(String text) =>
      text.replaceAll(RegExp('[\r\n]'), ' ').trim();

  void _done() {
    final typed = (
      name: _oneLine(_name.text),
      currency: AccountCurrencies.codeOf(_currency.text) ?? '',
      number: _number.text.trim(),
      expiry: _expiry.text.trim(),
      nameOnCard: _oneLine(_nameOnCard.text),
      code: _oneLine(_code.text),
    );
    final badCurrency = widget.create && typed.currency.isEmpty;
    final badNumber =
        typed.number.isNotEmpty && AccountCards.numberOf(typed.number) == null;
    final badExpiry =
        typed.expiry.isNotEmpty && AccountCards.expiryOf(typed.expiry) == null;
    // A new card is named by its name, its number or the name on it.
    final nothing =
        widget.create &&
        typed.name.isEmpty &&
        typed.number.isEmpty &&
        typed.nameOnCard.isEmpty;
    if (badCurrency || badNumber || badExpiry || nothing) {
      setState(() {
        _badCurrency = badCurrency;
        _badNumber = badNumber;
        _badExpiry = badExpiry;
        _nothing = nothing;
      });
      return;
    }
    Navigator.of(context).pop(typed);
  }

  void _typed() {
    // The number's mark follows what is typed; an answer about what was
    // wrong goes once it is typed into.
    setState(() {
      _badCurrency = false;
      _badNumber = false;
      _badExpiry = false;
      _nothing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final digits = AccountCards.numberOf(_number.text);
    InputDecoration named(String words, {String? error, String? hint}) =>
        InputDecoration(
          labelText: words,
          hintText: hint,
          errorText: error,
          errorMaxLines: 3,
        );
    Widget field(
      String key,
      TextEditingController controller,
      InputDecoration decoration, {
      TextInputType? keyboard,
      bool plain = false,
      bool focus = false,
      bool obscure = false,
      TextCapitalization capitals = TextCapitalization.words,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        key: ValueKey(key),
        controller: controller,
        autofocus: focus,
        keyboardType: keyboard,
        obscureText: obscure,
        autocorrect: !plain && !obscure,
        enableSuggestions: !plain && !obscure,
        textCapitalization: capitals,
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
            if (widget.create) ...[
              field('card-dialog-name', _name, named(t.cardTitle), focus: true),
              field(
                'card-dialog-currency',
                _currency,
                named(
                  t.accountCurrency,
                  hint: t.accountCurrencyHint,
                  error: _badCurrency ? t.accountCurrencyInvalid : null,
                ),
                plain: true,
                capitals: TextCapitalization.characters,
              ),
            ],
            field(
              'card-dialog-number',
              _number,
              named(
                t.cardNumber,
                error: _nothing
                    ? t.cardNothing
                    : _badNumber
                    ? t.cardNumberBad
                    : digits != null && !AccountCards.isLuhnValid(digits)
                    ? t.cardNumberInvalid
                    : null,
              ),
              keyboard: TextInputType.number,
              plain: true,
              focus: !widget.create,
            ),
            field(
              'card-dialog-expiry',
              _expiry,
              named(t.cardExpiry, error: _badExpiry ? t.cardExpiryBad : null),
              keyboard: TextInputType.datetime,
              plain: true,
            ),
            field(
              'card-dialog-name-on-card',
              _nameOnCard,
              named(t.cardNameOnCard),
              plain: true,
              capitals: TextCapitalization.characters,
            ),
            field(
              'card-dialog-code',
              _code,
              named(t.cardCode).copyWith(
                suffixIcon: IconButton(
                  key: const ValueKey('card-dialog-code-show'),
                  tooltip: _codeShown ? t.cardHideCode : t.cardShowCode,
                  icon: ActionIcon(
                    Icon(
                      _codeShown
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    _codeShown ? t.cardHideCode : t.cardShowCode,
                  ),
                  onPressed: () => setState(() => _codeShown = !_codeShown),
                ),
              ),
              keyboard: TextInputType.number,
              plain: true,
              obscure: !_codeShown,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: ActionWords(Icons.close, Text(t.cancel)),
        ),
        FilledButton(
          key: const ValueKey('card-dialog-save'),
          onPressed: _done,
          child: ActionWords(Icons.save_outlined, Text(widget.action)),
        ),
      ],
    );
  }
}

/// Whose copied card number of the Account [noteId] [SecretClipboard]
/// waits to take off.
String cardNumberOwner(String noteId) => '$noteId card number';

/// Whose copied security code of the Account [noteId] [SecretClipboard]
/// waits to take off.
String cardCodeOwner(String noteId) => '$noteId card code';

/// An Account's payment card in its Note's editor (obf-1379, ADR 0093),
/// headed "Card": its number masked, `•••• 4821`, its eye showing it in
/// groups of four, marked where its check digit does not match; its
/// expiry as `MM/YY`, marked "Expired" once past; the name on it; its
/// security code covered, its eye showing it. Number and code are copied
/// as a Login's password is ([SecretClipboard]), the number as digits
/// only; expiry and name copied say nothing (UI laws). Both are covered
/// again when a page opens on top, the app goes into the background or
/// they change. The pencil changes the card in [CardDialog] for who may;
/// without a card, "Add card…" gives it one, nothing for who may not.
/// Nothing while the Note is no Account. It follows the log.
class AccountCardSection extends StatefulWidget {
  final Notes notes;
  final String noteId;

  const AccountCardSection({
    super.key,
    required this.notes,
    required this.noteId,
  });

  @override
  State<AccountCardSection> createState() => _AccountCardSectionState();
}

class _AccountCardSectionState extends State<AccountCardSection>
    with ReloadsOnLogChange {
  /// What the code is covered by, for any code.
  static const _mask = '••••';

  late final _accounts = AccountNotes(widget.notes.store);
  var _account = false;
  AccountCard? _card;
  var _changes = false;
  var _expired = false;
  var _numberShown = false;
  var _codeShown = false;

  /// Hears the app go into the background once a secret was shown.
  AppLifecycleListener? _lifecycle;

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Left for a page on top: both are covered again.
    if ((_numberShown || _codeShown) &&
        ModalRoute.isCurrentOf(context) == false) {
      _numberShown = false;
      _codeShown = false;
    }
  }

  @override
  void didUpdateWidget(AccountCardSection old) {
    super.didUpdateWidget(old);
    if (old.noteId != widget.noteId || old.notes != widget.notes) _load();
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  void _load() {
    final account = _accounts.byNote(widget.noteId);
    final card = account?.card;
    final was = _card;
    // A secret that changed shows covered.
    if (was?.number != card?.number) _numberShown = false;
    if (was?.code != card?.code) _codeShown = false;
    _account = account != null;
    _card = card;
    _changes = account != null && _accounts.mayChangeCard(widget.noteId);
    _expired =
        card != null &&
        card.isExpired(Day.today(widget.notes.store.clock(), deviceWallClock));
  }

  void _show({bool number = false, bool code = false}) {
    // A page put on top of this one covers them: its route is heard from
    // now on.
    ModalRoute.isCurrentOf(context);
    _lifecycle ??= AppLifecycleListener(
      onStateChange: (state) {
        if (state != AppLifecycleState.resumed) _cover();
      },
    );
    setState(() {
      if (number) _numberShown = !_numberShown;
      if (code) _codeShown = !_codeShown;
    });
  }

  void _cover() {
    if (!mounted || !(_numberShown || _codeShown)) return;
    setState(() {
      _numberShown = false;
      _codeShown = false;
    });
  }

  Future<void> _edit() async {
    final t = context.t;
    final card = _card;
    final typed = await showDialog<CardTyped>(
      context: context,
      builder: (_) => CardDialog(
        title: t.accountCard,
        action: t.save,
        number: card?.number ?? '',
        expiry: card?.expiry ?? '',
        nameOnCard: card?.nameOnCard ?? '',
        code: card?.code ?? '',
      ),
    );
    if (typed == null || !mounted) return;
    // A sync may have taken the right away while the dialog was open.
    if (_accounts.mayChangeCard(widget.noteId)) {
      try {
        _accounts.setCard(
          widget.noteId,
          number: typed.number,
          expiry: typed.expiry,
          nameOnCard: typed.nameOnCard,
          code: typed.code,
        );
      } on ArgumentError {
        // The dialog let through only what the core takes.
      }
    }
    setState(_load);
  }

  @override
  Widget build(BuildContext context) {
    if (!_account) return const SizedBox.shrink();
    final card = _card;
    if (card == null && !_changes) return const SizedBox.shrink();
    final t = context.t;
    final theme = Theme.of(context);
    final weak = theme.colorScheme.onSurfaceVariant;
    final label = theme.textTheme.labelMedium?.copyWith(color: weak);
    final small = theme.textTheme.bodySmall;
    final heading = Row(
      children: [
        Expanded(child: Text(t.accountCard, style: sectionHeading(context))),
        if (card != null && _changes)
          IconButton(
            key: const ValueKey('payment-card-edit'),
            tooltip: t.edit,
            icon: ActionIcon(Icon(Icons.edit_outlined), t.edit),
            onPressed: () => unawaited(_edit()),
          ),
      ],
    );
    if (card == null) {
      return Column(
        key: const ValueKey('payment-card'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading,
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('payment-card-add'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () => unawaited(_edit()),
              icon: besideWords(context, const Icon(Icons.credit_card)),
              label: ActionWords(Icons.credit_card, Text(t.cardAdd)),
            ),
          ),
        ],
      );
    }
    Widget button(String key, IconData icon, String tip, VoidCallback onTap) =>
        IconButton(
          key: ValueKey(key),
          tooltip: tip,
          icon: ActionIcon(Icon(icon), tip),
          onPressed: onTap,
        );
    // The control goes below its text (UI laws).
    Widget field(
      String key,
      String words,
      String? value, {
      List<Widget> under = const [],
      List<Widget> actions = const [],
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(words, style: label),
          Text(value ?? '—', key: ValueKey(key)),
          ...under,
          if (value != null && actions.isNotEmpty)
            Wrap(spacing: 4, children: actions),
        ],
      ),
    );
    Widget copied(String key, String owner) => ValueListenableBuilder(
      valueListenable: SecretClipboard.pending,
      builder: (context, held, _) => held != owner
          ? const SizedBox.shrink()
          : Text(
              t.loginCopiedClears(SecretClipboard.clearAfter.inSeconds),
              key: ValueKey(key),
              style: small?.copyWith(color: weak),
            ),
    );
    Widget mark(String key, String words) => Text(
      words,
      key: ValueKey(key),
      style: small?.copyWith(color: theme.colorScheme.error),
    );
    final number = card.number;
    final expiry = card.expiry;
    final nameOnCard = card.nameOnCard;
    final code = card.code;
    final numberOwner = cardNumberOwner(widget.noteId);
    final codeOwner = cardCodeOwner(widget.noteId);
    return Column(
      key: const ValueKey('payment-card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading,
        field(
          'payment-card-number',
          t.cardNumber,
          switch (number) {
            final n? when _numberShown => AccountCards.grouped(n),
            final n? => AccountCards.masked(n),
            null => null,
          },
          under: [
            if (number != null && !card.luhnValid)
              mark('payment-card-number-invalid', t.cardNumberInvalid),
            copied('payment-card-number-copied', numberOwner),
          ],
          actions: [
            if (number != null) ...[
              button(
                'payment-card-number-show',
                _numberShown
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                _numberShown ? t.cardHideNumber : t.cardShowNumber,
                () => _show(number: true),
              ),
              button(
                'payment-card-number-copy',
                Icons.content_copy_outlined,
                t.cardCopyNumber,
                // Digits only, as a payment form takes it.
                () =>
                    unawaited(SecretClipboard.copy(number, owner: numberOwner)),
              ),
            ],
          ],
        ),
        field(
          'payment-card-expiry',
          t.cardExpiry,
          switch (expiry) {
            final e? => AccountCards.shownExpiry(e),
            null => null,
          },
          under: [if (_expired) mark('payment-card-expired', t.cardExpired)],
          actions: [
            if (expiry != null)
              button(
                'payment-card-expiry-copy',
                Icons.content_copy_outlined,
                t.cardCopyExpiry,
                // Copied says nothing: it is on the screen (UI laws).
                () => unawaited(
                  Clipboard.setData(
                    ClipboardData(text: AccountCards.shownExpiry(expiry)),
                  ),
                ),
              ),
          ],
        ),
        field(
          'payment-card-name',
          t.cardNameOnCard,
          nameOnCard,
          actions: [
            if (nameOnCard != null)
              button(
                'payment-card-name-copy',
                Icons.content_copy_outlined,
                t.cardCopyName,
                () => unawaited(
                  Clipboard.setData(ClipboardData(text: nameOnCard)),
                ),
              ),
          ],
        ),
        field(
          'payment-card-code',
          t.cardCode,
          switch (code) {
            final c? when _codeShown => c,
            _? => _mask,
            null => null,
          },
          under: [copied('payment-card-code-copied', codeOwner)],
          actions: [
            if (code != null) ...[
              button(
                'payment-card-code-show',
                _codeShown
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                _codeShown ? t.cardHideCode : t.cardShowCode,
                () => _show(code: true),
              ),
              button(
                'payment-card-code-copy',
                Icons.content_copy_outlined,
                t.cardCopyCode,
                () => unawaited(SecretClipboard.copy(code, owner: codeOwner)),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
