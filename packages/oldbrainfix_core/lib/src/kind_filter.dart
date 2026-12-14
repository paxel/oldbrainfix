import 'findings.dart';
import 'note_kinds.dart';

/// The Kind filter of a search (obf-1299): `kind:login` finds the Logins
/// alone, `kind:login bank` the Logins holding "bank". A filter is the
/// filter word of a language, a colon and the name of a Kind in one word,
/// lower case, in that language: `kind:shoppinglist` in English,
/// `art:einkaufsliste` in German. Every language's words are understood
/// whatever the app's language, English always, and are matched folded
/// as the search matches ([Findings.fold]): `Art:Zugang` is `art:zugang`.
///
/// The words live here rather than in the apps' strings because both
/// cores must read a query alike (the generator's `kind_filters.json`),
/// as [Search] reads it on the phone, the desktop and in Ask alike.
///
/// A filter is one word of the query, between blanks or at its ends; the
/// first one counts, and every other word, a filter again or one of an
/// unknown Kind such as `kind:frog`, is searched as text.
class KindFilter {
  /// The Kind it keeps, or null when the query has no filter.
  final NoteKind? kind;

  /// The query without the filter: what the text is searched for and
  /// what a find marks. The query as typed when it has no filter.
  final String words;

  const KindFilter._(this.kind, this.words);

  /// The filter words, by language: a prefix and the word of each Kind.
  static const Map<String, (String, Map<NoteKind, String>)> languages = {
    'en': _english,
    'de': (
      'art',
      {
        NoteKind.plain: 'einfachenotiz',
        NoteKind.checklist: 'checkliste',
        NoteKind.shoppingList: 'einkaufsliste',
        NoteKind.tally: 'strichliste',
        NoteKind.session: 'einheit',
        NoteKind.person: 'person',
        NoteKind.account: 'konto',
        NoteKind.login: 'zugang',
      },
    ),
  };

  /// The filter of [kind] as the app in [language] types it, such as
  /// `art:zugang`; in English for a language without words of its own.
  static String typed(NoteKind kind, String language) {
    final (prefix, words) = languages[language] ?? _english;
    return '$prefix:${words[kind]}';
  }

  /// The English words, understood in every language.
  static const (String, Map<NoteKind, String>) _english = (
    'kind',
    {
      NoteKind.plain: 'plainnote',
      NoteKind.checklist: 'checklist',
      NoteKind.shoppingList: 'shoppinglist',
      NoteKind.tally: 'tally',
      NoteKind.session: 'session',
      NoteKind.person: 'person',
      NoteKind.account: 'account',
      NoteKind.login: 'login',
    },
  );

  /// The Kind [word] names, folded, after any language's prefix.
  static NoteKind? _kindOf(String word) {
    final at = word.indexOf(':');
    if (at < 0) return null;
    final prefix = word.substring(0, at);
    final name = word.substring(at + 1);
    if (!languages.values.any((l) => l.$1 == prefix)) return null;
    for (final (_, words) in languages.values) {
      for (final MapEntry(:key, :value) in words.entries) {
        if (value == name) return key;
      }
    }
    return null;
  }

  /// [query] read: its first filter word and the rest. The words before
  /// and after the filter are joined by one space where both are there;
  /// the rest's inner spaces stay as typed.
  static KindFilter parse(String query) {
    var i = 0;
    while (i < query.length) {
      while (i < query.length && _blank(query.codeUnitAt(i))) {
        i++;
      }
      final start = i;
      while (i < query.length && !_blank(query.codeUnitAt(i))) {
        i++;
      }
      if (start == i) break;
      final kind = _kindOf(Findings.fold(query.substring(start, i)));
      if (kind == null) continue;
      final before = _trimmed(query.substring(0, start));
      final after = _trimmed(query.substring(i));
      final words = before.isEmpty || after.isEmpty
          ? '$before$after'
          : '$before $after';
      return KindFilter._(kind, words);
    }
    return KindFilter._(null, query);
  }

  /// [text] without the blanks at its ends.
  static String _trimmed(String text) {
    var start = 0;
    var end = text.length;
    while (start < end && _blank(text.codeUnitAt(start))) {
      start++;
    }
    while (end > start && _blank(text.codeUnitAt(end - 1))) {
      end--;
    }
    return text.substring(start, end);
  }

  /// Whether [unit], a UTF-16 code unit, is a blank between words: the
  /// Unicode White_Space characters, as Rust's `char::is_whitespace`.
  static bool _blank(int unit) =>
      (unit >= 0x09 && unit <= 0x0D) ||
      unit == 0x20 ||
      unit == 0x85 ||
      unit == 0xA0 ||
      unit == 0x1680 ||
      (unit >= 0x2000 && unit <= 0x200A) ||
      unit == 0x2028 ||
      unit == 0x2029 ||
      unit == 0x202F ||
      unit == 0x205F ||
      unit == 0x3000;
}
