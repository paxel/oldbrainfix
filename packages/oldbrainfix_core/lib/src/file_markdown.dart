part of 'file_text.dart';

// The text of Word documents and OpenDocument texts as Markdown
// (obf-1235, ADR 0047), within the subset of ADR 0033: headings, bold,
// italic, lists, tables and links; strike-through, code and code blocks
// too for a rich paste (obf-1174, `html_markdown.dart`); as the desktop
// core's `file_text/markdown.rs` writes it, character for character.

/// A run of text read out of a document, with its formats.
class _Run {
  String text;
  final bool bold;
  final bool italic;

  /// Where the link it is in leads; null outside a link.
  final String? link;

  /// Struck through, and code (obf-1174).
  final bool strike;
  final bool code;

  _Run(
    this.text,
    this.bold,
    this.italic,
    this.link, {
    this.strike = false,
    this.code = false,
  });

  bool sameFormat(_Run other) =>
      other.bold == bold &&
      other.italic == italic &&
      other.link == link &&
      other.strike == strike &&
      other.code == code;
}

/// A paragraph being read: a heading of [heading] 1 or 2, else 0; an
/// item of a list, [numbered] or bulleted, [level] 0 to 2 in (two spaces
/// each, obf-1187), else [numbered] null; and its runs.
class _Para {
  int heading = 0;
  bool? numbered;
  int level = 0;
  final runs = <_Run>[];
}

/// Writes a document's paragraphs and tables as Markdown: each paragraph
/// on a line, a table between blank lines.
class _MarkdownOut {
  final _out = StringBuffer();
  final _paras = <_Para>[];

  /// How deep in tables the reading is; only the outermost one is
  /// written as a table, a table in a cell goes into the cell's text.
  var _tables = 0;
  List<List<String>>? _rows;
  (int, List<String>)? _row;
  (int, List<String>)? _cell;
  var _span = 1;

  /// The text written.
  String get written => _out.toString();

  /// The paragraph being read, the innermost one; null outside one.
  _Para? get para => _paras.isEmpty ? null : _paras.last;

  /// Starts a paragraph, inside the one being read too (a text box, a
  /// note), which is then written first.
  void paragraph() => _paras.add(_Para());

  /// Adds [text] to the paragraph being read, with its formats.
  void text(
    String text, {
    bool bold = false,
    bool italic = false,
    String? link,
    bool strike = false,
    bool code = false,
  }) {
    final p = para;
    if (p == null || text.isEmpty) return;
    p.runs.add(
      _Run(
        text.replaceAll('\r\n', '\n').replaceAll('\r', '\n'),
        bold,
        italic,
        link,
        strike: strike,
        code: code,
      ),
    );
  }

  /// Writes [code] as a fenced code block on lines of its own, its
  /// fences of backticks longer than any run of them in it and at least
  /// three, as `Markdown.codeBlock` makes them; nothing for code of
  /// blanks alone or inside a table.
  void codeBlock(String code) {
    if (_tables > 0) return;
    var lines = code.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    var end = lines.length;
    while (end > 0 && lines.codeUnitAt(end - 1) == 0x0A) {
      end--;
    }
    lines = lines.substring(0, end);
    if (lines.codeUnits.every((c) => c == 0x20 || c == 0x09 || c == 0x0A)) {
      return;
    }
    final fence = '`' * math.max(3, _longestTicks(lines) + 1);
    _out.write('$fence\n$lines\n$fence\n');
  }

  /// The longest run of backticks in [text].
  static int _longestTicks(String text) {
    var longest = 0;
    var run = 0;
    for (final c in text.codeUnits) {
      run = c == 0x60 ? run + 1 : 0;
      if (run > longest) longest = run;
    }
    return longest;
  }

  /// Ends the paragraph being read: a line of its own, or in a table's
  /// cell a part of the cell's text.
  void endParagraph() {
    if (_paras.isEmpty) return;
    final p = _paras.removeLast();
    if (_tables > 0) {
      final line = _trimSpaces(_inline(p.runs, oneLine: true, cell: true));
      if (_cell case (_, final parts)? when line.isNotEmpty) parts.add(line);
      return;
    }
    final prefix = switch ((p.heading, p.numbered)) {
      (1, _) => '# ',
      (> 1, _) => '## ',
      (_, final numbered?) => '${'  ' * p.level}${numbered ? '1.' : '-'} ',
      _ => '',
    };
    final body = _inline(
      p.runs,
      oneLine: p.heading > 0,
      emphasis: p.heading == 0,
      cell: false,
    );
    if (body.trim().isNotEmpty) _out.write('$prefix$body');
    _out.write('\n');
  }

