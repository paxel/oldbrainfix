import 'package:meta/meta.dart';

import 'account_notes.dart';
import 'checklists.dart';
import 'findings.dart';
import 'kind_filter.dart';
import 'notes.dart';
import 'places.dart';
import 'schedule.dart';
import 'search_index.dart';
import 'shopping_lists.dart';
import 'store.dart';
import 'tallies.dart';
import 'text_format.dart';

/// Finding Notes by what they say: their text, the Transcripts of their
/// voice recordings, the Photo Texts of their photos, the names and
/// Attachment Texts of their attached files (ADR 0047) and the same of
/// their Sections (Amends and merged Notes), the text lines of the
/// entries of a Tally and the Lines of a Checklist or a Shopping List,
/// but those gone, the username and the addresses of a Login, never
/// its password or one-time code (ADR 0064), and the IBAN of an Account,
/// so one typed with or without its spaces finds it (obf-1363), and the
/// last four digits of its card's number, never the whole number nor its
/// code (obf-1379), and the payee, text, reference and the values of the
/// bank details of each of an Account's Transactions but those removed,
/// which find the Account, never the details' names (obf-1362, ADR 0090).
/// Capture Context joins later.
/// A query may carry filters ([SearchFilters], obf-1299, obf-1360),
/// `+kind:login -area:Work bank`: then only the Notes they keep count,
/// and the rest of the query is what their text is searched for.
/// A formatted text counts as it reads without its marks (ADR 0033), a
/// text in a format not known here as its source text.
/// A text and a query are matched folded ([Findings.fold], obf-1047):
/// in lower case, without accents and umlauts, "ß" as "ss".
///
/// The full-text index (ADR 0048) names the entities that may hold a
/// query, and only those are read; without it, or for a query holding a
/// box's glyph, which a tick changes, every Note is read as before. Both
/// find the same Notes.
class Search {
  final Store store;

  /// Whether the index is asked; else every Note is read.
  final bool _withIndex;

  /// The names the app shows for Areas and Topics, by id, where they
  /// are not the stored ones (a Starter Set place in the app's language):
  /// what `+area:` and `+topic:` know them by besides their stored names
  /// (obf-1360). Asked only for a query that may hold a filter.
  final Map<String, String> Function()? shownNames;

  /// Whether the values of a Transaction's bank details are read
  /// (obf-1362, ADR 0090): the AI's searches leave them out while the
  /// person does not let it read them (`AccountStatements.aiReadsDetails`);
  /// its payee, text and reference are read either way.
  final bool bankDetails;

  Search(this.store, {this.shownNames, this.bankDetails = true})
    : _withIndex = true;

  /// A search that reads every Note, as before the index: what tests and
  /// measurements compare the index with.
  @visibleForTesting
  Search.scanning(this.store, {this.bankDetails = true})
    : _withIndex = false,
      shownNames = null;

  /// [query] read into its filters and words, with the names of the
  /// store when it may hold a filter.
  (SearchFilters, FilterNames) _read(String query) {
    final names = SearchFilters.mayFilter(query)
        ? FilterNames.of(store, shown: shownNames?.call() ?? const {})
        : const FilterNames();
    return (SearchFilters.parse(query, names), names);
  }

  /// The words of [query] its text is searched for, without its filters:
  /// what a search's cards mark and the find bar of a Note opened from
  /// them finds (obf-1299).
  String words(String query) => _read(query).$1.words;

  /// The Notes whose text, Transcripts, Photo Texts, file names or
  /// Attachment Texts, or those of one of
  /// their Sections, or the text line of an entry of their Tally, or a
  /// Line of their Checklist or Shopping List, or what is read of a
  /// Transaction of their Account ([bankDetails]), hold
  /// [query], ignoring case, accents and umlauts, newest capture first.
  /// The query counts as typed, inner spaces included; only its ends are
  /// trimmed, and a blank one finds everything, one that folds to
  /// nothing, such as an accent alone, nothing. With [within], only the
  /// Notes inside that Area or Topic count (an Area's Topics included).
  /// Filters keep only the Notes they name or those they do not.
  List<Note> notes(String query, {String? within}) {
    final (filters, names) = _read(query);
    final found = _notes(filters.words, within);
    return SearchFilters.keep(store, filters.filters, names, found);
  }

