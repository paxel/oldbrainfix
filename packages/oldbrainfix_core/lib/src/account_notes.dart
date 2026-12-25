import 'dart:convert';

import 'account_categories.dart';
import 'account_statements.dart' show AccountStatementKeys, ImportColumns;
import 'checklists.dart';
import 'entry.dart';
import 'findings.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'person_notes.dart';
import 'person_settings.dart' show PersonSettingKeys;
import 'relations.dart';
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
  /// written once, when the Note is made an Account or, for one made
  /// without, later ([AccountNotes.setCurrency], obf-1363); anything
  /// else, or none, reads as no currency.
  static const currency = 'account:currency';

  /// The IBAN of the bank account (obf-1363, ADR 0092): without white
  /// space, `a` to `z` in capitals ([AccountIbans.compact]); absent when
  /// none. One its ISO 13616 check fails is kept and only marked.
  static const iban = 'account:iban';

  /// The BIC of its bank, as [iban] is kept; absent when none.
  static const bic = 'account:bic';

  /// The name of its holder as the bank has it, one line, trimmed; absent
  /// when none.
  static const holder = 'account:holder';

  /// Whether it is the person's own (obf-1363, ADR 0092): only
  /// [notMine] marks one that is not, so an Account made before, or
  /// without the field, is Mine. Only those that are count in the
  /// Finances page's list and totals ([AccountNotes.accounts]).
  static const mine = 'account:mine';

  /// The value of [mine] of an Account that is not the person's own.
  static const notMine = 'false';

  /// The number of the payment card the Account keeps (obf-1379, ADR
  /// 0093): its digits only, 12 to 19 of them ([AccountCards.numberOf]);
  /// absent when none. A secret: shown masked, never searched or given
  /// to the AI but for its last four digits.
  static const cardNumber = 'account:card_number';

  /// The month the card expires, `YYYY-MM` ([AccountCards.expiryOf]);
  /// absent when none.
  static const cardExpiry = 'account:card_expiry';

  /// The name on the card, one line, trimmed; absent when none.
  static const cardName = 'account:card_name';

  /// The card's security code, one line, trimmed; absent when none. A
  /// secret as a Login's password is: never searched or given to the AI.
  static const cardCode = 'account:card_code';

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

/// The IBANs of Accounts (obf-1363, ADR 0092): kept without white space
/// and in capitals, shown in groups of four, checked by ISO 13616's
/// mod 97. The desktop core's `ibans` is the same, which the fixture
/// `accounts` checks.
abstract final class AccountIbans {
  /// [typed] as [AccountKeys.iban] keeps it: without white space (Rust's
  /// `char::is_whitespace`), `a` to `z` in capitals, the rest as it is.
  /// Also how a BIC is kept.
  static String compact(String typed) {
    final out = StringBuffer();
    for (final c in typed.runes) {
      if (_isSpace(c)) continue;
      out.writeCharCode(c >= 0x61 && c <= 0x7A ? c - 0x20 : c);
    }
    return out.toString();
  }

  /// [iban], [compact], in groups of four characters a space apart, the
  /// last one shorter where it comes out so: `DE89 3704 0044 0532 0130
  /// 00`.
  static String grouped(String iban) {
    final chars = compact(iban).runes.toList();
    final out = StringBuffer();
    for (var i = 0; i < chars.length; i++) {
      if (i > 0 && i % 4 == 0) out.write(' ');
      out.writeCharCode(chars[i]);
    }
    return out.toString();
  }

  /// Whether [iban], [compact], passes ISO 13616's check: 15 to 34
  /// characters, two letters `A` to `Z`, two digits, then letters and
  /// digits, which read from the fifth on with the first four after them,
  /// each letter as 10 to 35, leave 1 divided by 97.
  static bool isValid(String iban) {
    final chars = compact(iban).runes.toList();
    if (chars.length < 15 || chars.length > 34) return false;
    for (final (i, c) in chars.indexed) {
      final ok = switch (i) {
        0 || 1 => _isLetter(c),
        2 || 3 => _isDigit(c),
        _ => _isLetter(c) || _isDigit(c),
      };
      if (!ok) return false;
    }
    var rest = 0;
    for (final c in [...chars.skip(4), ...chars.take(4)]) {
      rest = _isDigit(c)
          ? (rest * 10 + c - 0x30) % 97
          : (rest * 100 + c - 0x41 + 10) % 97;
    }
    return rest == 1;
  }

  static bool _isLetter(int c) => c >= 0x41 && c <= 0x5A;

  static bool _isDigit(int c) => c >= 0x30 && c <= 0x39;
}

/// The payment cards of Accounts (obf-1379, ADR 0093): the number kept
/// as digits, shown masked or in groups of four, checked by Luhn; the
/// expiry kept as `YYYY-MM`. The desktop core's `cards` is the same,
/// which the fixture `accounts` checks.
abstract final class AccountCards {
  /// The fewest digits a card number holds.
  static const minDigits = 12;

  /// The most digits a card number holds.
  static const maxDigits = 19;

  /// The dots before the last four digits of a masked number.
  static const dots = '\u2022\u2022\u2022\u2022';

