# A Login is a kind whose secrets lie in fields of its Note, never in its text

Amends ADR 0030, 0038, 0048, 0050, 0062 and 0063. Old Brain Fix keeps the person's passwords with the rest of their data (obf-1195, #519): a Login is a kind of Note (ADR 0038) with its addresses and apps, its username, its password, its one-time code (obf-1196) and its passkeys (obf-1198), synced end to end as every Note is (ADR 0003, 0012). Both cores read and write it alike (`logins.dart`, `logins.rs`).

## How a Login is stored

The kind lies in the Note's `kind`, as a list's does (ADR 0030): `login:<making id>`, a fresh id each time it is made one, null for a Plain Note again. A Note is therefore at most one of a list and a Login, and a version that does not know Logins reads `login:` as a list it does not know: it shows a Plain Note of the Login's name and description, and makes no list or Tally of it, since its `kind` is taken. `NoteKinds.of` (`NoteKind::of`) reads a Tally first, then a Session, then the list or Login the `kind` names.

Its name and description are the Note's text, as for every kind (ADR 0038). Its other parts are fields on the entity of the Note, each going by latest wins on its own:

- `login:username`: the username, one line, trimmed.
- `login:password`: the password, one line, as typed.
- `login:addresses`: the addresses, one a line, in their order: a web address or a domain as typed, an Android app as `androidapp://` and its package, as Bitwarden and KeePass write them for an app.
- `login:otp`: the one-time code's secret as its `otpauth://` link, the algorithm, digits and period in it (obf-1196).
- `login:passkey@<credential id>`: one passkey each, its value as obf-1198 writes it, null once removed.

A field that is empty is null. A value of more than one line is refused. The fields are sealed under the Area's key and travel wherever the Note goes: sync, the shared folder, bundles and Backups carry them as every entry (ADR 0003, 0012, 0016). Lying on the Note, they are changed as the Note is: by its author or a Manager of its Area (ADR 0013), so what another person's Device writes to them in a Shared Area counts only as the roles allow, and in no other Area at all. A Login may lie in a Shared Area with its passkeys and codes; no rule beyond the Area's applies.

## From a Plain Note and back

The kind badge makes a Plain Note a Login (`Logins.make`, `make`), where a list could be made: a Note in the lists, of a text known here and not code, that is no list, Tally or Session yet, by whoever may change it. Each line of the text is read as it shows, in a formatted text without its marks (`Markdown.plain`), so `**pass:** ||geheim||` reads as `pass: geheim`:

- A line starting with a label and a colon fills its field, the label in any case of its ASCII letters and with spaces around it: `user`, `username`, `login`, `email`, `e-mail`, `benutzer` and `benutzername` the username; `pass`, `password`, `pw`, `pwd`, `passwort` and `kennwort` the password; `otp` and `totp` the one-time code; `url`, `web`, `website` and `site` an address; `app` an app's, its package after `androidapp://` unless it has a scheme of its own. Several labels go on one line, a comma before each further one, as the person writes `user: emil, pass: link->locked/emailpass.md`; a comma before words that are no label stays in the value.
- A line that is a web address alone (`http://` or `https://`, as the text's addresses are found, ADR 0033), an app's (`androidapp://…`) or a one-time code's link (`otpauth://…`) fills that.
- The first line filling the username, the password or the one-time code fills it. A later one, a line whose label has no value and a line holding a field already filled stays in the description as written, so nothing typed is lost.
- The first line not blank is the name unless it fills a field; without such a line the name is the host of the first address that is no app's, without `www.`, so a Login made of an address and a password is not nameless. The other lines, as stored, are the description, without blank lines at its ends.

The text is written once, its name and description in the format it was in; the fields are written in the same batch, the kind first, and the Note leaves Unsorted, as a list does.

Back to a Plain Note (`Logins.toPlain`, `to_plain`), the fields become lines again under the name: `user: …`, `pass: …`, `otp: …`, each address on a line of its own, a web address or an app's as it is and any other after `url: `, then the description. In a formatted text each value is escaped so it reads as itself (`Markdown.escape`), and the password and the one-time code are Covered text (ADR 0062) unless they start or end with a space; a plain text keeps them as typed, as the person wrote them before it was a Login. The username, password, one-time code and addresses are then written null and the kind with them. The passkeys, which no line can hold, stay on the Note and come back when it is made a Login again; until then nothing shows or uses them. Made again, the text reads back as the same Login (the fixture `logins.json`).

## The secrets stay out of the text

The password, the one-time code and the passkeys never lie in the Note's text while it is a Login, so nothing that reads the text sees them: cards, the Agenda, notifications, the calendar, Search, Ask, the History's texts and every export.

- Search (ADR 0048) finds a Login by its name, its description, its username and its addresses, never by its password, one-time code or passkey. The index reads `login:username` and `login:addresses` beside the texts; its version goes to 3, so an index an earlier version built takes them in from the start.
- Ask's read tools (ADR 0051, 0058, 0063) name a Login's kind `login` and hand out its name, description, username and addresses under `login`, with only whether it holds a password, a one-time code and a passkey (`hasPassword`, `hasOneTimeCode`, `hasPasskey`), so the bot can say which Login has none or lead to the Login whose password the person needs, as they do in their own Notes with a link to a locked Note. `find_notes` matches the username and addresses, never a secret. The fields are allow-listed: a field added later goes to the AI only when a tool names it.
- The History (#193) lists each change of the username, the addresses, the password and the one-time code with the values before and after it. The password and the one-time code are marked secret (`NoteChange.secret`, `NoteChangeKind::secret`): the apps show them covered until they are tapped, as Covered text, and never in a list. So a password lost to a later edit from another Device, which latest wins hides, is found again there. The text a Plain Note had before it was made a Login stays in its History as every earlier text does, its `pass:` line with it.
- The passkeys' changes are left to obf-1198.

## Exports

Until obf-1200 asks whether a Login's secrets go along, every export carries a Login as its text alone, its name and description, as a Plain Note: Save as Markdown, Export as Pack, Export as AXT file, the vault (ADR 0050), Copy text, Share and Send to a person. No username, address, password, one-time code or passkey leaves this way, and the copy is a Plain Note. The Backup is no export: it holds the log, and so everything (ADR 0016).

## The Area for passwords

When the first Login is made, the apps offer an Area for passwords, as the person keeps theirs in an Area with a lock (`Logins.offersPasswordsArea`, `offers_passwords_area`: the Login is the only one in the lists, and neither it nor its Area is Hidden from AI). Taking the offer (`makePasswordsArea`, `make_passwords_area`) makes the Area under the name the app gives in its language, with the icon `key`, marks it Hidden from AI (ADR 0049) and files the Login into it, all in one batch, the same entries from both cores. The phone then locks it with the Area Lock when a PIN is set, and says whether it did; the desktop has no Area Locks.

## The password generator

`generatePassword` (`generate_password`) makes a password of 20 characters unless told otherwise (4 to 128), from letters, digits and signs, each kind switched on or off, at least one on. Each character is drawn alike from the kinds switched on by the system's secure random source (`Random.secure`, `getrandom` with rejection of the bytes that would favour some), and the password is drawn again until it holds one of each kind, as sites ask. The signs are `!#$%&*+-.:=?@^_~`: none that a text, a table or a shell reads as a mark, so a generated password goes into Covered text, a line of a Plain Note and a CSV file as it is. The characters are the same in both cores (`logins.json`); the passwords are random and no fixture holds them.

## Considered Options

- The password as Covered text in the Note's text, a Plain Note with lines (rejected: ADR 0062 hands covered text to search and the AI as plain text, so the bot and every export would carry the password; it stays the person's own way for Notes that are no Login).
- One JSON value holding all of a Login's fields (rejected: a username changed on the phone and a password on the desktop would meet as one value and one would be lost; each field going by latest wins keeps both).
- The kind as a field of its own beside `kind` (rejected: a Note could then be a list and a Login at once, and an older version would make a list of a Login).
- The password a Conflict unit as the text is (ADR 0011) (rejected for now: the Conflict screens show both versions side by side and would show the password; the History keeps every value and shows them covered instead).
- The History saying only that the password changed (rejected: a password overwritten by mistake, or changed on a site that kept the old one, could not be found again).
- Refusing to turn a Login with a passkey back into a Plain Note (rejected: the passkey stays on the Note and comes back with the Login, so nothing is lost and nothing has to be removed first).
- The secrets in every export, or the username and addresses in them now (rejected: obf-1200 asks first; until then nothing beyond the text leaves).
- A sign set with every ASCII sign (rejected: `|`, `\`, quotes, brackets and spaces are marks in Markdown, tables, CSV or a shell, and some sites refuse them).

## Consequences

- A Login read by a version before it shows as a Plain Note of its name and description, which that version makes no list or Tally of; its fields wait in the log.
- Search reads the username and addresses beside the texts, and every Device builds its index anew once.
- A Plain Note made a Login keeps its earlier text, with its password lines, in its History and the log; the person removes it there no more than any earlier text.
- A Plain Note turned back from a Login holds its passkeys unseen until it is a Login again.
- Copies and exports of a Login are Plain Notes of its name and description until obf-1200.
- A Login made of a text without a name line and without a web address has an empty name until one is typed; where only its words fit, in a row or an alarm, it goes by its kind (`Wordless.login`), as a list without a Name does (#309).

## Changes to earlier decisions

- ADR 0030: the Note's `kind` names a Login too, `login:<making id>`; it is no list, and the lists' checks of it read it as taken.
- ADR 0038: the Login is a kind, read after the Tally and the Session; the kind badge offers it from a Plain Note and a Plain Note from it.
- ADR 0048: the index reads a Login's username and addresses, version 3.
- ADR 0050: the vault writes a Login as its text alone until obf-1200.
- ADR 0062: a Login's password and one-time code go back into a formatted text as Covered text; a Login's own secrets are no covered text and so are not read as plain text.
- ADR 0063: `read_note` hands out a Login's username and addresses and whether it holds its secrets, `find_notes` matches its username and addresses, and neither ever hands out its password, one-time code or passkey.
