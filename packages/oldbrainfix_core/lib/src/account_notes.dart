import 'dart:convert';

import 'checklists.dart';
import 'entry.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'person_notes.dart';
import 'schedule.dart';
import 'sessions.dart';
import 'shared_areas.dart';
import 'store.dart';
import 'tallies.dart';
import 'text_format.dart';

/// Field keys of an Account (obf-1245, ADR 0078): its kind lies in the
/// Note's `kind` as a Person's does, `account:<making id>`, and its
/// currency on the entity of its Note; its Transactions are entities of
/// their own ([TransactionKeys]).
abstract final class AccountKeys {
  /// The kind's name in the Note's `kind` ([ChecklistKeys.kind]).
  static const account = 'account';

  /// The value of the Note's `kind` for an Account of the making
  /// [making].
  static String kindOf(String making) => '$account:$making';

  /// The currency, an ISO 4217 code ([AccountCurrencies.isCode]),
  /// written once, when the Note is made an Account; anything else, or
  /// none, reads as no currency.
  static const currency = 'account:currency';

  /// The built-in category "Transfer", the same in every language: money
  /// moved between two of the person's own Accounts.
  static const transferCategory = 'oldbrainfix.transfer';
}

/// Field keys of a Transaction (obf-1245, ADR 0078): an entity of its
/// own beside its Account, as a Tally's entry lies beside its Tally.
abstract final class TransactionKeys {
  static const type = r'$type';
  static const typeTransaction = 'transaction';

  /// The id prefix of a Transaction, which is its `$type`.
  static const prefix = 'transaction:';

  /// The Note of the Account it belongs to.
  static const note = 'note';

  /// The day it counts for, `YYYY-MM-DD`: a calendar day, no instant.
  static const date = 'date';

  /// A whole number of the currency's minor units, signed, money in
  /// positive: plain integer text without a plus, a leading zero or a
  /// decimal point, at most [AccountNotes.maxAmount] either way.
  static const amount = 'amount';

  /// Who was paid or paid, one line; absent when none.
  static const payee = 'payee';

  /// Its category as typed, or [AccountKeys.transferCategory], one line;
  /// absent when none.
  static const category = 'category';

  /// A text of one line; absent when none.
  static const text = 'text';

  /// The bank's reference of the booking, one line, trimmed; absent when
  /// none (obf-1247, ADR 0080). Only an import of a statement writes it;
  /// the form neither shows nor changes it, and an edit keeps it.
  static const reference = 'reference';

  /// The further columns of the bank's statement, in their order, each as
  /// its name and its value (obf-1362, ADR 0090): a JSON array of arrays
  /// of two strings, written compactly ([AccountNotes.encodeDetails]);
  /// absent when none. Only an import writes it; the form neither shows
  /// nor changes it, and an edit keeps it.
  static const details = 'details';

  /// When it was removed; absent while it is not.
  static const trashed = 'trashed';
}

/// The currencies an Account may keep (obf-1245, ADR 0078): how many
/// decimals each has, and the currency of each region. Both tables are
/// the desktop core's too, which the fixture `accounts` checks.
abstract final class AccountCurrencies {
  /// The decimals of every code that has other than two; every other
  /// code, and none, has two.
  static const decimalsTable = <String, int>{
    'BHD': 3,
    'BIF': 0,
    'CLF': 4,
    'CLP': 0,
    'DJF': 0,
    'GNF': 0,
    'IQD': 3,
    'ISK': 0,
    'JOD': 3,
    'JPY': 0,
    'KMF': 0,
    'KRW': 0,
    'KWD': 3,
    'LYD': 3,
    'OMR': 3,
    'PYG': 0,
    'RWF': 0,
    'TND': 3,
    'UGX': 0,
    'UYI': 0,
    'UYW': 4,
    'VND': 0,
    'VUV': 0,
    'XAF': 0,
    'XOF': 0,
    'XPF': 0,
  };