  /// [notes] for the text [query], without filters.
  List<Note> _notes(String query, String? within) {
    final notes = Notes(store);
    final typed = query.trim();
    final wanted = Findings.fold(typed);
    if (typed.isNotEmpty && wanted.isEmpty) return [];
    final read = <String, Note?>{};
    final found = wanted.isEmpty ? null : _indexed(wanted, read);
    if (found == null) {
      final scope = within == null ? notes.all() : notes.inside(within);
      return wanted.isEmpty ? scope : _scanned(wanted, scope);
    }
    final places = within == null
        ? null
        : {within, for (final topic in Places(store).topics(within)) topic.id};
    // The Notes found and not read yet, those merged into, read at once.
    _readAll(notes, found, read);
    // As [Notes.all] and [Notes.inside] list them.
    final hits = [
      for (final id in found)
        if (read.putIfAbsent(id, () => notes.byId(id)) case final note?
            when !note.isTrashed &&
                !note.isMerged &&
                (places == null || places.contains(note.place)))
          note,
    ];
    if (hits.length < 2) return hits;
    Map<String, int>? order;
    int at(String id) =>
        (order ??= {
          for (final (i, id) in store.everOfType(NoteKeys.typeNote).indexed)
            id: i,
        })[id] ??
        -1;
    // Newest capture first; at the same time in the order the store lists
    // the Notes in, as a stable sort of them keeps it.
    hits.sort((a, b) {
      final byTime = b.captured.compareTo(a.captured);
      return byTime != 0 ? byTime : at(a.id).compareTo(at(b.id));
    });
    return hits;
  }

  /// Those of [scope] that [query] finds, as [notes] finds them, in the
  /// order given: for a list the search does not read itself, such as the
  /// trash (#274). A blank query keeps them all, filters alone those
  /// they keep.
  List<Note> among(String query, List<Note> scope) {
    final (filters, names) = _read(query);
    return _among(
      filters.words,
      SearchFilters.keep(store, filters.filters, names, scope),
    );
  }

  /// [among] for the text [query], without filters.
  List<Note> _among(String query, List<Note> scope) {
    final typed = query.trim();
    if (typed.isEmpty) return scope;
    final wanted = Findings.fold(typed);
    if (wanted.isEmpty) return [];
    final found = _indexed(wanted, {});
    if (found == null) return _scanned(wanted, scope);
    return [
      for (final note in scope)
        if (found.contains(note.id)) note,
    ];
  }

  /// The glyphs of a box, which shows the state it is ticked to rather
  /// than the one it was written with (ADR 0035).
  static const _boxGlyphs = ['\u2610', '\u2705', '\u274C'];

  /// The ids of the Notes [wanted], folded and not empty, is found
  /// in, as [_scanned] finds them in a scope holding every Note: those of
  /// the candidates the index names, read as they are now. Each Note read
  /// is kept in [read]. Null when the index cannot answer.
  Set<String>? _indexed(String wanted, Map<String, Note?> read) {
    if (!_withIndex || _boxGlyphs.any(wanted.contains)) return null;
    final candidates = SearchIndex.candidates(store, wanted);
    if (candidates == null) return null;
    final notes = Notes(store);
    bool holds(String text) => Findings.fold(text).contains(wanted);
    Note? note(String id) => read.putIfAbsent(id, () => notes.byId(id));
    String shownUnder(String owner) => note(owner)?.mergedInto ?? owner;
    final found = <String>{};
    // Read in one query per few hundred rather than one each (#204),
    // the Notes' from a list of them read already (obf-1069).
    final fieldsOf = notes.currentFieldsOf(candidates);
    final makings = _makings([
      for (final fields in fieldsOf.values)
        if (fields[NoteKeys.type] == ChecklistKeys.typeLine &&
            fields[ChecklistKeys.trashed] == null)
          ?fields[ChecklistKeys.note],
    ]);
    // The Notes among the candidates and those the others name, read in
    // one pass rather than one each (obf-1069).
    _readAll(
      notes,
      {
        for (final MapEntry(key: id, value: fields) in fieldsOf.entries)
          switch (fields[NoteKeys.type]) {
            NoteKeys.typeNote => id,
            SectionKeys.typeSection => fields[SectionKeys.note],
            TallyKeys.typeEntry => fields[TallyKeys.note],
            ChecklistKeys.typeLine => fields[ChecklistKeys.note],
            TransactionKeys.typeTransaction => fields[TransactionKeys.note],
            _ => null,
          },
      }.nonNulls,
      read,
      known: fieldsOf,
    );
    for (final id in candidates) {
      final fields = fieldsOf[id] ?? const <String, String?>{};
      switch (fields[NoteKeys.type]) {
        case NoteKeys.typeNote:
          final own = note(id);
          if (own == null || !_holdsOwn(own, holds)) continue;
          found.add(id);
          if (own.mergedInto case final into?) found.add(into);
        case SectionKeys.typeSection:
          final owner = fields[SectionKeys.note];
          // One in the trash is found there no more (obf-1349).
          if (owner == null || fields[SectionKeys.trashed] != null) continue;
          if (holds(StoredText.read(fields[SectionKeys.text]).visible)) {
            found.add(shownUnder(owner));
          }
        case TallyKeys.typeEntry:
          final owner = fields[TallyKeys.note];
          final line = fields[TallyKeys.line];
          if (owner == null ||
              line == null ||
              fields[TallyKeys.trashed] != null) {
            continue;
          }
          if (holds(line)) found.add(shownUnder(owner));
        case TransactionKeys.typeTransaction:
          final owner = fields[TransactionKeys.note];
          final texts = _transactionTexts(fields);
          if (owner == null || texts == null) continue;
          if (texts.any(holds)) found.add(shownUnder(owner));
        case ChecklistKeys.typeLine:
          final owner = fields[ChecklistKeys.note];
          if (owner == null || fields[ChecklistKeys.trashed] != null) continue;
          final (:making, :shopping) = makings[owner] ?? _noList;
          if (making == null || fields[ChecklistKeys.made] != making) continue;
          if (shopping && ShoppingLists.isGone(fields)) continue;
          if (holds(StoredText.read(fields[ChecklistKeys.text]).text)) {
            found.add(shownUnder(owner));
          }
      }
    }
    return found;
  }

