# AXT takes any type, remembers its senders and meets apps nearby

Amends ADR 0056 and 0084. Other small apps, such as cat-a-log, should hand their records to Old Brain Fix for reminders and search, whatever their types (obf-1033, #340, Q735 to Q746 of 2026-11-15 and Q5 of 2026-12-06). Old Brain Fix took only `Note`, `Task` and `Appointment` from files, asked about every file, and had no other transport. Now it takes any type, a `Person` as a Person, keeps the records' relations, remembers the senders the user accepts, and exchanges records with an app on the same local network through a QR code.

## The libraries

Both cores move to the libraries that have live connections and QR codes: `axt_protocol` 0.3.1 (Dart) and `axt-protocol` 0.2.0 (Rust), both still conforming to AXT 0.2.0. The Rust one needs `rustls` 0.23.48, which deprecates the `ring` provider the LAN and the join already used: those two lines keep it, as the phone's TLS speaks its cipher suites. The Dart one moves `avro` to 0.4.0. No new licence.

## The manifest

Every file and every live connection carries one manifest. It takes, from version 1 on, each with its sentence in English and German:

- `Appointment`: "An Appointment becomes a Note with a Reminder at its start." / "Ein Termin wird zu einer Notiz mit einer Erinnerung zu seinem Beginn."
- `Task`: "A Task becomes a Note with a Reminder or Routine." / "Eine Aufgabe wird zu einer Notiz mit einer Erinnerung oder Routine."
- `Note`: "A Note becomes a Note." / "Eine Notiz wird zu einer Notiz."
- `Person`: "A Person becomes a Person with its names, birthday, phone numbers, email and postal addresses." / "Eine Person wird zu einer Person mit ihren Namen, Geburtstag, Telefonnummern, E-Mail-Adressen und Anschriften."

and any other type: "Any other type becomes a Note that shows its fields by their names, filed into Unsorted." / "Jeder andere Typ wird zu einer Notiz, die seine Felder mit ihren Namen zeigt, abgelegt in Unsortiert." It sends `Note` and `Task` as before (ADR 0056): a Person still goes as a Plain Note of its Name and Description. A file is read with the same manifest. The library raises the manifest's revision itself when its content changes.

## Reading any type

A record of a type that is no `Note`, `Task`, `Appointment` or `Person` is read by the description its sender wrote into the file: the library keeps each type description of a file it applies under `description/…` in the store it is opened on, and the cores read them back from their own store in memory after reading, by the type's full name, the one whose fingerprint (as `axtTypeFingerprints` writes it) sorts first where a store holds two of one name. The libraries offer no other way to a file's descriptions, so this is the one place the cores read the library's rows (amends ADR 0056's "public API only"); the fixture of a type no example names fails when a library moves them.

Such a record is a Plain Note (`format` plain), `AxtNoteDraft` without a schedule, whose text is, each line ending with LF but the last:

- **First line**: the shown value of the field the description names as its `title` where it is not empty; otherwise the type's label (`texts.label`); otherwise the last part of its full name.
- **Then** each other field in the description's order, but those of kind `RelationField`, `ExtensionField` and `BytesField`, whose shown value is not empty: `<label>: <value>`, the label the field's `texts.label` and its `name` where that is empty. A value of several lines keeps its lines.

The shown value, by the field's kind (a union's branch value read as the value):

- `BooleanField`: `yes` or `no`. `IntField`, `LongField`: decimal. `DoubleField`: the fewest digits that read back to the same double, in plain decimal without an exponent and without a fraction where it has none (`72`, `4.25`, `0.00000015`, `-0`), `NaN`, `Infinity` and `-Infinity` as such (`axtDouble`, `double_text`).
- `EnumField`: the symbol's `texts.label`, the symbol where that is empty.
- `DateField`: `YYYY-MM-DD`, `--MM-DD` without a year, `YYYY-MM` without a day, `YYYY` alone, `--MM` for a month alone. `DateTimeField`: `YYYY-MM-DD HH:MM`, then a space and the zone where it has one. `TimeField`: `HH:MM`. `DurationField`: ISO 8601 as AXT writes it, `P1M2DT3H`, `-PT15M`, `PT0S` for none, no part carried into the next (`PT25H`), seconds with their milliseconds as a fraction without trailing zeros where there are some (`PT1.5S`, `PT0.005S`) (`axtDuration`, `duration_text`).
- `ListField`: the items' shown values that are not empty, joined by `, `. `ObjectField`: its fields' shown values that are not empty, by the same rules, joined by `, `. `MapField`: `key: value` by key in the order of their code points, an entry whose value shows empty left out, joined by `, `.
- Every other kind, the texts: the string, trimmed. Null and empty are empty.

Taking it makes the Note in Unsorted, whatever place is chosen, as the ticket says; search finds it by its text.

## A Person as a Person

