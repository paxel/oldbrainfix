# Mail comes in from an IMAP mailbox

People get much of what they must remember by email: appointments, invoices, tickets, a note sent to themselves from work. Old Brain Fix runs no server of its own (ADR 0003), so it cannot give each person an address to mail to. Instead the person forwards Mails to a mailbox of their own, any provider with IMAP, and the app fetches them from there into Notes (obf-1323, #654).

## The Mailbox

The Mailbox's setup is a setting of the person on `settings:person`, read like every person setting from what the user's own Devices wrote (`currentByOwn`, `own_current`), so it reaches all of their Devices and never another person:

- `mailbox`: JSON `{"area","host","port","username"}`, keys sorted, null once cleared. `area` is the id of the Area "Mail", chosen when the setup is first saved, so every own Device files into the same Area. The port is 993, IMAP over TLS, unless the user types another.
- `mailboxPassword`: JSON `{"host","password","username"}`, the password bound to the server and username it was typed for. A setup changed to another server or username reads without a password until the user types it again, so a changed host never receives the password kept for the old one, by a slip or by a drafted change (see the AI port below).

`Mail.setUp` / `Mail::set_up` trims the host and username, refuses an empty host or username, a host with blanks, a port outside 1 to 65535, and a line break in any of them or the password; the same setup again writes nothing. `Mail.clear` / `Mail::clear` writes both fields null; the Area "Mail" and its Notes stay.

The password lies in the log as every setting does: encrypted at rest only as the store is, synced end to end to the user's own Devices, in their Backups, never in a Pack, a Sent Item or an export, never logged, and never handed to the AI. An app password of the provider, where it offers one, is what the guide recommends.

## A Mail as a Note

`MailNote.read` / `MailNote::read` reads the raw RFC 822 bytes as fetched; both cores give the same Note text, pinned by the fixture `mail/` (inputs and `mail.json`). Line endings are made CRLF first, so a Mail saved with line feeds alone reads the same.

- **Key.** The Message-ID without its angle brackets, blanks and control characters; for a Mail without one, or with one longer than 255 characters, the SHA-256 of its bytes in lower case hex.
- **Text.** The subject, decoded and on one line, "Mail" for none; in a formatted text a heading. Then a line "From: Name <address>" (the address alone when the name is empty or the same), on one line too, so a sender or subject can never forge a line of the Note. Then a blank line and the body.
- **Body.** The HTML parts, joined, read into formatted text by the Import's HTML reader (ADR 0036, #348): nothing run, fetched or loaded. Only without HTML the plain parts, joined by a blank line and tidied as an Attachment Text. The body is cut at 50 000 characters, back to the last line break; the whole Mail is then attached as `mail.eml`.
- **Parts.** Multiparts are walked depth first, at most 16 deep. A part with the disposition attachment or a file name is a file; else a `text/html` or `text/plain` part is body. A JPEG, PNG, GIF or WebP picture becomes a photo (its metadata stripped as every photo's); every other part is attached as a file, named and typed as the Mail gives it.
- **Date.** The Date header; a Mail without one, or one dated at or before 1970 or in the future, is captured at the store's now.

The Dart core reads with `enough_mail` (MPL-2.0), the desktop core with `mail-parser` (Apache-2.0 OR MIT). Where they differ the cores adjust to one reading: the first of a repeated header counts, and a part inside a multipart ends before the CRLF that precedes its boundary.

## Taking a Mail

`Mail.take` / `Mail::take` writes the Note:

- **The Area.** The Area of the setup, made with the first Mail under the first free name "Mail" (ADR 0069's rule for Areas the app makes), not Nudged, dated by the store's now. A deleted Area "Mail" is made again under the same id with the type alone, as the help Area is (ADR 0042), so no Mail is ever Unsorted.
- **The Note.** Its id is `note:mail-` and the first 32 hex digits of the SHA-256 of the Area's id and the key, so two own Devices that take the same Mail before they meet write one Note, and no other person's Note ever has that id. It is captured and dated when the Mail was sent, as an Import's Note is dated by its source (ADR 0036), not Nudged, with its text through Boxes as every text, its photos and files, and the field `mailId` holding the key.
- **Taken once.** A Mail is held, and nothing written, when one of the user's own Devices ever wrote an entry under its Note's id: in the trash or purged, it stays taken, so a Mail the user threw away never comes back. What another person's Device wrote under the id counts for nothing (the Note id is per Area, and a Shared Area's member could otherwise block a Mail from being taken).
- **Refused** without a setup, and when the Area "Mail" became a Shared Area in which this Device may not write.

## Fetching

`fetchMail` / `fetch_mail` runs over a `MailServer` (`ImapMailServer` in the apps, a fake in tests):

1. Without a setup or a password, or without the right to write into the Area, it returns at once with that problem; nothing connects.
2. It connects over TLS and logs in. The certificate is checked against the system's roots (Dart) or the roots `webpki-roots` brings (desktop) and against the host's name. There is no switch to skip the check: only tests inject a trust that takes a test server's own certificate.
3. It finds the folder "Old Brain Fix", at the top or right under the inbox, and makes it when there is none: right under the inbox first when every other folder lies there, as on servers whose namespace is the inbox's, else at the top first, the other tried when the first is refused.
4. It lists the inbox's Mails not marked deleted, oldest UID first, with their sizes. A Mail larger than 25 MiB is not fetched and stays; of the rest at most 50 are fetched in one run, the others left for the next.
5. Each Mail is fetched with `BODY.PEEK[]`, so it is not marked read, and taken. Only after its Note is written does it move into the folder: by `UID MOVE` where the server has MOVE; else `UID COPY`, the Mail marked `\Deleted`, and `UID EXPUNGE` of that UID alone where the server has UIDPLUS. A bare `EXPUNGE` is never sent: it would remove every Mail another program marked deleted. A Mail held already moves too. A Mail that does not read stays in the inbox and counts as failed.
6. Before each Mail it asks whether to stop and reads the deadline against the store's clock; it tells its progress before the first Mail and after each.
7. A problem of the server (unreachable, the certificate, the login, a refused command) ends the run with what was done kept and the problem in the summary; it never throws. The summary holds the Mails taken, held, too large, failed and left, the Area's id and whether it was stopped.

The apps call it from "Fetch now" and from their background work; neither keeps a connection open. IDLE is not used.

## The AI port

Amends ADR 0026: `read_mailbox` reads the setup, its server, port, username, whether a password is kept, and the Area's id (null when Hidden from AI), from the log alone, never the password. `set_up_mailbox` drafts a setup of a server, port and username, a Pending Change; a password kept stays while the server and username stay. An AI Task's draft of `mailbox` is allowed only as a setup that reads and keeps the Area the setup has, or for a first setup an id no entity has yet, so no draft files the Mails into a Shared Area; a draft of `mailboxPassword`, and one clearing the setup, is refused. The change is grouped as Other in the review. Ask has neither tool.

## Considered options

- **OAuth sign-in with the big providers** (rejected for now: each provider needs a registered client and its review, the tokens a refresh flow, and some providers bring libraries of their own; an app password over IMAP works everywhere and keeps the app free of provider code).
- **A server of our own with an address per person** (rejected: Old Brain Fix runs no server, and every Mail would pass through the developer's hands).
- **IDLE or a connection held open** (rejected: phones end it in the background, and a fetch now and then is enough for a memory aid).
- **Our own IMAP client** (rejected: the libraries in both cores are small and well used; the MIME reading is the hard part, and an own reader would be a second source of differences between the cores).
- **The Note's id from the key alone, or random** (rejected: from the key alone another person in a Shared Area could foresee and take the id; a random one lets two own Devices take the same Mail twice before they meet).
- **Marking a Mail read or deleting it instead of moving it** (rejected: nothing is lost when the Mails move into a folder the person can look into in any mail program).
- **The password in the same field as the setup** (rejected: a changed server would have been sent the password kept for the old one).
- **Fetching by sequence numbers or `EXPUNGE`** (rejected: sequence numbers shift as Mails move, and `EXPUNGE` removes what other programs marked).

## Consequences

- The person needs a mailbox with IMAP and, at many providers, an app password; the guide explains forwarding and the setup.
- Every Mail becomes a Note in one Area, never Unsorted, which Grooming and the Area's own tools tidy as any other.
- A Mail is taken once per person: trashing its Note does not bring it back, and a second Device never makes a second Note.
- The privacy policy names the mailbox among the times the app goes online.
- New dependencies: `enough_mail` in the Dart core (MPL-2.0, pure Dart); `imap` 3.0.0-alpha.15 pinned without its own TLS (2.4.1 pulls nom 5 and lexical-core 0.7, RUSTSEC-2023-0086, which the vulnerability gate refuses), `mail-parser` and `webpki-roots` (CDLA-Permissive-2.0) in the desktop core, over the `rustls` it already has. The licence lists need regenerating.
- GreenMail (`docker.io/greenmail/standalone:2.1.3`) runs the integration test of each core when `OBF_IMAP_TEST=host:port` names its IMAPS port; without it the test is skipped.