  /// The Notes of [ids] not in [read] yet, read in one pass and kept
  /// there, null for an id that is no Note, as [Notes.byId] gives them;
  /// the current fields in [known] are not read again.
  static void _readAll(
    Notes notes,
    Iterable<String> ids,
    Map<String, Note?> read, {
    Map<String, Map<String, String?>> known = const {},
  }) {
    final wanted = [
      for (final id in ids)
        if (!read.containsKey(id)) id,
    ];
    if (wanted.isEmpty) return;
    final built = notes.byIds(wanted, read: known);
    for (final id in wanted) {
      read[id] = built[id];
    }
  }

  /// Whether the Note's own text, Transcripts, Photo Texts, Attachment
  /// Texts or file names, a Login's username or addresses, a Person's
  /// names, company, emails or phone numbers, or an Account's IBAN,
  /// compact or in groups of four, or its card's last four digits,
  /// [holds] the query; never a Login's password nor a card's whole
  /// number or code (ADR 0064, 0075, 0092, 0093).
  static bool _holdsOwn(Note note, bool Function(String) holds) =>
      holds(note.visibleText) ||
      note.transcripts.values.any(holds) ||
      note.photoTexts.values.any(holds) ||
      note.attachmentTexts.values.any(holds) ||
      note.attachments.any((a) => holds(a.name)) ||
      note.loginTexts.any(holds) ||
      note.personTexts.any(holds) ||
      note.accountTexts.any(holds);

  /// What search reads of the Transaction of the current [fields]
  /// (obf-1362, ADR 0090), as [AccountNotes.searchTextsOfTransaction]
  /// gives it with [bankDetails]; null for one removed and for one the
  /// Account's list leaves out, without its Account, a readable day or a
  /// readable amount.
  List<String>? _transactionTexts(Map<String, String?> fields) {
    if (fields[TransactionKeys.note] == null ||
        fields[TransactionKeys.trashed] != null ||
        Day.tryParse(fields[TransactionKeys.date] ?? '') == null ||
        AccountNotes.amountOf(fields[TransactionKeys.amount]) == null) {
      return null;
    }
    return AccountNotes.searchTextsOfTransaction(
      payee: fields[TransactionKeys.payee],
      text: fields[TransactionKeys.text],
      reference: fields[TransactionKeys.reference],
      details: AccountNotes.detailsOf(fields[TransactionKeys.details]),
      bankDetails: bankDetails,
    );
  }

