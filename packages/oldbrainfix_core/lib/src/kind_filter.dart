import 'findings.dart';
import 'note_kinds.dart';
import 'notes.dart';
import 'places.dart';
import 'store.dart';
import 'tag_tree.dart';

/// What a search filter looks at (obf-1360): the Note's Kind, its Area,
/// its Topic or its tags.
enum FilterField { kind, area, topic, tag }

/// The filter words of one language: the word of each [FilterField] and
/// of each Kind.
typedef FilterLanguage = ({
  Map<FilterField, String> fields,
  Map<NoteKind, String> kinds,
});

/// One filter of a search: `+area:Car,Work` keeps the Notes in an Area
/// named Car or Work, `-area:Car,Work` those in neither.
class SearchFilter {
  final FilterField field;

  /// Whether it keeps the Notes it names (`+`) or leaves them out (`-`).
  final bool include;

  /// Its values as typed, without their quotes, in their order.
  final List<String> values;

  /// The Kinds a Kind filter names, in the order of [values]; none for
  /// any other filter.
  final List<NoteKind> kinds;

  const SearchFilter(this.field, this.include, this.values, this.kinds);
}

/// The names a search's filters may name, folded ([Findings.fold]): the
/// Areas and Topics by id, each by its stored name and the name the app
/// shows for it where that differs (a Starter Set place in the app's
/// language), and every tag of the Notes and each level above it, without
/// its `#`, such as `life` and `life/health` of `#Life/Health`.
class FilterNames {
  final Map<String, Set<String>> areas;
  final Map<String, Set<String>> topics;

  /// The Area of each Topic, by the Topic's id.
  final Map<String, String> areaOfTopic;
  final Set<String> tags;

  const FilterNames({
    this.areas = const {},
    this.topics = const {},
    this.areaOfTopic = const {},
    this.tags = const {},
  });

  /// The names of [store] as its reader sees them: as the AI does inside
  /// [Store.forAi], so a hidden Area is named by nothing. [shown] holds
  /// the names the app shows by id where they are not the stored ones.
  factory FilterNames.of(Store store, {Map<String, String> shown = const {}}) {
    Set<String> named(String id, String name) => {
      Findings.fold(SearchFilters._trimmed(name)),
      if (shown[id] case final other?)
        Findings.fold(SearchFilters._trimmed(other)),
    };
    final places = Places(store);
    final areas = <String, Set<String>>{};
    final topics = <String, Set<String>>{};
    final areaOfTopic = <String, String>{};
    for (final area in places.areas()) {
      areas[area.id] = named(area.id, area.name);
      for (final topic in places.topics(area.id)) {
        topics[topic.id] = named(topic.id, topic.name);
        areaOfTopic[topic.id] = area.id;
      }
    }
    final tags = <String>{};
    void walk(List<TagNode> level) {
      for (final node in level) {
        tags.add(Findings.fold(node.tag.substring(1)));
        walk(node.children);
      }
    }

    walk(TagTree(store).tree());
    return FilterNames(
      areas: areas,
      topics: topics,
      areaOfTopic: areaOfTopic,
      tags: tags,
    );
  }

  /// Whether [folded], a value folded, names something of [field].
  bool names(FilterField field, String folded) => switch (field) {
    FilterField.kind => SearchFilters._kindOf(folded) != null,
    FilterField.area => areas.values.any((n) => n.contains(folded)),
    FilterField.topic => topics.values.any((n) => n.contains(folded)),
    FilterField.tag => tags.contains(folded),
  };

  /// The Area [place], a Note's place, lies in: itself or its Topic's.
  String? areaOf(String? place) => place == null
      ? null
      : areaOfTopic[place] ?? (areas[place] == null ? null : place);
}