  void table() {
    if (_tables++ == 0) _rows = [];
  }

  /// Starts a row, written [repeat] times.
  void row({int repeat = 1}) {
    if (_tables == 1) _row = (repeat, []);
  }

  /// Starts a cell, written [repeat] times.
  void cell({int repeat = 1}) {
    if (_tables != 1) return;
    _cell = (repeat, []);
    _span = 1;
  }

  /// The cell being read spans [span] columns: empty cells follow it.
  void span(int span) {
    if (_tables == 1) _span = span;
  }

  void endCell() {
    if (_tables != 1) return;
    final (cell, row) = (_cell, _row);
    _cell = null;
    if ((cell, row) case ((final repeat, final parts)?, (_, final cells)?)) {
      final text = parts.join(' ');
      for (var i = 0; i < repeat; i++) {
        cells.add(text);
      }
      for (var i = 1; i < _span; i++) {
        cells.add('');
      }
    }
  }

  void endRow() {
    if (_tables != 1) return;
    final (row, rows) = (_row, _rows);
    _row = null;
    if ((row, rows) case ((final repeat, final cells), final into?)) {
      for (var i = 0; i < repeat; i++) {
        into.add(cells);
      }
    }
  }

  /// Ends a table: the outermost one is written as GFM's, its first row
  /// the header row, rows without text left out, as many columns as the
  /// last cell with text needs; nothing when no cell has text.
  void endTable() {
    if (_tables == 0) return;
    _tables--;
    if (_tables > 0) return;
    final rows = [
      for (final row in _rows ?? const <List<String>>[])
        if (row.any((c) => c.isNotEmpty)) row,
    ];
    _rows = null;
    if (rows.isEmpty) return;
    var columns = 1;
    for (final row in rows) {
      for (var i = 0; i < row.length; i++) {
        if (row[i].isNotEmpty && i + 1 > columns) columns = i + 1;
      }
    }
    _out.write('\n');
    for (final (k, row) in rows.indexed) {
      final cells = [
        for (var i = 0; i < columns; i++) i < row.length ? row[i] : '',
      ];
      _out.write('| ${cells.join(' | ')} |\n');
      if (k == 0) _out.write('|${' --- |' * columns}\n');
    }
    _out.write('\n');
  }

  /// [runs] as one line's Markdown, or several where they break the
  /// line: runs alike joined, each one's text escaped
  /// ([Markdown.escape]), bold, italic and struck through ones between
  /// `**`, `*` and `~~` where [emphasis] asks for them, code between
  /// backticks, runs in a link as its label. [oneLine] writes tabs and
  /// line breaks as spaces; in a table's [cell] a `|` of code is `\|`.
  static String _inline(
    List<_Run> runs, {
    bool oneLine = false,
    bool emphasis = true,
    required bool cell,
  }) {
    final merged = <_Run>[];
    for (final run in runs) {
      final text = oneLine
          ? run.text.replaceAll(RegExp('[\t\n]'), ' ')
          : run.text;
      final kept = _Run(
        text,
        emphasis && run.bold,
        emphasis && run.italic,
        _destination(run.link),
        strike: emphasis && run.strike,
        code: run.code,
      );
      if (merged.isNotEmpty && merged.last.sameFormat(kept)) {
        merged.last.text += text;
      } else {
        merged.add(kept);
      }
    }
    final out = StringBuffer();
    var k = 0;
    while (k < merged.length) {
      final link = merged[k].link;
      final label = StringBuffer();
      do {
        label.write(_emphasised(merged[k], cell: cell));
        k++;
      } while (link != null && k < merged.length && merged[k].link == link);
      final written = label.toString();
      if (link == null || written.trim().isEmpty || written.contains('\n')) {
        out.write(written);
      } else {
        out.write('[$written]($link)');
      }
    }
    return out.toString();
  }

