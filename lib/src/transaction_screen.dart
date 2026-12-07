import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'account_note_view.dart';
import 'l10n.dart';
import 'leave_saves.dart';
import 'look.dart';
import 'note_editor_screen.dart';
import 'page_bar.dart';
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
/// typed without a sign; the payee; the category, typed or "Transfer";
/// and one line of text. One that exists has Delete in the bar, which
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
  late final _category = TextEditingController(
    text: (_transaction?.isTransfer ?? false)
        ? ''
        : _transaction?.category ?? '',
  );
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
    final transaction = _transaction;
    if (transaction == null) return;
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
      (!_transfer &&
          _line(_category) !=
              ((_transaction?.isTransfer ?? false)
                  ? ''
                  : _transaction?.category ?? '')) ||
      _line(_text) != (_transaction?.text ?? '');

  bool _valid() => _changes && _parsed() != null;

  void _save() {
    final amount = _parsed();
    if (amount == null) {
      setState(() => _wrong = true);
      showField(_amountFocus);
      return;
    }
    final category = _transfer
        ? AccountKeys.transferCategory
        : _line(_category);
    final transaction = _transaction;
    if (transaction == null) {
      if (_accounts.mayAddTo(widget.noteId)) {
        _accounts.add(
          widget.noteId,
          date: _day,
          amount: amount,
          payee: _line(_payee),
          category: category,
          text: _line(_text),
        );
      }
    } else if (_accounts.mayChangeTransaction(transaction.id)) {
      _accounts.editTransaction(
        transaction.id,
        date: _day,
        amount: amount,
        payee: _line(_payee),
        category: category,
        text: _line(_text),
      );
    }
    Navigator.of(context).pop(true);
  }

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
                icon: const Icon(Icons.delete_outline),
              ),
            if (_changes)
              TextButton(
                key: const ValueKey('transaction-save'),
                onPressed: _save,
                child: Text(t.save),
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
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(labelText: t.accountCategory),
                    ),
                    const SizedBox(height: 8),
                    // The built-in category, the same in every language.
                    ChoiceChip(
                      key: const ValueKey('transaction-transfer'),
                      label: Text(t.accountTransfer),
                      selected: _transfer,
                      onSelected: _changes
                          ? (on) => setState(() => _transfer = on)
                          : null,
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
            ],
          ),
        ),
      ),
    );
  }
}
