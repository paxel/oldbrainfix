import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// How dates are written in numbers on the screens built from now on
/// (obf-1328): the person's choice, set by the app from its store.
DateStyle shownDateStyle = DateStyle.language;

/// A date in numbers, as [shownDateStyle] writes it: as [locale] does,
/// or in its fixed order.
DateFormat numericDate(String locale) => switch (shownDateStyle) {
  DateStyle.language => DateFormat.yMd(locale),
  DateStyle.dayMonthYear => DateFormat('dd.MM.yyyy', locale),
  DateStyle.yearMonthDay => DateFormat('yyyy-MM-dd', locale),
  DateStyle.monthDayYear => DateFormat('MM/dd/yyyy', locale),
};

/// A date in numbers with its short weekday first, as [numericDate].
DateFormat numericDateWithDay(String locale) =>
    shownDateStyle == DateStyle.language
    ? DateFormat.yMEd(locale)
    : (DateFormat.E(locale)..addPattern(numericDate(locale).pattern, ', '));

/// The day weeks start on on the screens built from now on (obf-1376):
/// the person's choice, set by the app from its store.
FirstDay shownFirstDay = FirstDay.region;

/// The day weeks start on, `DateTime.monday` to `DateTime.sunday`
/// (obf-1376): as [shownFirstDay] chose, else as the region the phone
/// reports, else as [context]'s language starts them.
int weekStartOf(BuildContext context) =>
    shownFirstDay.weekday ?? regionWeekStart(context);

/// The day weeks start on in the region the phone reports, as
/// [firstDayOfRegion] has it; without one, as [context]'s language starts
/// them.
int regionWeekStart(BuildContext context) {
  final region = firstDayOfRegion(
    WidgetsBinding.instance.platformDispatcher.locale.countryCode,
  );
  if (region != null) return region;
  final first = MaterialLocalizations.of(context).firstDayOfWeekIndex;
  return first == 0 ? DateTime.sunday : first;
}

/// [day] as a short date in words, as a paused Routine's "Back on" line
/// says it (obf-1378) and the Agenda's day headings write their date:
/// "11 Jan", in German "11. Jan."; with its year ("11 Jan 2028") only
/// where it lies a year or more after [today], as on the desktop.
String shortDayInWords(String locale, Day day, Day today) {
  final german = locale.split(RegExp('[-_]')).first == 'de';
  final inAYear = Day(today.year + 1, today.month, today.day);
  final pattern = '${german ? 'd. MMM' : 'd MMM'}${day < inAYear ? '' : ' y'}';
  return DateFormat(pattern, locale).format(day.wall);
}