  /// The text of [run] escaped, or as code ([_codeSpan]), each of its
  /// lines between the marks of its formats, the spaces at their ends
  /// outside them.
  static String _emphasised(_Run run, {required bool cell}) {
    final emphasis = run.bold && run.italic
        ? '***'
        : run.bold
        ? '**'
        : run.italic
        ? '*'
        : '';
    final strike = run.strike ? '~~' : '';
    final marks = '$strike$emphasis';
    final closing = '$emphasis$strike';
    return run.text
        .split('\n')
        .map((line) {
          if (marks.isEmpty && !run.code) return Markdown.escape(line);
          var start = 0;
          var end = line.length;
          while (start < end && _white(line.codeUnitAt(start))) {
            start++;
          }
          while (end > start && _white(line.codeUnitAt(end - 1))) {
            end--;
          }
          if (start == end) return line;
          final inner = line.substring(start, end);
          return '${line.substring(0, start)}$marks'
              '${run.code ? _codeSpan(inner, cell: cell) : Markdown.escape(inner)}'
              '$closing${line.substring(end)}';
        })
        .join('\n');
  }

  /// [code] between runs of backticks longer than any in it, a space
  /// inside both where it starts or ends with one; in a table's [cell]
  /// each `|` as `\|`, which code there shows as `|` (ADR 0033).
  static String _codeSpan(String code, {required bool cell}) {
    final ticks = '`' * (_longestTicks(code) + 1);
    final pad = code.startsWith('`') || code.endsWith('`') ? ' ' : '';
    final kept = cell ? code.replaceAll('|', r'\|') : code;
    return '$ticks$pad$kept$pad$ticks';
  }

  /// Whether [c] counts as space next to an emphasis mark (ADR 0033).
  static bool _white(int c) =>
      c == 0x20 ||
      c == 0x09 ||
      c == 0x0C ||
      c == 0xA0 ||
      c == 0x1680 ||
      (c >= 0x2000 && c <= 0x200A) ||
      c == 0x202F ||
      c == 0x205F ||
      c == 0x3000;

  /// The destination a link to [target] is written with: a web or mail
  /// address, its spaces as `%20`, with no other blank or control
  /// character, no `<`, `>` or `\`, and its parentheses balanced; null
  /// for any other, whose label stays as text.
  static String? _destination(String? target) {
    if (target == null) return null;
    final kept = _trimSpaces(target).replaceAll(' ', '%20');
    final lower = FileTexts._asciiLower(kept);
    if (!lower.startsWith('http://') &&
        !lower.startsWith('https://') &&
        !lower.startsWith('mailto:')) {
      return null;
    }
    var depth = 0;
    for (final c in kept.codeUnits) {
      if (c <= 0x20 || c == 0x7f || c == 0x3c || c == 0x3e || c == 0x5c) {
        return null;
      }
      if (c == 0x28) depth++;
      if (c == 0x29 && --depth < 0) return null;
    }
    return depth == 0 ? kept : null;
  }

  /// [text] without the spaces at its ends.
  static String _trimSpaces(String text) {
    var start = 0;
    var end = text.length;
    while (start < end && text.codeUnitAt(start) == 0x20) {
      start++;
    }
    while (end > start && text.codeUnitAt(end - 1) == 0x20) {
      end--;
    }
    return text.substring(start, end);
  }
}

/// A Word on/off property such as `<w:b/>`: on unless its value says
/// off.
bool _onOff(_Tag tag) => switch (tag.attribute('val')) {
  '0' || 'false' || 'off' || 'none' => false,
  _ => true,
};

/// The paragraph and character styles of a Word document
/// (`word/styles.xml`), by their ids.
class _DocxStyles {
  final _styles = <String, _DocxStyle>{};