A `Person` (`axt.example.v1.Person`, version 1) becomes a Person (ADR 0075): the Note's text is its `display_name`, trimmed, or its name parts joined by spaces where that is empty, or "Person"; then its `notes` as the Description after a line break where there are some. The kind is written `person:<making id>` and the fields as the Person editor writes them: the name parts trimmed with their line breaks as spaces, `person:birthday` from its `birthday` (`YYYY-MM-DD`, or `--MM-DD` without a year, nothing for a month or year alone), `person:phones`, `person:emails` and `person:addresses` from its lists, keys and labels as ADR 0075 names them, an item without its number, address or any part left out. The Dart core keeps the description of `Person` beside the other three (`axt_types.dart`, CC0 1.0), its fingerprint pinned to the Rust library's. An update rewrites the text and these fields; a field the record leaves empty takes the Person's off. A Person is filed where the person chose, as a Note is; it does not offer the Area for people.

## Relations

A record's relations (each `RelationField`, `relations` in the example types) become Relations of its Note (ADR 0072): one whose target is a record of the same sender (`sender` null or the file's sender), and a Note was taken from that record (its `axtFrom` as the user's own Devices wrote it, ADR 0056, the ids compared in lower case), the Note held by the Note taken from the record that holds the relation, as `relation:<id>`, `{"kind","note","target"}`. The id is the relation's UUID without its dashes, in lower case, so a record taken again keeps it once; one whose id is then not 32 hexadecimal digits, whose kind is no name ADR 0072 takes or whose note is longer than 4096 bytes is left out; its kind is AXT's, `axt.related` among them; its note the relation's `note`. Relations to things outside AXT, to records of other senders, to records no Note was taken from and to its own Note are left out, as is one of a kind and target the Note holds already, and one past the 256th. Taking writes the Notes first, then their Relations, then each `axtFrom`, so all a record brought lies before what says so, and is no change of the user's. An update adds the Relations the Note does not hold yet; a Relation the record no longer lists stays. The library leaves out a record's relations to records not in the same file unless its sender lets its links go along (AXT `spec/shares.md`, section 19.1), so a relation to a record taken from an earlier file comes only then.

**Parts (obf-1289, #617, Q18 and Q21 of 2026-12-11).** A cat from cat-a-log came as one Note per data point. Each Relation taken from a relation is written as `oldbrainfix.part_of` (ADR 0073), whatever AXT's kind, so the record's Note is a part of the Note it links to and shows below it as one document: a cat's Measurements, vet visits and kittens below the cat, an Appointment for two cats below both. Where the Note it links to is a part of the holder already, the relation keeps AXT's kind, so two Notes are never parts of each other. A `Measurement` (`axt.example.v1.Measurement`) whose `subject`, on one line, is the first line of the Note of exactly one `Pet` (`axt.example.v1.Pet`) or `Person` of the same file gets, when the file is read, a relation `axt.related` to that record after its own, under its own record id as the relation's id; with a relation of its own to that record it stays one part. A subject that names two such records, none, or a record of another file links to nothing, and a live connection, whose records come one at a time, links none so. Notes taken before keep the Relations they were written with, under the kind they had, as the Relation's id is held; only a Measurement taken before whose subject now names a record gains that part beside them, its relation's id being new. The parts follow by their capture (ADR 0073), so in the file's order; no order of parts is written, as it would be a change of the Note they are part of.

## Remembered senders

The library keeps the senders it accepted in its state (ADR 0084). A sender the user accepted with "Always take from this sender" is remembered there, and its records come in without asking from then on.

- **Reading** says whether the file asks (`asks`): it does for a sender the library does not know here, and for a file of the user's own, which would make every Note again.
- **Taking.** `takeWith` (Dart) and `axt_take_with` (Rust) take the chosen records with `remember`, the tick; `take` and `axt_take` take them without the library, as unticked. Both refuse before anything is written, the library's state included.
- **Asking.** The first file of a sender shows its records with the app name its manifest gives and its short fingerprint, the place, Accept and Decline, and "Always take from this sender" ticked. Decline takes nothing. Accept takes the records chosen; ticked, it applies the file through the library with the sender accepted, in the same transaction of the store as the Notes (`AxtState.commit` with the take), so the sender is remembered; unticked, the library's state is not touched and the next file asks again.
- **Without asking.** A file of a remembered sender is taken whole on opening, into Unsorted, through the library in the same transaction, and the app says how many records came in, from whom, and opens nothing. A file of the user's own always asks.
- **The remembered key.** An update or deletion changes a Note only when it comes from the key its `axtFrom` names (ADR 0056); that is Q744's "the sender's remembered key". A sender's key that changes is another sender.
- **Versions.** For a file, `axtFrom` keeps the record's version and the Notes judge it as ADR 0056 says. The library judges every record it applies too: of a remembered sender, a record it reports neither applied, merged nor withdrawn is taken neither, so a record the person did not choose from a file accepted for good is not offered again.

## Apps nearby

Two apps on the same local network exchange records over a live connection after one scans the other's QR code (AXT `spec/transports.md`, section 4), without a file and without the internet. The library is opened on the Device's state (`AxtState`) with the key a file is sent with: the Profile's AXT key, made where none counts yet, or the Device's key without an own Profile (ADR 0084). Its clock is the store's now when it is opened. The Dart core streams what happens (`AxtNearbyTake`, `AxtNearbySend` in `axt_nearby.dart`); the desktop core runs each connection on the library's thread and the app polls (`NearbyTake`, `NearbySend` in `axt/nearby.rs`).

- **Taking.** "Take from an app nearby" listens on a port of the system's choice, on the Device's IPv4 addresses (Dart) or on the machine's address on its local network, the loopback without one (desktop), and shows a QR code with the AXT key and the address (`QrPayload`, `join` off). The other app scans it and connects. A sender the library does not know is asked about as a first file is, with its app name and short fingerprint, without the tick: accepting a live connection remembers it, as scanning a code is already the person's act; declining closes it, and the library's state stays without it. The types offered are all accepted, as the manifest takes any; their descriptions give the text of a type none of the four names. Each record that comes is taken as a record of a remembered sender's file is, into Unsorted, one at a time, a record refused or whose Note may not be changed here left out. A new Note's `axtFrom` has version 0, as the library hands no version for it and judges the sender's later versions itself; an update or deletion of a Note keeps the version the Note was taken or last updated with, so that a file of that sender taken before stays older than it. As records come one at a time, a relation to a record that comes later in the connection is left out. The app counts what came in. Closing the screen ends listening and the connections.
- **Sending.** "Send to an app nearby" on the chosen Notes scans the other app's code (the phone's camera; the desktop takes the code's text pasted, as it does for a Legacy Sheet), connects, offers `Note` and `Task` with their counts once the other app's manifest is in, sends what the other app accepts as the file would (ADR 0056: the same records, ids, the Login question), and closes when each is acknowledged or after the library's waits. It ends as sent (with how many went and came back answered), declined (no type accepted, or closed before), not connected, or failed.
- **The user's own key.** A code of the user's own is not connected to, and a connection that signs with a key of the user's own (the AXT key or one of the own Devices' keys) is closed on taking without anything taken: it would make every Note again, as a file of the user's own would.
- **What it keeps.** The library's state, committed with the Notes taken in one transaction of the store: the Dart core takes each record inside the library's transaction and writes the state with it; the desktop core queues the records the connection threads hand over and takes them with the state when the app polls. The state is written again when a key is accepted, when a connection ends and when the screen closes. The state read when listening began is written over rows a file took meanwhile only where both changed the same row. No other data stays: the code is shown only while the screen is open, the certificate of each listening is new and never stored. The state itself holds, as the library keeps it for every sender it applies a file or a connection of, the sender's key, a copy of each record it took and the descriptions of its types; a Note deleted or purged leaves that copy, as the state is the library's bookkeeping of the Device (ADR 0084), never synced and not in a Backup. The privacy policy says so.
- **No fixture.** A live connection's bytes and timing differ every time, so no cross-core fixture pins it; each core's tests run both ends on the loopback in one process.

## The relay

Not built: neither library offers a client of an AXT relay through its API (Rust: only its conformance adapter seals; Dart: no client). The manifest's `relay` stays null, and no relay is chosen or contacted.

## The AI port

`read_note` keeps naming `axtFrom` (ADR 0056). No tool reads or takes a file or a connection, and none reads the remembered senders: both are the person's own acts with the system's picker, camera or share sheet, as a Pack's are.

## Considered

- One record per field, or the record as its JSON (rejected: a forgetful person reads lines with names, and search finds the words).
- The labels in the Device's language (rejected: both cores and every Device must write the same text, and the record is taken once).
- Asking about every file (rejected, Q5 c: a person who sends from cat-a-log every week should not confirm each time).
- Remembering every sender accepted, the tick left out (rejected: the person decides once whether this app may fill the lists).
- Forgetting a sender (left for later: neither library offers it).
- A Person sent as AXT's `Person` (left for later: the ticket sends Notes; a Person goes as a Plain Note of its Name and Description).
- Mapping every relation, also to records not taken (rejected: a Relation names a Note, and there is none).
- A relay the person chooses (not built, above).

## Consequences

- Another app's records all become Notes; nothing is listed as not taken for its type alone.
- The `axt` fixtures gain a file of a type no example names, a Person and relations (`tests/axt/types.axt`, written by the generator when it is missing or with `UPDATE_AXT=1`), read and taken alike by both cores; and a file of two Pets with Measurements and a vet visit (`tests/axt/pets.axt`, obf-1289), whose linked records become parts. The earlier files keep their bytes: the manifest they carry plays no part in reading them.
- A remembered sender stays remembered on that Device only, as the library's state is the Device's own; another Device asks once more.
- New dependencies: none; newer versions of `axt_protocol`, `axt-protocol`, `avro`, `rustls` and `rcgen`.