/// The filters of a search (obf-1299, obf-1360): `+kind:login` finds the
/// Logins alone, `+kind:login bank` the Logins holding "bank",
/// `-area:Car,Work -topic:People` the Notes neither in an Area Car or
/// Work nor in a Topic People.
///
/// A filter is one word of the query, between blanks or at its ends: `+`
/// to keep or `-` to leave out, the filter word of a language, a colon
/// and its values, separated by commas, any of which counts. A value with
/// a blank or a comma is quoted, `+area:"Old car",Work`; a quote is `"`,
/// and on a phone's keyboard also “ or „ before and ” or “ after. The
/// filter words are `kind:`, `area:`, `topic:` and `tag:`, in German
/// `art:`, `bereich:`, `thema:` and `wort:`; a Kind is named in one word,
/// lower case, in that language: `+kind:shoppinglist`,
/// `+art:einkaufsliste`. Every language's words are understood whatever
/// the app's language, English always, and are matched folded as the
/// search matches ([Findings.fold]): `+Art:Zugang` is `+art:zugang`. An
/// Area and a Topic are named by their names, a Topic in any Area, a tag
/// with or without its `#`; a tag keeps the Notes with it or a tag below
/// it, `+tag:life` those with `#life/health` too.
///
/// The words live here rather than in the apps' strings because both
/// cores must read a query alike (the generator's `kind_filters.json`),
/// as [Search] reads it on the phone, the desktop and in Ask alike.
///
/// Every other word is searched as text: one without `+` or `-`, such as
/// `kind:login`, an unknown filter word, a value that names nothing, an
/// empty value or an unclosed quote, and a filter that came before with
/// the same sign, whichever language: the first counts.
class SearchFilters {
  /// The filters of the query, in its order; each field once per sign.
  final List<SearchFilter> filters;

  /// The query without the filters: what the text is searched for and
  /// what a find marks. The query as typed when it has no filter.
  final String words;

  const SearchFilters._(this.filters, this.words);