  /// The currency of each region, by its ISO 3166 code (and XK for
  /// Kosovo): the one it pays in today. A region it does not hold has
  /// none.
  static const regions = <String, String>{
    'AD': 'EUR',
    'AE': 'AED',
    'AF': 'AFN',
    'AG': 'XCD',
    'AI': 'XCD',
    'AL': 'ALL',
    'AM': 'AMD',
    'AO': 'AOA',
    'AR': 'ARS',
    'AS': 'USD',
    'AT': 'EUR',
    'AU': 'AUD',
    'AW': 'AWG',
    'AX': 'EUR',
    'AZ': 'AZN',
    'BA': 'BAM',
    'BB': 'BBD',
    'BD': 'BDT',
    'BE': 'EUR',
    'BF': 'XOF',
    'BG': 'EUR',
    'BH': 'BHD',
    'BI': 'BIF',
    'BJ': 'XOF',
    'BL': 'EUR',
    'BM': 'BMD',
    'BN': 'BND',
    'BO': 'BOB',
    'BQ': 'USD',
    'BR': 'BRL',
    'BS': 'BSD',
    'BT': 'BTN',
    'BV': 'NOK',
    'BW': 'BWP',
    'BY': 'BYN',
    'BZ': 'BZD',
    'CA': 'CAD',
    'CC': 'AUD',
    'CD': 'CDF',
    'CF': 'XAF',
    'CG': 'XAF',
    'CH': 'CHF',
    'CI': 'XOF',
    'CK': 'NZD',
    'CL': 'CLP',
    'CM': 'XAF',
    'CN': 'CNY',
    'CO': 'COP',
    'CR': 'CRC',
    'CU': 'CUP',
    'CV': 'CVE',
    'CW': 'XCG',
    'CX': 'AUD',
    'CY': 'EUR',
    'CZ': 'CZK',
    'DE': 'EUR',
    'DJ': 'DJF',
    'DK': 'DKK',
    'DM': 'XCD',
    'DO': 'DOP',
    'DZ': 'DZD',
    'EC': 'USD',
    'EE': 'EUR',
    'EG': 'EGP',
    'EH': 'MAD',
    'ER': 'ERN',
    'ES': 'EUR',
    'ET': 'ETB',
    'FI': 'EUR',
    'FJ': 'FJD',
    'FK': 'FKP',
    'FM': 'USD',
    'FO': 'DKK',
    'FR': 'EUR',
    'GA': 'XAF',
    'GB': 'GBP',
    'GD': 'XCD',
    'GE': 'GEL',
    'GF': 'EUR',
    'GG': 'GBP',
    'GH': 'GHS',
    'GI': 'GIP',
    'GL': 'DKK',
    'GM': 'GMD',
    'GN': 'GNF',
    'GP': 'EUR',
    'GQ': 'XAF',
    'GR': 'EUR',
    'GS': 'GBP',
    'GT': 'GTQ',
    'GU': 'USD',
    'GW': 'XOF',
    'GY': 'GYD',
    'HK': 'HKD',
    'HM': 'AUD',
    'HN': 'HNL',
    'HR': 'EUR',
    'HT': 'HTG',
    'HU': 'HUF',
    'ID': 'IDR',
    'IE': 'EUR',
    'IL': 'ILS',
    'IM': 'GBP',
    'IN': 'INR',
    'IO': 'USD',
    'IQ': 'IQD',
    'IR': 'IRR',
    'IS': 'ISK',
    'IT': 'EUR',
    'JE': 'GBP',
    'JM': 'JMD',
    'JO': 'JOD',
    'JP': 'JPY',
    'KE': 'KES',
    'KG': 'KGS',
    'KH': 'KHR',
    'KI': 'AUD',
    'KM': 'KMF',
    'KN': 'XCD',
    'KP': 'KPW',
    'KR': 'KRW',
    'KW': 'KWD',
    'KY': 'KYD',
    'KZ': 'KZT',
    'LA': 'LAK',
    'LB': 'LBP',
    'LC': 'XCD',
    'LI': 'CHF',
    'LK': 'LKR',
    'LR': 'LRD',
    'LS': 'LSL',
    'LT': 'EUR',
    'LU': 'EUR',
    'LV': 'EUR',
    'LY': 'LYD',
    'MA': 'MAD',
    'MC': 'EUR',
    'MD': 'MDL',
    'ME': 'EUR',
    'MF': 'EUR',
    'MG': 'MGA',
    'MH': 'USD',
    'MK': 'MKD',
    'ML': 'XOF',
    'MM': 'MMK',
    'MN': 'MNT',
    'MO': 'MOP',
    'MP': 'USD',
    'MQ': 'EUR',
    'MR': 'MRU',
    'MS': 'XCD',
    'MT': 'EUR',
    'MU': 'MUR',
    'MV': 'MVR',
    'MW': 'MWK',
    'MX': 'MXN',
    'MY': 'MYR',
    'MZ': 'MZN',
    'NA': 'NAD',
    'NC': 'XPF',
    'NE': 'XOF',
    'NF': 'AUD',
    'NG': 'NGN',
    'NI': 'NIO',
    'NL': 'EUR',
    'NO': 'NOK',
    'NP': 'NPR',
    'NR': 'AUD',
    'NU': 'NZD',
    'NZ': 'NZD',
    'OM': 'OMR',
    'PA': 'PAB',
    'PE': 'PEN',
    'PF': 'XPF',
    'PG': 'PGK',
    'PH': 'PHP',
    'PK': 'PKR',
    'PL': 'PLN',
    'PM': 'EUR',
    'PN': 'NZD',
    'PR': 'USD',
    'PS': 'ILS',
    'PT': 'EUR',
    'PW': 'USD',
    'PY': 'PYG',
    'QA': 'QAR',
    'RE': 'EUR',
    'RO': 'RON',
    'RS': 'RSD',
    'RU': 'RUB',
    'RW': 'RWF',
    'SA': 'SAR',
    'SB': 'SBD',
    'SC': 'SCR',
    'SD': 'SDG',
    'SE': 'SEK',
    'SG': 'SGD',
    'SH': 'SHP',
    'SI': 'EUR',
    'SJ': 'NOK',
    'SK': 'EUR',
    'SL': 'SLE',
    'SM': 'EUR',
    'SN': 'XOF',
    'SO': 'SOS',
    'SR': 'SRD',
    'SS': 'SSP',
    'ST': 'STN',
    'SV': 'USD',
    'SX': 'XCG',
    'SY': 'SYP',
    'SZ': 'SZL',
    'TC': 'USD',
    'TD': 'XAF',
    'TF': 'EUR',
    'TG': 'XOF',
    'TH': 'THB',
    'TJ': 'TJS',
    'TK': 'NZD',
    'TL': 'USD',
    'TM': 'TMT',
    'TN': 'TND',
    'TO': 'TOP',
    'TR': 'TRY',
    'TT': 'TTD',
    'TV': 'AUD',
    'TW': 'TWD',
    'TZ': 'TZS',
    'UA': 'UAH',
    'UG': 'UGX',
    'UM': 'USD',
    'US': 'USD',
    'UY': 'UYU',
    'UZ': 'UZS',
    'VA': 'EUR',
    'VC': 'XCD',
    'VE': 'VES',
    'VG': 'USD',
    'VI': 'USD',
    'VN': 'VND',
    'VU': 'VUV',
    'WF': 'XPF',
    'WS': 'WST',
    'XK': 'EUR',
    'YE': 'YER',
    'YT': 'EUR',
    'ZA': 'ZAR',
    'ZM': 'ZMW',
    'ZW': 'ZWG',
  };

