import 'account_notes.dart';
import 'checklists.dart';
import 'logins.dart';
import 'notes.dart';
import 'person_notes.dart';
import 'sessions.dart';
import 'shopping_lists.dart';
import 'store.dart';
import 'tallies.dart';

/// The kind of a Note (#188): the page it is. A Note has exactly one.
/// A Frog is no kind but a mark any Note can carry.
enum NoteKind {
  /// A Note of text alone.
  plain,
  checklist,
  shoppingList,
  tally,

  /// A Note that picks Tallies for each Occurrence of its Routines
  /// (#191, ADR 0039).
  session,

  /// A Note that keeps a password with its username and addresses
  /// (obf-1195, ADR 0064).
  login,

  /// A Note that keeps a person's names, birthday, phone numbers, email
  /// and postal addresses (obf-1241, ADR 0075).
  person,

  /// A Note that keeps a household book: a currency and the Transactions
  /// beside it (obf-1245, ADR 0078).
  account,
}

/// Reads the kind of Notes, and splits the text of a Note of a kind into
/// its name and its description.
class NoteKinds {
  final Store store;

  NoteKinds(this.store);

  /// The kind of the Note [noteId]: a Tally while it has a field, which
  /// wins over the rest (ADR 0030), else a Session while it has a pool,
  /// on the Note or as an older version left it on a Routine (ADR 0039),
  /// else the list, the Login (ADR 0064), the Person (ADR 0075) or the
  /// Account (ADR 0078) its `kind` names, else a plain Note. Its fields
  /// are read once (#216).
  NoteKind of(String noteId) {
    if (Tallies(store).isTally(noteId)) return NoteKind.tally;
    if (Sessions(store).isSessionNote(noteId)) return NoteKind.session;
    final fields = store.currentFields(noteId);
    if (fields[NoteKeys.type] != NoteKeys.typeNote) return NoteKind.plain;
    return switch (parseListKind(fields[ChecklistKeys.kind])?.list) {
      ChecklistKeys.checklist => NoteKind.checklist,
      ShoppingKeys.shopping => NoteKind.shoppingList,
      LoginKeys.login => NoteKind.login,
      PersonKeys.person => NoteKind.person,
      AccountKeys.account => NoteKind.account,
      _ => NoteKind.plain,
    };
  }

  /// The kind of [note], read as [of] reads it, from the Note's own list
  /// kind rather than its fields read again: what search filters by
  /// (obf-1299).
  NoteKind ofNote(Note note) {
    if (Tallies(store).isTally(note.id)) return NoteKind.tally;
    if (Sessions(store).isSessionNote(note.id)) return NoteKind.session;
    return switch (note.listKind) {
      ChecklistKeys.checklist => NoteKind.checklist,
      ShoppingKeys.shopping => NoteKind.shoppingList,
      LoginKeys.login => NoteKind.login,
      PersonKeys.person => NoteKind.person,
      AccountKeys.account => NoteKind.account,
      _ => NoteKind.plain,
    };
  }

  /// The name of a Note of a kind with the text [text]: its first line,
  /// as stored, without a line break. Shown, nothing is written.
  static String name(String text) {
    final at = _lineEnd(text);
    return at < 0 ? text : text.substring(0, at);
  }

  /// The description of a Note of a kind with the text [text]: all after
  /// its first line, as stored; empty when it has one line.
  static String description(String text) {
    final at = _lineEnd(text);
    if (at < 0) return '';
    final skip = text.startsWith('\r\n', at) ? 2 : 1;
    return text.substring(at + skip);
  }

  /// The text of a Note of the name [name] and the description
  /// [description]: the name alone while the description is empty, else
  /// both, a line break between them. The text of a name and a
  /// description read from a text with "\n" between them is that text.
  static String join(String name, String description) =>
      description.isEmpty ? name : '$name\n$description';

  /// Where the first line of [text] ends, at `\n` or `\r`, or -1.
  static int _lineEnd(String text) {
    for (var i = 0; i < text.length; i++) {
      final c = text.codeUnitAt(i);
      if (c == 0x0A || c == 0x0D) return i;
    }
    return -1;
  }
}
