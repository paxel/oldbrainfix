# Grooming finds duplicates, junk and import Areas only when asked, and changes nothing without Do it

Amends ADR 0005, 0036 and 0046. People who forget things keep the same text in several places, leave empty Notes behind and never empty the Area an Import made (obf-1209, #533). The place Grooming finds these and shows them group by group; obf-1210 (#534) adds older versions, conflict copies and one subject spread over several Notes to the same place. Both cores find the same groups and write the same entries for Do it (`grooming.dart`, `grooming.rs`, the fixture `grooming`).

## Only when asked

Nothing is stored for Grooming and nothing runs for it in the background: the apps call the search when the place is opened, and its result is gone when the place is left. The search reads the store once (`Grooming.search`, `Grooming::search`), with three things the apps give:

- `closed`, the locked Areas not open now, as every read takes it: their Notes are left out. The apps ask for the fingerprint or PIN first and pass the locked Areas the person did not open.
- `locked`, the Areas with an Area Lock, which the phone keeps per Device and the desktop does not have: a group of duplicates keeps a Note of such an Area first.
- `stop`, asked after the Notes are read, between the Notes and between the groups; once it says so, the search ends with nothing (null, `None`). The phone may run the search in an isolate; it reads only the store.

It reads the person's own Notes: those filed nowhere and those of an Area that is not shared, neither in the trash nor merged. A Note of a Shared Area takes no part: trashing it would trash it for everyone, and keeping it would move a Reminder of a private Note into the Area.

## Groups

A group is one of a closed set of kinds, a sealed class in Dart and an enum in Rust (`GroomingGroup`); obf-1210 adds its kinds beside these. The search gives the duplicates first, by the capture of the Note each keeps, oldest first; then the junk, empty Notes before Checklists with every Line checked; then the import Areas by when they were made, by id among equals.

### Exact duplicates

Two Notes are exact duplicates when they hold the same content and keeping either loses nothing of the other:

- the same Kind (a Plain Note, a Checklist, a Shopping List or a Login; a Tally and a Session are never compared, their text being only their Name), the same text format, and the same text as it shows (each Box in the glyph of its state, so the ids of Boxes do not count), its line breaks `\r\n` and `\r` read as `\n` and the blanks and control characters of ASCII at its ends left out;
- the same photos, recordings and files, those removed whose text stays included, compared by their hashes;
- on a list the same Lines in the order they show: their texts, whether each is checked or struck, on a Checklist whether it is in a group, on a Shopping List its reappear time;
- on a Login the same username, password, addresses, one-time code and passkeys. Password reuse across sites is therefore no duplicate, and two Logins of one site with different passwords are none either, since keeping one would lose a password;
- neither has a Section, an Amend or a Note merged into it.

A Note that is junk (below) is no duplicate. The same text in one place, an Area, a Topic or filed nowhere, captured on different days of the Device's wall clock, is a diary: those Notes are entries of their days, and the whole set of that text is no group. The same text in different places, or twice in one place on one day, is.

The group lists the Notes, the one Do it keeps first, then the others oldest capture first, by id among equals. Kept is a Note in an Area of `locked` first, then the oldest.

### Junk

A Note is empty when it has no text as it reads (`visibleText`), no photo, recording or file, none removed whose text stays, no Line and no field of a Login. An empty Note and a Checklist whose every Line is checked are junk unless the Note has a Routine or Reminder, an open Frog, a photo, recording or file, or a Section. A Shopping List whose every Line is struck is no junk: its Lines come back. One group per kind of junk lists its Notes, oldest capture first.

### Import Areas

An import Area is an Area a Note of an Import names as the Area that Import made (`importArea`, ADR 0036), as one of the person's own Devices wrote it, so a mark another person's Device writes makes no Area one. An Import of a folder or of Google Keep writes this mark on every Note; an Import of passwords does not, and its Area, the home the app offers a lock for, is no import Area here. The group names the Area, its name as stored, how many Notes are filed directly in it, and since when: the date of the Area's first entry. It shows while the Area holds Notes and is neither shared nor closed.

## Do it

Later writes nothing. Do it is one batch, and it reads every Note of the group again first, so a group that grew stale does less, never more.

- **Duplicates** (`keepDuplicate`, `keep_duplicate`): nothing is done when the Note to keep is gone, in the trash, merged, shared or empty now. Of the others, those still of the same content, without a Section and outside Shared Areas go: first every Routine and Reminder of each, those of the Notes merged into it included, is moved to the Note kept by a new `note` entry on the Routine, which ADR 0005 never moved before; the Note kept is marked `spawned` when it was not, as spawning marks it. Then every App link to one of them (ADR 0046) in the text of a Note linking to it and in the texts of that Note's Sections is pointed at the Note kept, in a formatted text this version may change and only where this Device may change the Note or Section: each run of characters from the app's scheme, in any case of ASCII letters, up to a blank, a control character or one of `"'()<>[]\|` and the backtick, that reads as a link to one of them is written anew as the link to the Note kept; the rest of the text stays as it was. Last, each of them is moved to the Trash. A Frog stays with its Note.
- **Junk** (`trashJunk`, `trash_junk`): each Note still junk of the group's kind goes to the Trash.
- **Import Area**: the apps open the Area; the cores write nothing.

The Notes come back from the Trash as any Note does. A Routine moved to the Note kept stays there, and a link pointed at it keeps pointing at it: both reach a Note of the same content.

## Consequences

- The search costs one read of every Note and one of the Lines of the lists, the Logins' fields read only for Logins and the Sections only for the Notes found alike or empty; equal content is found with a map, never by comparing every pair.
- The wall clock decides what a day is, so the diary rule needs the apps' wall clock, as the Agenda does.
- A Routine's entries are still judged by the Area of its first `note` entry (ADR 0013): Do it never moves a Routine into or out of a Shared Area, so that Area and the one it moves to are both the person's own.
