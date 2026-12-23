# An Account keeps a payment card whose number and code are secrets

Amends ADR 0078 and ADR 0092. A credit or debit card's number, expiry, name and security code ended up in a Note as free text, where Search, Ask and every export read them, and the phone could not fill them into a payment form (obf-1379, #715). A card is kept the way a bank account is since ADR 0092: on an Account, whose statement is then booked as its Transactions. Both cores read and write alike (`account_notes.dart`, `account_notes.rs`, the fixtures `accounts` and `ask-tools`).

## Four fields on the Account

An Account gains four fields on its Note, each going by latest wins on its own, as a Login's do (ADR 0064):

- `account:card_number`: the number, its digits `0` to `9` only (`AccountCards.numberOf`, `cards::number_of`): white space (Unicode's White_Space, as Rust's `char::is_whitespace` takes it) and `-` are left out, and what is left must be 12 to 19 digits; anything else is refused when typed and reads as none when another app wrote it. Its Luhn check (`isLuhnValid`, `is_luhn_valid`) is shown, never enforced: a number copied with a typo is kept and marked, as a wrong IBAN is (ADR 0092). It shows masked, `•••• 4821` (`masked`), and revealed in groups of four (`grouped`).
- `account:card_expiry`: the month the card expires, `YYYY-MM` (`expiryOf`, `expiry_of`), read from `MM/YY`, `MM/YYYY` (the month of one or two digits, spaces around the `/`) and `YYYY-MM`, a year of two digits in 2000 to 2099, the month 1 to 12, ASCII digits only; anything else is refused when typed and reads as none. A card is valid through the last day of its month (`isExpired`, `is_expired`); the apps mark one past it "Expired". It shows as `MM/YY` (`shownExpiry`, `shown_expiry`).
- `account:card_name`: the name on the card, one line, trimmed.
- `account:card_code`: the security code, one line, trimmed, unchecked.

Each is absent when none; a blank value removes it. `setCard` (`set_card`) writes only those that differ, in that order. `AccountNote.card` (`AccountNote::card`) holds them, null while none is there.

"Add card…" in Finances (`addCard`, `add_card`) makes, in one batch, a new Note in Unsorted, made the person's own Account in the currency asked for (Mine, ADR 0092) with the card's fields, as New Account does (ADR 0078). Its text is the name typed or, when that is blank, the masked number, never the whole number, else the name on the card; with none of them it is refused. Any Account, one a Person holds too, may be given a card in its editor's section "Card".

## The number and the code are secrets

The number and the security code are secrets as a Login's password is (ADR 0064):

- They never lie in the Note's text, so nothing that reads the text sees them.
- Search (ADR 0048) reads only the last four digits of the number beside the text, never the whole number nor the code; the full-text index holds only those four digits, and its version goes to 6, so every Device builds it anew once. A card number on a Note that is no Account is not read. The name on the card is not searched, as a holder is not (ADR 0092).
- `read_note` hands out an Account's `card`: its number's last four digits (`last4`) and whether the number passes the Luhn check (`luhnValid`), its expiry (`expiry`) and whether it has expired today (`expired`), the name on it (`nameOnCard`) and only whether it holds a code (`hasCode`). The whole number and the code are never handed out, on the AI port not even with `secrets`, which hands out a Login's password (obf-1260): the person decided the code never goes to an AI. `find_notes` finds an Account by the last four digits as Search does. The fields are allow-listed as a Login's are.
- No AI tool sets or drafts a card, and an AI Task writes none of the four fields: they are the person's to type.
- A Pack, a Sent Item and the other exports carry an Account as a Plain Note of its Name and Description (ADR 0078), so a card stays home; it travels whole only in a sync and a Backup, sealed under the Area's key as every field. An Account taken back from a Backup, or taken over from a Legacy space, comes with its card, the number and the code as a Login's password comes on those ways (obf-1383, ADR 0092).
- The History lists no field of an Account, so it shows no card either.

Hidden from AI, locked Areas and Area Locks apply to an Account with a card as to any Note.

## Who changes a card

A card lies on its Account's Note and is changed as the Note is: by its author or a Manager of its Area (ADR 0013), `mayChangeCard` (`may_change_card`) being `mayChangeDetails`. So in a Shared Area a card follows the Login's rules (ADR 0064): every member reads it, as they read a Login's password there, and what another person's Device writes to it counts only as the roles allow; no rule beyond the Area's applies. A person who keeps a card for themselves keeps it outside a Shared Area, as they would a password.

## Autofill and copy buttons

- **Android** fills a card into a payment form through the app's autofill service, which already fills Logins (obf-1197). `Autofill.cards` (Dart only) lists every Account neither trashed nor merged, Mine or not, that keeps a card number, with its number, its expiry's month and year, the name on it and its code, those not expired first, each newest capture first. As for Logins, Locked Areas are not left out: the fill asks for the fingerprint or PIN first.
- **iPhone**: the iPhone app has no AutoFill credential provider extension, and Logins are not filled there either, so it shows copy buttons for the number, expiry, name and code, as the desktop does.
- **Desktop**: copy buttons for the number, expiry, name and code. Number and code show covered until clicked.

## Considered Options

- A Kind of its own for cards (rejected: a card's statement is booked as Transactions, which an Account already keeps).
- Refusing a number whose Luhn check fails (rejected: a typo the person fixes later is better kept than lost).
- Indexing the whole number, or the masked form with the number beside it (rejected: the person decided Search and the AI see only the last four digits).
- The code handed to the AI port with `secrets` as a Login's password is (rejected: the person decided the code never goes to an AI).
- The AI setting a card from a scanned statement (rejected: the number and the code are secrets the AI never reads, so it could not check what it writes).
- Keeping the number with its spaces as typed (rejected: one form lets the apps group, mask and fill it alike, and other apps write it either way).
- An expiry of any form kept as typed (rejected: "Expired" and the fill need a month and a year).

## Consequences

- The log gains the Note fields `account:card_number`, `account:card_expiry`, `account:card_name` and `account:card_code`.
- The search index is built anew once.
- A version before this record shows an Account with a card as an Account without it; the fields wait in the log.

## Changes to earlier decisions

- ADR 0078: an Account keeps a payment card; "Add card…" in Finances makes one; Search finds it by the last four digits of its number.
- ADR 0092: `read_note` hands out an Account's card as above; the search index's version is 6.
- ADR 0048: the index reads the last four digits of an Account's card number, version 6.