  /// The number [typed] as [AccountKeys.cardNumber] keeps it: without
  /// white space (Rust's `char::is_whitespace`) and `-`; null unless what
  /// is left is [minDigits] to [maxDigits] digits `0` to `9`.
  static String? numberOf(String typed) {
    final out = <int>[];
    for (final c in typed.runes) {
      if (_isSpace(c) || c == 0x2D) continue;
      if (!AccountIbans._isDigit(c)) return null;
      out.add(c);
    }
    if (out.length < minDigits || out.length > maxDigits) return null;
    return String.fromCharCodes(out);
  }

  /// Whether [number], as [numberOf] keeps it, passes the Luhn check:
  /// every second digit from the last one leftwards doubled, 9 taken off
  /// one over 9, all added up end in 0. False for no number.
  static bool isLuhnValid(String number) {
    final digits = numberOf(number);
    if (digits == null) return false;
    var sum = 0;
    var second = false;
    for (final c in digits.codeUnits.reversed) {
      var d = c - 0x30;
      if (second) {
        d *= 2;
        if (d > 9) d -= 9;
      }
      sum += d;
      second = !second;
    }
    return sum % 10 == 0;
  }

  /// The last four characters of [number], as [numberOf] keeps it; all
  /// of a shorter one.
  static String lastFour(String number) {
    final chars = number.runes.toList();
    final from = chars.length > 4 ? chars.length - 4 : 0;
    return String.fromCharCodes(chars.skip(from));
  }

  /// [number] as it shows until revealed: `•••• 4821`.
  static String masked(String number) => '$dots ${lastFour(number)}';

  /// [number] in groups of four characters a space apart, the last one
  /// shorter where it comes out so: `4111 1111 1111 1111`.
  static String grouped(String number) {
    final chars = number.runes.toList();
    final out = StringBuffer();
    for (var i = 0; i < chars.length; i++) {
      if (i > 0 && i % 4 == 0) out.write(' ');
      out.writeCharCode(chars[i]);
    }
    return out.toString();
  }

  /// The expiry [typed] as [AccountKeys.cardExpiry] keeps it, `YYYY-MM`:
  /// trimmed, `MM/YY` or `MM/YYYY`, the month of one or two digits and
  /// spaces allowed around the `/`, a year of two digits in 2000 to
  /// 2099, or `YYYY-MM`; digits `0` to `9` only, the month 1 to 12. Null
  /// for anything else.
  static String? expiryOf(String typed) {
    final text = PersonNotes.trimmed(typed);
    String? month;
    String? year;
    if (text.length == 7 && text.codeUnitAt(4) == 0x2D) {
      year = text.substring(0, 4);
      month = text.substring(5);
      if (!_digits(year) || !_digits(month)) return null;
    } else {
      final parts = text.split('/');
      if (parts.length != 2) return null;
      month = PersonNotes.trimmed(parts[0]);
      year = PersonNotes.trimmed(parts[1]);
      if (!_digits(month) || !_digits(year)) return null;
      if (month.length > 2) return null;
      if (year.length == 2) {
        year = '20$year';
      } else if (year.length != 4) {
        return null;
      }
    }
    final number = int.parse(month);
    if (number < 1 || number > 12) return null;
    return '$year-${number < 10 ? '0' : ''}$number';
  }

  /// [expiry] as the apps show it, `MM/YY`; as it is when [expiryOf]
  /// reads no expiry in it.
  static String shownExpiry(String expiry) {
    final kept = expiryOf(expiry);
    if (kept == null) return expiry;
    return '${kept.substring(5)}/${kept.substring(2, 4)}';
  }

  /// Whether a card of the [expiry] has expired on [today]: it is valid
  /// through the last day of its month. False for an [expiry] [expiryOf]
  /// reads none in.
  static bool isExpired(String expiry, Day today) {
    final kept = expiryOf(expiry);
    if (kept == null) return false;
    final year = int.parse(kept.substring(0, 4));
    final month = int.parse(kept.substring(5));
    return year < today.year || (year == today.year && month < today.month);
  }

  /// Whether [text] is one or more digits `0` to `9`.
  static bool _digits(String text) =>
      text.isNotEmpty && text.codeUnits.every(AccountIbans._isDigit);
}

/// The payment card an Account keeps (obf-1379, ADR 0093), each part
/// null for none. [number] and [code] are secrets: the apps show them
/// covered until tapped, and only [lastFour] goes to Search and the AI.
class AccountCard {
  /// Its digits, [AccountCards.numberOf].
  final String? number;

  /// `YYYY-MM`, [AccountCards.expiryOf].
  final String? expiry;

  /// The name on the card.
  final String? nameOnCard;

  /// The security code.
  final String? code;

  const AccountCard({this.number, this.expiry, this.nameOnCard, this.code});

  /// The last four digits of [number]; null for none.
  String? get lastFour => switch (number) {
    final n? => AccountCards.lastFour(n),
    null => null,
  };

  /// [number] as it shows until revealed, `•••• 4821`; null for none.
  String? get masked => switch (number) {
    final n? => AccountCards.masked(n),
    null => null,
  };

  /// Whether [number] passes the Luhn check; false for none. A wrong one
  /// is only marked, never refused.
  bool get luhnValid => switch (number) {
    final n? => AccountCards.isLuhnValid(n),
    null => false,
  };

  /// Whether the card has expired on [today] ([AccountCards.isExpired]);
  /// false without an [expiry].
  bool isExpired(Day today) => switch (expiry) {
    final e? => AccountCards.isExpired(e, today),
    null => false,
  };
}

