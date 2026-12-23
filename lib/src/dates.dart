import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// How dates are written in numbers on the screens built from now on
/// (obf-1328): the person's choice, set by the app from its store.
DateStyle shownDateStyle = DateStyle.region;

/// The fixed order the region the phone reports writes dates in on the
/// screens built from now on (obf-1377), as [dateStyleOfRegion] has it,
/// set by the app with [phoneRegionDateStyle]; null leaves them to the
/// language.
DateStyle? shownRegionDateStyle;

/// The fixed order the region the phone reports writes dates in
/// (obf-1377), as [dateStyleOfRegion] has it; null without one.
DateStyle? phoneRegionDateStyle() => dateStyleOfRegion(
  WidgetsBinding.instance.platformDispatcher.locale.countryCode,
);

/// A date in numbers, as [shownDateStyle] writes it: in its fixed order,
/// or as the region does, or as [locale] does.
DateFormat numericDate(String locale) =>
    _numeric(_pattern(shownDateStyle, shownRegionDateStyle, locale), locale);

/// A date in numbers with its short weekday first, as [numericDate].
DateFormat numericDateWithDay(String locale) =>
    switch (_pattern(shownDateStyle, shownRegionDateStyle, locale)) {
      final String pattern => DateFormat.E(locale)..addPattern(pattern, ', '),
      null => DateFormat.yMEd(locale),
    };

/// A date in numbers as [DateStyle.region] writes it with [region], the
/// region's fixed order: what its choice in the Settings shows (obf-1377).
DateFormat regionNumericDate(String locale, DateStyle? region) =>
    _numeric(_pattern(DateStyle.region, region, locale), locale);

DateFormat _numeric(String? pattern, String locale) =>
    pattern == null ? DateFormat.yMd(locale) : DateFormat(pattern, locale);

/// The pattern of the fixed order [style] writes dates in: its own, or
/// for [DateStyle.region] [region]'s where [locale]'s language writes
/// another form (obf-1377); null for the language's own, as before, so
/// "3/2/2026" stays so in the US and "2.3.2026" in Germany.
String? _pattern(DateStyle style, DateStyle? region, String locale) {
  final fixed = style == DateStyle.region
      ? (region == _languageStyle(locale) ? null : region)
      : style;
  return switch (fixed) {
    DateStyle.dayMonthYear => 'dd.MM.yyyy',
    DateStyle.dayMonthYearSlashed => 'dd/MM/yyyy',
    DateStyle.yearMonthDay => 'yyyy-MM-dd',
    DateStyle.monthDayYear => 'MM/dd/yyyy',
    DateStyle.region || null => null,
  };
}

/// The fixed order [locale]'s language writes a date in numbers in, if
/// it is one of them: month first with slashes in English, day first
/// with dots in German.
DateStyle? _languageStyle(String locale) =>
    switch (DateFormat.yMd(locale).pattern) {
      'M/d/y' => DateStyle.monthDayYear,
      'd.M.y' => DateStyle.dayMonthYear,
      _ => null,
    };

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
