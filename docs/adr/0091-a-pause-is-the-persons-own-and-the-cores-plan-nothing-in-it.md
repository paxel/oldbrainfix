# A pause is the person's own, and the cores plan nothing in it

Amends ADR 0053. On a three-week holiday the Routines for work keep ringing (obf-1378, #714). The user chose a **Pause**: "Pause…" in the Routine editor, until a day picked as the first day it runs again ("Back on 11 Jan") or until Unpause ("Paused"). While a Routine is paused it has no Occurrences: no alarm, no Re-nag, no Heads-up, nothing on the Agenda, nothing in the Missed Summary, and the Adherence leaves the time out and counts no skips. It is the person's, the same on all of their own Devices; the others in a Shared Area keep their Occurrences. Both cores read, plan and count it the same way (`routine_pauses.dart`, `routine_pauses.rs`), checked by the cross-core fixture `desktop/fixtures/routine-pauses/`.

## Kept in the log as a setting of the person, one field per Routine

A pause lies on the entity `settings:person` (ADR 0040), as a quiet day does (ADR 0053): it goes to the user's own Devices only, and only what they wrote counts. Each Routine has a field of its own, `pause@<routine id>`. Pause writes `on`, until Unpause, or the back-on day as written (`2027-01-11`); Unpause writes `off`. A day that does not read back as it is written, and any other value, starts no pause. It carries no version.

Unlike the other settings of the person, not only the newest entry counts. The field's entries from the user's own Devices are read in the log's order (ADR 0002's latest-wins order): each entry ends the pause before it, at its date, and an entry `on` or a day starts a pause at its date. So every pause there ever was stays in the log, from the date the pause was written to the next entry's date or to the midnight its back-on day begins with, whichever comes first. A pause that lasted no time is left out. Pause while paused writes the new back-on day, which ends the old pause and starts the new one at the same instant.

The stretch starts at the entry's date, the store's clock when Pause was tapped, not at the start of the day. The back-on day ends at its midnight on the wall clock of the Device reading it, so each Device runs the Routine again at its own midnight without writing anything.

## Only for repeating Routines

The cores refuse to pause a Reminder (one that happens once), a Routine in the trash and an id that is no Routine, and a back-on day that is not after today. A pause on a Routine that is a Reminder now, rescheduled since or written by a modified app, counts for nothing, so a Reminder always rings.

## The cores plan nothing in it

The pauses are a parameter of the pure plans as the quiet days are (`alarmPlan`, `headsUpPlan`, `missedSummary`, `openOccurrences` with `RoutinePauses`, `routineHistory` with the pauses of its Routine, and their Rust twins), empty by default, and the store's seams pass the person's:

- An Occurrence whose start, an all-day one's at the Device's all-day time, lies in a pause of its Routine has no alarm, also not by a snooze, and no Heads-up. It is not due, never Missed, and not in the Missed Summary.
- An Occurrence that began before the pause was set stays as it is: it Re-nags, and it becomes Missed as ever.
- A Heads-up that falls in a pause and warns of an Occurrence after it fires: it says the Routine is back.
- The Agenda (`Routines.agenda`, `agenda_over`), and with it what a card ticks today, leaves out an Occurrence that starts in a pause unless it is Done. So does the month calendar (`monthMarks`, `month_marks`), which takes the Device's wall clock for it.
- A Session's card tells its next run, and the Routine editor previews the next Occurrences, without those that start in a pause, Done or not (`RoutinePauses.nextOf`, `nextRunning`, and their Rust twins): with a back-on day they begin with what starts after it, and a Routine paused until Unpause has none after the pause began. The editor previews an edit with the pauses of the Routine as saved; an edit into a Reminder is not paused.
- The history leaves out an Occurrence that starts in a pause and is not Done: neither Missed nor skipped nor open, so the Adherence and the Streak pass over the time. Done stays Done.
- The Occurrences starting in a pause are among those whose notifications may close (`recentlyDone`).

Where ADR 0053 lists what a quiet day silences, the Nudge and the Changes Nudge are left out here: a pause is one Routine's, not the person's day.

The platforms follow the plan as they always did. A Device that learns of a pause by sync plans again after the entries arrive, as after any change.

## The AI

`list_routines` and `read_note` hand out a Routine paused now with `paused: true`, and `backOn`, the back-on day, when it has one; a Routine that runs has neither key, so its output stays the same. No tool writes a pause: an AI Task may write no field of `settings:person` but those ADR 0079, 0080 and 0089 name, so `pause@` fields are refused as fields it never writes. Pausing a Routine is the person's own decision about being reminded.

## Considered Options

- Only the newest entry counting, Unpause writing a value meaning none (rejected: Unpause, or the next pause, would forget the paused time, and what started in it would come back as Missed in the Missed Summary and the Adherence).
- One field per pause, as one per quiet day (rejected: the interview chose one field per Routine, and reading the field's entries in order keeps every pause).
- The pause's start written into the value (rejected: the entry's date is that start already; a second instant in the value would be one more thing to read alike in both cores).
- Writing a Skip for each Occurrence in the pause (rejected: a `skip@` field is the Routine's and would go to everyone in a Shared Area, and the Adherence would count the skips the user did not want counted).
- Platform code that silences a paused Routine (rejected, as in ADR 0053: the plans already decide everything that rings).

## Consequences

- Two of one's own Devices in different time zones end a pause at their own midnights.
- A Member's pause of a Routine in a Shared Area keeps only their own Devices quiet; the other people of the Area are rung as ever.
- A pause whose entry is dated by a Device whose clock is wrong starts when that clock said; it is one of the person's own Devices.
- The month calendar, a Session's next run and the editor's preview honour the pauses as the Agenda does (checked by the cross-core fixture `desktop/fixtures/month_marks.json`, under `paused`).
