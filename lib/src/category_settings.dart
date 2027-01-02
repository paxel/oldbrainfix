import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'account_note_view.dart';
import 'announcements.dart';
import 'l10n.dart';
import 'look.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'settings_search.dart';
import 'spotlight.dart';
import 'system_bars.dart';

/// The Finances page's Categories (obf-1246, ADR 0079; out of the
/// Settings since obf-1283): the person's categories of Transactions, a
/// setting of the person on all of their own Devices, in their order,
/// each with Rename and Remove; "Transfer" built in, without either; and
/// "Add category". A name the cores refuse is said under the field as it
/// is typed. Remove asks once, as it takes the category's payee rules
/// with it and nothing brings it back.
class CategoriesScreen extends StatefulWidget {
  final Store store;

  const CategoriesScreen({super.key, required this.store});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  late final _categories = AccountCategories(widget.store);

  /// The list in its order: each value with its name shown.
  List<(String, String)> _list = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _read();
  }

  void _read() {
    final words = categoryWords(context.t);
    _list = [
      for (final category in _categories.categories())
        (category.value, _categories.nameOf(category.value, shown: words)),
    ];
  }

  /// Why the name [typed] is refused, null while it is empty.
  static String? _refusal(AppLocalizations t, String typed) {
    final name = typed.trim();
    if (name.isEmpty) return null;
    return name.startsWith(AccountCategoryKeys.builtInPrefix)
        ? t.categoryNameReserved
        : t.categoryNameTaken;
  }

  Future<void> _add() async {
    final t = context.t;
    final words = categoryWords(t);
    final added = await _askCategoryName(
      context,
      key: const ValueKey('category-name'),
      title: t.categoryAdd,
      action: t.add,
      initial: '',
      check: (typed) =>
          _categories.mayAdd(typed, shown: words) ? null : _refusal(t, typed),
      save: (name) => _categories.addCategory(name, shown: words),
    );
    if (!mounted || !added) return;
    setState(_read);
  }

  Future<void> _rename(String value, String name) async {
    final t = context.t;
    final words = categoryWords(t);
    final renamed = await _askCategoryName(
      context,
      key: const ValueKey('category-name'),
      title: t.categoryRenameTitle,
      action: t.rename,
      initial: name,
      check: (typed) => _categories.mayRename(value, typed, shown: words)
          ? null
          : _refusal(t, typed),
      save: (name) => _categories.renameCategory(value, name, shown: words),
    );
    if (!mounted || !renamed) return;
    setState(_read);
  }

  /// Asks once, then removes the category [value] and its payee rules;
  /// its Transactions keep it.
  Future<void> _remove(String value, String name) async {
    final t = context.t;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('category-remove-ask'),
        title: Text(t.categoryRemoveTitle(name)),
        content: Text(t.categoryRemoveText),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: ActionWords(Icons.close, Text(t.cancel)),
          ),
          DestructiveButton(
            key: const ValueKey('category-remove-yes'),
            onPressed: () => Navigator.of(context).pop(true),
            child: ActionWords(Icons.delete_outline, Text(t.remove)),
          ),
        ],
      ),
    );
    if (!mounted || sure != true) return;
    _categories.removeCategory(value);
    setState(_read);
  }

  Widget _categoryRow(AppLocalizations t, String value, String name) =>
      ListTile(
        key: ValueKey('category-$value'),
        leading: const Icon(Icons.pie_chart_outline),
        title: Text(name),
        visualDensity: actionTileDensity(context),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: ValueKey('category-rename-$value'),
              tooltip: t.rename,
              onPressed: () => unawaited(_rename(value, name)),
              icon: ActionIcon(Icon(Icons.edit_outlined), t.rename),
            ),
            // Without words beside it, so the two buttons leave the name
            // room on a narrow phone in German with Fat fingers on.
            IconButton(
              key: ValueKey('category-remove-$value'),
              tooltip: t.remove,
              onPressed: () => unawaited(_remove(value, name)),
              icon: ActionIcon(Icon(Icons.close), t.remove),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Scaffold(
      appBar: pageBar(context, title: t.settingsCategories),
      body: ListView(
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.symmetric(vertical: 8),
        ),
        children: [
          SettingsSection(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(t.categoriesHint),
              ),
              for (final (value, name) in _list) _categoryRow(t, value, name),
              // Built in, the same in every language: neither renamed nor
              // removed.
              ListTile(
                key: const ValueKey('category-transfer'),
                leading: const Icon(Icons.sync_alt),
                title: Text(t.accountTransfer),
                subtitle: Text(t.categoryTransferBuiltIn),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Spotlight(
                    id: 'settings-categories',
                    child: OutlinedButton.icon(
                      key: const ValueKey('category-add'),
                      onPressed: () => unawaited(_add()),
                      icon: besideWords(context, const Icon(Icons.add)),
                      label: ActionWords(Icons.add, Text(t.categoryAdd)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The Finances page's Payee rules (obf-1246, ADR 0079; out of the
/// Settings since obf-1283): what they do, then each rule, its payee and
/// its category's name, with Remove, which goes at once, undone at the
/// top; "No payee rules yet." while there is none.
class PayeeRulesScreen extends StatefulWidget {
  final Store store;

  const PayeeRulesScreen({super.key, required this.store});

  @override
  State<PayeeRulesScreen> createState() => _PayeeRulesScreenState();
}

class _PayeeRulesScreenState extends State<PayeeRulesScreen> {
  late final _categories = AccountCategories(widget.store);

  /// The payee rules by their key, each with its category's name shown.
  List<(PayeeRule, String)> _rules = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _read();
  }

  void _read() {
    final words = categoryWords(context.t);
    _rules = [
      for (final rule in _categories.payeeRules())
        (rule, _categories.nameOf(rule.category, shown: words)),
    ];
  }

  /// Removes the payee rule [rule] at once; the top undoes it.
  void _removeRule(PayeeRule rule) {
    _categories.removePayeeRule(rule.payee);
    setState(_read);
    AnnouncementsScope.of(context)?.offerUndo(context.t.payeeRuleRemoved, () {
      _categories.setPayeeRule(rule.payee, rule.category);
      if (mounted) setState(_read);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: pageBar(context, title: t.payeeRulesHeading),
      body: ListView(
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.symmetric(vertical: 8),
        ),
        children: [
          SettingsSection(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(t.payeeRulesHint),
              ),
              for (final (rule, name) in _rules)
                ListTile(
                  key: ValueKey('payee-rule-${rule.payee}'),
                  leading: const Icon(Icons.storefront_outlined),
                  title: Text(rule.payee),
                  subtitle: Text(name),
                  visualDensity: actionTileDensity(context),
                  trailing: TextButton.icon(
                    key: ValueKey('payee-rule-remove-${rule.payee}'),
                    onPressed: () => _removeRule(rule),
                    icon: besideWords(context, const Icon(Icons.close)),
                    label: ActionWords(Icons.close, Text(t.remove)),
                  ),
                ),
              if (_rules.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Text(
                    t.payeeRulesNone,
                    key: const ValueKey('payee-rules-none'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                const SizedBox(height: 8),
            ],
          ),
        ],
      ),
    );
  }
}

/// Asks for a category's name, [initial] in the field; whether [save]
/// took it. [check] says why the name typed is refused, null while it is
/// free, which greys the button out and says so under the field as it
/// is typed. [save] gets the name before the dialog closes; when it
/// throws an [ArgumentError], as a sync can bring the name in meanwhile,
/// the dialog stays open with the text typed.
Future<bool> _askCategoryName(
  BuildContext context, {
  required Key key,
  required String title,
  required String action,
  required String initial,
  required String? Function(String typed) check,
  required void Function(String name) save,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _CategoryNameDialog(
        fieldKey: key,
        title: title,
        action: action,
        initial: initial,
        check: check,
        save: save,
      ),
    ) ??
    false;

class _CategoryNameDialog extends StatefulWidget {
  final Key fieldKey;
  final String title;
  final String action;
  final String initial;
  final String? Function(String typed) check;
  final void Function(String name) save;

  const _CategoryNameDialog({
    required this.fieldKey,
    required this.title,
    required this.action,
    required this.initial,
    required this.check,
    required this.save,
  });

  @override
  State<_CategoryNameDialog> createState() => _CategoryNameDialogState();
}

class _CategoryNameDialogState extends State<_CategoryNameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  /// Why the name typed is refused; null while it is free.
  late String? _refused = widget.check(widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _typed(String typed) => setState(() => _refused = widget.check(typed));

  bool get _takes => _refused == null && _name.text.trim().isNotEmpty;

  void _done() {
    // Done on the keyboard as well as the greyed button.
    if (!_takes) return;
    try {
      widget.save(_name.text.trim());
    } on ArgumentError {
      final t = context.t;
      setState(
        () => _refused = widget.check(_name.text) ?? t.categoryNameTaken,
      );
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: widget.fieldKey,
        controller: _name,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          hintText: t.nameHint,
          errorText: _refused,
          errorMaxLines: 2,
        ),
        onChanged: _typed,
        onSubmitted: (_) => _done(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: ActionWords(Icons.close, Text(t.cancel)),
        ),
        FilledButton(
          key: const ValueKey('category-name-save'),
          onPressed: _takes ? _done : null,
          child: ActionWords(Icons.save_outlined, Text(widget.action)),
        ),
      ],
    );
  }
}
