# Fixed schedules expressed as RRULE, unlike cat(a)log's chores

Routine schedules are iCalendar RRULEs, edited through a simple editor with an advanced mode, and they include several times per day (medication). Schedules are fixed: checking off early or late never moves the next Occurrence. This deliberately differs from cat(a)log, whose "every N days" chores count from the day they were last done and allow only one time per day. RRULE matches the calendar export one to one, and fixed schedules make Missed and Adherence well defined.

## The calendar file

Export (every Routine and Reminder) and Share (one Routine as its whole series with its end, or one Reminder) write the same iCalendar file, and the Dart and the Rust core write it byte for byte the same (fixture `ics.json`). Times are floating, without a TZID: an 08:00 Routine is 08:00 wherever the calendar is read, as the app's alarm is, and no VTIMEZONE is needed. Each time of day is one event with the Routine's RRULE; its UID is the Routine's id and that time, so importing a newer file replaces events instead of doubling them. COUNT over several times becomes the last Occurrence as UNTIL. DTSTAMP is the store's clock when the file is made, never the system time, so the same Routines at the same moment give the same file.

## Reading a calendar file (obf-1407)

An attached calendar file, one named `.ics` or of the media type `text/calendar`, can be imported: the other way round of the export, read the same by both cores (fixture `calendar-files`). Each event becomes a Note of its own with one Reminder, or one Routine when it repeats. A Reminder has no title, place or description, its Note has (ADR 0005), so one Note cannot hold several events. The Note lies in the Area or Topic of the Note that holds the file and has the Relation `axt.related` to it; the Attachment stays where it is. The Note's text is the event's title, place and description; its end, its alarms and the people invited are not kept.

Times: a time in UTC becomes this Device's wall clock, and so does an UNTIL in UTC. A time in a named zone (TZID) is taken as it stands, like one without a zone, because the core has no table of time zones and the names are not all from one (Outlook writes its own); the zone's name goes with the event, so the screen can say it. VTIMEZONE is not read.

An event is left out with one of six reasons: called off (`cancelled`), without a start that reads (`noStart`), without a title (`noTitle`), repeating in a way the app has no rule for (`repetition`), over (`past`), and here already (`already`). `repetition` covers a rule the app does not read, one that does not fall on the event's own start (a calendar shows the start all the same, the app would not), one in UTC whose days or times are others here, EXDATE and RDATE, and a single date moved out of a series (RECURRENCE-ID). Such an event is left out rather than imported once: a series that rings one time and then never again is a loss nobody notices.

No field was added to know an event again. The ids of its Note and its Reminder are `note:ics-` and `routine:ics-` with 32 hex digits of a SHA-256 over a counter, the id of the own Profile and the event's UID (or its start, rule and title when it has none). Two own Devices that import the same file before they meet write the same Notes, and no other person writes them. An event is here already when one of the user's own Devices wrote its Reminder and that Reminder and its Note are not in the trash; what another person's Device wrote under such an id counts for nothing. The counter moves on past ids that are used up, so an event whose Note was deleted can be imported again. An event with a UID of the app's own export is here already while its Routine is. A second import changes nothing on the first one's Reminders, even when the file is newer.

Who may import goes as who may spawn a Routine: a Manager of the Area of the Note that holds the file.

## Skip and Not today (#269)

An Occurrence the user won't do today is answered without changing the schedule. Skip marks it skipped: it is neither Done nor Missed, its alarm and Re-nag stop, it never shows in the Missed Summary, and it leaves the Adherence, which reports the skips beside it ("92 % this month · 3 skipped"); a skip neither breaks a Streak nor counts in it. Tomorrow skips it the same way and adds a one-time Occurrence of the same Routine the day after at the same time, an all-day one all day. The RRULE never changes.

Both write one field per Occurrence on the Routine, `skip@<Occurrence key>`, as Done writes `done@<key>`: its value is the moment it was skipped, as Dart's `toIso8601String` writes it, followed by a space and `tomorrow` for Tomorrow; null takes it back (unskip), and the Occurrence Tomorrow added goes with it. A Skip and a Tomorrow of the same Occurrence on two Devices go by latest wins. The added Occurrence is never written: it follows from the key, the next day at the same time, and only while the key is an Occurrence of the schedule or one added before it, so Tomorrow can move a moved Occurrence on again, a new schedule that no longer has the skipped Occurrence drops what was added for it, and no writer can plant an Occurrence anywhere else. When the schedule has that Occurrence already, nothing is added. An added Occurrence is one of the Routine's like any other: it rings, Re-nags until the Occurrence after it starts, is checked off, is Missed, and counts as the next Occurrence of the one before it. Done wins over a skip of the same Occurrence; an Occurrence already Done is not skipped. A value whose moment is not one the calendar has, in that exact shape, skips nothing; a word after the moment other than `tomorrow` is a later version's and reads as a plain skip. The field is no schedule field, so a skip never bounds what was asked for (`scheduledAt`).

Who may skip goes as who may check off: a Member's skip counts (ADR 0013), a blocked person's is kept in its exact shape as a check-off is (ADR 0021), and the AI port reads skips but never drafts one (ADR 0026). The calendar file stays the schedule: skips and added Occurrences are not exported.

## Considered Options

- cat(a)log's repeat set extended by several times per day (rejected: no "first Monday", and a lossy calendar export).
- "Every N days" counted from the last check-off (rejected: Adherence becomes meaningless, and medication must not drift).
- Tomorrow as a change of the RRULE or an exception date in it (rejected: the schedule would move, the calendar file with it, and a Member could not do it).
- Tomorrow writing the Occurrence it adds (rejected: anyone who may skip could place an alarm at any moment; derived from the key it can only be the next day at the same time).
- A skip counting as Done or as Missed in the Adherence (rejected: a skip is a decision, not a lapse; counting it beside the share keeps the user honest without spoiling it).
- Several Reminders on the Note that holds the calendar file (rejected: they would all show that Note's name and nothing of the event).
- An imported event's EXDATE as a Skip (not done: a Skip is what the user decided, and a file may hold any number of them; such an event is left out and says why).
