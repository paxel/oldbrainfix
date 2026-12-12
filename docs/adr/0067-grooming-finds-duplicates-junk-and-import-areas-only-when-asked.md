# Grooming finds duplicates, junk and import Areas only when asked, and changes nothing without Do it

Amends ADR 0005, 0036 and 0046. People who forget things keep the same text in several places, leave empty Notes behind and never empty the Area an Import made (obf-1209, #533). The place Grooming finds these and shows them group by group; obf-1210 (#534) adds older versions, conflict copies and one subject spread over several Notes to the same place. Both cores find the same groups and write the same entries for Do it (`grooming.dart`, `grooming.rs`, the fixture `grooming`).

## Only when asked

Nothing is stored for Grooming and nothing runs for it in the background: the apps call the search when the place is opened, and its result is gone when the place is left. The search reads the store once (`Grooming.search`, `Grooming::search`), with three things the apps give:

- `closed`, the locked Areas not open now, as every read takes it: their Notes are left out. The apps ask for the fingerprint or PIN first and pass the locked Areas the person did not open.
- `locked`, the Areas with an Area Lock, which the phone keeps per Device and the desktop does not have: a group keeps a Note of such an Area first.
- `stop`, asked after the Notes are read, between the Notes and between the groups; once it says so, the search ends with nothing (null, `None`). The phone may run the search in an isolate; it reads only the store.

It reads the person's own Notes: those filed nowhere and those of an Area that is not shared, neither in the trash nor merged. A Note of a Shared Area takes no part: trashing it would trash it for everyone, and keeping it would move a Reminder of a private Note into the Area.

## Groups

A group is one of a closed set of kinds, a sealed class in Dart and an enum in Rust (`GroomingGroup`); obf-1210 adds older versions (`OlderVersions`) and Notes of one subject (`OneSubject`), in Dart both a `MergeGroup`. The search gives the duplicates first, by the capture of the Note each keeps, oldest first; then the junk, empty Notes before Checklists with every Line checked; then the import Areas by when they were made, by id among equals; then the older versions and last the Notes of one subject, each by the capture of the Note it keeps, oldest first.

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

### Older versions and one subject

Amended by obf-1210 (#534). These groups are of Plain Notes of a text known here; a Login (obf-1216), a Checklist, a Shopping List, a Tally and a Session take part in none, as a Section shows neither Lines, fields nor entries. A Note that is junk, or of the same content as another (a duplicate, or a diary's same entry), takes part in none either: exact duplicates are found once, as duplicates. The app's own Conflicts, two versions of one field (ADR 0011), are no older versions; they are answered where they show.

Each rule below joins two Notes; a group is every set of two or more Notes joined, directly or through others, so a Note is in one group only. The versions are joined first and leave the rest to the subjects. Each group names why it was found, the first reason in the order given that joined two of its Notes.

What is compared is the Note's text as it reads (`visibleText`), its lines without the blanks and control characters of ASCII at their ends, empty lines and lines said before left out. Its name is its first line, and its title that name folded as search folds it (`Findings.fold`, `findings::fold`) and cut into words: a word is each run of characters that are ASCII digits and small letters, or characters from "À" on but "×", "÷", U+2000 to U+2BFF, U+3000 to U+303F, U+FE10 to U+FE6F, U+FF00 to U+FF0F, U+1F000 to U+1FAFF and U+FFFD, so no table of Unicode, which the platforms do not share, decides it (`Grooming.words`, `grooming::words`). The title is its words apart by one blank, so case, accents, punctuation and blanks do not count.

**Older versions** (`VersionWhy`):

- **Named as a copy** (`copyName`): the name without the marks of a copy (`uncopied`), taken off its end or start up to four times, is the title of another Note; for a conflict's copy, a name with "conflict" or "konflikt", also without the date or time at its end (its last ASCII digits, blanks, `.`, `-`, `_`, `/` and `:`), so "Tax 2025 (1)" is no copy of "Tax". A title more than five Notes have is a kind of Note and no copy's original. The marks are "sync-conflict" and all after it, as Syncthing names a file; brackets at the end around a text with "conflict" or "konflikt", as Dropbox's "(conflicted copy 2026-08-18)" or "18-08-2026 (conflict 2)", around a number from 1 to 99, as "(1)", or around "copy" or "kopie", with or without such a number; "copy" or "kopie" at the end after a blank, "-", "_" or a dash, with or without such a number; "copy of " or "kopie von " at the start. "Conflict with landlord", "Photocopy" and "Chapter 2" are no copies. An Import names a Note by its file's name, its first line, so a file's conflict copy is found so too.
- **Most lines in another** (`lines`): a Note of at least three lines, of which at least 80 % are lines of another Note with as many lines or more. The count is in whole numbers, five times the lines held against four times the lines.

**One subject** (`SubjectWhy`):

- **Title** (`title`): Notes of two lines or more with the same title of four characters or more.
- **Tags** (`tags`): Notes with the same set of two or more tags, as the tag tree reads them (ADR 0032).
- **Words** (`words`): Notes with five rare words in common, or with three and at least half the rare words of the one with fewer. A word is rare when it has four characters or more and is in two to *n* of the Notes the subjects read, *n* being 2 % of their number, at least 2 and at most 10.

A title or a set of tags more than five Notes have is a kind of Note, such as "Meeting" or "#work", and joins none of them. The diary rule holds for titles and tags: two Notes in one place, captured on different days of the wall clock, are a diary's entries and are not joined by them, while a copy's name, most lines and rare words join them still, as these are no diary's daily repetition.

The group lists its Notes, the one Do it keeps first, then the others oldest capture first, by id among equals. Kept is a Note in an Area of `locked` first, then the newest capture, by id among equals.

## Do it

Later writes nothing. Do it is one batch, and it reads every Note of the group again first, so a group that grew stale does less, never more.

- **Duplicates** (`keepDuplicate`, `keep_duplicate`): nothing is done when the Note to keep is gone, in the trash, merged, shared or empty now. Of the others, those still of the same content, without a Section and outside Shared Areas go: first every Routine and Reminder of each, those of the Notes merged into it included, is moved to the Note kept by a new `note` entry on the Routine, which ADR 0005 never moved before; the Note kept is marked `spawned` when it was not, as spawning marks it. Then every App link to one of them (ADR 0046) in the text of a Note linking to it and in the texts of that Note's Sections is pointed at the Note kept, in a formatted text this version may change and only where this Device may change the Note or Section: each run of characters from the app's scheme, in any case of ASCII letters, up to a blank, a control character or one of `"'()<>[]\|` and the backtick, that reads as a link to one of them is written anew as the link to the Note kept; the rest of the text stays as it was. Last, each of them is moved to the Trash. A Frog stays with its Note.
- **Junk** (`trashJunk`, `trash_junk`): each Note still junk of the group's kind goes to the Trash.
- **Import Area**: the apps open the Area; the cores write nothing.
- **Older versions and one subject** (`mergeGroup`, `merge_group`): nothing is done when the Note to keep is gone, in the trash, merged, shared or of another kind now. Of the others, those whose text reads as when they were found, of the group's kind, outside Shared Areas and this Device's to change are merged into the one kept, as Merge does (`mergeAll`, `merge_all`): each becomes a Section of it with its own Sections, and its Routines, Reminders and Frogs show under it as those of any Note merged do (ADR 0005); no Routine is written, so undoing the Merge gives them back. First every App link to one of them is pointed at the Note kept as for duplicates, in the texts of the Notes merged too, which show as Sections.

The Notes come back from the Trash as any Note does, and a Note merged by Do it stands alone again by undoing its Merge. A Routine moved to the Note kept stays there, and a link pointed at it keeps pointing at it: both reach a Note of the same content.

## Consequences

- The search costs one read of every Note and one of the Lines of the lists, the Logins' fields read only for Logins and the Sections only for the Notes found alike or empty; equal content is found with a map, never by comparing every pair.
- The older versions and the subjects compare no pair of Notes either: a copy's name looks up the titles in a map; most lines are counted only against the Notes a line of the Note is in, a line more than 20 Notes have finding none, though it counts; titles and tags are maps of their Notes; and rare words are in ten Notes at most, so the pairs counted for them stay few however many Notes there are.
- The wall clock decides what a day is, so the diary rule needs the apps' wall clock, as the Agenda does.
- A Routine's entries are still judged by the Area of its first `note` entry (ADR 0013): Do it never moves a Routine into or out of a Shared Area, so that Area and the one it moves to are both the person's own.

Amended by obf-1216 (#542): Logins are never offered to merge. Merged, a Login shows as a Section of another, fills nothing and offers its passkeys no more, and Logins that share a username and a site are as often two accounts as one; only an exact copy, every field the same, is offered as a duplicate to delete.

Amended by obf-1221 (#547): Areas and Topics of one name. Since ADR 0069 a name is refused where it is given, but a duplicate still arrives by sync, a Shared Area, a Pack or an Import, and Grooming offers to bring the two together.

- **The group** (`SameName`, `GroomingGroup::SameName`), last in the search: two Areas, or two Topics of one Area, whose names are one by the key of ADR 0069 (`Places.nameKey`, `places::name_key`). It names the place kept (`keep`), the other (`other`), the Area of two Topics (`areaId`, none for two Areas), the kept one's name as stored, and whether Do it may merge them (`mergeable`). Three of one name are two groups, each with the one kept. Kept is a help Area first, as its Notes go to it by its id and it would come back, then the one first written, by the earliest `$type` entry of the place in the log, one the log does not date last, by id among equals (`Places.byAge`, `Places::by_age`). The groups of two Areas come first, then those of Topics Area by Area, in that order of their places. The Topics of an Area of `closed` are not looked at; the Areas are, as their names show in the Areas list while locked.
- **Mergeable** (`Places.mayMerge`, `Places::may_merge`): the two are of one kind and one name, two Topics in one Area; this Device manages their Areas; the store is no Legacy space (ADR 0066); and two Areas are shared alike (`sameSharing`, `same_sharing`): both with nobody, or both with the same Devices, each holding the same grant, its person and role, and none a grant that needs a newer version (ADR 0034). Equal Devices, not only equal people, keep every rule of ADR 0013 as it was: a Note moved from one to the other stays its writer's, and no Device gains or loses it. Two Areas are not mergeable either when one is in `locked`, as the Rust core holds no Area Locks and the apps pass them. A group that is not mergeable names the clash; the apps offer Rename.
- **Do it** (`Places.mergePlace`, `Places::merge_place`), one batch, refused with an error where `mayMerge` says no, so a turned round offer or the AI port cannot pass by these rules. Every Note whose place is the one merged, in the trash and merged ones too, is filed into the one kept, so none comes back into a place that is gone. Of two Areas, each Topic of the other, the first written first, either goes into the Area kept by a new `area` entry, or, when a Topic of the kept Area, or one moved there before it, has its name, merges into the first written of them as two Topics do. The Area kept is Hidden from AI afterwards when the other carried the mark (ADR 0049). Last, the place merged is deleted, its `$type` written null as Delete writes it. The place kept keeps its name, colour and icon. A star or a place in the person's order of the place gone is not written away: both read past a place that is gone, as after Delete, and an AI Task may write neither. The offer can be turned round: the apps call the merge with the two the other way.
- **The AI port** (ADR 0026) drafts the same with `merge_places` (`id`, `into`), refused for a place that is or holds something Hidden from AI, as `delete_place` is.

Amended by obf-1250 (#565): see ADR 0083. Empty Areas and Topics are one more group (`EmptyPlaces`, `GroomingGroup::EmptyPlaces`), last in the search, and Do it deletes the ones left ticked (`deleteEmpty`, `delete_empty`).

Amended by obf-1282 (#610): Persons that are one. Join (ADR 0087) makes one Person of two, and Grooming offers the pairs an Import would take for one, so a contact imported beside a Person typed by hand is found.

- **The group** (`SamePerson`, `GroomingGroup::SamePerson`), after the Notes of one subject, in the section Same Person (`samePerson`), which is not ticked at first: Persons whose Names are one by the Import's match (`PersonCards.matchedName`, `vcards::matched_name`) and which are one by its rule (`PersonCards.samePerson`, `vcards::same_person`, obf-1270): a phone number or email address in common, or neither holding any. The rule is the Import's own, so Grooming and the Import agree; Persons are bucketed by Name first, so no pair of different Names is compared. Persons joined so pair by pair are one group, of at most 10 as the Notes of one subject; the one kept is a Person in a locked Area first, then the oldest, the others oldest capture first. A Person found as an exact copy, or as junk, takes no part, as it is offered as a duplicate.
- **Do it** opens Join for the first two in the apps, which joins the second into the first, at once where no field differs; the group then shows the rest and goes once one is left. The core writes nothing for it: Join does, with its own refusals and Undo.
