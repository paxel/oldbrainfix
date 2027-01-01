import 'dates.dart';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'account_statements_view.dart';
import 'announcements.dart';
import 'app_lock.dart';
import 'bank_accounts_view.dart';
import 'browser.dart';
import 'card_view.dart';
import 'l10n.dart';
import 'look.dart';
import 'pictograms.dart';
import 'spotlight.dart';
import 'tally_view.dart' show decimalSign;
import 'transaction_screen.dart';

/// [minor] in the minor units of [currency] as shown, with [decimal] as
/// the decimal sign and the code after it ("1234.50 EUR"); without a
/// code for an Account without a currency (obf-1245).
String accountAmount(int minor, String? currency, String decimal) {
  final amount = AccountNotes.formatAmount(
    minor,
    currency,
    decimalSign: decimal,
  );
  return currency == null || currency.isEmpty ? amount : '$amount $currency';
}

/// [accountAmount] with a `+` before money in, as a Transaction's row
/// shows it.
String accountSigned(int minor, String? currency, String decimal) =>
    '${minor > 0 ? '+' : ''}${accountAmount(minor, currency, decimal)}';

/// The app's word for each built-in category value, "Transfer" and the
/// starter set (obf-1246, ADR 0079): the `shown` the cores' categories
/// take.
Map<String, String> categoryWords(AppLocalizations t) => {
  AccountKeys.transferCategory: t.accountTransfer,
  AccountCategoryKeys.income: t.categoryIncome,
  AccountCategoryKeys.rent: t.categoryRent,
  AccountCategoryKeys.food: t.categoryFood,
  AccountCategoryKeys.transport: t.categoryTransport,
  AccountCategoryKeys.health: t.categoryHealth,
  AccountCategoryKeys.insurance: t.categoryInsurance,
  AccountCategoryKeys.leisure: t.categoryLeisure,
  AccountCategoryKeys.shopping: t.categoryShopping,
};

/// The stored [category] of a Transaction in words: "No category" for
/// none, else its name shown by the person's list [categories] (obf-1246):
/// the name they gave it, the app's word for a built-in one, else the
/// value as typed; never a stored key.
String accountCategoryName(
  AppLocalizations t,
  AccountCategories categories,
  String? category,
) => switch (category) {
  null || '' => t.accountNoCategory,
  final value => categories.nameOf(value, shown: categoryWords(t)),
};

/// What a compact card says of the Account [account] under its name
/// (obf-1245): its balance with its currency code; then who holds it,
/// of [holders] (obf-1363); then its payment card's number masked,
/// marked "Expired" once past on [today] (obf-1379).
List<String> accountGlance(
  AppLocalizations t,
  String decimal,
  AccountNote account,
  int balance, {
  List<AccountHolder> holders = const [],
  Day? today,
}) => [
  t.accountBalance(accountAmount(balance, account.currency, decimal)),
  ?accountHeldBy(t, holders),
  if (today != null) ?accountCardGlance(t, account, today),
];

/// The local setting that keeps the older Transactions of the Account
/// [noteId] shown.
String accountTransactionsShownSetting(String noteId) =>
    'accountTransactionsShown:$noteId';

/// The local setting that keeps the older months of the Account [noteId]
/// shown.
String accountMonthsShownSetting(String noteId) => 'accountMonthsShown:$noteId';

/// Asks for the currency of a new Account (obf-1245): a field holding
/// the currency of this Device's [region], empty for one the core does
/// not know, that takes only a code of three letters. The code, in
/// capitals, or null when cancelled. Its button says Create, or
/// [action] for an Account given its currency later (obf-1363).
Future<String?> askAccountCurrency(
  BuildContext context,
  String? region, {
  String? action,
}) => showDialog<String>(
  context: context,
  builder: (_) => _CurrencyDialog(
    initial: switch (region) {
      final region? => AccountCurrencies.forRegion(region) ?? '',
      null => '',
    },
    action: action,
  ),
);

class _CurrencyDialog extends StatefulWidget {
  final String initial;
  final String? action;

  const _CurrencyDialog({required this.initial, this.action});

  @override
  State<_CurrencyDialog> createState() => _CurrencyDialogState();
}

class _CurrencyDialogState extends State<_CurrencyDialog> {
  late final _typed = TextEditingController(text: widget.initial);

