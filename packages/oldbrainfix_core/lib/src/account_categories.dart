import 'dart:convert';

import 'account_notes.dart';
import 'entry.dart';
import 'person_notes.dart';
import 'person_settings.dart';
import 'profiles.dart';
import 'store.dart';

/// Where the person's categories and payee rules lie (obf-1246, ADR
/// 0079): fields of [PersonSettingKeys.entity], read by the user's own
/// Devices' entries alone.
abstract final class AccountCategoryKeys {
  /// The person's list of categories: a JSON list of objects in their
  /// order, each with the string `value` and, once renamed, the string
  /// `name`, written compactly with `name` before `value`. Absent, null
  /// or anything not a list reads as the starter set ([starters]).
  static const categories = 'categories';

  /// A payee rule: the field [payeeRule] of the payee's key
  /// ([AccountCategories.payeeKey]), holding the category's value; null
  /// once removed. A value that is empty or of more than one line reads
  /// as no rule.
  static String payeeRule(String key) => '$payeeRulePrefix$key';

  static const payeeRulePrefix = 'payeeRule@';

  /// What every built-in value starts with; no category the person adds
  /// does.
  static const builtInPrefix = 'oldbrainfix.';

  static const income = 'oldbrainfix.income';
  static const rent = 'oldbrainfix.rent';
  static const food = 'oldbrainfix.food';
  static const transport = 'oldbrainfix.transport';
  static const health = 'oldbrainfix.health';
  static const insurance = 'oldbrainfix.insurance';
  static const leisure = 'oldbrainfix.leisure';
  static const shopping = 'oldbrainfix.shopping';

  /// The starter set, in its order: the list of a person who never
  /// changed it, the same in every language.
  static const starters = [
    income,
    rent,
    food,
    transport,
    health,
    insurance,
    leisure,
    shopping,
  ];

  /// The English word of each built-in value, "Transfer" and the starter
  /// set: what the cores show without the app's word, and what the AI
  /// reads.
  static const english = <String, String>{
    AccountKeys.transferCategory: 'Transfer',
    income: 'Income',
    rent: 'Rent',
    food: 'Food',
    transport: 'Transport',
    health: 'Health',
    insurance: 'Insurance',
    leisure: 'Leisure',
    shopping: 'Shopping',
  };
}

/// One category of the person's list (obf-1246): its [value], which a
/// Transaction keeps, and the [name] the person gave it, null while it
/// was never renamed.
class AccountCategory {
  final String value;
  final String? name;

  const AccountCategory(this.value, {this.name});

  @override
  bool operator ==(Object other) =>
      other is AccountCategory && other.value == value && other.name == name;

  @override
  int get hashCode => Object.hash(value, name);

  @override
  String toString() => 'AccountCategory($value, $name)';
}

/// One payee rule (obf-1246): every later Transaction of the payee of
/// the key [payee] gets the category of the value [category].
class PayeeRule {
  /// The payee trimmed and in lower case ([AccountCategories.payeeKey]).
  final String payee;
  final String category;

  const PayeeRule(this.payee, this.category);

  @override
  bool operator ==(Object other) =>
      other is PayeeRule && other.payee == payee && other.category == category;

  @override
  int get hashCode => Object.hash(payee, category);

  @override
  String toString() => 'PayeeRule($payee, $category)';
}

/// The person's categories and payee rules (obf-1246, ADR 0079):
/// settings of the person, one list for all their Accounts, read from
/// the log alone by the user's own Devices' entries, the newest winning,
/// so another person's Device changes nothing. A Transaction keeps a
/// category's value; the list gives each value the name shown.
///
/// [shown] is the app's word for each built-in value it shows, by value
/// (`oldbrainfix.transfer` and the starter set); a built-in value it
/// does not hold shows by its English word ([AccountCategoryKeys.english]).
class AccountCategories {
  final Store store;

  AccountCategories(this.store);

