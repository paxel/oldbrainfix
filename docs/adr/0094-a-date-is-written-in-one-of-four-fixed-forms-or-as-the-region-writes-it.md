# A date is written in one of four fixed forms, or as the region writes it

The Date format under Settings ▸ Look (obf-1328, #659) writes every date in numbers on all of the person's own Devices. Since obf-1377 (#713) it follows the region the Device reports by default. Its fixed forms were 15.12.2026, 2026-12-15 and 12/15/2026, so a region writing the day first with slashes had none: an English phone in Britain wrote 12/15/2026. A fourth form, 15/12/2026, closes that gap. Both cores read and write alike (`person_settings.dart`, `person_settings.rs`, the fixture `desktop/fixtures/date_styles.json`).

## Kept in the log as a setting of the person

The setting lies on the entity `settings:person` (ADR 0040) in the field `dateStyle`, so it goes to the user's own Devices only and only what they wrote counts (`currentByOwn`). Its values (`DateStyle`):

- null: as the region (`DateStyle.region`, `DateStyle::Region`), the default. "As the language", the default before obf-1377, was written as null too and now reads as the region.
- `dmy`: 15.12.2026 (`dayMonthYear`, `DayMonthYear`).
- `d/m/y`: 15/12/2026 (`dayMonthYearSlashed`, `DayMonthYearSlashed`), since obf-1377.
- `ymd`: 2026-12-15 (`yearMonthDay`, `YearMonthDay`).
- `mdy`: 12/15/2026 (`monthDayYear`, `MonthDayYear`).

Any other value, in another case or with a space, reads as the region. The Settings offer them in this order. Day and month have two digits and the year four.

## The region's form

`dateStyleOfRegion` (`date_style_of_region`) gives the fixed form of an ISO country code, in any case, from CLDR 48's short date in the Gregorian calendar for the region's likely language (CLDR's likely subtags). Without dates for that language it takes the region's English or Norwegian, or Haiti's French and Paraguay's Spanish. Dotted forms with spaces count as the dots, every year-first form as 2026-12-15, and Arabic's marks of direction are left aside, so Egypt and Saudi Arabia write 15/12/2026. The two cores hold the same four lists.

It gives none, and the app's language decides, where CLDR writes another form (15-12-2026 in the Netherlands and Chile), where CLDR's locale of another official language there writes another order, for codes ISO 3166 withdrew or only reserved, and for anything that is not two ASCII letters. The regions left out for another official language are listed in the cores' comments. Five are kept as their main written languages have it: South Africa writes the year first; Singapore, the Isle of Man, Hong Kong and Macao write the day first with slashes.

## The language's own form stays where it is the region's

The region's form applies only where the app's language writes another fixed form. English writes 12/15/2026 and German 15.12.2026, both unpadded, so an English phone in the US keeps 3/2/2026 and a German one in Germany 2.3.2026. In Britain both write 02/03/2026, since neither language writes the day first with slashes. A form the person picks always wins.

## Considered Options

- Writing the slashed form in the region's own digits and marks (rejected: the app's languages are English and German, which write ASCII digits).
- Comparing only the order of day, month and year, so German keeps 2.3.2026 in France (rejected: the form the region writes is what the person sees on every other screen there).
- Taking every CLDR locale of a region into account, minority languages included (rejected: few regions would keep a form, and the forms the person sees there are those of the official languages).

## Consequences

- The log gains the value `d/m/y` for `dateStyle`. A version before this record reads it as the region, so it writes the region's form there until the update.
- The AI port's `read_settings` hands out `d/m/y` for it.
