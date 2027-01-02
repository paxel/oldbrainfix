import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'account_note_view.dart';
import 'l10n.dart';
import 'leave_saves.dart';
import 'look.dart';
import 'note_editor_screen.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'routine_editor_screen.dart' show deviceWallClock;
import 'system_bars.dart';
import 'tally_view.dart' show decimalSign, showField;

/// "Add transaction" (obf-1245): the form of a new Transaction of the
/// Account [noteId]; whether one was saved.
Future<bool> addTransaction(BuildContext context, Notes notes, String noteId) =>
    _open(context, TransactionScreen(notes: notes, noteId: noteId));

/// The form of the Transaction [id] of the Account [noteId]; whether it
/// was saved or deleted.
Future<bool> editTransaction(
  BuildContext context,
  Notes notes,
  String noteId,
  String id,
) => _open(
  context,
  TransactionScreen(notes: notes, noteId: noteId, transactionId: id),
);

Future<bool> _open(BuildContext context, Widget screen) async =>
    await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => screen)) ??
    false;

/// One Transaction of an Account on a full-screen page, Save in the top
/// bar (obf-1245, ADR 0078): the day it counts for, today for a new one;
/// Spent or Received, Spent first; the amount in the Account's currency,
/// typed without a sign; the payee; the category, typed or picked from
/// the person's list and "Transfer", filled from the payee's rule while
/// it is empty (obf-1246, ADR 0079); and one line of text; under them,
/// read-only, the bank's details an import kept (obf-1362, ADR 0090),
/// which a Save keeps as they are. Save remembers the category for the
/// payee. One that exists has Delete in the bar, which
/// removes it without asking; the announcement at the top undoes it.
/// Leaving by Back saves a change as Save does (#275); one that can't be
/// saved, an amount that is none, asks once whether to discard it. Left
/// as it opened, it writes nothing.
class TransactionScreen extends StatefulWidget {
  final Notes notes;
  final String noteId;

  /// The Transaction shown; null for a new one.
  final String? transactionId;

  const TransactionScreen({
    super.key,
    required this.notes,
    required this.noteId,
    this.transactionId,
  });

  @override
  State<TransactionScreen> createState() => _TransactionScreenState();
}

class _TransactionScreenState extends State<TransactionScreen> {
  late final _accounts = AccountNotes(widget.notes.store);
  late final _categories = AccountCategories(widget.notes.store);
  late final String? _currency = _accounts.byNote(widget.noteId)?.currency;
  late final AccountTransaction? _transaction = switch (widget.transactionId) {
    final id? => _accounts.transactionById(id),
    null => null,
  };

  late final _changes = switch (_transaction) {
    final transaction? => _accounts.mayChangeTransaction(transaction.id),
    null => _accounts.mayAddTo(widget.noteId),
  };

  late Day _day =
      _transaction?.date ??
      Day.today(widget.notes.store.clock(), deviceWallClock);
  late final Day _dayAsOpened;
  late var _spent = (_transaction?.amount ?? -1) <= 0;
  late final bool _spentAsOpened;
  late var _transfer = _transaction?.isTransfer ?? false;
  late final bool _transferAsOpened;

  final _amount = TextEditingController();
  final _amountFocus = FocusNode();
  var _amountAsOpened = '';
  late final _payee = TextEditingController(text: _transaction?.payee ?? '');
  final _category = TextEditingController();

  /// The category as the page opened, by the name shown for its value.
  var _categoryAsOpened = '';

  /// The person's categories offered to pick, by value with the name
  /// shown, read as the page opens.
  List<(String, String)> _offered = const [];

  /// Whether the category shown was filled in by the payee's rule and
  /// left so: a payee typed on changes it again.
  var _byRule = false;
  late final _text = TextEditingController(text: _transaction?.text ?? '');

  /// Whether the amount typed is none, said under it after a Save.
  var _wrong = false;
  var _started = false;

  @override
  void initState() {
    super.initState();
    // As the page opened, read before anything is changed.
    _dayAsOpened = _day;
    _spentAsOpened = _spent;
    _transferAsOpened = _transfer;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final words = categoryWords(context.t);
    _offered = [
      for (final category in _categories.categories())
        (category.value, _categories.nameOf(category.value, shown: words)),
    ];
    final transaction = _transaction;
    if (transaction == null) return;
    _categoryAsOpened = switch (transaction.category) {
      final value? when !transaction.isTransfer => _categories.nameOf(
        value,
        shown: words,
      ),
      _ => '',
    };
    _category.text = _categoryAsOpened;
    // Shown without its sign: Spent or Received holds it.
    _amountAsOpened = AccountNotes.formatAmount(
      transaction.amount.abs(),
      _currency,
      decimalSign: decimalSign(context),
    );
    _amount.text = _amountAsOpened;
  }