  /// The person's list in their order: the starter set while none was
  /// written, or the stored one is no list. An item that is no object,
  /// has no non-empty one-line string `value`, holds the value of
  /// "Transfer" or one an earlier item has, is skipped; a `name` that is
  /// no non-empty one-line string is ignored. Shared by every caller, so
  /// nobody changes it.
  List<AccountCategory> categories() {
    List<AccountCategory> read() => List<AccountCategory>.unmodifiable(
      listOf(ownLatest(AccountCategoryKeys.categories)),
    );
    if (store.drafter != null) return read();
    return store.workedOut((AccountCategories, #categories), read);
  }

  /// The entries of the person's settings, from the log alone; inside
  /// [AiTask.drafting] with what the AI Task drafted, which are this
  /// Device's, so a second change tool builds on the first (obf-1355),
  /// as the desktop core's.
  List<Entry> _entries() => store.drafter == null
      ? store.loggedHistory(PersonSettingKeys.entity)
      : store.history(PersonSettingKeys.entity);

  /// The newest value of [field] of the person's settings the user's own
  /// Devices wrote ([_entries]), as an Account's import columns are read
  /// too (obf-1247).
  String? ownLatest(String field) => store.latestByOwn(_entries(), field, {});

  /// The list a stored [value] of [AccountCategoryKeys.categories] reads
  /// as ([categories]).
  static List<AccountCategory> listOf(String? value) {
    final starters = [
      for (final v in AccountCategoryKeys.starters) AccountCategory(v),
    ];
    if (value == null) return starters;
    final Object? list;
    try {
      list = jsonDecode(value);
    } on FormatException {
      return starters;
    }
    if (list is! List) return starters;
    final seen = <String>{};
    final read = <AccountCategory>[];
    for (final item in list) {
      if (item is! Map) continue;
      final value = item['value'];
      if (value is! String ||
          !_isOneLine(value) ||
          value == AccountKeys.transferCategory ||
          !seen.add(value)) {
        continue;
      }
      final name = item['name'];
      read.add(
        AccountCategory(
          value,
          name: name is String && _isOneLine(name) ? name : null,
        ),
      );
    }
    return read;
  }

  /// Whether [value] is built in: "Transfer" or one of the starter set.
  static bool isBuiltIn(String value) =>
      AccountCategoryKeys.english.containsKey(value);

  /// The word shown for the built-in [value]: the app's in [shown], else
  /// the English one; null for a value not built in.
  static String? builtInWord(String value, Map<String, String> shown) =>
      isBuiltIn(value)
      ? shown[value] ?? AccountCategoryKeys.english[value]
      : null;

  /// The name shown for the category [value]: the name the person gave
  /// it in their list, else the word for a built-in value
  /// ([builtInWord]), else the value itself. A value not in the list,
  /// removed from it, typed by another person or imported shows so too.
  String nameOf(String value, {Map<String, String> shown = const {}}) =>
      _nameIn(categories(), value, shown);

  /// The name the list [list] shows for [value].
  static String _nameIn(
    List<AccountCategory> list,
    String value,
    Map<String, String> shown,
  ) {
    for (final c in list) {
      if (c.value != value) continue;
      if (c.name case final name?) return name;
      break;
    }
    return builtInWord(value, shown) ?? value;
  }

  /// The payee [payee] as a rule keeps it: trimmed and in lower case.
  static String payeeKey(String payee) =>
      PersonNotes.trimmed(payee).toLowerCase();

  /// Whether "Add category" takes [name]: one line, not empty when
  /// trimmed, not starting with `oldbrainfix.`, neither a value of the
  /// list nor a name the list or "Transfer" shows, in lower case.
  bool mayAdd(String name, {Map<String, String> shown = const {}}) =>
      _mayName(categories(), name, null, shown);

  /// Whether [name] may be a new name: of a category to add, or of the
  /// value [renamed] of [list] when given, compared against the names
  /// of the others then.
  static bool _mayName(
    List<AccountCategory> list,
    String name,
    String? renamed,
    Map<String, String> shown,
  ) {
    final kept = PersonNotes.trimmed(name);
    if (kept.isEmpty ||
        !_isOneLine(kept) ||
        kept.startsWith(AccountCategoryKeys.builtInPrefix)) {
      return false;
    }
    final folded = kept.toLowerCase();
    final transfer =
        builtInWord(AccountKeys.transferCategory, shown) ??
        AccountKeys.transferCategory;
    if (_fold(transfer) == folded) return false;
    for (final c in list) {
      if (c.value == renamed) continue;
      if (renamed == null && c.value == kept) return false;
      if (_fold(_nameIn(list, c.value, shown)) == folded) return false;
    }
    return true;
  }

  /// "Add category": appends a category whose value is [name] as typed,
  /// trimmed. Throws an [ArgumentError], writing nothing, when [mayAdd]
  /// refuses it.
  void addCategory(String name, {Map<String, String> shown = const {}}) {
    final list = categories();
    if (!_mayName(list, name, null, shown)) {
      throw ArgumentError.value(name, 'name', 'not a new category');
    }
    _store([...list, AccountCategory(PersonNotes.trimmed(name))]);
  }

  /// Whether Rename gives the category [value] of the list the name
  /// [name]: as [mayAdd], against the names of the others only.
  bool mayRename(
    String value,
    String name, {
    Map<String, String> shown = const {},
  }) {
    final list = categories();
    return list.any((c) => c.value == value) &&
        _mayName(list, name, value, shown);
  }

  /// Rename: gives the category [value] of the list the name [name],
  /// trimmed. The name it shows already writes nothing; the name it
  /// shows unnamed, the word of a built-in value or the value itself,
  /// takes the person's name off. Throws an [ArgumentError], writing
  /// nothing, when [mayRename] refuses it.
  void renameCategory(
    String value,
    String name, {
    Map<String, String> shown = const {},
  }) {
    final list = categories();
    if (!list.any((c) => c.value == value) ||
        !_mayName(list, name, value, shown)) {
      throw ArgumentError.value(name, 'name', 'not a new name of $value');
    }
    final kept = PersonNotes.trimmed(name);
    if (kept == _nameIn(list, value, shown)) return;
    final unnamed = builtInWord(value, shown) ?? value;
    _store([
      for (final c in list)
        if (c.value != value)
          c
        else
          AccountCategory(value, name: kept == unnamed ? null : kept),
    ]);
  }

  /// Remove: takes the category [value] out of the list and removes
  /// every payee rule that gives it, in one batch. Its Transactions keep
  /// their value. Nothing when the list does not hold it.
  void removeCategory(String value) {
    final list = categories();
    if (!list.any((c) => c.value == value)) return;
    store.batch(() {
      _store([
        for (final c in list)
          if (c.value != value) c,
      ]);
      for (final rule in payeeRules()) {
        if (rule.category != value) continue;
        store.append(
          PersonSettingKeys.entity,
          AccountCategoryKeys.payeeRule(rule.payee),
          null,
        );
      }
    });
  }

  /// The value a Transaction's form keeps for [typed]: none when it is
  /// empty, "Transfer" for its name or its value, the value of a name
  /// the list shows, else the text as typed, trimmed. Names are compared
  /// trimmed and in lower case.
  String? categoryValue(String typed, {Map<String, String> shown = const {}}) {
    final kept = PersonNotes.trimmed(typed);
    if (kept.isEmpty) return null;
    const transfer = AccountKeys.transferCategory;
    final folded = kept.toLowerCase();
    if (kept == transfer ||
        _fold(builtInWord(transfer, shown) ?? transfer) == folded) {
      return transfer;
    }
    final list = categories();
    for (final c in list) {
      if (_fold(_nameIn(list, c.value, shown)) == folded) return c.value;
    }
    return kept;
  }

  /// Save on a Transaction's form, added or edited (obf-1246): with the
  /// category [category] as typed, adds it to the end of the list when
  /// the list does not show it and Add takes it, and gives the payee
  /// [payee] the rule of its value when it differs, "Transfer" included,
  /// in one batch. Without a category nothing is written, so the payee's
  /// rule stays; without a payee, no rule. Throws an [ArgumentError] for
  /// a payee or category of more than one line.
  void rememberCategory({
    String? payee,
    String? category,
    Map<String, String> shown = const {},
  }) {
    final value = categoryValue(category ?? '', shown: shown);
    if (value == null) return;
    final key = payeeKey(payee ?? '');
    store.batch(() {
      final list = categories();
      if (value != AccountKeys.transferCategory &&
          !list.any((c) => c.value == value) &&
          _mayName(list, value, null, shown)) {
        _store([...list, AccountCategory(value)]);
      }
      if (key.isNotEmpty) setPayeeRule(key, value);
    });
  }

  /// The category value the payee rule of [payee] gives; null when there
  /// is none. A Transaction's form fills it in while its category is
  /// empty, and an import gives it to a Transaction it adds without one.
  String? categoryForPayee(String payee) {
    final key = payeeKey(payee);
    if (key.isEmpty) return null;
    final value = ownLatest(AccountCategoryKeys.payeeRule(key));
    return value != null && _isOneLine(value) ? value : null;
  }

  /// Gives the payee [payee] the rule of the category [value]; none
  /// removes its rule. The same again writes nothing. Throws an
  /// [ArgumentError] for a payee that is empty when trimmed, or a payee
  /// or value of more than one line.
  void setPayeeRule(String payee, String? value) {
    final key = payeeKey(payee);
    if (key.isEmpty || !_isOneLine(key)) {
      throw ArgumentError.value(payee, 'payee', 'not a payee');
    }
    final kept = PersonNotes.oneLine(value);
    if (categoryForPayee(key) == kept) return;
    store.append(
      PersonSettingKeys.entity,
      AccountCategoryKeys.payeeRule(key),
      kept,
    );
  }

  /// Remove on a payee rule: the payee [payee] has none any more. A key
  /// as [payeeRules] lists it is removed as written, so a rule the other
  /// core folded otherwise goes too; any other payee is folded first.
  void removePayeeRule(String payee) {
    final field = AccountCategoryKeys.payeeRule(payee);
    if (ownLatest(field) != null) {
      store.append(PersonSettingKeys.entity, field, null);
      return;
    }
    setPayeeRule(payee, null);
  }

  /// The payee rules, by their key in code-unit order, every key as
  /// written, so both cores list one log alike even where their lower
  /// case differs.
  List<PayeeRule> payeeRules() {
    final own = <String, bool>{};
    final held = <String, Entry>{};
    for (final e in _entries()) {
      if (!e.field.startsWith(AccountCategoryKeys.payeeRulePrefix)) continue;
      if (!own.putIfAbsent(e.device, () => store.writtenByOwn(e.device))) {
        continue;
      }
      final had = held[e.field];
      if (had == null || Store.latestWins(e, had) > 0) held[e.field] = e;
    }
    final rules = <PayeeRule>[];
    for (final MapEntry(key: field, value: e) in held.entries) {
      final key = field.substring(AccountCategoryKeys.payeeRulePrefix.length);
      final value = e.value;
      if (key.isEmpty) continue;
      if (value == null || !_isOneLine(value)) continue;
      rules.add(PayeeRule(key, value));
    }
    rules.sort((a, b) => a.payee.compareTo(b.payee));
    return rules;
  }

  /// Writes [list] as the person's list, compactly, `name` before
  /// `value`; the list as read already writes nothing.
  void _store(List<AccountCategory> list) {
    final text = _encode(list);
    if (text == _encode(categories())) return;
    store.append(
      PersonSettingKeys.entity,
      AccountCategoryKeys.categories,
      text,
    );
  }

  static String _encode(List<AccountCategory> list) => jsonEncode([
    for (final c in list) {'name': ?c.name, 'value': c.value},
  ]);

  /// The value of the category [given] names, as Ask's change tools take
  /// it (obf-1355), the desktop core's `value_named`: "Transfer" by its
  /// value or English word, a value of the list, or a name the list shows
  /// with the English words, compared trimmed and in lower case; null for
  /// anything else.
  String? valueNamed(String given) {
    final kept = given.trim();
    final list = categories();
    for (final c in list) {
      if (c.value == kept) return c.value;
    }
    final value = categoryValue(kept);
    return value == AccountKeys.transferCategory ||
            list.any((c) => c.value == value)
        ? value
        : null;
  }

  /// The values an AI Task may not take out of the list (ADR 0079): those
  /// of the list as the log holds it, and as the task reads it with what
  /// it drafted.
  Set<String> keptValues() => {
    for (final c in listOf(
      store.latestByOwn(
        store.loggedHistory(PersonSettingKeys.entity),
        AccountCategoryKeys.categories,
        {},
      ),
    ))
      c.value,
    for (final c in categories()) c.value,
  };

  /// [text] trimmed and in lower case: a name as names are compared.
  static String _fold(String text) => PersonNotes.trimmed(text).toLowerCase();

  /// Whether [text] is not empty when trimmed and holds no line break.
  static bool _isOneLine(String text) =>
      PersonNotes.trimmed(text).isNotEmpty &&
      !text.contains('\n') &&
      !text.contains('\r');
}