  /// Whether the last Create found no code typed.
  var _wrong = false;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  void _done() {
    final code = AccountCurrencies.codeOf(_typed.text);
    if (code == null) {
      setState(() => _wrong = true);
      return;
    }
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      title: Text(t.accountCurrency),
      content: TextField(
        key: const ValueKey('account-currency'),
        controller: _typed,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.characters,
        onChanged: (_) {
          if (_wrong) setState(() => _wrong = false);
        },
        onSubmitted: (_) => _done(),
        decoration: InputDecoration(
          labelText: t.accountCurrency,
          hintText: t.accountCurrencyHint,
          errorText: _wrong ? t.accountCurrencyInvalid : null,
          errorMaxLines: 3,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: ActionWords(Icons.close, Text(t.cancel)),
        ),
        FilledButton(
          key: const ValueKey('account-currency-create'),
          onPressed: _done,
          child: ActionWords(Icons.add, Text(widget.action ?? t.create)),
        ),
      ],
    );
  }
}

/// Removes the Transaction [id] without asking and offers to undo it at
/// the top (#268, obf-1245); whether it went. The undo restores it and
/// then runs [restored].
bool deleteTransaction(
  BuildContext context,
  AccountNotes accounts,
  String id, {
  VoidCallback? restored,
}) {
  if (!accounts.mayChangeTransaction(id)) return false;
  accounts.trashTransaction(id);
  AnnouncementsScope.of(context)
      ?.offerUndo(context.t.undoTransactionDeleted, () {
        // Taken by a sync meanwhile, or restored elsewhere.
        if (accounts.transactionById(id)?.isTrashed != true) return;
        if (!accounts.store.mayChange(id)) return;
        accounts.restoreTransaction(id);
        restored?.call();
      });
  return true;
}

/// An Account on its Note's detailed card and, with [page], in its
/// editor (obf-1245, ADR 0078), nothing while the Note is no Account: its
/// balance; on the page, while more than one Account shows, "All
/// accounts", their balances added per currency; "Add transaction" for
/// who may add one, and on the page "Import statement" beside it
/// (obf-1247); the Transactions, newest first, the latest
/// [shownTransactions] and the older folded under how many they are,
/// each opening its form for who may change it, or read-only while it
/// holds the bank's details, on the page under a search that lists,
/// none folded, only those holding every word typed, with "All" beside
/// it, which empties it (obf-1362); then the months, the
/// latest with its income, spending and categories, the older folded
/// under "Older months", which, as the balance, cover the whole Account
/// whatever the search. The folds are kept per Note on this Device. It
/// reads the Account when the card is built anew and after a change of
/// its own, never while building.
class CardAccount extends StatefulWidget {
  final Notes notes;
  final String noteId;

  /// The Note's kind as its list read it; read here when null.
  final NoteKind Function()? kind;

  /// Whether it shows on the Account's page: with "All accounts" and its
  /// tip.
  final bool page;

  /// How many Transactions show before the older ones fold.
  static const shownTransactions = 5;

  const CardAccount({
    super.key,
    required this.notes,
    required this.noteId,
    this.kind,
    this.page = false,
  });

  @override
  State<CardAccount> createState() => _CardAccountState();
}

class _CardAccountState extends State<CardAccount> with SearchesAfterPause {
  late final _accounts = AccountNotes(widget.notes.store);
  late final _categories = AccountCategories(widget.notes.store);
  AccountNote? _account;
  var _mayAdd = false;

  /// The Persons holding it (obf-1363), but those of a closed locked
  /// Area.
  List<AccountHolder> _holders = const [];

  /// Whether "Import statement" shows: on the page, for who may add.
  var _mayImport = false;
  var _balance = 0;
  List<AccountTransaction> _transactions = const [];

  /// The search over the Transactions, on the page (obf-1362).
  final _query = TextEditingController();

  /// The text [_found] was searched for; the field's own may be newer.
  var _searched = '';

  /// Those of [_transactions] the search finds, all while none is typed.
  List<AccountTransaction> _found = const [];

  /// Whether this Device may change each Transaction, by id; none of
  /// them is removed.
  Map<String, bool> _changes = const {};
  List<AccountMonth> _months = const [];

  /// The name shown for each category of the Transactions, by its value
  /// (obf-1246), read with them.
  Map<String, String> _names = const {};

  /// The balances of the Accounts shown, per currency, while more than
  /// one shows; on the page only.
  List<AccountTotal> _totals = const [];

