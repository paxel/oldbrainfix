# A birthday makes its Routine where it is written

Amends ADR 0075 and 0026. A Person's birthday should not be missed: every birthday gets a yearly all-day Routine on its Person, made when the birthday is entered and changed with it, deletable like any other (obf-1243, #575, Q9 of 2026-12-06). Both cores do it alike (`PersonNotes.setBirthday`, `set_birthday`, the fixture `persons`).

## How the link is kept

A birthday Routine is an ordinary Routine of the Person's Note (ADR 0005) with one more field, `birthday`, holding the birthday it follows as `person:birthday` holds it (`YYYY-MM-DD` or `--MM-DD`). A version that does not know it reads the Routine as any other.

Setting a birthday that differs from the one stored writes it and, in the same batch:

- **A birthday where there was none or another**: every birthday Routine of the Note not in the trash is given the new schedule and the new `birthday`, keeping the times of day the user gave it; when there is none, a Routine is spawned with it.
- **No birthday**: every birthday Routine of the Note not in the trash goes to the trash on its own, restorable from there.

The same birthday again writes nothing, so a birthday Routine the user deleted stays deleted until the birthday changes; then a new one is made, as the one in the trash is not followed. A birthday written as no app writes it (by sync from a version before this, or by hand) moves nothing.

## The schedule

All day, `FREQ=YEARLY`, from the birthday's day in the year it is written, by the store's clock in UTC: the simple editor shows it as "Every year", and nothing before that year is ever Missed. A birthday without its year repeats every year as one with it. 29 February rings on 28 February every year, a day early in a leap year, so it is never skipped for three years out of four (RFC 5545 skips a yearly day a year does not have).

The Routine has no title: as every Routine, cards, the Agenda and the alarms name it by its Note, the Person's name, and by its schedule.

## Who makes it

Only the Device where the birthday is written makes or moves the Routine, in the batch that writes the birthday; a Device that hears of the birthday by sync makes none, so two Devices never both make one for one entry. It is made only where this Device may change the Routines of the Note's Area (ADR 0013): a Member who may change a Person they wrote in a Shared Area sets its birthday without a Routine. In the AI port, `set_person` and `make_person` with a birthday draft the Routine into the AI Task with the birthday; accepted, it is that Routine (ADR 0026); `birthday` is among the Routine fields an AI Task may write.

## Considered Options

- A fixed Routine id per Person, so two Devices writing at once make the same one (rejected: a purged Routine keeps its entries in the log, so making it again under that id would bring back its old Done and Skip marks and rewrite its type and Note, which an AI Task may write only when it is made).
- The link on the Person's Note, a field naming its Routine (rejected: a field of the Person an AI Task and the review would have to know of; the mark on the Routine says the same and travels with it).
- Every Device making the Routine when it sees a birthday without one (rejected: two Devices would both make one, and a Routine the user deleted would come back).
- 29 February on 1 March, or only in leap years (rejected: a day late, or three years in four without a reminder); on the last day of February by `BYMONTH=2;BYMONTHDAY=-1` (rejected: the simple editor cannot show it and cards would show the raw rule).
- A title "Birthday of …" on the Routine (rejected: a Routine has no title of its own; the Person's name already heads it).

## Consequences

- Two Devices entering a first birthday for the same Person at the same time, before they sync, make two Routines; the user deletes one.
- Moving a Person back to a Plain Note leaves its birthday Routine as it is.
- A Backup's Notes taken back and a Legacy space's Area taken over bring a birthday Routine with its mark, its schedule from the birthday's day in the year of Add, its times kept; a Legacy space brings it though its other Routines stay there (obf-1390, ADR 0092).
- A Member who corrects the birthday of a Person whose Routine a Manager made leaves that Routine on the old day; a Manager's next change of the birthday moves it.
- A birthday Routine restored from the trash is followed again, beside one made since.
- A birthday stored before this version, or written as no app writes it, gets its Routine only once it is changed; an import of contacts (obf-1242) sets birthdays through `setBirthday` to make theirs.