  /// The filter words, by language.
  static const Map<String, FilterLanguage> languages = {
    'en': _english,
    'de': (
      fields: {
        FilterField.kind: 'art',
        FilterField.area: 'bereich',
        FilterField.topic: 'thema',
        FilterField.tag: 'wort',
      },
      kinds: {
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

  /// The filter keeping [kind] as the app in [language] types it, such
  /// as `+art:zugang`; in English for a language without words of its
  /// own.
  static String typed(NoteKind kind, String language) {
    final words = languages[language] ?? _english;
    return '+${words.fields[FilterField.kind]}:${words.kinds[kind]}';
  }

  /// The English words, understood in every language.
  static const FilterLanguage _english = (
    fields: {
      FilterField.kind: 'kind',
      FilterField.area: 'area',
      FilterField.topic: 'topic',
      FilterField.tag: 'tag',
    },
    kinds: {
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

  /// Whether [query] may hold a filter: a word starting with `+` or `-`
  /// with a colon in it. A search reads the names only then.
  static bool mayFilter(String query) {
    var i = 0;
    while (i < query.length) {
      while (i < query.length && _blank(query.codeUnitAt(i))) {
        i++;
      }
      final start = i;
      var colon = false;
      while (i < query.length && !_blank(query.codeUnitAt(i))) {
        colon = colon || query.codeUnitAt(i) == _colon;
        i++;
      }
      if (start == i) break;
      final sign = query.codeUnitAt(start);
      if ((sign == _plus || sign == _minus) && colon) return true;
    }
    return false;
  }

  /// The field the filter word [folded] names in any language.
  static FilterField? _fieldOf(String folded) {
    for (final language in languages.values) {
      for (final MapEntry(:key, :value) in language.fields.entries) {
        if (value == folded) return key;
      }
    }
    return null;
  }

  /// The Kind [folded] names in any language.
  static NoteKind? _kindOf(String folded) {
    for (final language in languages.values) {
      for (final MapEntry(:key, :value) in language.kinds.entries) {
        if (value == folded) return key;
      }
    }
    return null;
  }

  /// [value] of [field] folded as it is matched: a tag without its `#`.
  static String folded(FilterField field, String value) {
    final bare = field == FilterField.tag && value.startsWith('#')
        ? value.substring(1)
        : value;
    return Findings.fold(_trimmed(bare));
  }

  /// [query] read with the [names] its values may name: its filters and
  /// the rest. The words between the filters are joined by one space
  /// where there are some on both sides; inside them the spaces stay as
  /// typed.
  static SearchFilters parse(
    String query, [
    FilterNames names = const FilterNames(),
  ]) {
    final filters = <SearchFilter>[];
    final pieces = <String>[];
    var from = 0;
    var i = 0;
    while (i < query.length) {
      while (i < query.length && _blank(query.codeUnitAt(i))) {
        i++;
      }
      if (i == query.length) break;
      final start = i;
      final read = _filterAt(query, start);
      if (read == null) {
        while (i < query.length && !_blank(query.codeUnitAt(i))) {
          i++;
        }
        continue;
      }
      final (:filter, :end) = read;
      i = end;
      final known = filter.values.every(
        (v) => names.names(filter.field, folded(filter.field, v)),
      );
      final again = filters.any(
        (f) => f.field == filter.field && f.include == filter.include,
      );
      if (!known || again) continue;
      filters.add(filter);
      pieces.add(_trimmed(query.substring(from, start)));
      from = end;
    }
    if (filters.isEmpty) return SearchFilters._(const [], query);
    pieces.add(_trimmed(query.substring(from)));
    return SearchFilters._(
      filters,
      pieces.where((p) => p.isNotEmpty).join(' '),
    );
  }

  /// The filter written at [start] of [query], a word's start, and where
  /// it ends; null when the word there is no filter.
  static ({SearchFilter filter, int end})? _filterAt(String query, int start) {
    final sign = query.codeUnitAt(start);
    if (sign != _plus && sign != _minus) return null;
    var i = start + 1;
    while (i < query.length &&
        query.codeUnitAt(i) != _colon &&
        !_blank(query.codeUnitAt(i))) {
      i++;
    }
    if (i == query.length || query.codeUnitAt(i) != _colon) return null;
    final field = _fieldOf(Findings.fold(query.substring(start + 1, i)));
    if (field == null) return null;
    i++;
    final values = <String>[];
    while (true) {
      if (i == query.length) return null;
      final c = query.codeUnitAt(i);
      if (_opening.contains(c)) {
        var close = i + 1;
        while (close < query.length &&
            !_closing.contains(query.codeUnitAt(close))) {
          close++;
        }
        if (close == query.length || close == i + 1) return null;
        values.add(query.substring(i + 1, close));
        i = close + 1;
      } else {
        final at = i;
        while (i < query.length &&
            query.codeUnitAt(i) != _comma &&
            !_blank(query.codeUnitAt(i))) {
          i++;
        }
        if (i == at) return null;
        values.add(query.substring(at, i));
      }
      if (i == query.length || _blank(query.codeUnitAt(i))) break;
      if (query.codeUnitAt(i) != _comma) return null;
      i++;
    }
    final kinds = field == FilterField.kind
        ? [for (final v in values) ?_kindOf(Findings.fold(v))]
        : const <NoteKind>[];
    return (filter: SearchFilter(field, sign == _plus, values, kinds), end: i);
  }

  /// Those of [found] the [filters] keep, all of them without one, in
  /// their order; [names] as the filters were read with.
  static List<Note> keep(
    Store store,
    List<SearchFilter> filters,
    FilterNames names,
    List<Note> found,
  ) {
    if (filters.isEmpty || found.isEmpty) return found;
    final kinds = NoteKinds(store);
    Map<String, Set<String>>? tags;
    Set<String> tagsOf(Note note) =>
        (tags ??= _tagsOf(Notes(store), found))[note.id] ?? const {};
    final wanted = [
      for (final filter in filters)
        {for (final v in filter.values) folded(filter.field, v)},
    ];
    bool holds(int at, Note note) {
      final filter = filters[at];
      final values = wanted[at];
      return switch (filter.field) {
        FilterField.kind => filter.kinds.contains(kinds.ofNote(note)),
        FilterField.area =>
          names.areas[names.areaOf(note.place)]?.any(values.contains) ?? false,
        FilterField.topic =>
          names.topics[note.place]?.any(values.contains) ?? false,
        FilterField.tag => tagsOf(note).any(values.contains),
      };
    }

    return [
      for (final note in found)
        if (filters.indexed.every((f) => holds(f.$1, note) == f.$2.include))
          note,
    ];
  }

  /// The tags of each Note of [found] in its text and its Sections', as
  /// the texts draw them (TagTree), folded without their `#`, each with
  /// every level above it.
  static Map<String, Set<String>> _tagsOf(Notes notes, List<Note> found) {
    final sections = notes.sectionsOf([for (final n in found) n.id]);
    return {
      for (final note in found)
        note.id: {
          for (final (format, text) in [
            (note.textFormat, note.shownText),
            for (final s in sections[note.id] ?? const <Section>[])
              (s.textFormat, s.shownText),
          ])
            for (final tag in TagTree.tagsIn(format, text))
              ..._levels(Findings.fold(text.substring(tag.start + 1, tag.end))),
        },
    };
  }

  /// [tag], `a/b/c`, and each level above it: `a`, `a/b`, `a/b/c`.
  static Iterable<String> _levels(String tag) sync* {
    for (var at = tag.indexOf('/'); at >= 0; at = tag.indexOf('/', at + 1)) {
      yield tag.substring(0, at);
    }
    yield tag;
  }

  static const _plus = 0x2B;
  static const _minus = 0x2D;
  static const _colon = 0x3A;
  static const _comma = 0x2C;

  /// The quotes a quoted value opens with: `"`, “ and „.
  static const _opening = {0x22, 0x201C, 0x201E};

  /// The quotes it closes with: `"`, ” and “.
  static const _closing = {0x22, 0x201D, 0x201C};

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