  _DocxStyles(String? xml) {
    if (xml == null) return;
    _DocxStyle? current;
    var inParagraph = 0;
    var inRun = 0;
    for (final event in _Xml(xml).events()) {
      switch (event) {
        case _Start(:final tag):
          final style = current;
          switch (FileTexts._local(tag.name)) {
            case 'style' when !tag.empty:
              current = _DocxStyle();
              _styles[tag.attribute('styleId') ?? ''] = current;
            case 'name' when style != null:
              style.name = tag.attribute('val');
            case 'basedOn' when style != null:
              style.basedOn = tag.attribute('val');
            case 'pPr' when !tag.empty:
              inParagraph++;
            case 'rPr' when !tag.empty:
              inRun++;
            case 'outlineLvl' when style != null && inParagraph > 0:
              style.outline = FileTexts._whole(tag.attribute('val') ?? '');
            case 'numId' when style != null && inParagraph > 0:
              style.numId = tag.attribute('val');
            case 'ilvl' when style != null && inParagraph > 0:
              style.ilvl = FileTexts._whole(tag.attribute('val') ?? '');
            case 'b' when style != null && inRun > 0 && inParagraph == 0:
              style.bold = _onOff(tag);
            case 'i' when style != null && inRun > 0 && inParagraph == 0:
              style.italic = _onOff(tag);
          }
        case _End(:final name):
          switch (FileTexts._local(name)) {
            case 'style':
              current = null;
            case 'pPr':
              if (inParagraph > 0) inParagraph--;
            case 'rPr':
              if (inRun > 0) inRun--;
          }
        case _Text():
          break;
      }
    }
  }

  /// The first value [get] finds on the style [id] or the styles it is
  /// based on, at most 16 deep.
  T? find<T>(String? id, T? Function(_DocxStyle) get) {
    var at = id;
    for (var i = 0; i < 16 && at != null; i++) {
      final style = _styles[at];
      if (style == null) return null;
      final value = get(style);
      if (value != null) return value;
      at = style.basedOn;
    }
    return null;
  }

  /// The heading level of the paragraph style [id]: its outline level,
  /// else its name "heading 1" to "heading 9" or "Title" (an id of that
  /// form for a style not defined); 0 for none.
  int heading(String? id) {
    if (id == null) return 0;
    if (!_styles.containsKey(id)) return _named(id);
    return find(id, (s) {
          if (s.outline case final outline?) {
            return outline < 9 ? outline + 1 : 0;
          }
          final named = _named(s.name ?? '');
          return named > 0 ? named : null;
        }) ??
        0;
  }

  /// The heading level the style name [name] says, 0 for none.
  static int _named(String name) {
    final lower = FileTexts._asciiLower(name).replaceAll(' ', '');
    if (lower == 'title') return 1;
    if (!lower.startsWith('heading')) return 0;
    final level = FileTexts._whole(lower.substring(7));
    return level != null && level >= 1 && level <= 9 ? level : 0;
  }
}

class _DocxStyle {
  String? name;
  String? basedOn;
  int? outline;
  String? numId;
  int? ilvl;
  bool? bold;
  bool? italic;
}

/// What the numbering of a Word document (`word/numbering.xml`) makes of
/// each list's levels: by the list's id and the level, whether its items
/// are numbered (true), bulleted (false) or have no mark (null). A level
/// not found is bulleted.
Map<(String, int), bool?> _docxNumbering(String? xml) {
  if (xml == null) return const {};
  final formats = <(String, int), String>{};
  final lists = <String, String>{};
  String? abstract;
  int? level;
  String? list;
  for (final event in _Xml(xml).events()) {
    switch (event) {
      case _Start(:final tag):
        switch (FileTexts._local(tag.name)) {
          case 'abstractNum' when !tag.empty:
            abstract = tag.attribute('abstractNumId');
          case 'lvl' when !tag.empty:
            level = FileTexts._whole(tag.attribute('ilvl') ?? '');
          case 'numFmt':
            if ((abstract, level) case (final a?, final l?)) {
              formats[(a, l)] = tag.attribute('val') ?? '';
            }
          case 'num' when !tag.empty:
            list = tag.attribute('numId');
          case 'abstractNumId':
            if ((list, tag.attribute('val')) case (final n?, final a?)) {
              lists[n] = a;
            }
        }
      case _End(:final name):
        switch (FileTexts._local(name)) {
          case 'abstractNum':
            abstract = null;
          case 'lvl':
            level = null;
          case 'num':
            list = null;
        }
      case _Text():
        break;
    }
  }
  return {
    for (final MapEntry(key: list, value: abstract) in lists.entries)
      for (final MapEntry(key: (a, l), value: format) in formats.entries)
        if (a == abstract)
          (list, l): switch (format) {
            'bullet' => false,
            'none' => null,
            _ => true,
          },
  };
}

