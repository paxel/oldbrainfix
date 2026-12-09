# Shared Areas: roles per Device signed into the Area, enforced at projection, sent only in scope

A person shares one Area with another by Pairing in person, in a mode that invites the other Device to that Area as Manager or Member. Either side may be the inviter: a host shows an invite code (its `/vector` answer says `x-oldbrainfix-invite`, so the joiner sends nothing of its own), or a joiner scanning a plain code says `invite` in its `POST /sync`. The sync format went to version 3 so older builds, which would answer an invite with everything, refuse cleanly.

Roles are per Device key, signed into the Area as `role:<device>` on the Area entity, so they travel under the Area key with no plumbing of their own. The value is `{"profile":…,"role":"manager"|"member"}`; null removes. The person groups a person's Devices: it is the id of the Profile the invited Device sent and the inviter confirmed (ADR 0017), and a Device with a role gives a Device of its own group (paired without an invite) the same role and person when they sync and it has none. The first Device to share an Area grants itself Manager (the first Manager) under its own Profile, and its own paired Devices with it. A grant counts when a Manager signed it, or when it is that first self-grant, or when a Member gave Member under its own person to a Device that had no grant yet.

Every Device works out from the raw log which entries to ignore, the same way in both cores (`shared_areas.dart`, `shared.rs`), and every projection (`history`, the current fields, the entity lists) leaves them out; nothing is refused at import, so a Device that reads an entry it may not act on still relays it. The order is fixed: grants by latest wins; then Topics by their Area; then Notes by their Area or Topic; then Sections and Routines by their Note, each entry judged in the Area its entity was in at that point (its first filing for entries before it). An entry dated before the Area's first grant counts as the owner's. Otherwise a Device's role at an entry is its last grant before it, or its first grant when it had none yet (so a Device granted late keeps what it wrote meanwhile). Managers may do everything; Members may write Notes they own (a Note belongs to the person of the Device that wrote its first `$type`) and Sections they own (so they Amend any Note), check off and uncheck Occurrences (`done@…`), and add Transcripts and Photo Texts to any Note; nothing else of Routines, Topics or the Area. A Device without a role, or removed, is ignored in a Shared Area.

What leaves a Device for a Device paired by invite is cut to the Areas that Device holds a role in now: entries whose entity lies in one of them, those Areas' keys and never the personal one, the blobs of those Notes, and `wantBlobs` and blob requests likewise. Removing a person ends its roles in the log, so every Device of the group stops sending to it. A Device paired by invite stays one, even when it later pairs with a plain code. Keys a Device paired by invite hands over are taken only for the Areas shared with it. The invite session sends the Area's whole history, not a delta; afterwards a delta by vector, to which the whole history is added of every Note filed into a Shared Area within the delta (with its Sections and Routines), since a Note captured Unsorted and filed later has its start below the vector. The shared folder does the same: it adds the same histories, sealed under the Area's key.

A Shared Area reuses whatever shared folder both people reach, with no folder of its own. Segments are already per key (ADR 0012), so the other person reads the Area's segments and nothing else. An Area with a Starter Set id is moved to fresh ids (Area and Topics, the Notes filed again) before it is shared, since every Device plants those ids and the other person's private Household would otherwise be the same Area. An invited Device refuses an Area it already holds and nobody shared.

## Considered Options

- A person key that signs its Device keys (rejected for now: a key and a ceremony of its own; the person id inside the grant groups Devices well enough for Note ownership and for removing a person at once).
- Roles at their current value for every entry (rejected: demoting or removing someone would make their past Notes disappear).
- Refusing disallowed entries at import (rejected: a Device that cannot judge an entry yet, lacking the grant that comes later, would drop it for good).
- Sending the whole Area on every sync (rejected: a year of check-offs every minute).
- A shared folder per Shared Area (rejected: a second folder to pick and keep, for what the per-key segments already give).

## Consequences

- Removing someone only stops sending: they keep the key and what they had, and a shared folder still carries what is written after. Real revocation needs key rotation, which is still left out (ADR 0012).
- Roles keep honest people from mistakes; they do not stop a modified app. Dates are the writer's word, so a backdated entry counts as the owner's, a Device key made up by someone holding the Area key can be given Member by them, and entries a person's Device writes outside its Areas are not refused by the Devices it reaches.
- A Device of the other person joins through Pairing with them, or a Device of its own that already has a role; a Device that meets them only through the folder needs one LAN sync first to learn the signing keys.
- A Note moved out of a Shared Area stays as it was for the others.

## Profiles (ADR 0017)

