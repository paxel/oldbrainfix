# A Note merges only where its Kind fits, and each Section keeps its own format

Amends #183, #268, #273 and ADR 0030. A merged Note's buttons acted on its first part only: the text format badge made the Note's own text Code while the Sections merged in stayed as they were (obf-1236, #566, Q21 of 2026-12-06). Merge also folded any Note into any other, a Tally into a Checklist too, which nothing could show sensibly.

## The rule

- **Merge by Kind.** One predicate in both cores (`Notes.mayMergeInto`, `Notes::may_merge_into`) decides whether a Note may merge into another, beside the old conditions (both in the lists, not the same Note, the source this Device's to change, Hidden from AI and a Shared Area not meeting):
  - a Plain Note into a Plain Note, whatever its text format: it becomes a Section, as before;
  - a Checklist into a Checklist and a Shopping List into a Shopping List: the source becomes a Section (its Name and Description, Capture Context, photos and recordings) and its Lines go to the end of the target (below), when both lie in one Area or neither in a Shared Area, so a Line never changes the log it is judged in;
  - a Login into a Login of the same account: the same username, case and spaces around it ignored, and an address in common, compared as the Login's addresses are read for Autofill. Its password, one-time code and passkeys stay on it in the log, unseen, and come back with Undo; the target keeps its own;
  - a Tally and a Session never, either side, nor two different Kinds (a Checklist and a Shopping List neither).
- `Notes.merge` and `mergeAll` refuse what the predicate refuses. Reading is not filtered: Notes merged before, of any Kinds, keep showing as Sections and keep their Undo. A voice capture added to a Shopping List (#311) still becomes a Section of the list through an internal path the rule does not guard.
- **Lines merge.** In the Merge's batch each Line of the source, in the order it shows, gets new entries: `note` the target, `made` the target's making, `order` a key after the target's last Line, and the new field `from` the source's id. Line ids stay, so checks, a Routine's checks and the History stay with them, and a group stays under its parent. A Line whose name the target Shopping List already has is not moved; when it is open, the target's one comes back as adding the name brings it back. Undo of the Merge writes `note` and `made` back, and `from` to its earlier value, for every Line of the target whose `from` names the source, so a chain of Merges undoes step by step. Each Line goes back to its place: among the Lines the source held before the Merge (a name the target had, a ticked Line), by the key it had then, and before the Lines added to the source since; it keeps that key when it still fits there, else gets one between its neighbours. `from` is trusted from any writer: whoever may write it on a Line may write its `note` too. A Line added to the source on another Device after the Merge stays with the source and shows again with Undo, after the Lines that come back.
- **Each Section's own format.** `setFormat` and `setCodeLanguage` take a Section's id too: a merged Note's Section is a Note already; an Amend writes its `text` with the marker of ADR 0018 and a `language` key of its own. `Section` reads its `codeLanguage`. Both apps put a Text format button beside each Section this Device may edit.
- **Split to own Note.** `Notes.splitToOwnNote(id, start, end)` (Rust `split_to_own_note`) takes a range of the stored text of a Plain Note or of a Section of one and, in one batch, makes the range a new Plain Note, as it shows (Boxes in their state, made Boxes again), in the Note's Area or Topic or Unsorted with it, in the same text format and Code language, Hidden from AI when the Note carries its own mark, and writes the text without the range as an edit. A photo placed in the range stays in the source. Refused for an empty range, one holding all of the text, and a text this Device may not edit. Undo in the apps writes the text back and moves the new Note to the trash.
- **AI port.** `merge_notes` (ADR 0026) asks the same predicate and still refuses every Login (obf-1216), the stricter rule. No tool splits or sets a Section's format: both edit the user's own text, which the port only drafts as reviewed changes where a tool exists for it.

## Considered Options

- Merge any Note into any, as before: the reported bug and pages that cannot show what they hold.
- Copy a list's Lines into the target and trash the source, as "Add to a Shopping List" does with a Plain Note: no Undo of the Merge, and the copies lose their checks and History.
- Read a merged list's Lines through the target without writing: their order keys interleave with the target's, and every reader of Lines (Agenda, Routines, AXT, vault) would have to learn it.
- Sections without buttons, one format for the whole Note: a Merge would have to rewrite the merged Note's text, which is the other Note's, and its author's in a Shared Area.

## Consequences

- Merge into… lists only the Notes a Note may merge into, and a Note whose Kind never merges has none; a selection holding one greys it.
- A Login of another account, a Tally and a Session can no longer be merged by hand; Grooming merged Plain Notes only already.
- The log gains the Line field `from`, the Amend's `language` and Notes made by Split; the cross-core fixtures hold each.

## The Person (obf-1241)

Amended by obf-1241 (ADR 0075): a Person never merges, as a Tally and a Session never do: two Persons of one name are often two people, and one's numbers would be folded into the other's.

## Persons join (obf-1281)

Amended by ADR 0087: two Persons, which never merge, are joined instead, field by field, the other moving to the trash.

## Deleting a Section (obf-1349)

Amended by obf-1349: a Section is deleted from its ⋮ in the Note editor.
An Amend's Section gets the field `trashed`, the moment it was deleted,
as a Note does: every reader of Sections, search and the backlinks leave
it out; the trash lists it with its Note, which must not be in the trash
itself; it is purged after 30 days or by "Empty the trash now", and with
its Note when that is purged. Restore writes `trashed` empty. In a Shared
Area the field follows the Section's author rule, as its text does. A
merged Note's Section is the Note itself: Delete undoes its Merge and
moves it to the trash in one batch, so it comes back as a Note of its
own; the undo right after restores it and merges it again. Older
versions do not know the field and still show a deleted Amend.

## A Plain Note into a list (obf-1350)

Amended by obf-1350: a Plain Note merges into a Checklist or a Shopping
List where this Device may add Lines to it and its text is in a format
known here. In the Merge's batch its text, as it reads without its
marks, gives one new Line per non-empty line, trimmed, after the list's
last, open, each with the Note as `from`; into a Shopping List a name it
has is not added twice, a struck one comes back, and the new Lines get
the list's reappear time for new Lines. The Note's text is written empty,
so its Section does not repeat the Lines. Undo Merge removes those Lines
(their type cleared, checked or not) and writes the text from before
back while the text is still the empty one. No Area rule applies, as the
Lines are made in the list. Merge as a Section (#311) and Notes merged
before stay as they were. A Line that moved on with the list into
another list stays there at Undo, as for a list merged in.

## A Checklist and a Shopping List into each other (obf-1351)

Amended by obf-1351: a Checklist and a Shopping List merge into each other,
both ways, under the same Area rule as two lists of one kind. The Lines
move as before (Note, making, key, `from`), and across the kinds the
Merge's batch also clears `indent` and, into a Shopping List, writes the
list's reappear time for new Lines (obf-1358), into a Checklist clears
`reappear`. A checked Line stays with its list where it would be gone at
once: into a Shopping List whose new Lines are Once, or out of a Shopping
List as a checked Once Line. Undo Merge writes back each Line's `indent`
and `reappear` as they were before the Merge, read from the Line's
history before its `from` entry of the Merge, latest wins.