/// An Account as its Note holds it (obf-1245): its Name and Description
/// are the Note's text ([NoteKinds.name], [NoteKinds.description]).
class AccountNote {
  /// The Note that is the Account.
  final String noteId;

  /// Its ISO 4217 code; null for none, and for a value that is no code.
  final String? currency;

  /// Its IBAN, [AccountIbans.compact]; null for none (obf-1363).
  final String? iban;

  /// Its bank's BIC, kept as [iban]; null for none.
  final String? bic;

  /// The name of its holder; null for none.
  final String? holder;

  /// Whether it is the person's own ([AccountKeys.mine]).
  final bool isMine;

  /// The payment card it keeps (obf-1379); null while none of its parts
  /// is there.
  final AccountCard? card;

  const AccountNote({
    required this.noteId,
    this.currency,
    this.iban,
    this.bic,
    this.holder,
    this.isMine = true,
    this.card,
  });

  /// How many decimals its amounts show.
  int get decimals => AccountCurrencies.decimals(currency);

  /// Whether its IBAN passes ISO 13616's check ([AccountIbans.isValid]);
  /// false for none. A wrong one is only marked, never refused.
  bool get ibanValid => iban != null && AccountIbans.isValid(iban ?? '');
}

/// A Person holding an Account by a Relation [RelationKinds.holds]
/// (obf-1363): the Person's Note and its name, as its card line "Held by
/// Anna Weber" names it. Its Note may be of any kind (obf-1382), such as
/// a Person that came in a Pack as a Plain Note.
class AccountHolder {
  final Note person;

  /// The first line with words of what the Person's Note shows
  /// ([Note.shownName]), trimmed; empty for none.
  final String name;

  const AccountHolder(this.person, this.name);
}

/// An Account a Person holds by a Relation [RelationKinds.holds]
/// (obf-1363): its Note and what the Account holds, its IBAN among it.
class HeldAccount {
  final Note note;
  final AccountNote account;

  const HeldAccount(this.note, this.account);
}

/// The bank details of an Account as a Pack carries them (obf-1363, ADR
/// 0092): its IBAN, BIC, holder and currency, each null for none. Never
/// whether it is Mine, its card, its Transactions or its balance: a Pack
/// is anybody's file. The desktop core's `AccountFields` is the same.
class AccountFields {
  /// Its IBAN and its bank's BIC, [AccountIbans.compact].
  final String? iban;
  final String? bic;

  /// The name of its holder, trimmed.
  final String? holder;

  /// Its ISO 4217 code ([AccountCurrencies.isCode]).
  final String? currency;

  const AccountFields({this.iban, this.bic, this.holder, this.currency});

  /// The fields of [account] a Pack carries.
  factory AccountFields.of(AccountNote account) => AccountFields(
    iban: account.iban,
    bic: account.bic,
    holder: account.holder,
    currency: account.currency,
  );

  /// The fields as a Pack holds them, keys sorted, those it lacks left
  /// out: `bic`, `currency`, `holder` and `iban` texts. With none of them
  /// it is `{}`, so the Note still arrives as an Account.
  Map<String, Object?> toJson() => {
    'bic': ?bic,
    'currency': ?currency,
    'holder': ?holder,
    'iban': ?iban,
  };

  /// The fields [json] holds; null when it is no object, or when `bic`,
  /// `currency`, `holder` or `iban` is there, not null, and no text. Each
  /// reads as an Account's field reads: the IBAN and the BIC
  /// [AccountIbans.compact], the holder trimmed, each none when empty, a
  /// currency that is no code none. An IBAN whose check fails is kept.
  /// Other keys are left for a later version.
  static AccountFields? fromJson(Object? json) {
    if (json is! Map<Object?, Object?>) return null;
    for (final key in const ['bic', 'currency', 'holder', 'iban']) {
      final value = json[key];
      if (value != null && value is! String) return null;
    }
    String? compacted(Object? value) => switch (value) {
      final String v when AccountIbans.compact(v).isNotEmpty =>
        AccountIbans.compact(v),
      _ => null,
    };
    return AccountFields(
      iban: compacted(json['iban']),
      bic: compacted(json['bic']),
      holder: switch (json['holder']) {
        final String h when PersonNotes.trimmed(h).isNotEmpty =>
          PersonNotes.trimmed(h),
        _ => null,
      },
      currency: switch (json['currency']) {
        final String c when AccountCurrencies.isCode(c) => c,
        _ => null,
      },
    );
  }

  /// Makes the new Note [noteId] an Account of these fields, as
  /// [AccountNotes.makeHeld] writes one: its kind, its currency when it
  /// has one, not Mine, then its IBAN, BIC and holder where it has them.
  /// Not spawned, as a Login a Pack brings: the Note is filed already.
  /// With [whole] (obf-1383), what a Backup or a Legacy space brings
  /// beside: Mine left unwritten where it was Mine, then its card, its
  /// Transactions and its import columns ([AccountWhole.writeTo]).
  void writeTo(Store store, String noteId, {AccountWhole? whole}) {
    store.append(noteId, ChecklistKeys.kind, AccountKeys.kindOf(Store.newId()));
    if (currency case final currency?) {
      store.append(noteId, AccountKeys.currency, currency);
    }
    if (whole?.mine != true) {
      store.append(noteId, AccountKeys.mine, AccountKeys.notMine);
    }
    for (final (field, value) in [
      (AccountKeys.iban, iban),
      (AccountKeys.bic, bic),
      (AccountKeys.holder, holder),
    ]) {
      if (value != null) store.append(noteId, field, value);
    }
    whole?.writeTo(store, noteId);
  }
}