/// The paragraph properties of a Word paragraph being read.
class _DocxPara {
  String? style;
  int? outline;
  String? numId;
  int? ilvl;
}

/// The text of a Word document as Markdown (obf-1235): each paragraph on
/// a line, a heading by its style or outline level, an item of a list by
/// its numbering, a table as GFM's, bold, italic and links to web and
/// mail addresses; tabs and line breaks as written, deleted text and
/// field codes left out.
String _docxMarkdown(_Parts parts) {
  final xml = parts.text('word/document.xml');
  if (xml == null) return '';
  final styles = _DocxStyles(parts.text('word/styles.xml'));
  final numbering = _docxNumbering(parts.text('word/numbering.xml'));
  final targets = {
    for (final (id, target) in FileTexts._relationships(
      parts.text('word/_rels/document.xml.rels') ?? '',
    ))
      id: target,
  };
  final out = _MarkdownOut();
  final paras = <_DocxPara>[];
  final links = <String?>[];
  var inProperties = 0;
  var inRun = 0;
  var inRunProperties = 0;
  var inText = 0;
  bool? bold;
  bool? italic;
  String? runStyle;
  void write(String text) {
    final style = paras.isEmpty ? null : paras.last.style;
    out.text(
      text,
      bold:
          bold ??
          styles.find(runStyle, (s) => s.bold) ??
          styles.find(style, (s) => s.bold) ??
          false,
      italic:
          italic ??
          styles.find(runStyle, (s) => s.italic) ??
          styles.find(style, (s) => s.italic) ??
          false,
      link: links.isEmpty ? null : links.last,
    );
  }

  void endParagraph() {
    final p = out.para;
    if (paras.isNotEmpty && p != null) {
      final props = paras.removeLast();
      final level = switch (props.outline) {
        final outline? => outline < 9 ? outline + 1 : 0,
        null => styles.heading(props.style),
      };
      p.heading = level > 1 ? 2 : level;
      final numId = props.numId ?? styles.find(props.style, (s) => s.numId);
      if (level == 0 && numId != null && numId != '0') {
        final ilvl = props.ilvl ?? styles.find(props.style, (s) => s.ilvl) ?? 0;
        p.numbered = numbering.containsKey((numId, ilvl))
            ? numbering[(numId, ilvl)]
            : false;
        p.level = ilvl > 2 ? 2 : ilvl;
      }
    }
    out.endParagraph();
  }

  for (final event in _Xml(xml).events()) {
    switch (event) {
      case _Start(:final tag):
        final props = paras.isEmpty ? null : paras.last;
        switch (FileTexts._local(tag.name)) {
          case 'p':
            paras.add(_DocxPara());
            out.paragraph();
            if (tag.empty) endParagraph();
          case 'pPr' when !tag.empty:
            inProperties++;
          case 'pStyle' when props != null && inProperties > 0:
            props.style = tag.attribute('val');
          case 'outlineLvl' when props != null && inProperties > 0:
            props.outline = FileTexts._whole(tag.attribute('val') ?? '');
          case 'numId' when props != null && inProperties > 0:
            props.numId = tag.attribute('val');
          case 'ilvl' when props != null && inProperties > 0:
            props.ilvl = FileTexts._whole(tag.attribute('val') ?? '');
          case 'r' when !tag.empty:
            inRun++;
            bold = null;
            italic = null;
            runStyle = null;
          case 'rPr' when !tag.empty && inRun > 0:
            inRunProperties++;
          case 'b' when inRunProperties > 0:
            bold = _onOff(tag);
          case 'i' when inRunProperties > 0:
            italic = _onOff(tag);
          case 'rStyle' when inRunProperties > 0:
            runStyle = tag.attribute('val');
          case 't' when !tag.empty:
            inText++;
          case 'tab' when tag.empty && inRun > 0:
            write('\t');
          case 'br' || 'cr' when tag.empty:
            write('\n');
          case 'hyperlink' when !tag.empty:
            links.add(switch (tag.attribute('id')) {
              final id? => targets[id],
              null => null,
            });
          case 'tbl' when !tag.empty:
            out.table();
          case 'tr' when !tag.empty:
            out.row();
          case 'tc' when !tag.empty:
            out.cell();
          case 'gridSpan':
            final span = FileTexts._whole(tag.attribute('val') ?? '') ?? 1;
            out.span(span.clamp(1, FileTexts._maxRepeat));
        }
      case _End(:final name):
        switch (FileTexts._local(name)) {
          case 'p':
            endParagraph();
          case 'pPr':
            if (inProperties > 0) inProperties--;
          case 'r':
            if (inRun > 0) inRun--;
            bold = null;
            italic = null;
            runStyle = null;
          case 'rPr':
            if (inRunProperties > 0) inRunProperties--;
          case 't':
            if (inText > 0) inText--;
          case 'hyperlink':
            if (links.isNotEmpty) links.removeLast();
          case 'tbl':
            out.endTable();
          case 'tr':
            out.endRow();
          case 'tc':
            out.endCell();
        }
      case _Text(:final text):
        if (inText > 0) write(text);
    }
  }
  return out.written;
}