  /// Whether [code] is a currency code: three letters `A` to `Z`.
  static bool isCode(String? code) => code != null && _code.hasMatch(code);

  static final _code = RegExp(r'^[A-Z]{3}$');

  /// The code [typed] names, trimmed and in capitals; null for anything
  /// but three letters `a` to `z` or `A` to `Z`.
  static String? codeOf(String typed) {
    final code = _upper(PersonNotes.trimmed(typed));
    return isCode(code) ? code : null;
  }

  /// How many decimals the currency [code] has; two for every code the
  /// table does not hold, and for none.
  static int decimals(String? code) => decimalsTable[code] ?? 2;

  /// The currency of the region [region], an ISO 3166 code in capitals
  /// or small letters; null for a region the table does not hold.
  static String? forRegion(String region) =>
      region.length == 2 ? regions[_upper(region)] : null;

  /// [text] with `a` to `z` in capitals, the rest as it is.
  static String _upper(String text) => String.fromCharCodes([
    for (final c in text.codeUnits) c >= 0x61 && c <= 0x7A ? c - 0x20 : c,
  ]);
}

/// An Account as its Note holds it (obf-1245): its Name and Description
/// are the Note's text ([NoteKinds.name], [NoteKinds.description]).
class AccountNote {
  /// The Note that is the Account.
  final String noteId;

  /// Its ISO 4217 code; null for none, and for a value that is no code.
  final String? currency;

  const AccountNote({required this.noteId, this.currency});

  /// How many decimals its amounts show.
  int get decimals => AccountCurrencies.decimals(currency);
}