/// What of an Account only a Backup's Notes taken back and a Legacy
/// space's Area taken over bring beside its bank details (obf-1383,
/// obf-1391, ADR 0092): whether it is Mine, its card, its Transactions,
/// the removed ones as removed, and the columns its statements are
/// imported by. It lies in a Pack read here alone: no Pack's file writes
/// or reads it, so a Pack handed to others never carries it, and no file
/// can make an Account Mine or give it a card, Transactions or import
/// columns. The desktop core's `AccountWhole` is the same.
class AccountWhole {
  /// Whether it comes back the person's own: as it was in the person's
  /// own Backup, never from another person's Legacy space.
  final bool mine;

  /// Its card, the number and the code with it, as a Login's password
  /// comes back on the same way (ADR 0064); null for none.
  final AccountCard? card;

  /// Its Transactions not removed, newest first, as
  /// [AccountNotes.transactions] lists them.
  final List<AccountTransaction> transactions;

  /// Its removed Transactions, newest first, each with the value of its
  /// [TransactionKeys.trashed] as it was stored (obf-1391): they come
  /// back removed, as they lay there.
  final List<(AccountTransaction, String)> removed;

  /// The columns its CSV statements were imported by
  /// (`AccountStatements.importColumns`, obf-1391); null for none.
  final ImportColumns? columns;

  const AccountWhole({
    this.mine = false,
    this.card,
    this.transactions = const [],
    this.removed = const [],
    this.columns,
  });

  /// Writes the card, the Transactions and the import columns of the new
  /// Account [noteId]: the card's number, expiry, name and code where it
  /// has them, in the order [AccountNotes.setCard] writes them; then each
  /// Transaction not removed as a new one of [noteId], the oldest first,
  /// its values as they were and dated when it was first written, so they
  /// list in the order they had; then the removed ones so, the oldest
  /// first, each removed last as it was (obf-1391); then the columns, as
  /// `AccountStatements.setImportColumns` writes them for [noteId].
  void writeTo(Store store, String noteId) {
    if (card case final card?) {
      for (final (field, value) in [
        (AccountKeys.cardNumber, card.number),
        (AccountKeys.cardExpiry, card.expiry),
        (AccountKeys.cardName, card.nameOnCard),
        (AccountKeys.cardCode, card.code),
      ]) {
        if (value != null) store.append(noteId, field, value);
      }
    }
    for (final t in transactions.reversed) {
      _writeTransaction(store, noteId, t, null);
    }
    for (final (t, trashed) in removed.reversed) {
      _writeTransaction(store, noteId, t, trashed);
    }
    if (columns case final columns?) {
      store.append(
        PersonSettingKeys.entity,
        AccountStatementKeys.importColumns(noteId),
        columns.encode(),
      );
    }
  }

