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

/// What a row of the completion of a search filter takes (obf-1361): a
/// filter word, such as `+area:`, or a value of it.
enum CompletionStep { filter, value }

/// One row of the popup under a search field that completes a filter
/// (obf-1361).
class FilterCandidate {
  final CompletionStep step;
  final FilterField field;

  /// Whether the filter keeps (`+`) or leaves out (`-`).
  final bool include;

  /// What the row shows: the filter word with its sign and colon, an
  /// Area's or Topic's name, a Kind's word or a tag with its `#`.
  final String shown;

  /// What replaces the filter typed so far, from
  /// [FilterCompletion.start] to the cursor, when the row is taken.
  final String insertion;

  /// The Kind a Kind's word names; null on any other row.
  final NoteKind? kind;

  /// The Areas of the Topics of this name, joined by ", "; null on any
  /// other row.
  final String? areas;

  const FilterCandidate({
    required this.step,
    required this.field,
    required this.include,
    required this.shown,
    required this.insertion,
    this.kind,
    this.areas,
  });
}

/// What a search's filters may be completed with (obf-1361): the names
/// of the Areas and the Topics as the app shows them, each Topic with
/// its Area's, and the tags without their `#`, each above those under it.
class FilterChoices {
  final List<String> areas;
  final List<(String, String)> topics;
  final List<String> tags;

  const FilterChoices({
    this.areas = const [],
    this.topics = const [],
    this.tags = const [],
  });

  /// The choices of [store] its reader may see: those of the Areas of
  /// [closed], the locked Areas closed now, left out, their Topics and
  /// the tags only their Notes hold too. [shown] holds the names the app
  /// shows by id where they are not the stored ones. Areas and Topics by
  /// their names as shown, folded ([Findings.fold]).
  factory FilterChoices.of(
    Store store, {
    Map<String, String> shown = const {},
    Set<String> closed = const {},
  }) {
    final places = Places(store);
    int byName(String a, String b) =>
        Findings.fold(a).compareTo(Findings.fold(b));
    final areas = [
      for (final area in places.areas())
        if (!closed.contains(area.id)) (area.id, shown[area.id] ?? area.name),
    ]..sort((a, b) => byName(a.$2, b.$2));
    final topics =
        [
          for (final (id, area) in areas)
            for (final topic in places.topics(id))
              (shown[topic.id] ?? topic.name, area),
        ]..sort((a, b) {
          final byTopic = byName(a.$1, b.$1);
          return byTopic != 0 ? byTopic : byName(a.$2, b.$2);
        });
    final tags = <String>[];
    void walk(List<TagNode> level) {
      for (final node in level) {
        tags.add(node.tag.substring(1));
        walk(node.children);
      }
    }

    walk(TagTree(store).tree(closed: closed));
    return FilterChoices(
      areas: [for (final (_, name) in areas) name],
      topics: topics,
      tags: tags,
    );
  }
}

/// The completion of the search filter being typed (obf-1361): typing
/// `+` or `-` offers the filter words `kind:`, `area:`, `topic:` and
/// `tag:` with that sign in the app's language, those starting with what
/// follows the sign; after the colon, and after each comma, the values
/// starting with what is typed of the next one: the Kinds' words, the
/// Areas', the Topics' and the tags' names, matched folded
/// ([Findings.fold]), those already in the filter and the one typed in
/// full left out. A language's words that start with nothing typed give
/// way to the English ones. A name with a blank, a comma or a quote is
/// put in quotes. The same in both cores (`kind_filter.rs`).
class FilterCompletion {
  /// Where the filter being typed starts, in UTF-16 code units.
  final int start;

  /// Where the cursor is, at the end of what is typed of the filter.
  final int cursor;

  /// The rows, in their order; never empty.
  final List<FilterCandidate> candidates;

  const FilterCompletion._(this.start, this.cursor, this.candidates);

  /// [text] with [candidate] taken, and where the cursor goes: after it.
  (String, int) take(String text, FilterCandidate candidate) => (
    text.substring(0, start) + candidate.insertion + text.substring(cursor),
    start + candidate.insertion.length,
  );

  /// Where the filter typed up to [cursor] in [text] starts: a word
  /// starting with `+` or `-` that ends at the cursor, its quoted values'
  /// blanks inside it. Null when the cursor ends no such word.
  static int? startAt(String text, int cursor) {
    if (cursor < 0 || cursor > text.length) return null;
    if (cursor < text.length &&
        !SearchFilters._blank(text.codeUnitAt(cursor))) {
      return null;
    }
    int? start;
    var i = 0;
    while (i < cursor) {
      if (SearchFilters._blank(text.codeUnitAt(i))) {
        i++;
        start = null;
        continue;
      }
      start = i;
      final first = text.codeUnitAt(i);
      i++;
      if (first == SearchFilters._plus || first == SearchFilters._minus) {
        var quoted = false;
        var before = first;
        while (i < cursor) {
          final unit = text.codeUnitAt(i);
          if (quoted) {
            if (SearchFilters._closing.contains(unit)) quoted = false;
          } else if (SearchFilters._blank(unit)) {
            break;
          } else if ((before == SearchFilters._colon ||
                  before == SearchFilters._comma) &&
              SearchFilters._opening.contains(unit)) {
            quoted = true;
          }
          before = unit;
          i++;
        }
      } else {
        while (i < cursor && !SearchFilters._blank(text.codeUnitAt(i))) {
          i++;
        }
      }
    }
    if (start == null) return null;
    final sign = text.codeUnitAt(start);
    return sign == SearchFilters._plus || sign == SearchFilters._minus
        ? start
        : null;
  }