/// One Transaction of an Account (obf-1245, ADR 0078).
class AccountTransaction {
  /// Entity id, `transaction:<id>`.
  final String id;

  /// The Note of the Account, as stored.
  final String noteId;

  /// The day it counts for.
  final Day date;

  /// In the currency's minor units, money in positive.
  final int amount;
  final String? payee;

  /// Its category as stored; [AccountKeys.transferCategory] for a
  /// transfer; null for none.
  final String? category;
  final String? text;

  /// The bank's reference, as an import of a statement wrote it; null for
  /// none (obf-1247).
  final String? reference;

  /// The further columns of the bank's statement, each as its name and
  /// its value, in their order; empty for none (obf-1362).
  final List<(String, String)> details;

  /// When its `$type` was written.
  final DateTime written;

  /// Whether it was removed.
  final bool isTrashed;

  const AccountTransaction({
    required this.id,
    required this.noteId,
    required this.date,
    required this.amount,
    required this.written,
    this.payee,
    this.category,
    this.text,
    this.reference,
    this.details = const [],
    this.isTrashed = false,
  });

  /// Whether it is in the built-in category "Transfer".
  bool get isTransfer => category == AccountKeys.transferCategory;
}

/// One calendar month of an Account's Transactions (obf-1245): what came
/// in and went out, without "Transfer", and the sum of each category.
class AccountMonth {
  /// `YYYY-MM`.
  final String month;

  /// The sum of its positive amounts but transfers.
  final int income;

  /// The sum of its negative amounts but transfers: a negative number,
  /// or 0.
  final int spending;

  /// The sum of the amounts of each category, "Transfer" and none (the
  /// empty one) included, by the stored value in code-unit order, the
  /// empty one first.
  final Map<String, int> categories;

  const AccountMonth({
    required this.month,
    required this.income,
    required this.spending,
    required this.categories,
  });
}

/// The balances of several Accounts of one currency added up (obf-1245).
class AccountTotal {
  /// The ISO 4217 code; empty for the Accounts without a currency.
  final String currency;
  final int balance;

  const AccountTotal({required this.currency, required this.balance});
}

/// One calendar month of several Accounts of one currency added up
/// (obf-1283), the Finances page's "This month": what came in and went
/// out, without "Transfer", and the categories most spent on.
class AccountMonthTotal {
  /// The ISO 4217 code; empty for the Accounts without a currency.
  final String currency;

  /// The sum of their months' incomes ([AccountMonth.income]).
  final int income;

  /// The sum of their months' spendings ([AccountMonth.spending]): a
  /// negative number, or 0.
  final int spending;

  /// The [AccountNotes.mostSpentCount] categories most spent on, each with
  /// its sum over the Accounts, the most first, a tie by the stored value
  /// in code-unit order: only those whose sum is negative, neither
  /// "Transfer" nor none.
  final List<(String, int)> mostSpent;

  const AccountMonthTotal({
    required this.currency,
    required this.income,
    required this.spending,
    required this.mostSpent,
  });

  /// What is left of the month: [income] and [spending] added, held at
  /// the 64-bit limits.
  int get left => AccountNotes.addHeld(income, spending);
}

/// Making Accounts of Plain Notes and keeping their Transactions
/// (obf-1245, ADR 0078). An Account stays an Account. A Transaction is
/// judged like a Tally entry (ADR 0013): anyone with a role in the Area
/// adds one, only its author or a Manager changes or removes it.
class AccountNotes {
  final Store store;

  AccountNotes(this.store);

  /// The most an amount holds either way, in minor units: 10^15.
  static const maxAmount = 1000000000000000;

  /// Whether the Note [noteId] is an Account.
  bool isAccount(String noteId) =>
      NoteKinds(store).of(noteId) == NoteKind.account;

  /// The Account the Note [noteId] is, trashed or not; null when it is
  /// none.
  AccountNote? byNote(String noteId) {
    if (!isAccount(noteId)) return null;
    final currency = store.current(noteId, AccountKeys.currency);
    return AccountNote(
      noteId: noteId,
      currency: AccountCurrencies.isCode(currency) ? currency : null,
    );
  }

