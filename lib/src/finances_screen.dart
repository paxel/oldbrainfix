import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'account_note_view.dart';
import 'account_statements_view.dart';
import 'app_links.dart' show LinkedFrom;
import 'app_lock.dart';
import 'areas_screen.dart';
import 'ask_screen.dart' show askModelIcon;
import 'browser.dart';
import 'card_view.dart' show addCardAccount;
import 'category_settings.dart';
import 'file_platform.dart';
import 'l10n.dart';
import 'look.dart' show SwitchBelow;
import 'merge_into_screen.dart';
import 'note_card.dart';
import 'note_editor_screen.dart';
import 'note_selection.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'routine_editor_screen.dart' show deviceWallClock, spawnFromNote;
import 'settings_search.dart';
import 'spotlight.dart';
import 'system_bars.dart';
import 'tally_view.dart' show decimalSign;
import 'tap_mark.dart';

/// The Finances page (obf-1283), reached from the Dashboard and built
/// like the People page: on top a search that finds Accounts only, with
/// ✕ to clear it, and All, which lists every Account again; under it the
/// "This month" card of every Account shown, whatever the search: In,
/// Out, Left and the 3 categories most spent on, per currency; then the
/// actions, Import statement where files can be picked, Categories,
/// Payee rules and New Account; under them the Accounts the search or
/// All shows, as compact cards with their balance, by name, and last
/// the switch "AI reads the bank details", off at first (obf-1362, ADR
/// 0090). Those of a closed locked Area are left out, of the card too.
/// A tap on a card opens the Account. Select ticks cards as on a Note list,
/// and the bar then acts on them as there; Merge into… is not offered,
/// as an Account never merges.
class FinancesScreen extends StatefulWidget {
  final Notes notes;
  final Places places;

  const FinancesScreen({super.key, required this.notes, required this.places});

  @override
  State<FinancesScreen> createState() => _FinancesScreenState();
}

