# A Note shows its parts below it as one document

A document made of several Notes should read as one, while each part stays a Note of its own, with its own Kind and buttons (obf-1238, #571, Q24 of 2026-12-06). It builds on the Relations of ADR 0072: a part holds `oldbrainfix.part_of` to the Note it is part of, which reads "Has part" on that Note.

## The rule

- **Parts.** The parts of a Note are the Notes holding a Relation `oldbrainfix.part_of` to it that it shows (ADR 0072), each once: a part holding two such Relations, as two Devices may make at once, shows by the one of the lowest id. Only one level: a part's own parts are not shown under it, so a Note that is part of its own part shows nothing twice.
- **Order.** The order lies on the Note they are part of, the field `parts:order`: the parts' Note ids joined by `,`, as a Session's pool; null for none. Being a field of that Note, it syncs with it and is judged as any edit of it (ADR 0013); not under `relation:`, it is no Relation. Read, the ids it names come first in its order, whatever else it names is ignored, an empty name is none, and the parts it does not name follow by their capture, oldest first, then their id: a new part goes to the end. Both cores read and write it alike (`partsOf`, `parts_of`, `orderParts`, `order_parts`).
- **Ordering.** `orderParts(note, order)` takes the ids of its parts as the reader sees them, refused for an id twice or one that is no part, and where this Device may not change the Note or it is in the trash or merged. The ids the value named before that `order` leaves out keep their places, so a part in a closed locked Area, of a Shared Area the reader is no member of or Hidden from AI stays where it was; those of `order` take the places its ids had, in its order, and the rest go after. The same order again writes nothing.
- **Showing.** The Note editor, the desktop's Note dialog and a Note's own window show a Note's parts below it, after its own Sections and files, each under a tear line as a Section, in no box of its own, with its own Kind and its own buttons: its text, a Checklist's Lines to tick, a Tally's entry buttons and charts. Its first line opens it; a handle drags it to another place, which writes the order at once, where this Device may order the parts; a remove button takes it out of the document where this Device may change the part, which holds the Relation. Every other Relation of the Note follows under "Related", then Linked from, as before.
- **AI port.** `read_note` lists a Note's parts in their order (`parts`, the ids), in the AI port and in Ask on both cores alike, as the AI sees the Notes. `order_parts` sets the order as a Pending Change through the same call (ADR 0026); a part Hidden from AI keeps its place, and an order newly naming such a Note is refused as unknown.

## Considered Options

- The order on each part, a number in its Relation's value (rejected: moving one part rewrites others the reader may not change, and two Devices moving at once would leave two parts on one place).
- The order as a JSON list (rejected: a Session's pool already keeps an order of Notes joined by `,`, and the AI port's check for Hidden from AI reads it so).
- Editing each part's text inside the parent's editor (rejected: each part keeps its own editor, its own Undo and History; the document shows them as they read, its Kind's buttons working in place).
- Showing parts of parts (rejected: a cycle would repeat, and one level is what a forgetful reader follows).

## Consequences

- The log gains the Note field `parts:order`; the cross-core fixtures (`parts`, and `ask-tools` for `read_note`) hold it, values no app writes included.
- A Sent Item, a Pack and Share to an app carry no order of parts, as they carry no Relations. A Backup's Notes taken back and a Legacy space's Area taken over bring it, each id by the copy of its Note, those of Notes that stay behind left out, never through a file (obf-1391, ADR 0092).
- A record of an AXT file linked to another record of its sender becomes a part of that record's Note (obf-1289, ADR 0085), in no order of parts but by its capture.
