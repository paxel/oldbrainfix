import 'package:intl/intl.dart';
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
