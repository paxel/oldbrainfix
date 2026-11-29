# Each entity's entries are held until the log changes

Every read of an entity's current fields read all its entries from SQLite and replayed them (ADR 0002), and what both cores worked out from the log (`Store.workedOut`, `Store::worked_out`) was forgotten at every change. So after each edit or sync, the next screen read the whole log again. On the Fairphone, four fifths of the slow frames' time after a change was SQLite and parsing the entries' dates, and an eighth was drawing (obf-1165, #486). Both cores now hold the entries of each entity they read, and a change lets go of only those it touched.

## What is held

The entries of an entity in the log that apply (`v` not above this version), in log order, as read: the per-entity reads (`history`, `loggedHistory`, their batch forms) take them from there, and read and hold those not held yet. The batch reads of a field or two of many entities (obf-1069) take what is held and read the rest without holding it, since they read only some fields.

What decides what counts is applied on each read, as before: the judgement of the roles of Shared Areas (ADR 0013), the entries a block refused (ADR 0021), the shown Pending Changes (ADR 0022) and what is hidden from the AI (ADR 0049). So a change of a role, a block or a pending set needs nothing let go here. What is worked out from the reads (`workedOut`, `worked_out`) is still forgotten at every change and worked out again from what is held.

## Kept true

Before a read, the store reads the log's high-water mark (ADR 0002) and a count of deletions in one query:

- The mark moved up: the entities with entries above the old mark are let go, whichever connection wrote them, such as the phone's sync in its isolate (#225) or the background sync's engine.
- The mark went back, or the count changed: everything is let go.

The count is the local setting `log:deletions`. Deleting entries (`deleteEntries`, `delete_entries`, only a block does, ADR 0021) counts it up in the same transaction, so another connection sees a deletion that leaves the mark where it was. A batch rolled back lets go of everything, since the log hands out its numbers again. Each connection holds its own; nothing of it is stored or synced.

## Considered options

- A table of current fields beside the log, as the search index is (ADR 0048), kept by the mark (rejected for now, Q1 of obf-1165): fast from the start of the app too, but each write would have to decide again what the roles, blocks and pending sets let count, which ADR 0048 avoided for the same reason.
- Holding each entity's current fields instead of its entries (rejected): they depend on the judgement and the shown pending sets, which change without an entry of that entity.
- Updating the lists worked out over everything (all Routines, all Notes, the tag chips) entity by entity (deferred, Q3): only where a list is still over the time budget once it is rebuilt from what is held.

## Consequences

- The first read of an entity after the app starts costs what it did; later ones read no SQL but the mark.
- What a connection reads of the log stays in its memory while it is open.
- Both cores hold alike; a test of each writes, deletes and rolls back through a second connection.