Amended by ADR 0017 (#50): nobody types a name any more. The grant's `name` and its person id (the id of the first Device invited) gave way to the Profile id; no release carried the old grants, so nothing is migrated. The invite shows the other person's Profile, with picture, name and short code, and the grant is written only once the inviter confirmed it: a phone inviting a computer fetches the computer's Profile with `GET /profile` before its `POST /sync`; a computer inviting a phone holds the phone's `POST /sync`, which carries the phone's Profile, until the user answers. The person of a Note is its Profile, found through the key of the Device that wrote it, the Profile's binding and the aliases, and checked against the person the grant names. The Profiles of the people of a Shared Area travel with its sync, the shared folder and bundles; the details are in ADR 0017.

## Blocks and leaving (ADR 0021)

Amended by ADR 0021 (#90): a blocked person's Devices are those the grants name them for, and what they write is refused at import, but their check-offs, grants and the filing of their Notes. A grant set to null counts also when the Device that signed it holds a grant naming the same person as the grant it ends: a person may end the grants of their own Devices, and so leave an Area, a Member too.

## Phones as hosts (ADR 0003, #105)

Amended for #105: any Device hosts (ADR 0003), so a phone or tablet shows an invite code as the computer does. While it invites, every joiner's `POST /sync` is held, with the Profile its person sent, until the user confirms it, and a Device trusted before is asked as well; anyone else asking meanwhile hears 503 and tries again. Two people with only phones share an Area so; the consequence that phones only join is gone. The invited Device names its certificate like any joiner, so a Device paired by invite is joined the other way round too, and gets only what it shares.

## From afar (ADR 0023)

Amended by ADR 0023 (#108): an Area is also shared with a person who is not on the same network, one added from a Profile card among them: the grants are written to the Devices of theirs whose keys are known here, and an offer file, a bundle of the Area's whole history with the Area's key sealed to those Devices' X25519 keys, goes through any messenger; later changes travel by the shared folder or by bundles. The receiver holds the offer as Pending Changes until the user accepts it. A bundle for another person's Device, one paired by invite, one a grant names for another person or one bound to another person's Profile kept here, holds only what that Device shares, also when it was never paired.

## Removing generated texts (ADR 0025)

Amended by ADR 0025 (#110): a Member adds Transcripts and Photo Texts to any Note only as texts; a null under `transcript:` or `ocr:`, which removes one, is judged like any other edit of the Note, so only the Note's owner or a Manager removes it.

## Frogs (ADR 0027)

Amended by ADR 0027 (#101): a Frog is judged by its Note like a Routine. A Manager spawns, trashes and restores it; a Member writes only its `done`, so every Member can check it off and uncheck it.

## Tallies (ADR 0028)

Amended by ADR 0028 (#103): a Tally's fields lie on its Note and are changed as the Note is, by its owner or a Manager. Its entries are judged like Sections: anyone with a role adds one, and only its author or a Manager changes or removes it.

## Sessions (ADR 0029)

Amended by ADR 0029 (#104): a Member writes a Session's picks and the marks of the entries recorded for them (`pick@` and `entry@` on its Routine) as they write `done@`, so everyone in the Area gets the same picks and shares one Done; the pool, counts and rule are the Manager's.

## Editing a Section (#183)

Amended by #183: the text of a Section, an Amend or a Note merged into another, is edited in place as a Note's text is: a new `text` entry on the Section's own entity, judged as any other edit of it, so only its author or a Manager of its Area changes it, and the old texts stay in the log. Both cores refuse the edit where this Device may not change the Section (`Notes.mayEditSection`/`may_edit_section`), and the judge ignores one written all the same. A Section reads when its text was last edited and by whom from the `text` entries that count, never from a field: once there is more than one, the one that wins by latest wins gives the date (`modified`) and, through the key of its Device and in a Shared Area the person its grant names, the Profile (`editedBy`/`edited_by`), the own one for the user's Devices. Latest wins, not the order of the log, decides, so every Device shows the same. A Section accepted from a Sent Item has one text and shows as never edited, though its text is dated when it was accepted. Its capture time and its place among the Sections stay.

## Undoing a Merge (#268)

Amended by #268: a Merge is the `merged` field on the merged Note, naming its target; nothing else moves, so its place, its Sections, Routines, Reminders, Frogs and Tally entries keep pointing at it and only show under the target. Undoing the Merge writes that field back to null, one entry signed by this Device and won by latest wins like any other, so the user's other Devices and a Shared Area's people follow with their next sync, and a later Merge wins again in its turn. The Note then stands alone where it was filed, or in Unsorted when it was filed nowhere and spawned nothing, with all of the above under it again.

Both cores offer it as `Notes.mayUndoMerge`/`undoMerge` (`may_undo_merge`/`undo_merge` in Rust). They refuse a Note that does not show merged: one standing alone, one whose Merge points at a Note this Device does not hold, and the Note a loop of Merges is kept under; an undo there would write an entry that changes nothing. They also refuse it where this Device may not change the merged Note (`mayChange`): the field lies on that Note and is judged by its Area, as the Merge itself was, so a Member undoes the Merge of their own Notes and a Manager anyone's. The judge needs no new rule and ignores a Member's undo on another person's Note written all the same. Nothing is written on the target, so no role there is needed.

Undoing one Merge of a chain takes out that Note with the Notes merged into it, which stay its Sections. Of two Notes merged into each other on two Devices before they synced, undoing the Merge that shows leaves the other one standing, so the Note kept under before now shows under the other. No version marker is needed (ADR 0034): an older version reads a null `merged` as standing alone, as it reads an absent one.

## Undoing a filing from Unsorted (#268)

Amended by #268: a Note is filed by its `place` field, and the desktop's undo of a filing from Unsorted writes that field back to null, the entry that deleting an Area or Topic already writes when its Notes go back to Unsorted. It is one entry signed by this Device and won by latest wins, so the user's other Devices follow with their next sync, and a later filing wins again in its turn. Nothing else is written: a Note that was filed nowhere but out of Unsorted before the filing, having spawned a Routine, Reminder or Frog or been made a Tally, Checklist or Shopping List, is as it was; one that did so after the filing keeps that too, filed nowhere and out of Unsorted.

Both cores offer it as `Notes.mayUnfile`/`unfile` (`may_unfile`/`unfile` in Rust). They refuse a Note that does not show filed, including one whose Area or Topic is gone here, since the entry would change nothing, and where this Device may not change the Note (`mayChange`), as for filing it: the judge reads the null `place` as a filing that leaves the Area, so a Member takes their own Notes out of a Shared Area and a Manager anyone's. The judge needs no new rule and ignores a Member's entry on another person's Note written all the same. Lying in no Area afterwards, the Note's entry is sealed under the personal key and does not reach the Area's other people, for whom it stays filed there, as for any Note moved out of a Shared Area (above). No version marker is needed (ADR 0034): every version reads a null `place` as filed nowhere.

## Attached files (ADR 0047)

Amended by #267: attaching a file to a Note (`file:<hash>`) is an edit of the Note, so a Member attaches files to their own Notes only. A Member's machine adds Attachment Texts (`fileText:<hash>`) to any Note, as Photo Texts; removing one stays the owner's or a Manager's (ADR 0025). A file of a Note in a Shared Area goes to the Devices that get the Area (`blob_in`, `blobIn`).

Amended by obf-1049: while a Note has no text of its own, the first line of its first Transcript with words, else of its first Photo Text, is the name it is shown by on cards, the Agenda, the calendar and in notifications (`shownName`, `shown_name`; the whole text for the calendar, `calendarText`, `calendar_text`). As a Member's machine adds those texts to any Note, a Member's Device can word the name of another person's Note without text in a Shared Area, its alarm and calendar entry included, as it already words the Transcript shown on its card. The name does not check which Device wrote the text: the current fields of a Note do not say who wrote each, and finding out would cost a read per Note in every list and alarm plan. A Note's own text, which only its owner or a Manager writes, always wins.

Amended by obf-1234 (ADR 0025): a Member no longer adds Transcripts, Photo Texts or Attachment Texts to any Note. Text read out of a file goes into the Note's text at once, so `transcript:`, `ocr:` and `fileText:` are judged as any other edit of the Note, with or without a text: a Member's Device writes them only on its own Notes, and one written on another person's Note is ignored on every Device.

## Judging again inside a batch (#405)

Amended by #405: what the roles allow stays what the whole raw log says, but a Device no longer works it out from the whole log after each of its own entries inside a batch. Judging an entity looks only at its own entries and at those of the Areas, Topics and Notes their values name, linked on in turn (`judgedLink`, `judged_link`). After an own entry inside a batch, both cores judge again the entity it lies on, every entity that links to it, directly or through others, and everything those link to, and keep the rest as judged; the result is the one the whole log gives, which the tests check after every entry. A judgement worked out before the batch is not carried on, and an entry taken in from another Device, a deletion and the end of the batch forget it, so it is worked out from the whole log again. A rule that looks at an entity beyond these links widens `judgedLink` with it.

## Relations (obf-1237)

Amended by obf-1237 (ADR 0072): a Relation is a field of the Note that holds it, `relation:<id>`, so it is judged as any other edit of that Note: its owner or a Manager makes and removes it, a Member only on their own Notes. The Note it points at plays no part in judging it, and its value names no entity `judgedLink` follows. A Relation to a Note the reader may not see is not shown.

## The order of parts (obf-1238)

Amended by obf-1238 (ADR 0073): the order of a Note's parts is a field of that Note, `parts:order`, judged as any other edit of it; the parts it names play no part in judging it, and `judgedLink` follows none of them.