  /// Whether this Device may make the Note [noteId] an Account: a Note in
  /// the lists, of a text known here and not code, neither a Tally, a
  /// Session nor a list, Login, Person or Account already, which it may
  /// change.
  bool mayMake(String noteId) {
    final note = Notes(store).byId(noteId);
    return note != null &&
        !note.isTrashed &&
        !note.isMerged &&
        note.textEditable &&
        note.textFormat != TextFormats.code &&
        parseListKind(store.current(noteId, ChecklistKeys.kind)) == null &&
        !Tallies(store).isTally(noteId) &&
        !Sessions(store).isSessionNote(noteId) &&
        store.mayChange(noteId);
  }

  /// Makes the Plain Note [noteId] an Account in the currency [currency]
  /// ([AccountCurrencies.isCode]): the kind and the currency in one
  /// batch. Its text stays, its first line the Name. Takes it out of
  /// Unsorted, as a list does.
  void make(String noteId, String currency) {
    if (!AccountCurrencies.isCode(currency)) {
      throw ArgumentError.value(currency, 'currency', 'no currency code');
    }
    final note = Notes(store).byId(noteId);
    if (note == null || !mayMake(noteId)) {
      throw StateError('$noteId may not be made an Account here');
    }
    store.batch(() {
      store.append(
        noteId,
        ChecklistKeys.kind,
        AccountKeys.kindOf(Store.newId()),
      );
      if (store.current(noteId, AccountKeys.currency) != currency) {
        store.append(noteId, AccountKeys.currency, currency);
      }
      if (!note.spawned) {
        store.append(
          noteId,
          NoteKeys.spawned,
          store.clock().toUtc().toIso8601String(),
        );
      }
    });
  }

  /// Whether this Device may add a Transaction to the Account [noteId]:
  /// one in the lists, where it holds a role.
  bool mayAddTo(String noteId) {
    final note = Notes(store).byId(noteId);
    return note != null &&
        !note.isTrashed &&
        !note.isMerged &&
        isAccount(noteId) &&
        store.mayWriteIn(noteId);
  }

  /// Adds a Transaction to the Account [noteId]: [amount] in its minor
  /// units, money in positive, counting for [date], with a [payee], a
  /// [category] and a [text], each of one line, trimmed, none when empty.
  /// Throws an [ArgumentError] for an amount beyond [maxAmount] or a
  /// value of more than one line.
  AccountTransaction add(
    String noteId, {
    required Day date,
    required int amount,
    String? payee,
    String? category,
    String? text,
  }) {
    if (!mayAddTo(noteId)) {
      throw StateError('no Transaction may be added to $noteId here');
    }
    _checkAmount(amount);
    final values = [
      (TransactionKeys.payee, PersonNotes.oneLine(payee)),
      (TransactionKeys.category, PersonNotes.oneLine(category)),
      (TransactionKeys.text, PersonNotes.oneLine(text)),
    ];
    final id = '${TransactionKeys.prefix}${Store.newId()}';
    final now = store.clock().toUtc();
    store.batch(() {
      store.append(
        id,
        TransactionKeys.type,
        TransactionKeys.typeTransaction,
        date: now,
      );
      store.append(id, TransactionKeys.note, noteId, date: now);
      store.append(id, TransactionKeys.date, '$date', date: now);
      store.append(id, TransactionKeys.amount, '$amount', date: now);
      for (final (key, value) in values) {
        if (value != null) store.append(id, key, value, date: now);
      }
    });
    return transactionById(id) ??
        (throw StateError('$id does not read back after it was written'));
  }

  /// Whether this Device may change or remove the Transaction [id]: one
  /// not removed, by its author or a Manager of its Area.
  bool mayChangeTransaction(String id) {
    final transaction = transactionById(id);
    return transaction != null && !transaction.isTrashed && store.mayChange(id);
  }

  /// Sets the values of the Transaction [id], as [add] takes them; only
  /// those that differ are written. Its reference stays as it is.
  void editTransaction(
    String id, {
    required Day date,
    required int amount,
    String? payee,
    String? category,
    String? text,
  }) {
    _requireChangeable(id);
    _checkAmount(amount);
    final wanted = [
      (TransactionKeys.date, '$date'),
      (TransactionKeys.amount, '$amount'),
      (TransactionKeys.payee, PersonNotes.oneLine(payee)),
      (TransactionKeys.category, PersonNotes.oneLine(category)),
      (TransactionKeys.text, PersonNotes.oneLine(text)),
    ];
    final held = store.currentFields(id);
    store.batch(() {
      for (final (key, value) in wanted) {
        if (held[key] != value) store.append(id, key, value);
      }
    });
  }