/// The text styles and list styles of an OpenDocument text, from
/// `styles.xml` and then `content.xml`.
class _OdtStyles {
  /// Each style by its name: the style it is based on, and whether it
  /// makes text bold and italic, null where it does not say.
  final _styles = <String, (String?, bool?, bool?)>{};

  /// Each list style by its name: by level from 1, whether its items are
  /// numbered.
  final _lists = <String, Map<int, bool>>{};

  void read(String? xml) {
    if (xml == null) return;
    String? style;
    String? list;
    for (final event in _Xml(xml).events()) {
      switch (event) {
        case _Start(:final tag):
          switch (FileTexts._local(tag.name)) {
            case 'style':
              final name = tag.attribute('name');
              if (name != null) {
                _styles[name] = (
                  tag.attribute('parent-style-name'),
                  null,
                  null,
                );
              }
              style = tag.empty ? null : name;
            case 'text-properties':
              if (style != null) {
                if (_styles[style] case (final parent, final b, final i)?) {
                  final weight = tag.attribute('font-weight');
                  final slant = tag.attribute('font-style');
                  _styles[style] = (
                    parent,
                    weight == null
                        ? b
                        : weight == 'bold' ||
                              (FileTexts._whole(weight) ?? 0) >= 600,
                    slant == null ? i : slant == 'italic' || slant == 'oblique',
                  );
                }
              }
            case 'list-style':
              list = tag.empty ? null : tag.attribute('name');
              if (list != null) _lists[list] = {};
            case 'list-level-style-number' when list != null:
              if (FileTexts._whole(tag.attribute('level') ?? '')
                  case final l?) {
                _lists[list]?[l] = tag.attribute('num-format') != '';
              }
            case 'list-level-style-bullet' || 'list-level-style-image'
                when list != null:
              if (FileTexts._whole(tag.attribute('level') ?? '')
                  case final l?) {
                _lists[list]?[l] = false;
              }
          }
        case _End(:final name):
          switch (FileTexts._local(name)) {
            case 'style':
              style = null;
            case 'list-style':
              list = null;
          }
        case _Text():
          break;
      }
    }
  }

  /// Whether the style [name] makes text bold ([italic] false) or italic,
  /// by it or the styles it is based on, at most 16 deep; null where none
  /// says.
  bool? says(String? name, {required bool italic}) {
    var at = name;
    for (var i = 0; i < 16 && at != null; i++) {
      final style = _styles[at];
      if (style == null) return null;
      final value = italic ? style.$3 : style.$2;
      if (value != null) return value;
      at = style.$1;
    }
    return null;
  }

  /// Whether the items of the list style [name] at [level] are numbered;
  /// bulleted where it does not say.
  bool numbered(String? name, int level) => _lists[name]?[level] ?? false;
}

