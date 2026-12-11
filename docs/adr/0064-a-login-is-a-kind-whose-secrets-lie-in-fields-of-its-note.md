# A Login is a kind whose secrets lie in fields of its Note, never in its text

Amends ADR 0009, 0030, 0038, 0043, 0048, 0050, 0056, 0062 and 0063. Old Brain Fix keeps the person's passwords with the rest of their data (obf-1195, #519): a Login is a kind of Note (ADR 0038) with its addresses and apps, its username, its password, its one-time code (obf-1196) and its passkeys (obf-1198), synced end to end as every Note is (ADR 0003, 0012). Both cores read and write it alike (`logins.dart`, `logins.rs`).

## How a Login is stored

The kind lies in the Note's `kind`, as a list's does (ADR 0030): `login:<making id>`, a fresh id each time it is made one, null for a Plain Note again. A Note is therefore at most one of a list and a Login, and a version that does not know Logins reads `login:` as a list it does not know: it shows a Plain Note of the Login's name and description, and makes no list or Tally of it, since its `kind` is taken. `NoteKinds.of` (`NoteKind::of`) reads a Tally first, then a Session, then the list or Login the `kind` names.

Its name and description are the Note's text, as for every kind (ADR 0038). Its other parts are fields on the entity of the Note, each going by latest wins on its own:

- `login:username`: the username, one line, trimmed.
- `login:password`: the password, one line, as typed.
- `login:addresses`: the addresses, one a line, in their order: a web address or a domain as typed, an Android app as `androidapp://` and its package, as Bitwarden and KeePass write them for an app.
- `login:otp`: the one-time code's secret as its `otpauth://` link, the algorithm, digits and period in it, or as the secret alone, as given (obf-1196); see One-time codes below.
- `login:passkey@<credential id>`: one passkey each, its value as obf-1198 writes it, null once removed.

A field that is empty is null. A value of more than one line is refused. The fields are sealed under the Area's key and travel wherever the Note goes: sync, the shared folder, bundles and Backups carry them as every entry (ADR 0003, 0012, 0016). Lying on the Note, they are changed as the Note is: by its author or a Manager of its Area (ADR 0013), so what another person's Device writes to them in a Shared Area counts only as the roles allow, and in no other Area at all. A Login may lie in a Shared Area with its passkeys and codes; no rule beyond the Area's applies.

## From a Plain Note and back

The kind badge makes a Plain Note a Login (`Logins.make`, `make`), where a list could be made: a Note in the lists, of a text known here and not code, that is no list, Tally or Session yet, by whoever may change it. Each line of the text is read as it shows, in a formatted text without its marks (`Markdown.plain`), so `**pass:** ||geheim||` reads as `pass: geheim`:

- A line starting with a label and a colon fills its field, the label in any case of its ASCII letters and with spaces around it: `user`, `username`, `login`, `email`, `e-mail`, `benutzer` and `benutzername` the username; `pass`, `password`, `pw`, `pwd`, `passwort` and `kennwort` the password; `otp` and `totp` the one-time code; `url`, `web`, `website` and `site` an address; `app` an app's, its package after `androidapp://` unless it has a scheme of its own. Several labels go on one line, a comma before each further one, as the person writes `user: emil, pass: link->locked/emailpass.md`; a comma before words that are no label stays in the value.
- A line that is a web address alone (`http://` or `https://`, as the text's addresses are found, ADR 0033), an app's (`androidapp://…`) or a one-time code's link (`otpauth://…`) fills that.
- The first line filling the username, the password or the one-time code fills it. A later one, a line whose label has no value and a line holding a field already filled stays in the description as written, so nothing typed is lost.
- The first line not blank is the name unless it fills a field; without such a line the name is the host of the first address that is no app's, without `www.`, so a Login made of an address and a password is not nameless. The other lines, as stored, are the description, without blank lines at its ends.

The text is written once, its name and description in the format it was in; the fields are written in the same batch, the kind first, and the Note leaves Unsorted, as a list does.

**Make a Login…** (obf-1287, `Logins.makeWith`, `make_with`) makes it so too, and in the same batch then writes the web address, the username and the password the person picked among the Note's lines or typed: each line as it shows, trimmed, blank lines and repeats left out (`loginLines`, `login_lines`), a line with a label giving the value it fills that field with (`loginLineValue`, `login_line_value`). Its fields start on what the kind badge fills them with, so taken as they start it writes what the badge writes; the further addresses read from the text stay after the first. The first line of the text the password comes from, one that shows as it or whose label fills the password with it, leaves the text in the same batch, so the password never lies there; a line picked for the username or the address stays. A value read from a line that the person replaces has left the text as with the badge and stays in the Note's History. Nothing new is stored.

Back to a Plain Note (`Logins.toPlain`, `to_plain`), the fields become lines again under the name: `user: …`, `pass: …`, `otp: …`, each address on a line of its own, a web address or an app's as it is and any other after `url: `, then the description. In a formatted text each value is escaped so it reads as itself (`Markdown.escape`), and the password and the one-time code are Covered text (ADR 0062) unless they start or end with a space; a plain text keeps them as typed, as the person wrote them before it was a Login. The username, password, one-time code and addresses are then written null and the kind with them. The passkeys, which no line can hold, stay on the Note and come back when it is made a Login again; until then nothing shows or uses them. Made again, the text reads back as the same Login (the fixture `logins.json`).

## One-time codes

A Login computes the one-time codes of its second factor by the time (TOTP, RFC 6238) from the value of `login:otp` (obf-1196), an `otpauth://` link or a secret alone; both cores read the link and compute the codes alike (`one_time_codes.dart`, `one_time_codes.rs`, the fixture `one_time_codes.json`).

- The link is the Key Uri Format of Google Authenticator, `otpauth://totp/<label>?secret=…&issuer=…&algorithm=…&digits=…&period=…`, as a site's QR code holds it. The scheme, the kind and the parameters' names go in any case. The label is `%`-decoded and split at its first colon into the issuer and the account, each without spaces at its ends; the `issuer` parameter goes before the label's. Parameter values are `%`-decoded with `+` a space; each decoded part leaves out a byte order mark at its start, as Dart's UTF-8 decoder does; the first of a name counts, and an empty one counts as none.
- The secret is base32 (RFC 4648) in any case, with spaces anywhere and `=` padding at its end; bits short of a byte at its end are left out, so a secret of any length reads. The algorithm is SHA1, SHA256 or SHA512, SHA1 unless named; a code has 6 or 8 digits, 6 unless named, as the format allows; the period is 1 to 300 seconds, 30 unless named.
- A code is the HMAC (RFC 2104) of the count of periods since 1970 as 8 bytes, big-endian, truncated as RFC 4226 says and written with zeros in front; the apps show it with the seconds it still holds. A time before 1970 counts as 1970.
- What is no such code is refused with its reason (`OneTimeCodeProblem`): another address, a broken `%` escape or a label or value that is no UTF-8; a counter-based code (`hotp`); another kind; no secret or one that is no base32; another algorithm; other digits; a period out of range. The period is checked before anything is divided by it, since another person's Device may write the link of a Login in a Shared Area (ADR 0013).
- A secret alone reads as a code with the defaults, no issuer and no account. The apps take a link pasted or scanned and keep it as given, trimmed, so nothing in it is lost; one holding a line break is refused, as a Login's field holds one line. A secret alone, as the desktop takes it typed, becomes a link of its own under the Login's name, `%`-encoded but for letters, digits and `-._~`, its secret in capitals without spaces and padding, with the defaults (`OneTimeCode.linkOf`, `link_of`). The value of an `otp:` line of a text made a Login stays as written: it gives a code when it reads as a link or a secret alone, and none otherwise, without being lost (`Logins.oneTimeCodeOf`, `one_time_code_of`).
- The link is a secret as the password is (see below): neither it nor its codes go to Ask or Search, nor to an export unless the person says so (see Exports), and its History is covered. The cores never hand out the secret's bytes and do not show them when printed.

## The secrets stay out of the text

The password, the one-time code and the passkeys never lie in the Note's text while it is a Login, so nothing that reads the text sees them: cards, the Agenda, notifications, the calendar, Search, Ask and the History's texts. An export takes them only as Exports says.

- Search (ADR 0048) finds a Login by its name, its description, its username and its addresses, never by its password, one-time code or passkey. The index reads `login:username` and `login:addresses` beside the texts; its version goes to 3, so an index an earlier version built takes them in from the start.
- Ask's read tools (ADR 0051, 0058, 0063) name a Login's kind `login` and hand out its name, description, username and addresses under `login`, with only whether it holds a password, a one-time code and a passkey (`hasPassword`, `hasOneTimeCode`, `hasPasskey`), so the bot can say which Login has none or lead to the Login whose password the person needs, as they do in their own Notes with a link to a locked Note. `find_notes` matches the username and addresses, never a secret. The fields are allow-listed: a field added later goes to the AI only when a tool names it.
- The History (#193) lists each change of the username, the addresses, the password and the one-time code with the values before and after it. The password and the one-time code are marked secret (`NoteChange.secret`, `NoteChangeKind::secret`): the apps show them covered until they are tapped, as Covered text, and never in a list. So a password lost to a later edit from another Device, which latest wins hides, is found again there. The text a Plain Note had before it was made a Login stays in its History as every earlier text does, its `pass:` line with it.
- The passkeys' changes are left to obf-1198.

## Exports

An export that holds Logins asks once whether their secrets go along (obf-1200, #524, Q41 (c)), "No" picked at the start; the answer holds for every Login of that export. The exports are Copy text, Share to an app, Send to a person (a Sent Item), Export as Pack…, Export as AXT file…, Save as Markdown… and the vault (ADR 0050), from a Note, a selection, a Topic or an Area. The Backup is no export: it holds the log, and so everything (ADR 0016), and the Notes taken back from a Backup (ADR 0043, #285) come back whole. The Pack of Notes sent with feedback (#214) never carries a password or a one-time code, and nothing there asks.

One rule writes a Login out (`loginExportText`, `login_export_text`): its text as it shows with its fields as lines, as it goes back to a Plain Note (above), its username and addresses always, its password and one-time code only with the answer "Include them"; never its passkeys, which no line holds and whose value obf-1198 defines. `Logins.exportText` (`export_text`) gives it for a Note that is a Login; `holdsLogins` (`holds_logins`) counts the Logins among the Notes of an export, each once, and the apps ask while it is more than 0.

- **Copy text, Share to an app and Save as Markdown…** hand along the export text in place of the Note's own (`NoteShare.of` with `text`, `share::login_share`), so in a formatted text the password and the one-time code are Covered text there and in the HTML beside it.
- **Export as AXT file…**: AXT's `Note` and `Task` have no field for a password (ADR 0056), so the record's `text`, or a `Task`'s `notes`, is the export text; its `title` and `tags` stay those of the Note's own text, so a `#` in a password or an address makes no Tag. Another app, and Old Brain Fix taking the record, gets a Plain Note of these lines, which the kind badge makes a Login again.
- **A Pack and a Sent Item** carry a Login's fields under `login` in its Note: `{"addresses":[…],"otp":…,"password":…,"username":…}`, keys sorted, those it lacks left out, `password` and `otp` only with the answer. The kind is told by `login` being there, so the bytes of every other Note stay as they were, and a version before obf-1200 reads the Note as a Plain Note of its name and description and leaves `login`. The receiver checks it as a Login's fields are checked: each value a text of one line, not empty, the addresses a list of such texts; anything else, or `login` beside a list's Lines, a Tally's fields or a Session, makes the file no Pack (`NotAPack`) or no Sent Item. A Pack's Note added and a Sent Item accepted new land as a Login of a new making with the fields they carry, written after the Note's files, as `Logins.make` writes them, not spawned (`LoginFields`). An update of a Sent Item leaves the fields of the Login accepted before as they are here, as its receiver may have changed them, and its preview names no change of them; its text, Sections and Routines go as before (ADR 0009). The fixture `login-exports` holds every export without and with the secrets and what the receiver writes, the same from both cores.
- **The vault** (ADR 0050) gives a Login's file the properties `kind: "login"` and `login`, the same object with the secrets only with the answer, and draws its fields as lines for the other tool after its text. A rebuild makes it a Login of them again; one whose `login` is no Login's fields stays a Plain Note of its text.

## The Area for passwords

When the first Login is made, the apps offer an Area for passwords, as the person keeps theirs in an Area with a lock (`Logins.offersPasswordsArea`, `offers_passwords_area`: the Login is the only one in the lists, and neither it nor its Area is Hidden from AI). Taking the offer (`makePasswordsArea`, `make_passwords_area`) makes the Area under the name the app gives in its language (since obf-1220 the first free name after it when an Area is called so already, "Passwords (2)", ADR 0069), with the icon `key`, marks it Hidden from AI (ADR 0049) and files the Login into it, all in one batch, the same entries from both cores. The phone then locks it with the Area Lock when a PIN is set, and says whether it did; the desktop has no Area Locks.

An Import of passwords (obf-1199, ADR 0036) writes Logins of the same fields and kind, and offers the new Area it made so: `offersPasswordsAreaFor` (`offers_passwords_area_for`) while it is there, not shared and not Hidden from AI; `makePasswordsAreaOf` (`make_passwords_area_of`) gives that Area the icon `key` and marks it Hidden from AI in one batch, and the phone locks it as above. It keeps its name, and nothing is filed.

## The password generator

`generatePassword` (`generate_password`) makes a password of 20 characters unless told otherwise (4 to 128), from letters, digits and signs, each kind switched on or off, at least one on. Each character is drawn alike from the kinds switched on by the system's secure random source (`Random.secure`, `getrandom` with rejection of the bytes that would favour some), and the password is drawn again until it holds one of each kind, as sites ask. The signs are `!#$%&*+-.:=?@^_~`: none that a text, a table or a shell reads as a mark, so a generated password goes into Covered text, a line of a Plain Note and a CSV file as it is. The characters are the same in both cores (`logins.json`); the passwords are random and no fixture holds them.

## Considered Options

- The password as Covered text in the Note's text, a Plain Note with lines (rejected: ADR 0062 hands covered text to search and the AI as plain text, so the bot and every export would carry the password; it stays the person's own way for Notes that are no Login).
- One JSON value holding all of a Login's fields (rejected: a username changed on the phone and a password on the desktop would meet as one value and one would be lost; each field going by latest wins keeps both).
- The kind as a field of its own beside `kind` (rejected: a Note could then be a list and a Login at once, and an older version would make a list of a Login).
- The password a Conflict unit as the text is (ADR 0011) (rejected for now: the Conflict screens show both versions side by side and would show the password; the History keeps every value and shows them covered instead).
- The History saying only that the password changed (rejected: a password overwritten by mistake, or changed on a site that kept the old one, could not be found again).
- Refusing to turn a Login with a passkey back into a Plain Note (rejected: the passkey stays on the Note and comes back with the Login, so nothing is lost and nothing has to be removed first).
- The secrets in every export, or the username and addresses in them before obf-1200 (rejected: an export asks first, "No" picked).
- "Include them" picked at the start (rejected, Q41 (c): the answer given without reading must keep the password at home).
- Asking for each Login (rejected: an Area of forty Logins would ask forty times; one answer goes for the whole export).
- Asking at Save… of the Pack's tree, over the Notes ticked (rejected for now: asked before the tree opens, both apps ask at one place for every export, and the tree then shows only what goes).
- A Login's fields as lines of its text in a Pack and a Sent Item (rejected: the receiver would hold a Plain Note to make a Login by hand; as fields it lands as the Login it was).
- An update of a Sent Item writing the Login's fields again (rejected for now: the receiver's own change would be lost without a word, as no preview names it).
- The passkeys with "Include them" (left to obf-1198, which defines what a passkey's value is).
- Counter-based codes (HOTP) beside TOTP (rejected: their counter would have to move on every Device at once, and a latest-wins field loses counts; sites give TOTP).
- Codes of 7 digits, or of any number of digits (rejected: the Key Uri Format allows 6 and 8, and a link with other digits is more likely broken than meant).
- The link written back in a form of the app's own when it is given (rejected: a link kept as given loses nothing, such as an `image` parameter, and reads the same).
- Refusing an `otp:` line that is no such link or secret when a text becomes a Login (rejected: nothing typed is lost; the code is computed when the value is read, and none shows for a value that gives none).
- A sign set with every ASCII sign (rejected: `|`, `\`, quotes, brackets and spaces are marks in Markdown, tables, CSV or a shell, and some sites refuse them).

## Consequences

- A Login read by a version before it shows as a Plain Note of its name and description, which that version makes no list or Tally of; its fields wait in the log.
- Search reads the username and addresses beside the texts, and every Device builds its index anew once.
- A Plain Note made a Login keeps its earlier text, with its password lines, in its History and the log; the person removes it there no more than any earlier text.
- A Plain Note turned back from a Login holds its passkeys unseen until it is a Login again.
- An export of a Login asks first; without the secrets it carries the name, description, username and addresses. A Pack and a Sent Item land as a Login, an AXT record and the text forms as lines of a Plain Note.
- A Login made of a text without a name line and without a web address has an empty name until one is typed; where only its words fit, in a row or an alarm, it goes by its kind (`Wordless.login`), as a list without a Name does (#309).

## Changes to earlier decisions

- ADR 0030: the Note's `kind` names a Login too, `login:<making id>`; it is no list, and the lists' checks of it read it as taken.
- ADR 0038: the Login is a kind, read after the Tally and the Session; the kind badge offers it from a Plain Note and a Plain Note from it.
- ADR 0048: the index reads a Login's username and addresses, version 3.
- ADR 0009: a Sent Item carries a Login's fields under `login` and is accepted as a Login; an update leaves the fields as they are.
- ADR 0043: a Pack's Note carries a Login's fields under `login`, the secrets as asked, and is added as a Login; a Backup's Notes keep their secrets, the feedback's Pack never has them.
- ADR 0050: the vault writes a Login's kind and fields as properties, the secrets as asked, and a rebuild reads them back.
- ADR 0056: an AXT record of a Login holds its fields as lines of its text, the secrets as asked.
- ADR 0062: a Login's password and one-time code go back into a formatted text as Covered text; a Login's own secrets are no covered text and so are not read as plain text.
- ADR 0063: `read_note` hands out a Login's username and addresses and whether it holds its secrets, `find_notes` matches its username and addresses, and neither ever hands out its password, one-time code or passkey.