  /// Removes the Transaction [id] from the Account and its sums; it can be
  /// restored.
  void trashTransaction(String id) {
    _requireChangeable(id);
    store.append(
      id,
      TransactionKeys.trashed,
      store.clock().toUtc().toIso8601String(),
    );
  }

  /// Brings the removed Transaction [id] back.
  void restoreTransaction(String id) {
    final transaction = transactionById(id);
    if (transaction == null || !transaction.isTrashed) {
      throw ArgumentError.value(id, 'id', 'not a removed Transaction');
    }
    if (!store.mayChange(id)) throw StateError('may not change $id');
    store.append(id, TransactionKeys.trashed, null);
  }

  /// The Transaction [id], removed or not; null when it is none or holds
  /// no readable date and amount.
  AccountTransaction? transactionById(String id) {
    final history = store.historiesOf([id])[id];
    return history == null ? null : _read(id, history);
  }

  /// The Transactions of the Account [noteId] not removed, newest first:
  /// by date, then by when their `$type` was written, then by id, the
  /// greater first.
  List<AccountTransaction> transactions(String noteId) => [
    for (final t in _all()[noteId] ?? const <AccountTransaction>[])
      if (!t.isTrashed) t,
  ];

  /// The balance of the Account [noteId]: the sum of all its amounts not
  /// removed, transfers included, held at the 64-bit limits.
  int balance(String noteId) =>
      sumHeld([for (final t in transactions(noteId)) t.amount]);

  /// The calendar months of the Account [noteId], newest first, of its
  /// Transactions not removed, only those of the days [from] to [until]
  /// when given, both included.
  List<AccountMonth> months(String noteId, {Day? from, Day? until}) =>
      monthsOf([
        for (final t in transactions(noteId))
          if ((from == null || !(t.date < from)) &&
              (until == null || !(t.date > until)))
            t,
      ]);

