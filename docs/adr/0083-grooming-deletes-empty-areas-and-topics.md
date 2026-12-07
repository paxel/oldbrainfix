# Grooming deletes empty Areas and Topics

Amends ADR 0026 and 0067. Areas and Topics that hold nothing pile up: the ones a Starter Set or an Import left, the ones the Notes were moved out of (obf-1250, #565). Grooming now offers them as one more group, with a box per row, and Do it deletes the ones left ticked. Both cores find the same places and write the same entries (`grooming.dart`, `grooming.rs`, the fixture `grooming`).

## Empty

An Area or Topic is empty when no Note outside the trash names it as its place, and an Area also when none of its Topics holds one. "Outside the trash" is meant as written: a Note merged into another, still filed there, holds the place, as undoing its Merge brings it back there. A Note of any writer counts, in a Shared Area too. Both cores read it in one pass over the Notes' fields (`Notes.placesHeld`, `Notes::places_held`), with no count per place.

A Note in the trash holds no place. It stays filed where it was; restored after Do it, it reads as Unsorted, as after Delete.

## Never offered

The search offers nothing in a Legacy space (ADR 0066), as a merge of places is refused there (ADR 0067, obf-1221). Neither an Area of the following nor its Topics is ever offered:

- **An Area of `closed`**, a locked Area not open now: its Notes are not read, so it would look empty.
- **An Area of `locked`**, one with an Area Lock: the person locked it on purpose, as the Area for passwords is locked when a PIN is set (obf-1195).
- **A help Area**, its id starting `area:help-` (ADR 0042), the person's own and its aliases (obf-1222): its Notes are written to it by its id, and an update would make it again.
- **The Area for people** (ADR 0077, `PersonCards.peopleArea`, `PersonCards::people_area`): the contacts are filed into it when they are read.
- **A Shared Area this Device does not manage** (`mayManage`, `may_manage`): it is not the person's to delete. A Shared Area this Device manages is offered.

## The group

`EmptyPlaces` (`GroomingGroup::EmptyPlaces`) comes last in the search, after the places of one name, and is one group or none. Its `places` are ids of Areas and Topics, walked through the Areas by name as the Areas list sorts them: an empty Area is one row, its Topics going with it unlisted; of an Area that holds Notes each empty Topic is a row, by name.

## Do it

`deleteEmpty` (`delete_empty`) is given the group and the ids the person left ticked, with `closed` and `locked` as for the search; an id the group does not list is none of them. It reads every place again first and deletes, in the group's order and in one batch, only those still there, still empty and still offered by the rules above, so a Note that arrived since keeps its place. An Area goes with its Topics as Delete writes it: the `$type` of each Topic, then of the Area, written null. A Topic goes by its `$type` written null. A Topic whose Area goes in the same call goes with it and is not written twice. It answers the ids deleted.

## The screens

Both apps show the group as the others, a tick box before each row, every box ticked when the group shows; the box alone ticks, and a tap or click on the row's name opens the place. Do it is greyed while nothing is ticked, and it asks once, "Delete 2 empty Areas and Topics?", as deleting an Area or a Topic asks once (ui-laws): a place deleted does not come back. Done, the whole group goes, the unticked rows with it until Grooming is opened again, and nothing is said at the top.

## The AI port

No new tool: `list_notes` with `place` already tells whether a place holds Notes, and `delete_place` deletes it (ADR 0026), refused for a place that holds a Note Hidden from AI.

## Considered Options

- A merged Note holds no place, as the lists show none (rejected: undoing the Merge would put the Note back into a place that is gone, and it would read as Unsorted with no sign of where it was).
- A Note in the trash holds its place (rejected: the trash is emptied by itself after a while, and a place emptied into it is what the person meant to tidy).
- One row per Topic of an empty Area too (rejected: the Topics go with their Area anyway, and the list would grow long for one decision).
- A Shared Area left out altogether (rejected by the ticket: a Manager may change the Area itself and its Topics, and Grooming offers what the person may do).

## Consequences

- The search reads every Note's fields once more only when the pass of the lists is not kept; otherwise it shares it.
- A Starter Set planted and never used is offered whole; deleting its places is dated later than its planting and wins over a planting on another Device.
- An app that matches every group kind needs a case for this one.