  /// Writes [t] as a new Transaction of [noteId], its values as they were
  /// and dated when it was first written, removed with [trashed] when
  /// given.
  static void _writeTransaction(
    Store store,
    String noteId,
    AccountTransaction t,
    String? trashed,
  ) {
    final id = '${TransactionKeys.prefix}${Store.newId()}';
    final at = t.written;
    store
      ..append(
        id,
        TransactionKeys.type,
        TransactionKeys.typeTransaction,
        date: at,
      )
      ..append(id, TransactionKeys.note, noteId, date: at)
      ..append(id, TransactionKeys.date, '${t.date}', date: at)
      ..append(id, TransactionKeys.amount, '${t.amount}', date: at);
    for (final (key, value) in [
      (TransactionKeys.payee, t.payee),
      (TransactionKeys.category, t.category),
      (TransactionKeys.text, t.text),
      (TransactionKeys.reference, t.reference),
      (TransactionKeys.details, AccountNotes.encodeDetails(t.details)),
      (TransactionKeys.trashed, trashed),
    ]) {
      if (value != null) store.append(id, key, value, date: at);
    }
  }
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
    return _accountOf(noteId, store.currentFields(noteId));
  }

  /// The Account [noteId] as its current [fields] hold it.
  static AccountNote _accountOf(String noteId, Map<String, String?> fields) {
    final currency = fields[AccountKeys.currency];
    String? compacted(String key) => switch (fields[key]) {
      final value? when AccountIbans.compact(value).isNotEmpty =>
        AccountIbans.compact(value),
      _ => null,
    };
    String? trimmed(String key) => switch (fields[key]) {
      final value? when PersonNotes.trimmed(value).isNotEmpty =>
        PersonNotes.trimmed(value),
      _ => null,
    };
    final card = AccountCard(
      number: AccountCards.numberOf(fields[AccountKeys.cardNumber] ?? ''),
      expiry: AccountCards.expiryOf(fields[AccountKeys.cardExpiry] ?? ''),
      nameOnCard: trimmed(AccountKeys.cardName),
      code: trimmed(AccountKeys.cardCode),
    );
    return AccountNote(
      noteId: noteId,
      currency: AccountCurrencies.isCode(currency) ? currency : null,
      iban: compacted(AccountKeys.iban),
      bic: compacted(AccountKeys.bic),
      holder: switch (fields[AccountKeys.holder]) {
        final holder? when PersonNotes.trimmed(holder).isNotEmpty =>
          PersonNotes.trimmed(holder),
        _ => null,
      },
      isMine: fields[AccountKeys.mine] != AccountKeys.notMine,
      card:
          card.number == null &&
              card.expiry == null &&
              card.nameOnCard == null &&
              card.code == null
          ? null
          : card,
    );
  }

  /// Whether the Account [noteId] is the person's own ([AccountKeys.mine],
  /// obf-1363): true for one without the field, as every Account made
  /// before it.
  bool isMine(String noteId) =>
      store.current(noteId, AccountKeys.mine) != AccountKeys.notMine;

  /// What search reads of an Account beside its text (obf-1363, ADR
  /// 0092): its IBAN compact and in groups of four, so a search typed
  /// either way finds it ([AccountIbans]), and the last four digits of
  /// its card's number, never the whole number nor its security code
  /// (obf-1379, ADR 0093); empty for any other Note, of the current
  /// [fields] of a Note.
  static List<String> searchTextsOf(Map<String, String?> fields) {
    if (parseListKind(fields[ChecklistKeys.kind])?.list !=
        AccountKeys.account) {
      return const [];
    }
    final texts = <String>[];
    final iban = AccountIbans.compact(fields[AccountKeys.iban] ?? '');
    if (iban.isNotEmpty) {
      final grouped = AccountIbans.grouped(iban);
      texts.addAll(grouped == iban ? [iban] : [iban, grouped]);
    }
    final number = AccountCards.numberOf(fields[AccountKeys.cardNumber] ?? '');
    if (number != null) texts.add(AccountCards.lastFour(number));
    return texts;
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
  void make(String noteId, String currency) =>
      _make(noteId, currency, mine: true);

  /// Makes the Plain Note [noteId] an Account, the kind, the currency
  /// when given and, for one not [mine], [AccountKeys.mine] in one batch,
  /// as [make] does.
  void _make(String noteId, String? currency, {required bool mine}) {
    if (currency != null && !AccountCurrencies.isCode(currency)) {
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
      if (currency != null &&
          store.current(noteId, AccountKeys.currency) != currency) {
        store.append(noteId, AccountKeys.currency, currency);
      }
      if (!mine &&
          store.current(noteId, AccountKeys.mine) != AccountKeys.notMine) {
        store.append(noteId, AccountKeys.mine, AccountKeys.notMine);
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

  /// Makes the Plain Note [noteId] an Account the Person [personId] holds
  /// (obf-1363, ADR 0092): not the person's own ([AccountKeys.mine]), in
  /// the currency [currency] when given, else in none until
  /// [setCurrency] gives it one, with the IBAN, BIC and holder given
  /// ([setDetails]), and the Person given a Relation
  /// [RelationKinds.holds] to it, all in one batch. Throws an
  /// [ArgumentError] for a currency that is no code or a holder of more
  /// than one line, and a [StateError] where [mayMake] says no for the
  /// Note or [mayHold] for the Person.
  void makeHeld(
    String noteId,
    String personId, {
    String? currency,
    String? iban,
    String? bic,
    String? holder,
  }) {
    if (currency != null && !AccountCurrencies.isCode(currency)) {
      throw ArgumentError.value(currency, 'currency', 'no currency code');
    }
    final values = _details(iban: iban, bic: bic, holder: holder);
    if (!mayMake(noteId)) {
      throw StateError('$noteId may not be made an Account here');
    }
    if (!mayHold(personId, noteId)) {
      throw StateError('$personId may not hold $noteId');
    }
    store.batch(() {
      _make(noteId, currency, mine: false);
      _writeDetails(noteId, values);
      Relations(store).relate(personId, noteId, RelationKinds.holds);
    });
  }

  /// Whether the Person [personId] may be given a Relation
  /// [RelationKinds.holds] to the Note [noteId] (obf-1363): a Person in
  /// the lists that does not hold it yet, where [Relations.mayRelate]
  /// says yes.
  bool mayHold(String personId, String noteId) {
    final person = Notes(store).byId(personId);
    return person != null &&
        !person.isTrashed &&
        !person.isMerged &&
        NoteKinds(store).of(personId) == NoteKind.person &&
        Relations(store).mayRelate(personId, noteId) &&
        !Relations(store)
            .heldBy(personId)
            .any((r) => r.target == noteId && r.kind == RelationKinds.holds);
  }

  /// Whether this Device may add a bank account to the Person [personId]
  /// with [addBankAccount] (obf-1363): a Person in the lists it may change, as
  /// it holds the Relation, with room for one more, in a place this
  /// Device may write in.
  bool mayAddBankAccount(String personId) {
    final person = Notes(store).byId(personId);
    if (person == null || person.isTrashed || person.isMerged) return false;
    final place = person.place;
    return NoteKinds(store).of(personId) == NoteKind.person &&
        store.mayChange(personId) &&
        Relations(store).heldBy(personId).length < RelationKeys.maxPerNote &&
        (place == null || store.mayWriteIn(place));
  }

  /// "Add bank account…" of a Person (obf-1363, ADR 0092): a new Note
  /// where the Person is, its text [name] or, when that is blank, the
  /// first of the IBAN in groups of four, the BIC and the holder given,
  /// made an Account the Person holds without a currency ([makeHeld]);
  /// returns its id. Throws an [ArgumentError] where all four are blank
  /// or the holder is of more than one line, and a [StateError] where
  /// [mayAddBankAccount] says no.
  String addBankAccount(
    String personId, {
    String name = '',
    String? iban,
    String? bic,
    String? holder,
  }) {
    final values = _details(iban: iban, bic: bic, holder: holder);
    final text = [
      PersonNotes.trimmed(name),
      AccountIbans.grouped(values[0].$2 ?? ''),
      values[1].$2 ?? '',
      values[2].$2 ?? '',
    ].firstWhere((t) => t.isNotEmpty, orElse: () => '');
    if (text.isEmpty) {
      throw ArgumentError.value(name, 'name', 'nothing to make an Account of');
    }
    final person = Notes(store).byId(personId);
    if (person == null || !mayAddBankAccount(personId)) {
      throw StateError('no bank account may be added to $personId here');
    }
    return store.batch(() {
      final id = Notes(store).capture(text, place: person.place).id;
      makeHeld(id, personId, iban: iban, bic: bic, holder: holder);
      return id;
    });
  }

  /// Whether this Device may change the IBAN, BIC, holder and Mine of the
  /// Account [noteId] (obf-1363): one in the lists it may change.
  bool mayChangeDetails(String noteId) {
    final note = Notes(store).byId(noteId);
    return note != null &&
        !note.isTrashed &&
        !note.isMerged &&
        isAccount(noteId) &&
        store.mayChange(noteId);
  }

  /// Sets the IBAN, the BIC and the holder of the Account [noteId]
  /// (obf-1363, ADR 0092): the IBAN and the BIC [AccountIbans.compact],
  /// the holder trimmed, each none when empty; only those that differ are
  /// written. An IBAN whose check fails is kept. Throws an
  /// [ArgumentError] for a holder of more than one line and a
  /// [StateError] where [mayChangeDetails] says no.
  void setDetails(
    String noteId, {
    required String? iban,
    required String? bic,
    required String? holder,
  }) {
    final values = _details(iban: iban, bic: bic, holder: holder);
    if (!mayChangeDetails(noteId)) throw StateError('may not change $noteId');
    store.batch(() => _writeDetails(noteId, values));
  }

  /// Marks the Account [noteId] the person's own or not ([AccountKeys.mine],
  /// obf-1363): Mine writes the field to null, not Mine
  /// [AccountKeys.notMine]; nothing where it is so already. Throws a
  /// [StateError] where [mayChangeDetails] says no.
  void setMine(String noteId, bool mine) {
    if (!mayChangeDetails(noteId)) throw StateError('may not change $noteId');
    if (isMine(noteId) == mine) return;
    store.append(noteId, AccountKeys.mine, mine ? null : AccountKeys.notMine);
  }

  /// Whether this Device may give the Account [noteId], which has no
  /// currency, the currency [currency], or any when none is given
  /// (obf-1363, ADR 0092): as [mayChangeDetails], and, while it holds a
  /// Transaction, removed ones included, only a currency of two decimals,
  /// in whose minor units they were read so far.
  bool maySetCurrency(String noteId, {String? currency}) {
    if (!mayChangeDetails(noteId) || byNote(noteId)?.currency != null) {
      return false;
    }
    if (currency == null) return true;
    return AccountCurrencies.isCode(currency) &&
        ((_all()[noteId] ?? const []).isEmpty ||
            AccountCurrencies.decimals(currency) == 2);
  }

  /// Gives the Account [noteId], which has none, the currency [currency]
  /// once (obf-1363, ADR 0092), as [make] would have. Throws an
  /// [ArgumentError] for one that is no code and a [StateError] where
  /// [maySetCurrency] says no.
  void setCurrency(String noteId, String currency) {
    if (!AccountCurrencies.isCode(currency)) {
      throw ArgumentError.value(currency, 'currency', 'no currency code');
    }
    if (!maySetCurrency(noteId, currency: currency)) {
      throw StateError('$noteId may not be given the currency $currency');
    }
    store.append(noteId, AccountKeys.currency, currency);
  }

  /// Whether this Device may change the payment card of the Account
  /// [noteId] (obf-1379, ADR 0093): as [mayChangeDetails], its author or
  /// a Manager of its Area, as a Login's password (ADR 0064).
  bool mayChangeCard(String noteId) => mayChangeDetails(noteId);

  /// Sets the payment card of the Account [noteId] (obf-1379, ADR 0093):
  /// the [number] as [AccountCards.numberOf] keeps it, the [expiry] as
  /// [AccountCards.expiryOf] does, the [nameOnCard] and the [code]
  /// trimmed, each none when null or blank; only those that differ are
  /// written. A number whose Luhn check fails is kept. Throws an
  /// [ArgumentError] for a number or an expiry that is none such, and a
  /// name or a code of more than one line, and a [StateError] where
  /// [mayChangeCard] says no.
  void setCard(
    String noteId, {
    required String? number,
    required String? expiry,
    required String? nameOnCard,
    required String? code,
  }) {
    final values = _card(
      number: number,
      expiry: expiry,
      nameOnCard: nameOnCard,
      code: code,
    );
    if (!mayChangeCard(noteId)) throw StateError('may not change $noteId');
    store.batch(() => _writeDetails(noteId, values));
  }

  /// "Add card…" in Finances (obf-1379, ADR 0093): a new Note in Unsorted,
  /// its text [name] trimmed or, when that is blank, the number masked
  /// ([AccountCards.masked]), never the whole of it, else the name on
  /// the card, made the person's own Account in [currency] ([make]) with
  /// the card given ([setCard]), all in one batch; returns its id. Throws
  /// an [ArgumentError] for a currency that is no code, a card [setCard]
  /// refuses, and where nothing names it.
  String addCard(
    String name,
    String currency, {
    String? number,
    String? expiry,
    String? nameOnCard,
    String? code,
  }) {
    if (!AccountCurrencies.isCode(currency)) {
      throw ArgumentError.value(currency, 'currency', 'no currency code');
    }
    final values = _card(
      number: number,
      expiry: expiry,
      nameOnCard: nameOnCard,
      code: code,
    );
    final text = [
      PersonNotes.trimmed(name),
      switch (values[0].$2) {
        final n? => AccountCards.masked(n),
        null => '',
      },
      values[2].$2 ?? '',
    ].firstWhere((t) => t.isNotEmpty, orElse: () => '');
    if (text.isEmpty) {
      throw ArgumentError.value(name, 'name', 'nothing to name the card by');
    }
    return store.batch(() {
      final id = Notes(store).capture(text).id;
      _make(id, currency, mine: true);
      _writeDetails(id, values);
      return id;
    });
  }

  /// The number, the expiry, the name on the card and the code as
  /// [setCard] writes them, by their keys; throws an [ArgumentError] for
  /// what it refuses.
  static List<(String, String?)> _card({
    String? number,
    String? expiry,
    String? nameOnCard,
    String? code,
  }) {
    String? blankless(String? value) => switch (value) {
      final v? when PersonNotes.trimmed(v).isNotEmpty => v,
      _ => null,
    };
    String? kept(String? typed, String? Function(String) read, String what) =>
        switch (blankless(typed)) {
          null => null,
          // The value typed is left out of the refusal: it may be a
          // secret.
          final v => read(v) ?? (throw ArgumentError('no $what')),
        };
    return [
      (
        AccountKeys.cardNumber,
        kept(number, AccountCards.numberOf, 'card number'),
      ),
      (AccountKeys.cardExpiry, kept(expiry, AccountCards.expiryOf, 'expiry')),
      (AccountKeys.cardName, PersonNotes.oneLine(nameOnCard)),
      (AccountKeys.cardCode, PersonNotes.oneLine(code)),
    ];
  }

  /// The IBAN, the BIC and the holder as [setDetails] writes them, by
  /// their keys; throws an [ArgumentError] for a holder of more than one
  /// line.
  static List<(String, String?)> _details({
    String? iban,
    String? bic,
    String? holder,
  }) {
    String? compacted(String? value) => switch (value) {
      final v? when AccountIbans.compact(v).isNotEmpty => AccountIbans.compact(
        v,
      ),
      _ => null,
    };
    return [
      (AccountKeys.iban, compacted(iban)),
      (AccountKeys.bic, compacted(bic)),
      (AccountKeys.holder, PersonNotes.oneLine(holder)),
    ];
  }

  /// Writes [values] of [_details] to the Account [noteId], those that
  /// differ.
  void _writeDetails(String noteId, List<(String, String?)> values) {
    final held = store.currentFields(noteId);
    for (final (key, value) in values) {
      if (held[key] != value) store.append(noteId, key, value);
    }
  }

  /// The Notes holding the Account [noteId] by a Relation
  /// [RelationKinds.holds] as [Relations.of] shows them (obf-1363): only
  /// those in the lists this reader sees, none of [closed], each once, in
  /// the order it shows them. A Person mostly, but whatever its kind
  /// (obf-1382): a Person that came in a Pack is a Plain Note there, and
  /// still names who holds the Account.
  List<AccountHolder> holdersOf(
    String noteId, {
    Set<String> closed = const {},
  }) {
    final seen = <String>{};
    return [
      for (final r in Relations(store).of(noteId, closed: closed))
        if (!r.outgoing &&
            r.relation.kind == RelationKinds.holds &&
            seen.add(r.other.id))
          AccountHolder(r.other, holderName(r.other)),
    ];
  }

  /// The Accounts the Person [personId] holds by a Relation
  /// [RelationKinds.holds] as [Relations.of] shows them (obf-1363): only
  /// those in the lists this reader sees, none of [closed], each once, in
  /// the order it shows them, Mine or not.
  List<HeldAccount> accountsHeldBy(
    String personId, {
    Set<String> closed = const {},
  }) {
    final seen = <String>{};
    return [
      for (final r in Relations(store).of(personId, closed: closed))
        if (r.outgoing &&
            r.relation.kind == RelationKinds.holds &&
            seen.add(r.other.id))
          if (byNote(r.other.id) case final account?)
            HeldAccount(r.other, account),
    ];
  }

  /// The name a holder goes by ([AccountHolder.name]): the first line
  /// with words of what [person] shows ([Note.shownName]), trimmed; empty
  /// for none.
  static String holderName(Note person) {
    for (final line in splitLines(person.shownName)) {
      final trimmed = PersonNotes.trimmed(line);
      if (trimmed.isNotEmpty) return trimmed;
    }
    return '';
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

  /// The removed Transactions of the Account [noteId], newest first, as
  /// [transactions] lists those not removed (obf-1391).
  List<AccountTransaction> removedTransactions(String noteId) => [
    for (final t in _all()[noteId] ?? const <AccountTransaction>[])
      if (t.isTrashed) t,
  ];

  /// The Transactions of the Account [noteId] not removed that hold every
  /// word of [query], in the order of [transactions] (obf-1362, ADR 0090):
  /// what the search of an Account's list of Transactions finds. The
  /// query is cut into words at its white space and each word folded as
  /// search folds it ([Findings.fold]); each may be found in another of
  /// the Transaction's texts: what search reads of it
  /// ([searchTextsOfTransaction], the values of its bank details while
  /// [bankDetails]), its category by the name shown
  /// ([AccountCategories.nameOf] with [shown]) and its amount as written
  /// with either decimal sign, so "42.50" and "42,50" both find -42.50
  /// ([formatAmount]). A blank query gives them all; one whose words fold
  /// to nothing, such as an accent alone, none.
  List<AccountTransaction> transactionsMatching(
    String noteId,
    String query, {
    Map<String, String> shown = const {},
    bool bankDetails = true,
  }) {
    final all = transactions(noteId);
    final typed = _words(query);
    if (typed.isEmpty) return all;
    final words = [
      for (final word in typed)
        if (Findings.fold(word) case final folded when folded.isNotEmpty)
          folded,
    ];
    if (words.isEmpty) return const [];
    final categories = AccountCategories(store);
    final currency = byNote(noteId)?.currency;
    return [
      for (final t in all)
        if (_holdsAll(words, [
          ...searchTextsOfTransaction(
            payee: t.payee,
            text: t.text,
            reference: t.reference,
            details: t.details,
            bankDetails: bankDetails,
          ),
          if (t.category case final category? when category.isNotEmpty)
            categories.nameOf(category, shown: shown),
          formatAmount(t.amount, currency),
          formatAmount(t.amount, currency, decimalSign: ','),
        ]))
          t,
    ];
  }

  /// Whether each of [words], folded, is found in one of [texts] folded.
  static bool _holdsAll(List<String> words, List<String> texts) {
    final folded = [for (final text in texts) Findings.fold(text)];
    return words.every((w) => folded.any((text) => text.contains(w)));
  }

  /// The words of [text]: its runs between white space as Rust's
  /// `char::is_whitespace` takes it ([_isSpace]), none empty.
  static List<String> _words(String text) {
    final words = <String>[];
    final word = StringBuffer();
    for (final c in text.runes) {
      if (!_isSpace(c)) {
        word.writeCharCode(c);
      } else if (word.isNotEmpty) {
        words.add('$word');
        word.clear();
      }
    }
    if (word.isNotEmpty) words.add('$word');
    return words;
  }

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

  /// The ids of the person's own Accounts in the lists, those Mine
  /// ([AccountKeys.mine], obf-1363): neither in the trash nor merged, by
  /// id. What the Finances page lists and adds up, and Home counts.
  List<String> accounts() => _listed(mineOnly: true);

  /// The ids of every Account in the lists, Mine or not (obf-1363):
  /// neither in the trash nor merged, by id.
  List<String> allAccounts() => _listed(mineOnly: false);

  List<String> _listed({required bool mineOnly}) {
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
      if (mineOnly && fields[AccountKeys.mine] == AccountKeys.notMine) {
        continue;
      }
      if (isAccount(id)) ids.add(id);
    }
    return ids..sort();
  }

  /// The balances of the Accounts [noteIds] added per currency, never
  /// converted: one sum per code, by code in code-unit order, the empty
  /// code of those without a currency first. Each Account counts once;
  /// what is no Account, or not the person's own (obf-1363), counts not.
  List<AccountTotal> totals(Iterable<String> noteIds) {
    final sums = <String, int>{};
    for (final id in noteIds.toSet()) {
      final account = byNote(id);
      if (account == null || !account.isMine) continue;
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
  /// currency first. Each Account counts once; what is no Account, or
  /// not the person's own (obf-1363), counts not.
  List<AccountMonthTotal> monthTotals(Iterable<String> noteIds, Day day) {
    final month = _monthOf(day);
    final incomes = <String, int>{};
    final spendings = <String, int>{};
    final categories = <String, Map<String, int>>{};
    for (final id in noteIds.toSet()) {
      final account = byNote(id);
      if (account == null || !account.isMine) continue;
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

  /// What search reads of a Transaction (obf-1362, ADR 0090), as `Search`
  /// finds its Account by it and [transactionsMatching] finds it: its
  /// [payee], its [text] and its [reference], and the values of its bank
  /// [details] while [bankDetails], never their names. The AI's searches
  /// leave the details out while the person does not let it read them
  /// (`AccountStatements.aiReadsDetails`).
  static List<String> searchTextsOfTransaction({
    String? payee,
    String? text,
    String? reference,
    List<(String, String)> details = const [],
    required bool bankDetails,
  }) => [
    ?payee,
    ?text,
    // The AI is never handed the reference, so it searches it only with
    // the details.
    if (bankDetails) ?reference,
    if (bankDetails)
      for (final (_, value) in details) value,
  ];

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

/// Whether [c] is a space of Unicode's White_Space property, as Rust's
/// `char::is_whitespace` takes it.
bool _isSpace(int c) =>
    (c >= 0x09 && c <= 0x0D) ||
    c == 0x20 ||
    c == 0x85 ||
    c == 0xA0 ||
    c == 0x1680 ||
    (c >= 0x2000 && c <= 0x200A) ||
    c == 0x2028 ||
    c == 0x2029 ||
    c == 0x202F ||
    c == 0x205F ||
    c == 0x3000;