  AppLock? _lock;
  var _read = false;
  late bool _allShown =
      _store.localSetting(accountTransactionsShownSetting(widget.noteId)) ==
      'true';
  late bool _monthsShown =
      _store.localSetting(accountMonthsShownSetting(widget.noteId)) == 'true';

  Store get _store => widget.notes.store;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lock = LockScope.of(context);
    if (_read && lock == _lock) {
      // The app's words for the built-in categories may have changed.
      _name();
      _search();
      return;
    }
    _read = true;
    _lock = lock;
    _load();
  }

  @override
  void didUpdateWidget(CardAccount old) {
    super.didUpdateWidget(old);
    // A Transaction changes no Note, so this reads every time the card
    // is built anew.
    _load();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _load() {
    final kind = widget.kind?.call() ?? NoteKinds(_store).of(widget.noteId);
    final account = _account = kind == NoteKind.account
        ? _accounts.byNote(widget.noteId)
        : null;
    if (account == null) return;
    _holders = _accounts.holdersOf(
      widget.noteId,
      closed: closedAreasNow(_store, _lock),
    );
    _mayAdd = _accounts.mayAddTo(widget.noteId);
    _mayImport =
        widget.page && AccountStatements(_store).mayImport(widget.noteId);
    _transactions = _accounts.transactions(widget.noteId);
    _balance = AccountNotes.sumHeld([for (final t in _transactions) t.amount]);
    _months = AccountNotes.monthsOf(_transactions);
    _changes = {for (final t in _transactions) t.id: _store.mayChange(t.id)};
    // The person's own money, on the page of an Account of theirs only
    // (obf-1363).
    _totals = widget.page && account.isMine ? _allAccounts() : const [];
    _name();
    _search();
  }

  /// Reads which of [_transactions] the search finds: by payee, text,
  /// reference, a bank detail's value, the category's name shown or the
  /// amount (obf-1362, ADR 0090).
  void _search() {
    _searched = _query.text;
    _found = _searched.trim().isEmpty
        ? _transactions
        : _accounts.transactionsMatching(
            widget.noteId,
            _searched,
            shown: categoryWords(context.t),
          );
  }

  /// A letter typed: the search runs once typing pauses.
  void _typed(String _) => searchAfterPause(() => setState(_search));

  /// The search set as a whole, or cleared, runs now.
  void _set(String _) => searchNow(() => setState(_search));

  /// All: the search emptied, every Transaction listed.
  void _showAll() {
    _query.clear();
    _set('');
  }

  /// Reads the name shown for each category of [_transactions].
  void _name() {
    final t = context.t;
    _names = {
      for (final transaction in _transactions)
        ?transaction.category: accountCategoryName(
          t,
          _categories,
          transaction.category,
        ),
    };
  }

  /// The balances per currency of the Accounts in the lists but those of
  /// a closed locked Area; none while one Account or none shows. Without
  /// an App Lock to ask, a locked Area counts as closed.
  List<AccountTotal> _allAccounts() {
    final notes = widget.notes;
    final lock = _lock;
    final locks = AreaLocks(_store);
    final shown = [
      for (final id in _accounts.accounts())
        if (notes.byId(id) case final note?)
          if (!(lock?.hides(note) ?? locks.hides(note, const {}))) id,
    ];
    return shown.length > 1 ? _accounts.totals(shown) : const [];
  }

  void _toggleAll() {
    final setting = accountTransactionsShownSetting(widget.noteId);
    setState(() => _allShown = !_allShown);
    _allShown
        ? _store.setLocalSetting(setting, 'true')
        : _store.removeLocalSetting(setting);
  }

  void _toggleMonths() {
    final setting = accountMonthsShownSetting(widget.noteId);
    setState(() => _monthsShown = !_monthsShown);
    _monthsShown
        ? _store.setLocalSetting(setting, 'true')
        : _store.removeLocalSetting(setting);
  }

  /// Add transaction, the currency asked first where there is none
  /// ([_currencyGiven]).
  Future<void> _add() async {
    if (!await _currencyGiven()) return;
    if (!mounted) return;
    await addTransaction(context, widget.notes, widget.noteId);
    if (!mounted) return;
    setState(_load);
  }

  /// Asks an Account without a currency, as one a Person holds, for it
  /// once before its first money comes in (obf-1363); whether to go on:
  /// Cancel there adds nothing.
  Future<bool> _currencyGiven() async {
    if (_account?.currency != null ||
        !_accounts.maySetCurrency(widget.noteId)) {
      return true;
    }
    final given = await giveAccountCurrency(context, _store, widget.noteId);
    if (mounted && !given) setState(_load);
    return given;
  }

  Future<void> _import() async {
    if (!await _currencyGiven()) return;
    if (!mounted) return;
    await importStatement(context, _store, widget.noteId);
    if (!mounted) return;
    setState(_load);
  }

  Future<void> _edit(AccountTransaction transaction) async {
    await editTransaction(context, widget.notes, widget.noteId, transaction.id);
    if (!mounted) return;
    setState(_load);
  }

  /// A heading of a part of the card.
  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Text(text, style: sectionHeading(context)),
  );

  /// A fold of the card: [label] beside its arrow, a tap showing or
  /// hiding what it holds.
  Widget _fold(String key, String label, bool open, VoidCallback onTap) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      expanded: open,
      child: InkWell(
        key: ValueKey(key),
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Icon(
                open ? Icons.expand_less : Icons.expand_more,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A line of a sum: [label] and its amount at the end.
  Widget _sum(String key, String label, String amount) => Padding(
    key: ValueKey(key),
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: 8),
        Text(amount),
      ],
    ),
  );

  Widget _row(
    AccountTransaction transaction,
    AccountNote account,
    DateFormat date,
    String decimal,
  ) {
    final t = context.t;
    final what =
        transaction.payee ??
        (transaction.category == null
            ? null
            : _names[transaction.category] ?? t.accountNoCategory);
    final day = date.format(transaction.date.wall);
    // The day under who was paid, or in its place without one.
    final lines = [if (what != null) day, ?transaction.text];
    return ListTile(
      key: ValueKey('account-transaction-${transaction.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text(what ?? day),
      subtitle: lines.isEmpty ? null : Text(lines.join('\n')),
      trailing: Text(
        accountSigned(transaction.amount, account.currency, decimal),
        style: Theme.of(context).textTheme.bodyLarge,
      ),
      // One with the bank's details opens read-only too, to show them
      // (obf-1362).
      onTap:
          (_changes[transaction.id] ?? false) || transaction.details.isNotEmpty
          ? () => _edit(transaction)
          : null,
    );
  }

  /// A month: its name, its income and spending, then the sum of each
  /// category.
  List<Widget> _month(
    AccountMonth month,
    AccountNote account,
    DateFormat name,
    String decimal,
  ) {
    final t = context.t;
    String amount(int minor) => accountAmount(minor, account.currency, decimal);
    final day = Day.tryParse('${month.month}-01');
    return [
      Padding(
        key: ValueKey('account-month-${month.month}'),
        padding: const EdgeInsets.only(top: 8, bottom: 2),
        child: Text(
          day == null ? month.month : name.format(day.wall),
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ),
      _sum(
        'account-income-${month.month}',
        t.accountIncome,
        amount(month.income),
      ),
      _sum(
        'account-spending-${month.month}',
        t.accountSpending,
        amount(month.spending),
      ),
      for (final MapEntry(key: category, value: sum)
          in month.categories.entries)
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 16),
          child: _sum(
            'account-category-${month.month}-$category',
            // None is the empty one.
            _names[category] ?? t.accountNoCategory,
            amount(sum),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final account = _account;
    if (account == null) return const SizedBox.shrink();
    final t = context.t;
    final theme = Theme.of(context);
    final decimal = decimalSign(context);
    final locale = Localizations.localeOf(context).toString();
    final date = numericDate(locale);
    final monthName = DateFormat.yMMMM(locale);
    // A search lists all it finds, nothing folded (obf-1362).
    final searching = _searched.trim().isNotEmpty;
    final older = searching
        ? 0
        : _transactions.length - CardAccount.shownTransactions;
    final transactions = searching
        ? _found
        : older > 0 && !_allShown
        ? _transactions.take(CardAccount.shownTransactions).toList()
        : _transactions;
    final balance = Text(
      t.accountBalance(accountAmount(_balance, account.currency, decimal)),
      key: const ValueKey('account-balance'),
      style: theme.textTheme.titleMedium,
    );
    return Material(
      key: const ValueKey('account-card'),
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8),
            // Its tip says what an Account keeps and how a transfer is
            // written (obf-1245).
            child: widget.page
                ? Spotlight(id: 'editor-account', child: balance)
                : balance,
          ),
          if (accountHeldBy(t, _holders) case final held?)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(held, key: const ValueKey('account-held-by')),
            ),
          if (_totals.isNotEmpty)
            Padding(
              key: const ValueKey('account-all'),
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${t.accountAllAccounts}: ${[for (final total in _totals) accountAmount(total.balance, total.currency, decimal)].join(' · ')}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (_mayAdd)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: const ValueKey('account-add-transaction'),
                      onPressed: _add,
                      icon: besideWords(context, const Icon(Icons.add)),
                      label: ActionWords(
                        Icons.add,
                        Text(t.accountAddTransaction),
                      ),
                    ),
                    if (_mayImport)
                      // Its tip says what it reads and that nothing
                      // comes in twice (obf-1247).
                      Spotlight(
                        id: 'editor-import-statement',
                        child: OutlinedButton.icon(
                          key: const ValueKey('account-import-statement'),
                          onPressed: _import,
                          icon: besideWords(
                            context,
                            const Icon(Icons.file_download_outlined),
                          ),
                          label: ActionWords(
                            Icons.file_download_outlined,
                            Text(t.accountImportStatement),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          Column(
            key: const ValueKey('account-transactions'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _heading(t.accountTransactions),
              // Over the list it searches, on a band as every list's
              // search (UI laws, "The header band"), while there is one
              // to search (obf-1362).
              if (widget.page && (_transactions.isNotEmpty || searching))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: SearchBand(
                    child: Row(
                      children: [
                        Expanded(
                          child: BrowserSearchField(
                            key: const ValueKey('account-transactions-search'),
                            controller: _query,
                            hint: t.transactionsSearchHint,
                            onChanged: _typed,
                            onSet: _set,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(0, 8, 16, 0),
                          child: OutlinedButton(
                            key: const ValueKey('account-transactions-all'),
                            onPressed: _showAll,
                            child: ActionWords(
                              Icons.expand_more,
                              Text(t.peopleAll),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_transactions.isEmpty)
                Text(t.accountNoTransactions)
              else if (transactions.isEmpty)
                Text(
                  t.transactionsSearchNone,
                  key: const ValueKey('account-transactions-none'),
                ),
              for (final transaction in transactions)
                _row(transaction, account, date, decimal),
              // The older ones folded under the latest, as a Tally's
              // entries (#190).
              if (older > 0)
                _fold(
                  'account-older',
                  t.accountOlderTransactions(older),
                  _allShown,
                  _toggleAll,
                ),
            ],
          ),
          if (_months.isNotEmpty)
            Column(
              key: const ValueKey('account-months'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ..._month(_months.first, account, monthName, decimal),
                if (_months.length > 1) ...[
                  _fold(
                    'account-older-months',
                    t.accountOlderMonths,
                    _monthsShown,
                    _toggleMonths,
                  ),
                  if (_monthsShown)
                    for (final month in _months.skip(1))
                      ..._month(month, account, monthName, decimal),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

/// The Account of [noteId] in its Note's editor (obf-1245): its bank
/// details ([AccountBankDetails], obf-1363), its payment card
/// ([AccountCardSection], obf-1379), then [CardAccount] as its
/// page shows it, read again as the log changes.
class EditorAccount extends StatefulWidget {
  final Notes notes;
  final String noteId;

  const EditorAccount({super.key, required this.notes, required this.noteId});

  @override
  State<EditorAccount> createState() => _EditorAccountState();
}

class _EditorAccountState extends State<EditorAccount> with ReloadsOnLogChange {
  /// Whether the Note is an Account, for the space under it.
  var _account = false;

  /// The card as last read. The same widget while the log stays as it
  /// is, so the editor's rebuilds as the user types read nothing.
  late Widget _card;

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
  void didUpdateWidget(EditorAccount old) {
    super.didUpdateWidget(old);
    if (old.noteId != widget.noteId || old.notes != widget.notes) _load();
  }

  // A new card reads the Account again.
  void _load() {
    _account = AccountNotes(widget.notes.store).isAccount(widget.noteId);
    _card = CardAccount(notes: widget.notes, noteId: widget.noteId, page: true);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: _account ? 16 : 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Its IBAN, BIC, holder and Mine above the card (obf-1363).
        if (_account)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AccountBankDetails(
              notes: widget.notes,
              noteId: widget.noteId,
            ),
          ),
        // Its payment card under them (obf-1379).
        if (_account)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AccountCardSection(
              notes: widget.notes,
              noteId: widget.noteId,
            ),
          ),
        _card,
      ],
    ),
  );
}