class _FinancesScreenState extends State<FinancesScreen>
    with ReloadsOnLogChange, SelectsNotes, SearchesAfterPause {
  final _query = TextEditingController();

  /// Every Account shown, by name, whatever the search.
  List<PlacedNote> _all = const [];

  /// Those the search finds.
  List<PlacedNote> _shown = const [];

  /// "This month" of [_all], per currency.
  List<AccountMonthTotal> _month = const [];

  /// Whether the AI reads the bank details (obf-1362, ADR 0090).
  var _aiReadsDetails = false;

  Store get _store => widget.notes.store;

  @override
  Store get log => _store;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A locked Area opened or closed, or the first read.
    _load();
    keepShown(_shown);
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// The Accounts in the lists, by name, but those of a closed locked
  /// Area; those the search finds; and their month.
  void _load() {
    final accounts = AccountNotes(_store);
    final notes = [
      for (final id in accounts.accounts()) ?widget.notes.byId(id),
    ];
    final names = {for (final note in notes) note.id: _nameOf(note)};
    notes.sort((a, b) {
      final byName = (names[a.id] ?? '').compareTo(names[b.id] ?? '');
      return byName != 0 ? byName : a.id.compareTo(b.id);
    });
    _all = placeNotesShown(widget.places, notes, LockScope.of(context));
    final query = _query.text;
    if (query.trim().isEmpty) {
      _shown = _all;
    } else {
      final found = {
        for (final note in Search(
          _store,
        ).among(query, [for (final p in _all) p.note]))
          note.id,
      };
      _shown = [
        for (final p in _all)
          if (found.contains(p.note.id)) p,
      ];
    }
    _month = accounts.monthTotals([
      for (final p in _all) p.note.id,
    ], Day.today(_store.clock(), deviceWallClock));
    _aiReadsDetails = AccountStatements(_store).aiReadsDetails;
  }

  void _setAiReadsDetails(bool on) {
    AccountStatements(_store).setAiReadsDetails(on);
    setState(() => _aiReadsDetails = on);
  }

  static String _nameOf(Note note) => LinkedFrom.nameOf(note).toLowerCase();

  void _reload() => setState(() {
    _load();
    keepShown(_shown);
  });

  @override
  void reloadLog() => _reload();

  void _typed(String _) => searchAfterPause(_reload);

  void _set(String _) => searchNow(_reload);

  /// All: the search emptied, every Account listed.
  void _showAll() {
    _query.clear();
    searchNow(_reload);
  }

  Future<void> _open(Note note) async {
    await openNote(context, widget.notes, widget.places, note);
    if (mounted) _reload();
  }

  Future<void> _file(Note note) async {
    if (await fileNote(context, widget.notes, widget.places, note) && mounted) {
      _reload();
    }
  }

  Future<void> _merge(Note note) async {
    if (await mergeNote(context, widget.notes, widget.places, note) &&
        mounted) {
      _reload();
    }
  }

  Future<void> _schedule(Note note, Spawn spawn) async {
    await spawnFromNote(
      context,
      widget.notes,
      widget.places,
      note,
      spawn: spawn,
    );
    if (mounted) _reload();
  }

  /// New Account: asks a name, then its currency, the one of this
  /// Device's region in the field; makes a Note of the name, Unsorted, an
  /// Account in that currency, then opens it. Nothing is made while
  /// either is cancelled.
  Future<void> _newAccount() async {
    final t = context.t;
    final name = await askName(
      context,
      title: t.financesNewAccount,
      creates: true,
    );
    if (!mounted || name == null) return;
    final code = await askAccountCurrency(
      context,
      WidgetsBinding.instance.platformDispatcher.locale.countryCode,
    );
    if (!mounted || code == null) return;
    final note = widget.notes.capture(name);
    AccountNotes(_store).make(note.id, code);
    _reload();
    final made = widget.notes.byId(note.id);
    if (made != null) await _open(made);
  }

  /// Add card…: asks the card and its currency, the one of this
  /// Device's region in the field; makes the person's own Account holding
  /// it, Unsorted, then opens it (obf-1379). Nothing is made while it is
  /// cancelled.
  Future<void> _addCard() async {
    final id = await addCardAccount(
      context,
      _store,
      WidgetsBinding.instance.platformDispatcher.locale.countryCode,
    );
    if (!mounted || id == null) return;
    _reload();
    final made = widget.notes.byId(id);
    if (made != null) await _open(made);
  }

  /// Import statement: into the one Account shown, or the one picked of
  /// them; nothing while none shows.
  Future<void> _importStatement() async {
    final accounts = _all;
    if (accounts.isEmpty) return;
    final noteId = accounts.length == 1
        ? accounts.first.note.id
        : await _pickAccount(accounts);
    if (!mounted || noteId == null) return;
    await importStatement(context, _store, noteId);
    if (mounted) _reload();
  }

  /// Asks which of [accounts] a statement goes into; its Note's id, or
  /// null when cancelled.
  Future<String?> _pickAccount(List<PlacedNote> accounts) {
    final t = context.t;
    return showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        key: const ValueKey('finances-import-into'),
        title: Text(t.financesImportInto),
        children: [
          for (final p in accounts)
            SimpleDialogOption(
              key: ValueKey('finances-import-into-${p.note.id}'),
              onPressed: () => Navigator.of(context).pop(p.note.id),
              child: Text(LinkedFrom.nameOf(p.note)),
            ),
        ],
      ),
    );
  }

  Future<void> _push(Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) _reload();
  }

  List<Widget> _selectionBar(BuildContext context) {
    Future<void> then(Future<bool> step) async {
      if (await step && mounted) _reload();
    }

    final notes = widget.notes;
    return selectionActions(
      context,
      _shown,
      onFile: () => then(fileSelected(notes, widget.places, _shown)),
      onImportance: (importance) {
        setSelectedImportance(notes, _shown, importance);
        _reload();
      },
      onExportAxt: () => exportSelectedAxt(_store, _shown),
      onSendNearby: () => sendSelectedNearby(_store, _shown),
      onTrash: () {
        trashSelected(notes, _shown);
        _reload();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final searching = _query.text.trim().isNotEmpty;
    return selectionBack(
      Scaffold(
        appBar: pageBar(
          context,
          title: selecting
              ? t.notesSelected(selected.length)
              : t.dashboardFinances,
          background: searchHeaderColour(context),
          actions: selecting
              ? _selectionBar(context)
              : [if (mayTick(_shown)) selectButton(context)],
        ),
        body: CustomScrollView(
          slivers: [
            SearchHeaderSliver(
              controller: _query,
              child: Row(
                children: [
                  Expanded(
                    child: BrowserSearchField(
                      key: const ValueKey('finances-search'),
                      controller: _query,
                      hint: t.financesSearchHint,
                      onChanged: _typed,
                      onSet: _set,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 8, 16, 0),
                    child: OutlinedButton(
                      key: const ValueKey('finances-all'),
                      onPressed: _showAll,
                      child: ActionWords(Icons.expand_more, Text(t.peopleAll)),
                    ),
                  ),
                ],
              ),
            ),
            const SearchHeaderLine(),
            SliverPadding(
              padding: clearOfSystemBars(
                context,
                const EdgeInsets.symmetric(vertical: 8),
              ),
              sliver: SliverList.list(
                children: [
                  if (_month.isNotEmpty) ...[
                    _ThisMonth(store: _store, totals: _month),
                    const SizedBox(height: 8),
                  ],
                  _actions(context),
                  const SizedBox(height: 8),
                  if (_shown.isEmpty)
                    BrowserEmpty(
                      text: searching
                          ? t.financesNothingFound
                          : t.financesNoneYet,
                    )
                  else
                    ...diaryCards(
                      context,
                      _shown,
                      _file,
                      _merge,
                      _open,
                      notes: widget.notes,
                      onChanged: _reload,
                      // From every Area: no title names one.
                      showPlace: (_) => true,
                      onSchedule: _schedule,
                      compact: true,
                      // A tap opens the Account.
                      onSwitch: _open,
                      selected: selecting ? selected : null,
                      onSelect: setSelected,
                    ),
                  const SizedBox(height: 8),
                  SwitchBelow(
                    switchKey: const ValueKey('finances-ai-reads-details'),
                    leading: const Icon(askModelIcon),
                    value: _aiReadsDetails,
                    onChanged: _setAiReadsDetails,
                    title: Text(t.financesAiReadsDetails),
                    subtitle: Text(t.financesAiReadsDetailsDetail),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The actions for Finances, outlined buttons that wrap: Import
  /// statement where files can be picked and an Account shows,
  /// Categories, Payee rules and New Account.
  Widget _actions(BuildContext context) {
    final t = context.t;
    Widget action(String key, IconData icon, String label, VoidCallback run) =>
        OutlinedButton.icon(
          key: ValueKey(key),
          onPressed: run,
          icon: besideWords(context, Icon(icon)),
          label: ActionWords(icon, Text(label)),
        );
    return Spotlight(
      id: 'finances-actions',
      child: Padding(
        key: const ValueKey('finances-actions'),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (FileScope.of(context).pickable && _all.isNotEmpty)
              action(
                'finances-import-statement',
                Icons.file_download_outlined,
                t.accountImportStatement,
                // Long work, marked again at its end (UI laws).
                () => unawaited(TapMarks.track(context, _importStatement())),
              ),
            action(
              'finances-categories',
              Icons.pie_chart_outline,
              t.settingsCategories,
              () => unawaited(_push(CategoriesScreen(store: _store))),
            ),
            action(
              'finances-payee-rules',
              Icons.storefront_outlined,
              t.payeeRulesHeading,
              () => unawaited(_push(PayeeRulesScreen(store: _store))),
            ),
            action(
              'finances-new-account',
              Icons.account_balance_wallet_outlined,
              t.financesNewAccount,
              () => unawaited(_newAccount()),
            ),
            Spotlight(
              id: 'finances-add-card',
              child: action(
                'finances-add-card',
                Icons.credit_card,
                t.cardAdd,
                () => unawaited(_addCard()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The Finances page's "This month" (obf-1283) on one card: per currency,
/// its code heading it while there are more than one, In, Out and Left,
/// then the categories most spent on, each with its sum.
class _ThisMonth extends StatelessWidget {
  final Store store;
  final List<AccountMonthTotal> totals;

  const _ThisMonth({required this.store, required this.totals});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final decimal = decimalSign(context);
    final categories = AccountCategories(store);
    Widget row(String key, String label, String amount, {bool strong = false}) {
      final style = strong
          ? theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600)
          : theme.textTheme.bodyLarge;
      return Padding(
        key: ValueKey(key),
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(child: Text(label, style: style)),
            Text(amount, style: style),
          ],
        ),
      );
    }

    final many = totals.length > 1;
    return SettingsSection(
      children: [
        Padding(
          key: const ValueKey('finances-this-month'),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t.financesThisMonth, style: theme.textTheme.titleMedium),
              for (final total in totals) ...[
                const SizedBox(height: 8),
                if (many)
                  Text(
                    total.currency.isEmpty
                        ? t.financesNoCurrency
                        : total.currency,
                    style: theme.textTheme.titleSmall,
                  ),
                row(
                  'finances-in-${total.currency}',
                  t.financesIn,
                  accountAmount(total.income, total.currency, decimal),
                ),
                row(
                  'finances-out-${total.currency}',
                  t.financesOut,
                  accountAmount(total.spending, total.currency, decimal),
                ),
                row(
                  'finances-left-${total.currency}',
                  t.financesLeft,
                  accountAmount(total.left, total.currency, decimal),
                  strong: true,
                ),
                if (total.mostSpent.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    t.financesMostSpent,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  for (final (category, sum) in total.mostSpent)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 16),
                      child: row(
                        'finances-spent-${total.currency}-$category',
                        accountCategoryName(t, categories, category),
                        accountAmount(sum, total.currency, decimal),
                      ),
                    ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}
