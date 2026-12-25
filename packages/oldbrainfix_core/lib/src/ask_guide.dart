import 'dart:convert';

import 'app_link.dart';
import 'ask_tools.dart';
import 'guide_text.dart';

/// The user guide as Ask reads it (obf-1223), the twin of the desktop
/// core's `ai_tools/guide.rs`: the guide's pages made plain text by
/// `tool/site/guide-text.js` into [guideJson], which both cores read. A
/// question about the app itself is answered from it, not from the
/// Notes: `read_guide` lists the pages, gives a page's outline, or one
/// of its boxes in full, in the language of the app, English where the
/// guide has none; `read_compendium` gives a box's section of the
/// compendium, the guide's in-depth twin (obf-1336).

/// The guide's text by language, read once.
final Map<String, Object?> _guide = switch (jsonDecode(guideJson)) {
  final Map<String, Object?> all => all,
  _ => const {},
};

/// How many lines of a box make the page's outline: its heading with its
/// link, and its purpose.
const _outlineLines = 2;

/// How many characters of a box's compendium section `read_compendium`
/// gives at most, its last line not counted: a fixed cut, about a
/// thousand tokens, so that one section does not flood a small local
/// model's context (obf-1336).
const compendiumChars = 4000;

/// What starts the line after a compendium section cut, before the
/// address of the rest.
const _rest = 'Cut here; the rest is at ';

/// The language the guide is read in for [language]: it, or English
/// where the guide has none.
String _shown(String language) =>
    _guide.containsKey(language) ? language : 'en';

/// The pages of the guide in [language], English where it has none.
List<Map<String, Object?>> _pages(String language) {
  final pages = _guide[_shown(language)];
  return [
    if (pages is List)
      for (final page in pages)
        if (page is Map<String, Object?>) page,
  ];
}

String _text(Map<String, Object?> json, String key) => switch (json[key]) {
  final String text => text,
  _ => '',
};

/// The lines under [key] of [json].
List<String> _lines(Map<String, Object?> json, String key) => [
  if (json[key] case final List<Object?> lines)
    for (final line in lines)
      if (line is String) line,
];

List<Map<String, Object?>> _boxes(Map<String, Object?> page) => [
  if (page['boxes'] case final List<Object?> boxes)
    for (final box in boxes)
      if (box is Map<String, Object?>) box,
];

/// The text under [key] of the arguments [args]; null for none, for an
/// empty one and for any other value.
String? _named(Object? args, String key) =>
    switch (args is Map ? args[key] : null) {
      final String text when text.isNotEmpty => text,
      _ => null,
    };

/// The one of [all] whose [key] is [name], or null.
Map<String, Object?>? _find(
  List<Map<String, Object?>> all,
  String key,
  String name,
) => all.where((one) => one[key] == name).firstOrNull;

/// The failure for the page [name] the guide has not, naming its [pages].
AskToolOutput _noPage(List<Map<String, Object?>> pages, String name) =>
    AskToolOutput.failed(
      'no guide page $name; the pages are '
      '${[for (final p in pages) _text(p, 'page')].join(', ')}',
    );

/// The failure for the box [name] the guide page [page] has not, naming
/// its [boxes].
AskToolOutput _noBox(
  List<Map<String, Object?>> boxes,
  String name,
  String page,
) => AskToolOutput.failed(
  'no box $name on the guide page $page; its boxes are '
  '${[for (final b in boxes) _text(b, 'box')].join(', ')}',
);

/// The answer of `read_guide` to [args] in [language] (obf-1223):
/// without a page the pages with their titles; with a page
/// its outline, the text before its boxes and each box's heading with its
/// link and its purpose; with a page and a box that box in full.
AskToolOutput readGuide(Object? args, String language) {
  final pages = _pages(language);
  final name = _named(args, 'page');
  if (name == null) {
    return AskToolOutput.json({
      'pages': [
        for (final page in pages)
          {'page': _text(page, 'page'), 'title': _text(page, 'title')},
      ],
    });
  }
  final page = _find(pages, 'page', name);
  if (page == null) return _noPage(pages, name);
  final boxes = _boxes(page);
  final boxName = _named(args, 'box');
  if (boxName == null) {
    return AskToolOutput.json({
      'page': name,
      'text': [
        ..._lines(page, 'intro'),
        for (final box in boxes) ..._lines(box, 'lines').take(_outlineLines),
      ].join('\n'),
      'title': _text(page, 'title'),
    });
  }
  final box = _find(boxes, 'box', boxName);
  if (box == null) return _noBox(boxes, boxName, name);
  return AskToolOutput.json({
    'box': boxName,
    'page': name,
    'text': _lines(box, 'lines').join('\n'),
    'title': _text(page, 'title'),
  });
}

/// The answer of `read_compendium` to [args] in [language] (obf-1336):
/// the compendium's section of the box `box` on the guide page `page`,
/// named as `read_guide` takes them, cut by [compendiumText] with the
/// address of the section on the website in the language read.
AskToolOutput readCompendium(Object? args, String language) {
  final pages = _pages(language);
  final name = _named(args, 'page');
  final boxName = _named(args, 'box');
  if (name == null || boxName == null) {
    return AskToolOutput.failed(
      'name a page and one of its boxes, as read_guide takes them',
    );
  }
  final page = _find(pages, 'page', name);
  if (page == null) return _noPage(pages, name);
  final boxes = _boxes(page);
  final box = _find(boxes, 'box', boxName);
  if (box == null) return _noBox(boxes, boxName, name);
  final url =
      '${AppLink.site}/${_shown(language)}/compendium/$name.html'
      '#${_text(box, 'name')}';
  return AskToolOutput.json({
    'box': boxName,
    'page': name,
    'text': compendiumText(_lines(box, 'deep'), url),
    'title': _text(page, 'title'),
  });
}

/// The [lines] of a compendium section as one text: in full while it
/// holds at most [limit] characters, else its whole lines that fit
/// ([limit] characters of its first line when that alone is longer) and
/// a line saying that the rest is at [url] (obf-1336). Characters are
/// counted as the desktop core counts them, by code point.
String compendiumText(
  List<String> lines,
  String url, [
  int limit = compendiumChars,
]) {
  final text = lines.join('\n');
  final runes = text.runes;
  if (runes.length <= limit) return text;
  final head = String.fromCharCodes(runes.take(limit + 1));
  final end = head.lastIndexOf('\n');
  final kept = end < 0
      ? String.fromCharCodes(runes.take(limit))
      : head.substring(0, end);
  return '$kept\n$_rest$url';
}