  @override
  void dispose() {
    _amount.dispose();
    _amountFocus.dispose();
    _payee.dispose();
    _category.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day.wall,
      firstDate: DateTime(1970),
      lastDate: DateTime(2200),
    );
    if (picked == null || !mounted) return;
    setState(() => _day = Day.of(picked));
  }

  /// The amount typed, signed as Spent or Received; null when it is none
  /// in the Account's currency. A sign typed counts for nothing.
  int? _parsed() {
    final typed = AccountNotes.parseAmount(_amount.text, _currency);
    if (typed == null) return null;
    return _spent ? -typed.abs() : typed.abs();
  }

  /// A typed field in one line, as the core keeps it.
  static String _line(TextEditingController controller) =>
      controller.text.replaceAll(RegExp('[\r\n]+'), ' ').trim();

  /// Whether anything differs from the page as it opened (#275).
  bool _changed() =>
      _day != _dayAsOpened ||
      _spent != _spentAsOpened ||
      _transfer != _transferAsOpened ||
      _amount.text.trim() != _amountAsOpened ||
      _line(_payee) != (_transaction?.payee ?? '') ||
      (!_transfer && _line(_category) != _categoryAsOpened) ||
      _line(_text) != (_transaction?.text ?? '');

  bool _valid() => _changes && _parsed() != null;

  void _save() {
    final amount = _parsed();
    if (amount == null) {
      setState(() => _wrong = true);
      showField(_amountFocus);
      return;
    }
    final words = categoryWords(context.t);
    final transaction = _transaction;
    // The category as typed, and the value the Transaction keeps: one
    // left as it opened keeps its value, as a removed category's name
    // would read as a new one.
    final String typed;
    final String? category;
    if (_transfer) {
      typed = category = AccountKeys.transferCategory;
    } else if (!_transferAsOpened && _line(_category) == _categoryAsOpened) {
      category = transaction?.category;
      typed = category ?? '';
    } else {
      typed = _line(_category);
      category = _categories.categoryValue(typed, shown: words);
    }
    final payee = _line(_payee);
    // Save remembers the category for the payee, with the Transaction.
    void remember() => _categories.rememberCategory(
      payee: payee,
      category: typed,
      shown: words,
    );
    final store = widget.notes.store;
    if (transaction == null) {
      if (_accounts.mayAddTo(widget.noteId)) {
        store.batch(() {
          _accounts.add(
            widget.noteId,
            date: _day,
            amount: amount,
            payee: payee,
            category: category,
            text: _line(_text),
          );
          remember();
        });
      }
    } else if (_accounts.mayChangeTransaction(transaction.id)) {
      store.batch(() {
        _accounts.editTransaction(
          transaction.id,
          date: _day,
          amount: amount,
          payee: payee,
          category: category,
          text: _line(_text),
        );
        remember();
      });
    }
    Navigator.of(context).pop(true);
  }

  /// A payee typed while the category is empty, or still what a rule
  /// filled in, fills in the payee's rule (obf-1246); one without a rule
  /// takes a rule's category back out.
  void _payeeTyped(String _) {
    if (!_byRule && (_transfer || _line(_category).isNotEmpty)) return;
    final value = _categories.categoryForPayee(_line(_payee));
    if (value == null && !_byRule) return;
    final words = categoryWords(context.t);
    setState(() {
      _byRule = value != null;
      _transfer = value == AccountKeys.transferCategory;
      _category.text = value == null || _transfer
          ? ''
          : _categories.nameOf(value, shown: words);
    });
  }

  /// A category picked from the list, or taken back by a second tap.
  void _pick(String name, bool on) => setState(() {
    _transfer = false;
    _byRule = false;
    _category.text = on ? name : '';
  });

  /// Whether the category typed reads as [name], as the cores compare
  /// names.
  bool _shows(String name) =>
      !_transfer && _line(_category).toLowerCase() == name.toLowerCase();

  /// Removes the Transaction without asking and closes; the announcement
  /// at the top undoes it (#268).
  void _delete(AccountTransaction transaction) {
    if (!deleteTransaction(context, _accounts, transaction.id)) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final transaction = _transaction;
    final date = DateFormat.yMMMEd(Localizations.localeOf(context).toString());
    final example = AccountNotes.formatAmount(
      1250,
      _currency,
      decimalSign: decimalSign(context),
    );
    return LeaveSaves(
      changed: _changed,
      valid: _valid,
      save: _save,
      // Save shows what to fix without saving.
      onKeep: _save,
      child: Scaffold(
        appBar: pageBar(
          context,
          title: transaction == null
              ? t.accountNewTransaction
              : t.accountTransaction,
          actions: [
            if (transaction != null && _changes)
              IconButton(
                key: const ValueKey('transaction-trash'),
                tooltip: t.delete,
                onPressed: () => _delete(transaction),
                icon: ActionIcon(Icon(Icons.delete_outline), t.delete),
              ),
            if (_changes)
              TextButton(
                key: const ValueKey('transaction-save'),
                onPressed: _save,
                child: ActionWords(Icons.save_outlined, Text(t.save)),
              ),
          ],
        ),
        // A short page, built whole, so a field to fix can come into view.
        body: SingleChildScrollView(
          padding: clearOfSystemBars(context, const EdgeInsets.all(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EditorPanel(
                heading: t.accountDate,
                child: Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    key: const ValueKey('transaction-date'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_outlined),
                    title: Text(date.format(_day.wall)),
                    onTap: _changes ? _pickDay : null,
                  ),
                ),
              ),
              EditorPanel(
                child: ChoiceChips<bool>(
                  key: const ValueKey('transaction-direction'),
                  value: _spent,
                  options: [
                    RadioOption(
                      key: const ValueKey('transaction-spent'),
                      value: true,
                      title: Text(t.accountSpent),
                    ),
                    RadioOption(
                      key: const ValueKey('transaction-received'),
                      value: false,
                      title: Text(t.accountReceived),
                    ),
                  ],
                  onChanged: _changes
                      ? (spent) => setState(() => _spent = spent)
                      : null,
                ),
              ),
              EditorPanel(
                child: TextField(
                  key: const ValueKey('transaction-amount'),
                  controller: _amount,
                  focusNode: _amountFocus,
                  readOnly: !_changes,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) {
                    if (_wrong) setState(() => _wrong = false);
                  },
                  decoration: InputDecoration(
                    labelText: t.accountAmount,
                    suffixText: _currency,
                    errorText: _wrong ? t.accountAmountInvalid(example) : null,
                    errorMaxLines: 3,
                  ),
                ),
              ),
              EditorPanel(
                child: TextField(
                  key: const ValueKey('transaction-payee'),
                  controller: _payee,
                  readOnly: !_changes,
                  onChanged: _payeeTyped,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(labelText: t.accountPayee),
                ),
              ),
              EditorPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      key: const ValueKey('transaction-category'),
                      controller: _category,
                      readOnly: !_changes,
                      enabled: !_transfer,
                      onChanged: (_) => setState(() => _byRule = false),
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(labelText: t.accountCategory),
                    ),
                    const SizedBox(height: 8),
                    // The person's list to pick from, any name still
                    // typed, and the built-in "Transfer", the same in
                    // every language.
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (value, name) in _offered)
                          ChoiceChip(
                            key: ValueKey('transaction-category-$value'),
                            label: Text(name),
                            selected: _shows(name),
                            onSelected: _changes
                                ? (on) => _pick(name, on)
                                : null,
                          ),
                        ChoiceChip(
                          key: const ValueKey('transaction-transfer'),
                          label: Text(t.accountTransfer),
                          selected: _transfer,
                          onSelected: _changes
                              ? (on) => setState(() {
                                  _transfer = on;
                                  _byRule = false;
                                })
                              : null,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              EditorPanel(
                child: TextField(
                  key: const ValueKey('transaction-text'),
                  controller: _text,
                  readOnly: !_changes,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(labelText: t.accountText),
                ),
              ),
              if (transaction != null && transaction.details.isNotEmpty)
                EditorPanel(
                  heading: t.transactionDetails,
                  child: _Details(details: transaction.details),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The bank's details of a Transaction (obf-1362), read-only: each
/// column's name beside its value, in their order.
class _Details extends StatelessWidget {
  final List<(String, String)> details;

  const _Details({required this.details});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      key: const ValueKey('transaction-details'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (key, value)) in details.indexed)
          Padding(
            key: ValueKey('transaction-detail-$i'),
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 2, child: Text(key, style: name)),
                const SizedBox(width: 8),
                Expanded(flex: 3, child: Text(value)),
              ],
            ),
          ),
      ],
    );
  }
}
