# A Person holds bank accounts kept as Accounts

Amends ADR 0072 and ADR 0078. A Person held only AXT's Person fields (ADR 0075), so an IBAN ended up in its Description as free text, unchecked. The case that brought it up: a Note asking for a refund "to my account" with an IBAN and no name; the IBAN belonged to a Person in the People Area, and nothing in the app tied the two together (obf-1363, #699). Both cores read and write alike (`account_notes.dart`, `account_notes.rs`, `relations.dart`, `relations.rs`, `packs.dart`, `packs.rs`, the fixtures `accounts`, `relations`, `ask-tools`, `ask-changes` and `pack-accounts`).

## A bank account is an Account

A Person gets no fields of its own. A bank account, the user's or someone else's, is an Account Note (ADR 0078), and its bank's name stays its Name, the first line of its text. An Account gains three fields on its Note:

- `account:iban`: the IBAN, kept without white space (Unicode's White_Space, as Rust's `char::is_whitespace` takes it) and with `a` to `z` in capitals (`AccountIbans.compact`, `ibans::compact`); absent when none. It is shown in groups of four characters a space apart, the last one shorter where it comes out so (`grouped`). Its ISO 13616 check (`isValid`, `is_valid`) holds for 15 to 34 characters, two letters `A` to `Z`, two digits, then letters and digits, which read from the fifth on with the first four after them, each letter as 10 to 35, leave 1 divided by 97. A wrong one is kept and marked, never refused: a person copying an IBAN from a letter should not lose it to a typo they can fix later.
- `account:bic`: the BIC of its bank, kept as the IBAN is; absent when none. It is not checked.
- `account:holder`: the name of its holder as the bank has it, one line, trimmed; absent when none. A value of more than one line is refused.

Reading trims and compacts again, so a value another app wrote with spaces reads as the cores write it. The three are judged as any edit of the Note (ADR 0013): its author or a Manager of its Area changes them. No rule of their own decides which Device wrote them, as none does for a Login's password: in a Shared Area a Manager could change an IBAN, as they could change any Note there.

## Mine

`account:mine` says whether an Account is the person's own. Only the value `false` marks one that is not; absent, null or any other value reads as Mine. So every Account made before this record, and one an older version makes, is Mine without a write. Making an Account in Finances or on the kind badge (`make`) writes nothing for it; Mine on writes the field to null, Mine off `false` (`setMine`, `set_mine`), each only where it differs.

Only Accounts that are Mine count where the person's own money is meant: `accounts()` lists them, which the Finances page lists and searches, its "This month" adds up, its statement import offers, an Account's "All accounts" adds up and Home counts; `totals` and `monthTotals` (`month_totals`) leave out any other Account they are passed. `allAccounts()` (`all_accounts`) lists every Account in the lists. An Account not Mine still shows on its Person, in All Notes, in Search and in its Area, and keeps its Transactions, which anyone with a role may add.

A version before this record (1.2.x) does not know the field: it lists and totals an Account not Mine as any other, and shows none of the new fields.

## Held by a Person

A new Relation kind, `oldbrainfix.holds`, read from the holder to the target: the Person holds the bank account, which is held by the Person. It is the sixth kind the app makes (ADR 0072), offered and shown after Follows. Being a Relation, it lies on the Person's Note and is made and removed by whoever may change the Person. An existing Account is linked with Relate to….

"Add bank account…" of a Person (`addBankAccount`, `add_bank_account`) makes, in one batch, a new Note in the Person's place, Area or Topic, its text the bank's name when one is typed, else the IBAN in groups of four, else the BIC, else the holder; made an Account without a currency and not Mine; with the IBAN, BIC and holder given, the holder prefilled by the app with the Person's name; and gives the Person a Relation `oldbrainfix.holds` to it. It is refused where all four are blank, for a holder of two lines, and where this Device may not change the Person or write in its place. `makeHeld` (`make_held`) does the same for a Note there is.

`holdersOf` (`holders_of`) gives the Notes holding an Account, each once, with its name, the first line with words of what its Note shows, for the card line "Held by Anna Weber": a Person mostly, but since obf-1382 a Note of any kind, as a Person that came in a Pack is a Plain Note (below); `accountsHeldBy` (`accounts_held_by`) the Accounts a Person holds, Mine or not, with their IBANs. Both read through `Relations.of`, so a Person or an Account in the trash, merged, in a closed locked Area or one this reader may not see is left out.