  /// The months [transactions] fall in, newest first ([months]).
  static List<AccountMonth> monthsOf(
    Iterable<AccountTransaction> transactions,
  ) {
    final byMonth = <String, List<AccountTransaction>>{};
    for (final t in transactions) {
      final month = _monthOf(t.date);
      (byMonth[month] ??= []).add(t);
    }
    final keys = byMonth.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final month in keys)
        () {
          var income = 0;
          var spending = 0;
          final sums = <String, int>{};
          for (final t in byMonth[month] ?? const <AccountTransaction>[]) {
            final category = t.category ?? '';
            sums[category] = addHeld(sums[category] ?? 0, t.amount);
            if (t.isTransfer) continue;
            if (t.amount > 0) income = addHeld(income, t.amount);
            if (t.amount < 0) spending = addHeld(spending, t.amount);
          }
          final names = sums.keys.toList()..sort();
          return AccountMonth(
            month: month,
            income: income,
            spending: spending,
            categories: {for (final name in names) name: sums[name] ?? 0},
          );
        }(),
    ];
  }

  /// The ids of the Accounts in the lists: neither in the trash nor
  /// merged, by id.
  List<String> accounts() {
    final ids = <String>[];
    for (final MapEntry(key: id, value: fields)
        in store.currentFieldsOfType(NoteKeys.typeNote).entries) {
      if (fields[NoteKeys.trashed] != null || fields[NoteKeys.merged] != null) {
        continue;
      }
      if (parseListKind(fields[ChecklistKeys.kind])?.list !=
          AccountKeys.account) {
        continue;
      }
      if (isAccount(id)) ids.add(id);
    }
    return ids..sort();
  }

  /// The balances of the Accounts [noteIds] added per currency, never
  /// converted: one sum per code, by code in code-unit order, the empty
  /// code of those without a currency first. Each Account counts once;
  /// what is no Account counts not.
  List<AccountTotal> totals(Iterable<String> noteIds) {
    final sums = <String, int>{};
    for (final id in noteIds.toSet()) {
      final account = byNote(id);
      if (account == null) continue;
      final code = account.currency ?? '';
      sums[code] = addHeld(sums[code] ?? 0, balance(id));
    }
    final codes = sums.keys.toList()..sort();
    return [
      for (final code in codes)
        AccountTotal(currency: code, balance: sums[code] ?? 0),
    ];
  }

  /// How many categories [AccountMonthTotal.mostSpent] holds.
  static const mostSpentCount = 3;

  /// The month [day] falls in of the Accounts [noteIds] added per
  /// currency, never converted (obf-1283): one total per code of the
  /// Accounts, a code without a Transaction that month with nothing in
  /// it, by code in code-unit order, the empty code of those without a
  /// currency first. Each Account counts once; what is no Account counts
  /// not.
  List<AccountMonthTotal> monthTotals(Iterable<String> noteIds, Day day) {
    final month = _monthOf(day);
    final incomes = <String, int>{};
    final spendings = <String, int>{};
    final categories = <String, Map<String, int>>{};
    for (final id in noteIds.toSet()) {
      final account = byNote(id);
      if (account == null) continue;
      final code = account.currency ?? '';
      incomes[code] ??= 0;
      spendings[code] ??= 0;
      final sums = categories[code] ??= {};
      final found = monthsOf([
        for (final t in transactions(id))
          if (_monthOf(t.date) == month) t,
      ]);
      for (final m in found) {
        incomes[code] = addHeld(incomes[code] ?? 0, m.income);
        spendings[code] = addHeld(spendings[code] ?? 0, m.spending);
        for (final MapEntry(key: category, value: sum)
            in m.categories.entries) {
          sums[category] = addHeld(sums[category] ?? 0, sum);
        }
      }
    }
    final codes = incomes.keys.toList()..sort();
    return [
      for (final code in codes)
        AccountMonthTotal(
          currency: code,
          income: incomes[code] ?? 0,
          spending: spendings[code] ?? 0,
          mostSpent: _mostSpent(categories[code] ?? const {}),
        ),
    ];
  }

  /// The categories of [sums] most spent on ([AccountMonthTotal.mostSpent]).
  static List<(String, int)> _mostSpent(Map<String, int> sums) {
    final spent = [
      for (final MapEntry(key: category, value: sum) in sums.entries)
        if (sum < 0 &&
            category.isNotEmpty &&
            category != AccountKeys.transferCategory)
          (category, sum),
    ];
    spent.sort((a, b) {
      final bySum = a.$2.compareTo(b.$2);
      return bySum != 0 ? bySum : a.$1.compareTo(b.$1);
    });
    return spent.take(mostSpentCount).toList();
  }

  /// [a] + [b], held at the largest and smallest 64-bit numbers.
  static int addHeld(int a, int b) {
    const max = 0x7fffffffffffffff;
    const min = -max - 1;
    if (b > 0 && a > max - b) return max;
    if (b < 0 && a < min - b) return min;
    return a + b;
  }

  /// The sum of [amounts], held at the 64-bit limits ([addHeld]).
  static int sumHeld(Iterable<int> amounts) =>
      amounts.fold(0, (sum, amount) => addHeld(sum, amount));

  /// The amount [minor] in the minor units of [currency] as a decimal
  /// with its decimals ([AccountCurrencies.decimals]): `-` before a
  /// negative one, [decimalSign] between the whole and the decimals, no
  /// grouping.
  static String formatAmount(
    int minor,
    String? currency, {
    String decimalSign = '.',
  }) {
    final decimals = AccountCurrencies.decimals(currency);
    final text = '$minor';
    final negative = text.startsWith('-');
    final digits = negative ? text.substring(1) : text;
    final sign = negative ? '-' : '';
    if (decimals == 0) return '$sign$digits';
    final padded = digits.padLeft(decimals + 1, '0');
    final cut = padded.length - decimals;
    return '$sign${padded.substring(0, cut)}$decimalSign'
        '${padded.substring(cut)}';
  }

  /// The amount [typed] in the minor units of [currency]: trimmed, an
  /// optional `+` or `-`, digits, and at most the currency's decimals
  /// after one `.` or `,`; null for anything else, more decimals than the
  /// currency has or more than [maxAmount] either way.
  static int? parseAmount(String typed, String? currency) {
    final decimals = AccountCurrencies.decimals(currency);
    final text = PersonNotes.trimmed(typed);
    final match = _typed.firstMatch(text);
    if (match == null) return null;
    final whole = match.group(2) ?? '';
    final part = match.group(3) ?? '';
    if (part.length > decimals) return null;
    var value = 0;
    for (final c in '$whole${part.padRight(decimals, '0')}'.codeUnits) {
      value = value * 10 + (c - 0x30);
      if (value > maxAmount) return null;
    }
    return match.group(1) == '-' ? -value : value;
  }

  static final _typed = RegExp(r'^([+-]?)([0-9]+)(?:[.,]([0-9]+))?$');

  /// The amount a stored [value] holds: `0`, or a whole number without a
  /// plus or a leading zero, at most [maxAmount] either way; null for
  /// anything else.
  static int? amountOf(String? value) {
    if (value == null || !_stored.hasMatch(value)) return null;
    final negative = value.startsWith('-');
    final digits = negative ? value.substring(1) : value;
    if (digits.length > 16) return null;
    final whole = int.parse(digits);
    if (whole > maxAmount) return null;
    return negative ? -whole : whole;
  }

  static final _stored = RegExp(r'^(?:0|-?[1-9][0-9]*)$');

  /// The details a stored [value] of [TransactionKeys.details] holds: a
  /// JSON array of arrays of two strings, each a name and its value, in
  /// their order (obf-1362, ADR 0090); empty for anything else.
  static List<(String, String)> detailsOf(String? value) {
    if (value == null) return const [];
    final Object? read;
    try {
      read = jsonDecode(value);
    } on FormatException {
      return const [];
    }
    if (read is! List) return const [];
    final details = <(String, String)>[];
    for (final pair in read) {
      if (pair case [final String name, final String value]) {
        details.add((name, value));
      } else {
        return const [];
      }
    }
    return details;
  }

  /// [details] as [TransactionKeys.details] stores them: a JSON array of
  /// `[name, value]` arrays, compactly; null for none.
  static String? encodeDetails(List<(String, String)> details) =>
      details.isEmpty
      ? null
      : jsonEncode([
          for (final (name, value) in details) [name, value],
        ]);

  /// `YYYY-MM` of [day].
  static String _monthOf(Day day) => '$day'.substring(0, 7);

  static void _checkAmount(int amount) {
    if (amount > maxAmount || amount < -maxAmount) {
      throw ArgumentError.value(amount, 'amount', 'beyond 10^15');
    }
  }

  AccountTransaction _requireChangeable(String id) {
    final transaction = transactionById(id);
    if (transaction == null || transaction.isTrashed) {
      throw ArgumentError.value(id, 'id', 'not a Transaction');
    }
    if (!store.mayChange(id)) throw StateError('may not change $id');
    return transaction;
  }

  /// Every Transaction that holds a readable date and amount, removed
  /// ones included, by the Note of its Account, newest first: read in
  /// one query, kept until the log changes. Shared by every caller, so
  /// nobody changes it.
  Map<String, List<AccountTransaction>> _all() =>
      store.workedOut((AccountNotes, #all), () {
        final all = <String, List<AccountTransaction>>{};
        final ids = store.everOfType(TransactionKeys.typeTransaction);
        for (final MapEntry(key: id, value: history)
            in store.historiesOf(ids).entries) {
          if (_read(id, history) case final t?) {
            (all[t.noteId] ??= []).add(t);
          }
        }
        for (final list in all.values) {
          list.sort(_newestFirst);
        }
        return all;
      });

  /// Newest first: by date, then by when its `$type` was written, then by
  /// id, the greater first.
  static int _newestFirst(AccountTransaction a, AccountTransaction b) {
    final byDate = b.date.compareTo(a.date);
    if (byDate != 0) return byDate;
    final byWritten = b.written.compareTo(a.written);
    if (byWritten != 0) return byWritten;
    return b.id.compareTo(a.id);
  }

  /// The Transaction [id] of its [history]; null when it is none or holds
  /// no readable date or amount.
  static AccountTransaction? _read(String id, List<Entry> history) {
    Entry? type;
    for (final e in history) {
      if (e.field != TransactionKeys.type) continue;
      if (type == null || Store.latestWins(e, type) > 0) type = e;
    }
    if (type == null || type.value != TransactionKeys.typeTransaction) {
      return null;
    }
    final fields = Store.latestFields(history);
    final noteId = fields[TransactionKeys.note];
    final date = Day.tryParse(fields[TransactionKeys.date] ?? '');
    final amount = amountOf(fields[TransactionKeys.amount]);
    if (noteId == null || date == null || amount == null) return null;
    return AccountTransaction(
      id: id,
      noteId: noteId,
      date: date,
      amount: amount,
      written: type.date.toUtc(),
      payee: fields[TransactionKeys.payee],
      category: fields[TransactionKeys.category],
      text: fields[TransactionKeys.text],
      reference: fields[TransactionKeys.reference],
      details: detailsOf(fields[TransactionKeys.details]),
      isTrashed: fields[TransactionKeys.trashed] != null,
    );
  }
}