  /// The making of the Checklist or Shopping List of each Note of
  /// [owners] whose Lines count now, and whether it is a Shopping List:
  /// read for all of them at once, not once per Note (obf-1068).
  Map<String, ({String? making, bool shopping})> _makings(
    Iterable<String> owners,
  ) {
    final ids = owners.toSet();
    final lists = Checklists(store).makingsOf(ids);
    final shopping = ShoppingLists(store).makingsOf([
      for (final id in ids)
        if (!lists.containsKey(id)) id,
    ]);
    return {
      for (final id in ids)
        id: switch (lists[id]) {
          final making? => (making: making, shopping: false),
          null => (making: shopping[id], shopping: true),
        },
    };
  }

  /// What [_makings] gives a Note that is no list.
  static const ({String? making, bool shopping}) _noList = (
    making: null,
    shopping: true,
  );

  /// Those of [scope] [wanted], folded and not empty, is found
  /// in, each Note read in full: the search without the index.
  List<Note> _scanned(String wanted, List<Note> scope) {
    final sections = _sectionTexts(Notes(store));
    bool holds(String text) => Findings.fold(text).contains(wanted);
    return [
      for (final note in scope)
        if (_holdsOwn(note, holds) ||
            (sections[note.id] ?? const []).any(holds))
          note,
    ];
  }

  /// The texts of every Section, Tally entry, Line and Transaction, by
  /// the Note they show under, read in one pass: a merged Note's text,
  /// Transcripts and Photo Texts under the end of its Merge chain, an
  /// Amend, the text line of an entry not removed, a Line not deleted of
  /// the Checklist its Note is now under or what is read of a Transaction
  /// not removed ([_transactionTexts]) under its Note, or where that Note
  /// was merged into.
  Map<String, List<String>> _sectionTexts(Notes notes) {
    final texts = <String, List<String>>{};
    // Every Note, read in one pass (obf-1069): what [Notes.byId] gives
    // for an id, null for one that is no Note.
    final ids = store.entitiesOfType(NoteKeys.typeNote);
    final every = notes.byIds(ids);
    String shownUnder(String owner) => every[owner]?.mergedInto ?? owner;
    for (final id in ids) {
      if (every[id] case final note?) {
        final into = note.mergedInto;
        if (into == null) continue;
        (texts[into] ??= []).addAll([
          note.visibleText,
          ...note.transcripts.values,
          ...note.photoTexts.values,
          ...note.attachmentTexts.values,
          for (final file in note.attachments) file.name,
        ]);
      }
    }
    for (final id in store.entitiesOfType(SectionKeys.typeSection)) {
      final fields = store.currentFields(id);
      final owner = fields[SectionKeys.note];
      if (owner == null || fields[SectionKeys.trashed] != null) continue;
      (texts[shownUnder(owner)] ??= []).add(
        StoredText.read(fields[SectionKeys.text]).visible,
      );
    }
    for (final id in store.entitiesOfType(TallyKeys.typeEntry)) {
      final fields = store.currentFields(id);
      final owner = fields[TallyKeys.note];
      final line = fields[TallyKeys.line];
      if (owner == null || line == null || fields[TallyKeys.trashed] != null) {
        continue;
      }
      (texts[shownUnder(owner)] ??= []).add(line);
    }
    // Every Transaction's fields, read at once: an Account may hold
    // thousands (obf-1362).
    for (final fields
        in store.currentFieldsOfType(TransactionKeys.typeTransaction).values) {
      final owner = fields[TransactionKeys.note];
      final read = _transactionTexts(fields);
      if (owner == null || read == null) continue;
      (texts[shownUnder(owner)] ??= []).addAll(read);
    }
    // Every Line's fields, then the lists of their Notes, read at once.
    final lines = [
      for (final MapEntry(key: id, value: fields)
          in store.currentFieldsOfType(ChecklistKeys.typeLine).entries)
        (id, fields),
    ];
    final makings = _makings([
      for (final (_, fields) in lines)
        if (fields[ChecklistKeys.trashed] == null) ?fields[ChecklistKeys.note],
    ]);
    for (final (_, fields) in lines) {
      final owner = fields[ChecklistKeys.note];
      if (owner == null || fields[ChecklistKeys.trashed] != null) continue;
      final (:making, :shopping) = makings[owner] ?? _noList;
      if (making == null || fields[ChecklistKeys.made] != making) continue;
      if (shopping && ShoppingLists.isGone(fields)) continue;
      (texts[shownUnder(owner)] ??= []).add(
        StoredText.read(fields[ChecklistKeys.text]).text,
      );
    }
    return texts;
  }
}
