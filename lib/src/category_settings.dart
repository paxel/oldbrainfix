import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'account_note_view.dart';
import 'announcements.dart';
import 'l10n.dart';
import 'look.dart';
import 'settings_search.dart';
import 'spotlight.dart';

/// Settings ▸ Categories (obf-1246, ADR 0079): the person's categories of
/// Transactions, a setting of the person on all of their own Devices, in
/// their order, each with Rename and Remove; "Transfer" built in, without
/// either; "Add category"; and under them the payee rules, each with
/// Remove. A name the cores refuse is said under the field as it is
/// typed. Remove on a category asks once, as it takes the category's
/// payee rules with it and nothing brings it back; Remove on a payee rule
/// goes at once, undone at the top.
class CategorySettings extends StatefulWidget {
  final Store store;

  /// The heading's key, for an app link (#261).
  final Key? headingKey;

  const CategorySettings({super.key, required this.store, this.headingKey});

  @override
  State<CategorySettings> createState() => _CategorySettingsState();
}

class _CategorySettingsState extends State<CategorySettings> {
  late final _categories = AccountCategories(widget.store);

  /// The list in its order: each value with its name shown.
  List<(String, String)> _list = const [];

  /// The payee rules by their key, each with its category's name shown.
  List<(PayeeRule, String)> _rules = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _read();
  }

  void _read() {
    final words = categoryWords(context.t);
    String name(String value) => _categories.nameOf(value, shown: words);
    _list = [
      for (final category in _categories.categories())
        (category.value, name(category.value)),
    ];
    _rules = [
      for (final rule in _categories.payeeRules()) (rule, name(rule.category)),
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
            child: Text(t.cancel),
          ),
          DestructiveButton(
            key: const ValueKey('category-remove-yes'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(t.remove),
          ),
        ],
      ),
    );
    if (!mounted || sure != true) return;
    _categories.removeCategory(value);
    setState(_read);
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

  SettingsRow _categoryRow(AppLocalizations t, String value, String name) =>
      SettingsRow(
        words: [t.settingsCategories, name],
        child: ListTile(
          key: ValueKey('category-$value'),
          leading: const Icon(Icons.category_outlined),
          title: Text(name),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: ValueKey('category-rename-$value'),
                tooltip: t.rename,
                onPressed: () => unawaited(_rename(value, name)),
                icon: const Icon(Icons.edit_outlined),
              ),
              // Without words beside it, so the two buttons leave the name
              // room on a narrow phone in German with Fat fingers on.
              IconButton(
                key: ValueKey('category-remove-$value'),
                tooltip: t.remove,
                onPressed: () => unawaited(_remove(value, name)),
                icon: const Icon(Icons.remove_circle_outline),
              ),
            ],
          ),
        ),
      );

  SettingsRow _ruleRow(AppLocalizations t, PayeeRule rule, String name) =>
      SettingsRow(
        words: [t.settingsCategories, t.payeeRulesHeading, rule.payee, name],
        // A search hit by its payee and category (obf-1284).
        label: '${rule.payee} → $name',
        child: ListTile(
          key: ValueKey('payee-rule-${rule.payee}'),
          leading: const Icon(Icons.rule),
          title: Text(rule.payee),
          subtitle: Text(name),
          trailing: TextButton.icon(
            key: ValueKey('payee-rule-remove-${rule.payee}'),
            onPressed: () => _removeRule(rule),
            icon: const Icon(Icons.remove_circle_outline),
            label: Text(t.remove),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    return SettingsGroup(
      heading: t.settingsCategories,
      headingKey: widget.headingKey,
      children: [
        SettingsSection(
          children: [
            SettingsRow(
              words: [t.settingsCategories, t.categoriesHint],
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(t.categoriesHint),
              ),
            ),
            for (final (value, name) in _list) _categoryRow(t, value, name),
            // Built in, the same in every language: neither renamed nor
            // removed.
            SettingsRow(
              words: [
                t.settingsCategories,
                t.accountTransfer,
                t.categoryTransferBuiltIn,
              ],
              child: ListTile(
                key: const ValueKey('category-transfer'),
                leading: const Icon(Icons.swap_horiz),
                title: Text(t.accountTransfer),
                subtitle: Text(t.categoryTransferBuiltIn),
              ),
            ),
            SettingsRow(
              words: [t.settingsCategories, t.categoryAdd],
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Spotlight(
                    id: 'settings-categories',
                    child: OutlinedButton.icon(
                      key: const ValueKey('category-add'),
                      onPressed: () => unawaited(_add()),
                      icon: const Icon(Icons.add),
                      label: Text(t.categoryAdd),
                    ),
                  ),
                ),
              ),
            ),
            // The payee rules under the list, on the same card.
            SettingsRow(
              words: [
                t.settingsCategories,
                t.payeeRulesHeading,
                t.payeeRulesHint,
              ],
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Divider(height: 1),
                    const SizedBox(height: 12),
                    Text(
                      t.payeeRulesHeading,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(t.payeeRulesHint),
                  ],
                ),
              ),
            ),
            for (final (rule, name) in _rules) _ruleRow(t, rule, name),
            if (_rules.isEmpty)
              SettingsRow(
                words: [t.payeeRulesHeading, t.payeeRulesNone],
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Text(
                    t.payeeRulesNone,
                    key: const ValueKey('payee-rules-none'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              const SizedBox(height: 8),
          ],
        ),
      ],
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
          child: Text(t.cancel),
        ),
        FilledButton(
          key: const ValueKey('category-name-save'),
          onPressed: _takes ? _done : null,
          child: Text(widget.action),
        ),
      ],
    );
  }
}
