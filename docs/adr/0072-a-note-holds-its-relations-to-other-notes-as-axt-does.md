# A Note holds its Relations to other Notes, as AXT does

Notes could point at each other only through App links in their text (ADR 0046). Separate Notes should be linkable with a meaning, shown on both and still edited as separate Notes, as AXT's relations link records (obf-1237, #570, Q22 and Q23 of 2026-12-06).

## The rule

- **Held by one Note.** A Relation lies on the Note that holds it, one field per Relation, `relation:<relation id>`, its value JSON of `kind`, `note` and `target` (the other Note's id), keys sorted; null removes it. The id is a fresh entity id, 32 hexadecimal digits, so it becomes AXT's relation id as a Note's id becomes a record id (ADR 0056). Being a field of the Note, it syncs with it and is judged as any edit of it (ADR 0013): its owner or a Manager makes and removes it, a Member only on their own Notes, and the judge needs no new rule. Neither `conflictUnit` nor `judgedLink` takes it: two Devices relating at once make two Relations.
- **Kinds.** The app makes five, each read from the holder to the target, with its wording both ways: `axt.related` (AXT's own: Related to, both ways), `oldbrainfix.part_of` (Part of / Has part), `oldbrainfix.about` (About / Written about in), `oldbrainfix.met` (Met, both ways) and `oldbrainfix.follows` (Follows / Followed by). The names follow AXT's rule for a kind: Avro names joined by dots, at most 256 bytes. A kind the app does not know, as another app may write, is kept and shown by its name both ways; only the core's `relate` writes one, the apps and the AI port offer the five alone. AXT relations map onto these one to one.
- **Reading.** Both cores (`relations.dart`, `relations.rs`) read every Relation once per state of the log from the Notes' judged current fields (`Relations.of`, `heldBy`): a value that is no JSON object, has no kind or names no Note, or names its own Note is none; keys it does not know are ignored and never rewritten; a note that is no text reads as none. Both Notes show a Relation, sorted by kind (the five in their order, then others by name), the holder's side first, then the other Note's capture, newest first. A Relation shows only while both of its Notes are neither in the trash nor merged and the reader may see them: none to a Note of a Shared Area the reader is no member of, to a Note in a closed locked Area, or for the AI to a Note Hidden from AI. A merged Note's Relations come back with Undo of the Merge.
- **Making and removing.** `relate(note, other, kind, note)` gives `note` a Relation, refused for the same Note, a Note in the trash or merged, where this Device may not change the holder, for a kind that is no name, a note of more than 4096 bytes, a 257th Relation (AXT's limits) and where the holder already holds one of that kind to the other. `remove(holder, id)` writes null, wherever it is shown, where this Device may change the holder. `edit(holder, id, kind, note)` (obf-1352) writes the same field again with a new kind and note, the other Note kept, where this Device may change the holder; a kind another app wrote may stay as it is, a new kind must be a name, and a new kind the holder already holds to that Note is refused. Keys another app wrote into the value besides `kind`, `note` and `target` are not kept.
- **Apps.** The Note editor and the desktop's Note dialog and own window offer Relate to… under Add: a Note picked from all others, then its kind from this Note's side and an optional note. Each shows its Relations after its Sections, before Linked from, each as its wording and the other Note's first line, its note under it; a tap or click opens the other Note. Each row ends in the pencil, which opens the other Note on top of this one, closing it coming back, "Add entry" where the other Note is a Tally this Device may add to, and where this Device may change the holder Change Relation and a remove button (obf-1352).
- **AI port.** `read_note` lists a Note's Relations both ways (`relations`: id, kind, note, the other Note's id and title, and `holds`), in the AI port and in Ask on both cores alike, as the AI sees the Notes. `relate_notes` and `remove_relation` draft them as Pending Changes through the same calls (ADR 0026); `relate_notes` takes the five kinds only.

## Considered Options

- A Relation as an entity of its own, `relation:<id>` with `from`, `to` and `kind` (rejected: its judging would need a rule of its own, and AXT keeps relations inside the record that holds them).
- One field per target, `relation:<note id>` (rejected: one Note may relate to another in two kinds, and AXT gives each relation its own id).
- Offering the reverse wordings in the picker, writing the Relation on the other Note (rejected: the person may not change that Note, and the editor would write on a Note it does not show).
- Showing a Relation to a Note in the trash, greyed (rejected: Linked from leaves such Notes out, and a forgetful reader should not follow a link into the trash).

## Consequences

- The log gains the Note field `relation:<id>`; the cross-core fixtures (`relations`, and `ask-tools` for `read_note`) hold it, kinds unknown and values no app writes included.
- A Sent Item and Share to an app carry no Relations; a Pack carries only `oldbrainfix.holds` between two of its Notes (obf-1363, below). A Backup's Notes taken back and a Legacy space's Area taken over bring every kind between two of the Notes that come along, with its note, `oldbrainfix.holds` with its note since obf-1391, and never through a file (obf-1390, ADR 0092). AXT import carries a record's relations to records of the same sender as Relations (obf-1033, ADR 0085); AXT export does not carry them yet.
- A Note's History does not list Relations yet.

## Parts as one document (obf-1238)

Amended by obf-1238 (ADR 0073): a Note with parts, the Notes holding `oldbrainfix.part_of` to it, shows them below itself as one document, each with its own Kind and buttons, in an order kept on it as `parts:order`. Its other Relations follow under "Related", before Linked from; the "Has part" rows are no longer listed there.

## Holds (obf-1363)

Amended by obf-1363 (ADR 0092): the app makes a sixth kind, `oldbrainfix.holds` (Holds / Held by), from a Person to an Account that is a bank account the Person holds. "Add bank account…" of a Person makes the Account and the Relation in one go; `relate_notes` takes the kind.

A Pack (ADR 0043) carries a Relation `oldbrainfix.holds` when both of its Notes go along, as the payload's `relations` by the Notes' indices, without its note, and "Add" makes it between the two new Notes. Every other kind stays home, as before: a Pack is a file of copies, and a Relation to a Note the receiver never gets would point at nothing.