/// The text of an OpenDocument text as Markdown (obf-1235): each
/// paragraph and heading on a line, a heading by its outline level, an
/// item of a list by its list style, a table as GFM's, bold, italic and
/// links to web and mail addresses; spaces, tabs and line breaks as
/// written, tracked deletions left out.
String _odtMarkdown(_Parts parts) {
  final xml = parts.text('content.xml');
  if (xml == null) return '';
  final styles = _OdtStyles()
    ..read(parts.text('styles.xml'))
    ..read(xml);
  final out = _MarkdownOut();
  var inBody = 0;
  var inParagraph = 0;
  var inDeleted = 0;
  // Each paragraph's and span's style, innermost last.
  final formats = <String?>[];
  final links = <String?>[];
  // The style of each list, innermost last; an inner one without its
  // own has its outer one's.
  final lists = <String?>[];
  var item = false;
  bool says({required bool italic}) {
    for (final style in formats.reversed) {
      if (styles.says(style, italic: italic) case final value?) return value;
    }
    return false;
  }

  void write(String text) => out.text(
    text,
    bold: says(italic: false),
    italic: says(italic: true),
    link: links.isEmpty ? null : links.last,
  );

  void startParagraph(_Tag tag) {
    out.paragraph();
    final p = out.para;
    if (p == null) return;
    if (FileTexts._local(tag.name) == 'h') {
      final level = FileTexts._whole(tag.attribute('outline-level') ?? '') ?? 1;
      p.heading = level > 1 ? 2 : 1;
    } else if (item && lists.isNotEmpty) {
      p.numbered = styles.numbered(lists.last, lists.length);
      p.level = lists.length > 3 ? 2 : lists.length - 1;
    }
    item = false;
  }

  for (final event in _Xml(xml).events()) {
    final reading = inBody > 0 && inDeleted == 0;
    switch (event) {
      case _Start(:final tag):
        final name = FileTexts._local(tag.name);
        if (tag.empty) {
          if (!reading) continue;
          switch (name) {
            case 'p' || 'h':
              startParagraph(tag);
              out.endParagraph();
            case 'table-cell' || 'covered-table-cell':
              out.cell(
                repeat: FileTexts._repeated(tag, 'number-columns-repeated'),
              );
              out.endCell();
            case 'table-row':
              out.row(repeat: FileTexts._repeated(tag, 'number-rows-repeated'));
              out.endRow();
            case _ when inParagraph > 0:
              final mark = StringBuffer();
              FileTexts._inlineMark(tag, mark);
              write(mark.toString());
          }
          continue;
        }
        switch (name) {
          case 'body':
            inBody++;
          case 'tracked-changes':
            inDeleted++;
          case _ when !reading:
            break;
          case 'p' || 'h':
            inParagraph++;
            startParagraph(tag);
            formats.add(tag.attribute('style-name'));
          case 'span':
            formats.add(tag.attribute('style-name'));
          case 'a':
            links.add(tag.attribute('href'));
          case 'list':
            lists.add(
              tag.attribute('style-name') ??
                  (lists.isEmpty ? null : lists.last),
            );
          case 'list-item':
            item = true;
          case 'list-header':
            item = false;
          case 'table':
            out.table();
          case 'table-row':
            out.row(repeat: FileTexts._repeated(tag, 'number-rows-repeated'));
          case 'table-cell' || 'covered-table-cell':
            out.cell(
              repeat: FileTexts._repeated(tag, 'number-columns-repeated'),
            );
        }
      case _End(:final name):
        switch (FileTexts._local(name)) {
          case 'body':
            if (inBody > 0) inBody--;
          case 'tracked-changes':
            if (inDeleted > 0) inDeleted--;
          case _ when !reading:
            break;
          case 'p' || 'h':
            if (inParagraph > 0) inParagraph--;
            if (formats.isNotEmpty) formats.removeLast();
            out.endParagraph();
          case 'span':
            if (formats.isNotEmpty) formats.removeLast();
          case 'a':
            if (links.isNotEmpty) links.removeLast();
          case 'list':
            if (lists.isNotEmpty) lists.removeLast();
            item = false;
          case 'list-item':
            item = false;
          case 'table':
            out.endTable();
          case 'table-row':
            out.endRow();
          case 'table-cell' || 'covered-table-cell':
            out.endCell();
        }
      case _Text(:final text):
        if (reading && inParagraph > 0) write(text);
    }
  }
  return out.written;
}
