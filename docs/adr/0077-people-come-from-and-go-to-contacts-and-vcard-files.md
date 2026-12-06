# People come from and go to contacts and vCard files

Amends ADR 0075 and 0036. People should not have to be typed in by hand (obf-1242, #574, Q8 of 2026-12-06). The phone's contacts are read once and the contacts picked become Persons; vCard files come in and go out on both apps; a Person goes into the phone's contacts; a contact shared from the contacts app becomes a Person. Nothing stays linked: a two-way sync with the system's contacts is out of scope. Both cores read and write vCards alike (`vcards.dart`, `vcards.rs`, the fixtures `vcards.json` and `person-cards`).

## One format crosses: vCard

Every way in goes through one reader of vCard text in the cores, `VCards.read` (`vcards::read`): a file picked, a contact shared from the contacts app, and the phone's own contacts, which the platform hands over as the vCards it writes itself (Android's `CONTENT_VCARD_URI`). The platform code stays small and the mapping lies where the fixtures test it.

- **Read**: vCard 2.1, 3.0 and 4.0. Lines unfolded (a line starting with a space or a tab goes on the one before), Quoted-Printable values with their soft line breaks and a CHARSET of UTF-8 or Latin-1, 2.1's bare parameters (`TEL;CELL:`), groups and Apple's `X-ABLabel`, escapes (`\n`, `\,`, `\;`, `\\`). A file is UTF-8, else Latin-1, a byte order mark left out; one larger than 32 MiB is not read.
- **Mapping**: FN the Name, NOTE the Description; N the name parts (family, given, middle, prefix, suffix); BDAY `YYYY-MM-DD`, `YYYYMMDD`, `--MM-DD` or `--MMDD`, a time after it left out, the year Apple's `X-APPLE-OMIT-YEAR` names as none, a day there is not as none; TEL, EMAIL and ADR in their order, each with its label: the group's `X-ABLabel`, else its types `CELL` "mobile", `HOME` "home", `WORK` "work", `FAX` "fax", `PAGER` "pager", joined by a space; ADR's street, extended address and post office box as the street's lines; the first ORG part the company; TITLE, else ROLE, the role; the first URL the website; PHOTO the picture when it is a JPEG or PNG in the card itself, by ENCODING=b or BASE64 or a `data:` address, never fetched from a link. The first of each wins where a Person holds one. One-line values have their line breaks made spaces.
- **A card naming nobody** (no FN, N, ORG, email or phone number) is skipped and counted. Without FN the name is the name parts, else the company, else the first email, else the first phone number.
- **Write**: one version, **vCard 3.0**, the one address books import most widely: CRLF, lines folded at 75 octets without cutting a character, TEXT escaped. FN, N, ORG, TITLE, BDAY, TEL, EMAIL, ADR, URL, NOTE and PHOTO (`ENCODING=b;TYPE=JPEG` or `PNG`). A birthday without its year is `--MM-DD`, as Android and Google write it. A label of known words goes as TYPE (`mobile`/`cell` CELL, `home` HOME, `work` WORK, `fax` FAX, `pager` PAGER; email and address only home and work); any other label as `itemN.` with `itemN.X-ABLabel`, so it comes back as typed.

## Where they land: the Area for people

Persons made from cards are filed into the Area for people (`PersonCards.peopleArea`, `people_area`): of the Areas with the icon `meetings` that are no Shared Area, the first by name, then id; a Shared Area is never taken, so an address book is never handed to its Members. When there is none it is made as the first Person's offer makes it (ADR 0075), named "People" in the app's language. Each card is one Note of its name and notes, its picture the Note's photo, made a Person, its fields set as the Person page sets them; its birthday through `setBirthday` (`set_birthday`), so it gets its yearly Routine as one typed in does (ADR 0076). Each card is a batch of its own, as an Import writes each Note. It runs as the other Imports do (obf-1061, obf-1078): beside the app on a connection of its own, one Import at a time (one coming meanwhile waits on the phone; its button is greyed on the desktop), its count shown, stopped by Abort on the page Running before its next card, the Persons made staying. Only the reading of the cards is done at once: a thousand cards of 2.8 MB, a hundred of them with a picture, read in about 0.2 s in a test, while writing a thousand Persons took about 40 s.

Unlike the Imports of ADR 0036 there is no new Area per Import and no fill-in: the Area for people is the place for Persons, and an Import of the same contacts again makes them again, as two people of one name are never matched (ADR 0075).

## The phone's contacts

- **Import contacts** (phone only): asks for reading the contacts when it is used, lists them by name, none ticked, reads only the ones ticked, once. The app keeps no link to them.
- **Write to phone** on a Person, and **Write all to phone** for every Person but those of a closed locked Area (phone only): asks for writing the contacts when used and adds each as a new contact, every time, never looking for one added before. On Android it inserts the contact through `ContactsContract` in no account, so it stays on the phone and goes to no cloud account unless the person moves it there.
- **A contact shared from the contacts app** (a `text/x-vcard` or `text/vcard` share, or a `.vcf` file) becomes a Person as a vCard file does, not a Note with an Attachment.
- **Export people as vCard** (both apps): every Person, on the phone but those of a closed locked Area, into one file, `people.vcf`.

## Considered Options

- **Write to phone by Android's insert screen** (`ACTION_INSERT`, no permission, the person saves in the contacts app; rejected: "Write all to phone" would open one screen per Person, and a forgetful person would lose count). The insert through `ContactsContract` asks for the permission once, when it is first used, and writes into no account.
- **Handing a `.vcf` to the contacts app** (rejected: not every contacts app imports a shared file, and it fails silently where none does).
- **Reading the contacts field by field through `ContactsContract`** (rejected: the mapping would live in uncompiled Kotlin, untested; the phone's own vCards go through the reader the fixtures cover).
- **vCard 4.0 for writing** (rejected: 3.0 is the version address books have read longest; whether a given one reads 4.0 was not checked).
- **A new Area per Import, named after the file** (rejected: ADR 0075 made the Area for people the place for Persons).
- **Matching a contact to a Person of the same name** (rejected as in ADR 0075).
- **The labels in the app's language** (rejected for now: labels are free text; the known English words map to vCard types both ways, any other goes as `X-ABLabel` and comes back as typed).

## Consequences

- Importing the same contacts twice makes the Persons twice; the person deletes the copies.
- The phone's own picture of a contact comes with it where the phone puts it into the vCard.
- Write to phone carries no picture.
- The AI port gets no tool for this: Import and Write to phone need the person's pick and the phone's permission; `make_person` and `set_person` already draft Persons.
- The iPhone's side is not built: `Contacts` there would read and write through `CNContactStore`; whether `CNContactVCardSerialization` hands over a contact's notes without Apple's notes entitlement was not checked. The channel's contract is in `contacts_platform.dart`.
- A Pack, a Sent Item, Share to an app, the vault and an AXT export still carry a Person as a Plain Note of its Name and Description (ADR 0075).

## Changes to earlier decisions

- ADR 0075: the Import of contacts and vCards is built, as above; the Area for people is found by its icon.
- ADR 0036: an Import of People lands in the Area for people, not in a new Area, and fills nothing in.
