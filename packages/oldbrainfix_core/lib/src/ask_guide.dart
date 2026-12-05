import 'dart:convert';

import 'ask_tools.dart';
import 'guide_text.dart';

/// The user guide as Ask reads it (obf-1223), the twin of the desktop
/// core's `ai_tools/guide.rs`: the guide's pages made plain text by
/// `tool/site/guide-text.js` into [guideJson], which both cores read. A
/// question about the app itself is answered from it, not from the
/// Notes: `read_guide` lists the pages, gives a page's outline, or one
/// of its boxes in full, in the language of the app, English where the
/// guide has none.

/// The guide's text by language, read once.
final Map<String, Object?> _guide = switch (jsonDecode(guideJson)) {
  final Map<String, Object?> all => all,
  _ => const {},
};

/// How many lines of a box make the page's outline: its heading with its
/// link, and its purpose.
const _outlineLines = 2;

/// The pages of the guide in [language], English where it has none.
List<Map<String, Object?>> _pages(String language) {
  final pages = _guide[language] ?? _guide['en'];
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

/// The answer of `read_guide` to [args] in [language] (obf-1223):
/// without a page the pages with their titles and summaries; with a page
/// its outline, the text before its boxes and each box's heading with its
/// link and its purpose; with a page and a box that box in full.
AskToolOutput readGuide(Object? args, String language) {
  final pages = _pages(language);
  final name = _named(args, 'page');
  if (name == null) {
    return AskToolOutput.json({
      'pages': [
        for (final page in pages)
          {
            'page': _text(page, 'page'),
            'summary': _text(page, 'summary'),
            'title': _text(page, 'title'),
          },
      ],
    });
  }
  final page = pages.where((p) => p['page'] == name).firstOrNull;
  if (page == null) {
    return AskToolOutput.failed(
      'no guide page $name; the pages are '
      '${[for (final p in pages) _text(p, 'page')].join(', ')}',
    );
  }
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
  final box = boxes.where((b) => b['box'] == boxName).firstOrNull;
  if (box == null) {
    return AskToolOutput.failed(
      'no box $boxName on the guide page $name; its boxes are '
      '${[for (final b in boxes) _text(b, 'box')].join(', ')}',
    );
  }
  return AskToolOutput.json({
    'box': boxName,
    'page': name,
    'text': _lines(box, 'lines').join('\n'),
    'title': _text(page, 'title'),
  });
}