## A currency given later

ADR 0078 writes the currency once, when the Account is made, and offers no change. An Account made from a Person has none, and an Account without a currency shows its amounts with two decimals under the empty code. Such an Account may be given its currency once later (`setCurrency`, `set_currency`), by whoever may change it: while it holds no Transaction, removed ones included, any currency; once it holds one, only a currency of two decimals, in whose minor units its amounts were read so far, so no sum changes. Once it has a currency, nothing changes it. Switching an Account without a currency to Mine leaves it without one: it counts under the empty code, as ADR 0078 has it, until it is given one; the apps ask for it there.

## Search

Search reads an Account's IBAN beside its text, compact and in groups of four, a line each, so a query typed either way, in any case, finds it, and so does a part of either form, such as `0532 0130` or `05320130`. A query with spaces in other places, such as `DE89 37040044`, finds it not. The full-text index (ADR 0048) holds both forms; its version goes to 5, so every Device builds it anew once. An `account:iban` on a Note that is no Account is not read. The AI's `find_notes` searches each word as Search does, so it finds an Account by its IBAN the same.

## Packs, vCard and Joins

A vCard stays as ADR 0077 has it: no bank account goes in or out. Accounts travel with Packs and syncs (#699, point 7); a Sent Item, Share to an app, AXT export and the other exports still carry an Account as a Plain Note of its Name and Description (ADR 0078), its details home. Joining two Persons (ADR 0087) moves the Relations of the one joined, `oldbrainfix.holds` among them; where both hold the same Account, the kept Person holds it once.

**A Pack** (ADR 0043, obf-1363) carries an Account as an Account: its Note says `account`, before `area`, an object of the texts `bic`, `currency`, `holder` and `iban`, keys sorted, each left out where the Account has none, and `{}` with none of them, so the Note still arrives as an Account (`AccountFields`, beside `LoginFields` of ADR 0064). Mine, the card (ADR 0093), the Transactions, the balance, the payee rules and the categories never go along: a Pack is anybody's file, and a bank account handed over is someone's to be paid on, not the receiver's money. The details go whenever their Account goes, without a question as a Login's secrets have (ADR 0064): an IBAN is what one hands out to be paid. What keeps a Note out of a Pack keeps its details out with it: a Note Hidden from AI refuses the export and stays out of the feedback's Pack, a closed locked Area keeps its Notes home.

The payload says `relations`, after `profile`, a list of `{"from":<i>,"kind":"oldbrainfix.holds","to":<j>}`: the indices of the holder and of the Account among the Pack's `notes`, by `from` then `to`, each once, left out while there is none. Only `oldbrainfix.holds` goes, and only between two Notes of the Pack (ADR 0072); its note stays home. Ticks keep a Relation only while both of its Notes are ticked and renumber it as they renumber a Session's pool, on export and on import.

Reading: an `account` that is no object, or whose `bic`, `currency`, `holder` or `iban` is there, not null and no text, is no Pack, and so is an Account that is a Login, a list, a Tally or a Session too; other keys in it are left for a later version. The IBAN and the BIC read compacted and the holder trimmed, as the fields read, each none when empty; an IBAN whose check fails is kept and marked; a currency that is no ISO 4217 code reads as none. An entry of `relations` of another kind is skipped, for a later version; one of `oldbrainfix.holds` whose `from` or `to` is no whole number naming a Note of the Pack, or names the same Note twice, makes the file no Pack, as does `relations` that is no list or an entry that is no object. The same pair twice reads once.

"Add" makes each Account an Account as "Add bank account…" does, after the Note's files and a Login's fields: its kind of a new making, its currency when it has one, `account:mine` `false`, then its IBAN, BIC and holder, not spawned, as the Note is filed already. After the Sessions' pools come the Relations, each made between the two new Notes; one past the 256 a Note may hold is left out. A Person still travels as a Plain Note, so the receiver's copy of the holder is a Plain Note holding the Account: the Relation shows as Holds / Held by, and, since obf-1382, the card line "Held by Anna Weber" too, as a holder of any kind gives it; as first built only a Person gave it, so it did not show. Search finds the Account by its IBAN at once, as the index reads the fields written.

The Pack's `format` stays 1, as for the Ring and `login`: a version before (1.2.x) leaves the keys it does not know, `account` on a Note and `relations` beside `notes`, and adds the Notes as Plain Notes, as it did with an Account before. A Backup carries the whole log; a Backup's Notes taken back (ADR 0043, #285) and a Legacy space's Area taken over (ADR 0066) go through a Pack's "Add" and, as first built, brought an Account back with its details alone, not Mine, without its card and its Transactions; since obf-1383 they bring it back whole (below). The fixture `pack-accounts` holds a Pack of a Person holding an Account and of an Account with a card, written and added by both cores alike, the Relation, the Accounts not Mine, Search by IBAN, and the same Pack added without the Person.

## Ask and the AI port

- `read_note` hands out an Account's `iban` (compact), `ibanValid`, `bic`, `holder` and `mine` beside its currency and balance. They are read as a Person's phone numbers are, gated only by Hidden from AI: they are not a Transaction's details, which "AI reads the bank details" (ADR 0090) keeps.
- The `holds` flag of a Relation in `read_note` still says which of the two Notes holds it; the tool descriptions name the kind `oldbrainfix.holds` apart from it.
- `relate_notes` takes `oldbrainfix.holds`.
- `make_account` takes `iban`, `bic` and `holder`, and `person`, the Person who holds it: with a Person the Account is made not Mine, its currency optional, and the Person given the Relation; without one, a currency is needed, as before. `set_account` sets an Account's IBAN, BIC and holder, what is left out staying.
- The AI never sets Mine: no tool takes it, and an AI Task writes `account:mine` only as `false`, only on a Note the log does not hold as an Account, which is while it makes one a Person holds. So it neither takes an Account out of Finances nor puts one in.

## Considered Options

- Fields of the user's own on a Person (rejected for now: a dynamic data model for all non-text Notes is a ticket of its own for 2.0.0).
- An IBAN list on the Person (rejected: a bank account has a balance, Transactions and statements, which an Account keeps already).
- Storing Mine as `true` and its absence as not Mine (rejected: every Account there is would leave Finances).
- Refusing an IBAN whose check fails (rejected: a typo the person fixes later is better kept than lost).
- A search that drops every space of the query (rejected: search is by phrase, and dropping spaces would find other Notes by accident; the two forms the index holds cover what a person types).
- Leaving an Account without a currency out of every total (rejected: ADR 0078 counts it under the empty code, and a person who switched it to Mine should see its money).
- A Pack carrying an Account as a Plain Note, as first built (rejected, #699 point 7: the receiver would type the IBAN again, and a typo there costs money).
- Asking before a Pack carries the bank details, as for a Login's secrets (rejected: an IBAN is handed out to be paid; the card, the one secret of an Account, never goes).
- Pack format 2 for the two keys (rejected: a version before leaves keys it does not know, so its readers still open the file, as with `login` and the Ring).

## Consequences

- The log gains the Note fields `account:iban`, `account:bic`, `account:holder` and `account:mine` and the Relation kind `oldbrainfix.holds`.
- The search index is built anew once.
- An older Device lists and totals an Account not Mine and shows a held Account as an Account without the new fields; the Relation `oldbrainfix.holds` shows there by its name.
- A Pack's Note may say `account` and the payload `relations`; an older version adds such a Pack's Notes as Plain Notes without the Relations.

## Changes to earlier decisions

- ADR 0072: the kinds the app makes are six, `oldbrainfix.holds` the sixth; a Pack carries `oldbrainfix.holds` between two of its Notes and no other kind.
- ADR 0043: a Pack's Note carries an Account's bank details under `account`, and the payload its Relations `oldbrainfix.holds` under `relations`.
- ADR 0078: an Account keeps an IBAN, a BIC, a holder and Mine; only Accounts that are Mine are listed and added up on the Finances page and in "All accounts"; an Account made without a currency may be given one once.

## A payment card (obf-1379)

Amended by obf-1379 (ADR 0093): beside the IBAN, BIC and holder an Account keeps a payment card. `read_note` hands out its `card` (the last four digits, whether they pass the Luhn check, the expiry and whether it passed, the name on it and whether it holds a code, never the number or the code), Search reads the last four digits of its number beside the IBAN, and the index's version goes to 6. No AI tool sets a card.

## Taken back from a Backup and taken over from a Legacy space (obf-1383)

Amended by obf-1383 (#719): a Backup's Notes taken back (ADR 0043, #285) and a Legacy space's Area taken over (ADR 0066) are added as a Pack is, so their Accounts came back with their bank details alone, not Mine, without their card and their Transactions. The person's own Accounts lost their book on the way back. Both cores now bring an Account back whole on these two ways (`AccountWhole` in `account_notes.dart` and `account_notes.rs`, the fixture `backup-notes`):

- **From the person's own Backup** (`packOfEverything`, `pack_of_everything`) an Account comes back as it was: Mine as it was there, its card with its number and its security code, as a Login comes back with its password and one-time code (ADR 0064), and its Transactions.
- **From a Legacy space** (`packOfArea`, `pack_of_area`) an Account of the Area comes with its card and its Transactions, and not Mine: it was another person's money, and Mine would add it to the contact's totals. The contact switches Mine on where it is theirs now. Its card comes as the Area's Logins come with their passwords there.
- **The Transactions** are those not removed, read as the app shows them where they come from. Each becomes a new Transaction of the new Account, the oldest first, with its day, amount, payee, category, text and the bank's reference and details as they were, its entries dated when its `$type` was first written, so they list in the order they had. As first built a removed one stayed behind; since obf-1391 it comes too, removed (below). The categories and payee rules are the person's settings (ADR 0079), one list for all their Accounts and none of an Account's own: a Transaction keeps its category's value, which on the own Backup's way is in the person's list anyway and from a Legacy space shows as written until the contact names it. The import columns remembered for the Account stayed behind as first built; since obf-1391 they come (below).
- **"Add"** writes them after the bank details: the kind, the currency, `account:mine` `false` only where it comes not Mine, the IBAN, BIC and holder, the card's number, expiry, name and code where it has them, in the order "Card" writes them (ADR 0093), then the Transactions.
- **The tree** is a Pack's (ADR 0043) and shows nothing more: the card and the Transactions go with their Account's Note when it is ticked, as a Login's secrets do, and count nothing in its size. The Relation `oldbrainfix.holds` comes as before, with both of its Notes ticked.
- **Never in a file.** What comes beside the bank details lies only in the Pack the core reads from the Backup or the space (`PackNote.whole`), from which no file is written: the Pack's writer never writes it and its reader never reads it. So a Pack handed to others stays as it was, byte for byte, and no file can make an Account Mine or give it a card or Transactions. A Pack exported, the feedback's Pack and a Sent Item carry an Account as before.

### Considered (obf-1383)

- Mine, the card and the Transactions under `account` in the Pack's format, written only for a Backup (rejected: a Pack is anybody's file; a file anyone hands over could make an Account Mine, and the format would change for two ways that never write a file).
- A Legacy space's Account Mine as it was (rejected: the owner's money would count as the contact's).
- Leaving the card in the space (rejected: the Area's Logins come with their passwords, and the card is what the contact may need to have it stopped).
- Bringing the removed Transactions too (rejected at first: they were removed; a Backup restored whole still holds them. Reversed by obf-1391, below: nothing taken back should be lost on the way).

### Consequences (obf-1383)

- An Account taken back from the person's own Backup counts on the Finances page again as it did, its balance and months as before; one taken over from a Legacy space stays off the Finances page and out of "All accounts" until the contact switches Mine on.
- The fixture `backup-notes` holds Ada's own card Account and a Giro not Mine, each with Transactions and one removed, taken back as they were, the same entries from both cores.

## Who holds an Account that came in a Pack (obf-1382)

Amended by obf-1382 (#718): an Account received in a Pack with the Person who holds it showed no "Held by …", as the Person arrived a Plain Note and only a Person was named. And a Person taken back from the person's own Backup came back a Plain Note, though ADR 0064 says the Notes taken back from a Backup come back whole. Both cores now read and write alike (`holdersOf`, `PersonWhole` in `person_notes.dart` and `person_notes.rs`, the fixtures `pack-accounts` and `backup-notes`):

- **Held by any Note.** `holdersOf` (`holders_of`) names every Note that holds the Account by `oldbrainfix.holds` and shows through `Relations.of`, whatever its kind, its name the first line with words of what it shows. Nothing else is read of it, so a Plain Note's text names the holder as a Person's Name does. The Relation lies on the holder's Note and is made by whoever may change it (ADR 0072), so a holder of another kind names no more than a Person could. `accountsHeldBy` (`accounts_held_by`) and "Add bank account…" stay a Person's, as the Person page shows them; a Plain Note holding an Account shows it under Related as Holds.
- **A Pack's file still carries a Person as a Plain Note**, its contact details home: the issue asked that no contact detail travel that does not travel today. The receiver's copy names the holder by its text.
- **From the person's own Backup** (`packOfEverything`) and **from a Legacy space** (`packOfArea`) a Person comes back a Person: the Pack read there holds, beside the Note, its fields as they lie on it (`PackNote.person`, `PersonWhole`), every `person:*` field that holds a value, by `PersonKeys.all`. A Legacy space is the owner's own data handed to the contact, and its Logins come with their passwords there (ADR 0066), so a Person's numbers and addresses come too. "Add" writes, after an Account's fields, the kind `person:<new making>` and each field as it was, in that order, not spawned, as the Note is filed already. The picture (`person:photo`) only where the new Note holds that photo, which it does when the photo was ticked, as a photo keeps its hash; else the Person shows its first photo, as ADR 0075 has it for a picture the Note no longer holds.
- **Never in a file**, as an Account's Mine, card and Transactions: the Pack's writer never writes `PackNote.person` and its reader never reads one, so a Pack handed to others stays as it was, byte for byte, and no file makes a Note a Person. The tree shows the Note with a Person's look on the phone; the sizes count nothing more.
- **What stayed behind.** As first built, a birthday wrote no Routine on the way back, as on a Device that hears of it by sync (ADR 0076): the person's own Backup brought the Person's birthday Routine as an ordinary Routine, without the mark that ties it to the birthday, so a birthday changed later made a second one and left the first where it was; a Legacy space brought none, as its Routines stay in the space (ADR 0066). The fields of a Note that was a Person once and is a Plain Note now stayed behind, and so did the Relations other than `oldbrainfix.holds` (ADR 0072), a Tally's Met with the Person among them. Since obf-1390 all of these come back (below). An app link to the Person in another Note's text still points at the Person it was made to, unless that Note comes along too (obf-1391, below). What a Join (ADR 0087) moved onto the kept Person, its fields, Routines and Relations, comes back as those do; nothing of a Join lies on the Person beside them.

### Considered (obf-1382)

- Carrying a Person's fields in a Pack's file, under `person` as `login` and `account` go (rejected: the issue keeps every contact detail home that does not travel today, and a Pack is anybody's file).
- A holder named only where it is a Person, the receiver making the copy a Person by hand (rejected: the Pack says who holds the Account, and the person reading the card should see it at once).
- Writing the fields through `setBirthday` and the other setters (rejected: `setBirthday` makes a birthday Routine beside the one the Backup brings, and the setters would trim again what was kept as it was).

### Consequences (obf-1382)

- An Account received with the Note of its holder says "Held by Anna Weber" on its card on the phone and the desktop; added without the holder it names nobody.
- A Person taken back from the person's own Backup or taken over from a Legacy space is a Person again, with its name parts, birthday, phones, emails, addresses, company, role, website and picture.
- The fixture `pack-accounts` names the holder of Ben's Sparkasse; the fixture `backup-notes` holds the Person Anna Weber holding the Giro, taken back with her fields, the same entries from both cores.

## A Person brought back whole: its birthday Routine, unseen fields and Relations (obf-1390)

Amended by obf-1390 (#729): a Person taken back from the person's own Backup or taken over from a Legacy space still left four things behind (above, "What stayed behind"). Both cores now bring them on these two ways, and on these alone (`PackRoutine.birthday`, `PersonWhole.isPerson`, `Pack.wholeRelations` in `packs.dart` and `person_notes.dart`, `birthday`, `is_person` and `whole_relations` in `packs.rs` and `person_notes.rs`, the fixture `backup-notes`):

- **The birthday Routine keeps its mark.** The Pack read from a Backup or a space holds, beside each Routine of a Note, the `birthday` that ties it to the Person's birthday (ADR 0076), as it was stored. "Add" writes the Routine as before and the mark after its Ring, so the birthday Routine taken back is the Person's birthday Routine again: changing the birthday moves it, and no second one is made. A marked Routine does not start on the day of Add, as other Routines do (Q464, ADR 0043): a yearly rule without a day rings on the day it starts, so it would ring on that day every year. It gets the schedule a birthday written now gets, from the birthday's day in this year by the store's clock in UTC, keeping its times of day. A mark that is no birthday leaves the Routine an ordinary one, starting on the day of Add, its mark kept. A birthday Routine in the trash stays behind, as every Routine in the trash does.
- **From a Legacy space the birthday Routines come.** The Area's other Routines, Reminders and Frogs stay in the space (ADR 0066); a Routine with the mark comes with its Note, ticked, with its sound of one's own copied over first as the files are. The birthday is the Person's, not the owner's day, and the contact who takes over the owner's people keeps their birthdays. Only the Routines the owner kept come: one the owner deleted stays deleted, and the contact's Device makes none for a birthday that had none.
- **The fields of a Note that was a Person once** come with it on both ways: every `person:*` field that holds a value, whatever the Note's kind now (`PersonWhole` with `isPerson` false). "Add" writes them as they were, after a Login's or an Account's fields and before a list's kind, and no Person kind, so they lie on the new Note unseen and come back when it is made a Person again (ADR 0075). The picture only where the Note holds its photo, as for a Person.
- **The Relations of every other kind** between two of the Notes that come along come too, on both ways: the kind and the note of each, as the log held it, a Relation a Person holds and one another Note holds to it alike, a Tally's Met with the Person among them. The Pack holds them by the index of the Note holding each, in the Pack's order, then by the Relation's id; ticks keep one only while both of its Notes are ticked, as for `oldbrainfix.holds`. "Add" makes them after the Relations `oldbrainfix.holds`, each between the two new Notes. One the app would not make is left out rather than refusing the whole: a kind that is no name, a note longer than 4096 bytes, one past the 256 a Note may hold, and one of the same kind to the same Note twice. A Relation to a Note that does not come along stays behind, as it would point at nothing.
- **Own and others alike.** None of the four is the person's own money or a secret, so neither way decides by whose it was: the person's own Backup and another person's Legacy space bring them the same, as both bring a Person's fields (above). Mine stays the one thing only the own Backup brings.
- **Never in a file.** The writer of a Pack's file never writes the mark, the unseen fields or the other Relations, and its reader never reads them: a Pack exported from the same Area, with the same ticks, has the same bytes as one written of the Pack read from a space, and no file can mark a Routine, put fields on a Note or relate two Notes other than by `oldbrainfix.holds`.

### Considered (obf-1390)

- Making a new birthday Routine on "Add" where the Person has a birthday, as `setBirthday` does (rejected: a birthday Routine the person deleted would come back, and the own Backup's way would make a second one beside the one it brings).
- Keeping the birthday Routine's start as it was (rejected: every year since would show as Missed, as nothing of its Done marks comes along).
- Bringing a Legacy space's other Routines too (rejected, as ADR 0066 has it: they are the owner's days).
- The other Relations in the Pack's format (rejected: a Pack is anybody's file, and a Relation's note is free text the sender never chose to hand over).

### Consequences (obf-1390)

- A Person taken back or taken over has its birthday Routine as its own again; changing the birthday moves it.
- The contact who takes over a Legacy space's Area is reminded of the birthdays its Persons had Routines for.
- What was still not carried: a Relation's note on `oldbrainfix.holds`, the order of a Note's parts (`parts:order`, which names the old Notes' ids), an app link in a Note's text, and the day a yearly Routine without the mark rings on, which moves to the day of Add (Q464). obf-1391 brings the first three (below); since obf-1396 a yearly Routine naming no day keeps its day too, starting on its next one from the day of Add (ADR 0043).
- The fixture `backup-notes` holds Anna's birthday Routine taken back with its mark on her birthday, a Note that was a Person once with its unseen fields, and a Relation `oldbrainfix.about` with a note from another Note to Anna, the same entries from both cores.

## The rest of an Account, and the Notes it came with (obf-1391)

Amended by obf-1391 (#730): an Account taken back from the person's own Backup or taken over from a Legacy space still left two things behind (above, obf-1383), and the Notes that come with it three more (above, obf-1390). Both cores now bring them on these two ways, and on these alone (`AccountWhole.removed` and `AccountWhole.columns` in `account_notes.dart` and `account_notes.rs`, `PackNote.wholeId` and `PackNote.partsOrder` in `packs.dart`, `whole_id` and `parts_order` in `packs.rs`, `Grooming.relinkedBy` and `relinked_by`, the fixture `backup-notes`):

- **The import columns** (ADR 0080, 0090) lie on `settings:person` under `importColumns@` and the Account's Note id, read by the user's own Devices' entries alone. The Pack read from the Backup or the space holds the columns as they read there; "Add" writes them, as "Import statement" writes them (`ImportColumns.encode`), for the new Account's id, after its Transactions, so its next CSV statement imports without asking again. A value that reads as no columns stays behind. Both ways bring them: the columns name a bank's CSV header and nothing of the money, and the contact who takes over an Account may well import the same bank's statements; where a file does not read with them, the app asks again.
- **The removed Transactions** come too, removed. A removed Transaction (`trashed`, the time it was removed) leaves the balance, the months, the list and Search, and stays in the log so Undo can put it back; a statement imported again does not skip it, as the duplicate rule reads the Transactions not removed (ADR 0090). Each comes as a new Transaction of the new Account, after those not removed, the oldest first, with every field as it was and `trashed` last with its value as stored, all of its entries dated when its `$type` was first written. So the new Account holds what the old one held, and one is put back as before. Both ways bring them: they count nowhere, no list shows them, and a Legacy contact gets the book as the owner left it.
- **The note of a Relation `oldbrainfix.holds`** comes with it: the Pack read there holds such a Relation with a note beside the other kinds (`Pack.wholeRelations`), and "Add" makes the Relation `oldbrainfix.holds` with that note, the first one there where a Note held two; a note longer than 4096 bytes is left empty. A Pack's file still carries the Relation without its note, as before.
- **The order of a Note's parts** (`parts:order`, ADR 0073) comes as the ids of the Notes it names (`PackNote.partsOrder`). "Add" writes it last, after the Relations, each id by the new Note made of it; an id of a Note that does not come along is left out, as its part does not come either. An order left empty is not written.
- **App links** (ADR 0046) in a Note's text and in its Sections' that point at a Note that comes along point at its copy. The Pack read there holds the id each Note had (`PackNote.wholeId`); "Add" makes the new Notes' ids first, before it writes the first of them, and writes each formatted text this version may change with the links to those Notes pointing at their copies, as Grooming points a link (`Grooming.relinkedBy`). A link to a Note that stays behind, to anything else, and any text in another format stay as they were. A Pack of a Backup or a space is the only one whose Notes' ids are made first; every other Pack is added as before, entry for entry.
- **Own and others alike.** None of the five is the person's money or a secret, and each is part of the book or the Notes as they lay there, so both ways bring them the same. Mine stays the one thing only the own Backup brings.
- **Never in a file.** The writer of a Pack's file never writes the import columns, a removed Transaction, a note on `oldbrainfix.holds`, a Note's id or its parts' order, and its reader never reads them: a Pack exported from the same Area has the same bytes as one written of the Pack read from a space, and no file can remember columns, add a removed Transaction, put a note on a Relation, order parts or repoint a link.

### Considered (obf-1391)

- The import columns kept only from the own Backup (rejected: they say how a bank's file reads, and the contact importing that bank's statements would have to map them again).
- The removed Transactions brought not removed (rejected: the person removed them; they would count in the balance again).
- Writing the texts first and pointing their links at the copies in a second entry (rejected: each Note would show a change of its text it never had).
- The ids of the Notes in the Pack's format (rejected: a Pack is anybody's file, and its receiver's ids are its own).

### Consequences (obf-1391)

- An Account taken back or taken over imports its next CSV statement without asking for its columns, and holds its removed Transactions as the old one did.
- A Person's Relation holding an Account keeps its note; a Note of parts keeps their order; a Note linking to another Note that comes along links to the copy.
- What is still not carried: an app link in a Checklist's or Shopping List's Line, which is plain text. The day a yearly Routine without the mark rings on is kept since obf-1396: it starts on its next one from the day of Add (ADR 0043).
- The fixture `backup-notes` holds the Visa's import columns and its removed Transaction, the Relation holding the Giro with a note, the Training's parts in an order set by hand with one not taken back, and an Amend of Bert's linking to a Note taken back and to one not, the same entries from both cores.