  /// The completion of the filter typed up to [cursor] in [text], in the
  /// app's [language], with the values of [choices]; null when the cursor
  /// ends no filter or nothing fits.
  static FilterCompletion? at(
    String text,
    int cursor,
    String language,
    FilterChoices choices,
  ) {
    final start = startAt(text, cursor);
    if (start == null) return null;
    final word = text.substring(start, cursor);
    final sign = word.substring(0, 1);
    final include = sign == '+';
    final body = word.substring(1);
    final own = SearchFilters.languages[language] ?? SearchFilters._english;
    final colon = body.indexOf(':');
    final List<FilterCandidate> found;
    if (colon < 0) {
      final typed = Findings.fold(body);
      List<FilterCandidate> offered(FilterLanguage words) => [
        for (final field in FilterField.values)
          if (words.fields[field] case final name?
              when Findings.fold(name).startsWith(typed))
            FilterCandidate(
              step: CompletionStep.filter,
              field: field,
              include: include,
              shown: '$sign$name:',
              insertion: '$sign$name:',
            ),
      ];
      final mine = offered(own);
      found = mine.isNotEmpty ? mine : offered(SearchFilters._english);
    } else {
      final field = SearchFilters._fieldOf(
        Findings.fold(body.substring(0, colon)),
      );
      if (field == null) return null;
      final values = body.substring(colon + 1);
      final read = _values(values);
      if (read == null) return null;
      final (:done, :current) = read;
      final kept =
          '$sign${body.substring(0, colon + 1)}'
          '${values.substring(0, current)}';
      var typed = values.substring(current);
      if (typed.isNotEmpty &&
          SearchFilters._opening.contains(typed.codeUnitAt(0))) {
        typed = typed.substring(1);
      }
      final wanted = SearchFilters.folded(field, typed);
      final taken = {for (final v in done) SearchFilters.folded(field, v)};
      bool fits(String folded) =>
          folded.startsWith(wanted) &&
          folded != wanted &&
          !taken.contains(folded);
      FilterCandidate value(
        String shown,
        String name, {
        NoteKind? kind,
        String? areas,
      }) => FilterCandidate(
        step: CompletionStep.value,
        field: field,
        include: include,
        shown: shown,
        insertion: '$kept${_quoted(name)}',
        kind: kind,
        areas: areas,
      );
      switch (field) {
        case FilterField.kind:
          final takenKinds = {for (final v in taken) ?SearchFilters._kindOf(v)};
          List<FilterCandidate> offered(FilterLanguage words) => [
            for (final kind in NoteKind.values)
              if (words.kinds[kind] case final name?
                  when fits(Findings.fold(name)) && !takenKinds.contains(kind))
                value(name, name, kind: kind),
          ];
          final mine = offered(own);
          found = mine.isNotEmpty ? mine : offered(SearchFilters._english);
        case FilterField.area:
          final seen = <String>{};
          found = [
            for (final name in choices.areas)
              if (SearchFilters.folded(field, name) case final folded
                  when fits(folded) && seen.add(folded))
                value(name, name),
          ];
        case FilterField.topic:
          final areas = <String, List<String>>{};
          final names = <String, String>{};
          for (final (name, area) in choices.topics) {
            final folded = SearchFilters.folded(field, name);
            if (!fits(folded)) continue;
            names.putIfAbsent(folded, () => name);
            (areas[folded] ??= []).add(area);
          }
          found = [
            for (final MapEntry(key: folded, value: name) in names.entries)
              value(name, name, areas: (areas[folded] ?? const []).join(', ')),
          ];
        case FilterField.tag:
          final seen = <String>{};
          found = [
            for (final tag in choices.tags)
              if (SearchFilters.folded(field, tag) case final folded
                  when fits(folded) && seen.add(folded))
                value('#$tag', tag),
          ];
      }
    }
    return found.isEmpty ? null : FilterCompletion._(start, cursor, found);
  }

  /// The values typed after a filter's colon: those done, each before a
  /// comma, and where the one being typed starts. Null when a quoted
  /// value is closed at the end, or is followed by anything but a comma.
  static ({List<String> done, int current})? _values(String values) {
    final done = <String>[];
    var i = 0;
    while (true) {
      if (i == values.length) return (done: done, current: i);
      if (SearchFilters._opening.contains(values.codeUnitAt(i))) {
        var close = i + 1;
        while (close < values.length &&
            !SearchFilters._closing.contains(values.codeUnitAt(close))) {
          close++;
        }
        if (close == values.length) return (done: done, current: i);
        if (close + 1 == values.length ||
            values.codeUnitAt(close + 1) != SearchFilters._comma) {
          return null;
        }
        done.add(values.substring(i + 1, close));
        i = close + 2;
        continue;
      }
      final comma = values.indexOf(',', i);
      if (comma < 0) return (done: done, current: i);
      done.add(values.substring(i, comma));
      i = comma + 1;
    }
  }

  /// [name] as a filter's value: in quotes when it holds a blank, a comma
  /// or a quote.
  static String _quoted(String name) {
    for (var i = 0; i < name.length; i++) {
      final unit = name.codeUnitAt(i);
      if (SearchFilters._blank(unit) ||
          unit == SearchFilters._comma ||
          SearchFilters._opening.contains(unit) ||
          SearchFilters._closing.contains(unit)) {
        return '"$name"';
      }
    }
    return name;
  }
}
