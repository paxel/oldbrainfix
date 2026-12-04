/// Formatted text (ADR 0033): the subset of Markdown a Note's or a
/// Section's text in [TextFormats.markdown] is read in, the visible text
/// without its marks, and the edits the editors make, the same in both
/// cores (`markdown.rs`).
///
/// The text is kept as it was written; nothing here rewrites it, and
/// whatever the subset does not know shows as the characters it is.
/// Every line is a block of its own, so a line break always shows as
/// one. A line is, the first that fits:
///
/// - a heading: up to three spaces, `#` or `##`, then a space, a tab or
///   the line's end;
/// - a quote: up to three spaces and `>`, one space or tab after it
///   belonging to the mark;
/// - a bulleted item: any spaces and tabs, `-`, `*` or `+`, then a space,
///   a tab or the line's end;
/// - a numbered item: any spaces and tabs, one to nine digits and `.`,
///   then a space, a tab or the line's end;
/// - a paragraph line otherwise, its spaces at the start included.
///
/// Spaces count one and a tab four. Lists nest three levels (obf-1187):
/// an item indented by two or more beyond the item above it, with only
/// items between them, is one level further in than that one; any other
/// line ends the list, so the item after it starts on the first level.
/// An item deeper than the third level shows on the third. The spaces
/// and tabs after an item's or a heading's mark belong to the mark. A
/// numbered item right after one of its level, with only items further
/// in between, shows the number after that one's; any other shows its
/// own.
///
/// Within a line: `\` before ASCII punctuation shows that character; a
/// run of backticks up to the next run of as many is code, shown as it
/// is, one space at both ends dropped when there is one at both; `[`
/// with its `]` and `(destination)` right after it is a link, its
/// destination without spaces, any parentheses in it balanced, and no
/// link inside; `*` and `_` runs are emphasis by CommonMark's flanking
/// rules, ASCII punctuation counting as punctuation and the start and
/// end of the line as space, one for italic and two for bold; a run of
/// exactly two `~` is strike-through, of exactly two `+` underline, of
/// exactly two `=` a highlight (ADR 0059) and of exactly two `|` covered
/// text (ADR 0062), by the flanking rules of `*`, a highlight's closing
/// `==` followed by `{.name}` of its colour, `==text=={.green}`. A line
/// of a table is split into its cells first, at every `|`, so no covered
/// text is read there. A `[` with its `]` and `{…}` right after it,
/// holding a colour's name and a size's mark, `[text]{.red .large}`, is
/// a bracketed span (ADR 0059); one holding the names of doodles,
/// `[word]{.ring}`, `[a]{.from-1}` and `[b]{.to-1}`, is a doodle's span,
/// a ring around its words or an end of an arrow (ADR 0061,
/// [MarkdownDoodles]). A `[` right after a `!` is neither a link nor a
/// span, so an image within a line shows as written.
///
/// A table (GFM, #128) takes a line of its own per row: a header row,
/// the delimiter row under it, `| --- | :-: |`, with as many cells, and
/// the rows under those; [MarkdownTables] reads and edits them, every
/// line of one a [MarkdownBlockKind.table] block.
///
/// A fenced code block (#212) is CommonMark's: a line of up to three
/// spaces and at least three backticks or tildes opens it, an info
/// string after them, whose first word is the language; it runs to the
/// first line of up to three spaces and at least as many of the same
/// character with only spaces and tabs after them, or to the end of the
/// text. Its lines are [MarkdownBlockKind.code] blocks, shown as
/// written; nothing in them is read as a format, a table, a tag or a
/// box.
///
/// An image (obf-1183, ADR 0060) is a line that is, without the spaces
/// and tabs at its ends, `![alt](photo:<hash>)`: one of the Note's photos
/// placed in the text by its hash; [MarkdownImages] reads and edits them,
/// each a [MarkdownBlockKind.image] block. A table and an image are the
/// blocks that stand in place of their lines ([MarkdownEmbed]).
library;

import 'app_link.dart';
import 'findings.dart';
import 'text_boxes.dart';
import 'text_format.dart';
import 'text_tags.dart';

part 'markdown_doodle.dart';
part 'markdown_image.dart';
part 'markdown_table.dart';
part 'markdown_table_sort.dart';

/// What a line of a formatted text is.
enum MarkdownBlockKind {
  paragraph,
  heading1,
  heading2,
  bullet,
  numbered,
  quote,

  /// A line of a table: its header row, its delimiter row, one of its
  /// rows, or the line marking its first column as headings.
  table,

  /// A line of a fenced code block: one of its fences or a line between
  /// them, shown as written.
  code,

  /// A line that is one of the Note's photos placed in the text
  /// (obf-1183, ADR 0060).
  image,
}

/// A fenced code block: where it lies in the text from [start] to [end],
/// its fences included, on the lines from [firstLine], its opening
/// fence, to [lastLine], its closing fence when [closed], else the
/// text's last line. Its [fence] is the run of backticks or tildes that
/// opened it, its [info] the info string after that without the spaces
/// and tabs around it, as written, and its [language] the first word of
/// that. Offsets are UTF-16 code units.
class MarkdownCodeBlock {
  final int start;
  final int end;
  final int firstLine;
  final int lastLine;
  final String fence;
  final String info;
  final bool closed;

  const MarkdownCodeBlock._({
    required this.start,
    required this.end,
    required this.firstLine,
    required this.lastLine,
    required this.fence,
    required this.info,
    required this.closed,
  });

  /// The first word of [info], what a highlighter would go by; empty
  /// when there is none.
  String get language {
    var end = 0;
    while (end < info.length && !Markdown._blank(info.codeUnitAt(end))) {
      end++;
    }
    return info.substring(0, end);
  }

  /// Whether the line [line] is one of its fences rather than a line of
  /// its content.
  bool isFence(int line) => line == firstLine || (closed && line == lastLine);
}

/// What a part of a line is: [text] and [code] hold what shows, the
/// others the parts inside them. [styled] is a bracketed span with a
/// colour, a size or both, [highlight] a ground of a colour behind its
/// words (ADR 0059), [doodle] a bracketed span a ring or an arrow's end
/// hangs on (ADR 0061), [covered] words covered on the screen until
/// tapped (ADR 0062).
enum MarkdownSpanKind {
  text,
  bold,
  italic,
  strike,
  code,
  link,
  underline,
  styled,
  highlight,
  doodle,
  covered,
}

/// A text colour of formatted text (ADR 0059), written as `.` and its
/// name in a bracketed span, `[text]{.red}`. The text holds only the
/// name; each app draws it in its [light] or [dark] shade, as
/// `0xRRGGBB`, by its theme, each at least 4.5:1 against the ground, the
/// question marks and the cards of that theme.
enum MarkdownColour {
  red(0xA31515, 0xFF9A9A),
  orange(0x9A4000, 0xFFB74D),
  green(0x1B5E20, 0x81C784),
  blue(0x0D47A1, 0x90CAF9),
  purple(0x7B1FA2, 0xDBA8E5),
  grey(0x455A64, 0xB0BEC5);

  final int light;
  final int dark;

  const MarkdownColour(this.light, this.dark);

  /// Its light shade as CSS, `#a31515`, for [Markdown.html].
  String get css => '#${light.toRadixString(16).padLeft(6, '0')}';
}

/// The colour of a highlight of formatted text (ADR 0059), the ground
/// behind its words: [yellow] for `==text==`, any other written as `.`
/// and its name after the closing `==`, `==text=={.green}`. The text
/// holds only the name; each app draws it in its [light] or [dark]
/// shade, as `0xRRGGBB`, by its theme, the words keeping the colour they
/// have, the text's own at least 4.5:1 on each.
enum MarkdownHighlight {
  yellow(0xFFF176, 0x6B5B00),
  green(0xC5E1A5, 0x2E5E30),
  blue(0xBBDEFB, 0x1F4E79),
  pink(0xF8BBD0, 0x7A2E4E),
  orange(0xFFCC80, 0x7A4500),
  purple(0xE1BEE7, 0x5B3470);

  final int light;
  final int dark;

  const MarkdownHighlight(this.light, this.dark);

  /// Its light shade as CSS, `#fff176`, for [Markdown.html].
  String get css => '#${light.toRadixString(16).padLeft(6, '0')}';
}

/// A font size of formatted text (ADR 0059), a fixed step from the size
/// of the text around it, written as `.` and its [mark] in a bracketed
/// span, `[text]{.large}`; the normal size has no mark. [scale] is the
/// step's factor, [css] the same for [Markdown.html].
enum MarkdownSize {
  small('small', 0.85, '0.85em'),
  large('large', 1.25, '1.25em'),
  veryLarge('x-large', 1.5, '1.5em');

  final String mark;
  final double scale;
  final String css;

  const MarkdownSize(this.mark, this.scale, this.css);
}

/// A part of a line: its [kind], where it lies in the text from [start]
/// to [end] with its marks, and its content between them, from
/// [contentStart] to [contentEnd]: a link's label, the characters
/// between a code part's backticks, a bracketed span's between `[` and
/// `]`, a highlight's between its `==`, its end after its `{…}` when it
/// has one. Offsets are UTF-16 code units of the whole text.
///
/// A [MarkdownSpanKind.text] part is either a run of characters shown as
/// written, [text] the same as the source from [start] to [end], or one
/// escaped character, `\*` showing `*`, its [contentStart] one after
/// [start].
class MarkdownSpan {
  final MarkdownSpanKind kind;
  final int start;
  final int end;
  final int contentStart;
  final int contentEnd;

  /// What a text or a code part shows; empty for the others.
  final String text;

  /// Where a link goes, its escapes resolved, as written by whoever wrote
  /// the text; empty for the others.
  final String url;

  /// The colour and the size of a bracketed span, one of them at least;
  /// null for the others. A span inside another shows its own.
  final MarkdownColour? colour;
  final MarkdownSize? size;

  /// The colour of a highlight, [MarkdownHighlight.yellow] when none is
  /// written; null for the others.
  final MarkdownHighlight? highlight;

  /// The parts inside bold, italic, strike-through, underline, a
  /// bracketed span, a highlight, a doodle's span, covered text and a
  /// link's label.
  final List<MarkdownSpan> children;

  const MarkdownSpan(
    this.kind, {
    required this.start,
    required this.end,
    required this.contentStart,
    required this.contentEnd,
    this.text = '',
    this.url = '',
    this.colour,
    this.size,
    this.highlight,
    this.children = const [],
  });

  /// The text this part shows, without its marks.
  String get visible =>
      kind == MarkdownSpanKind.text || kind == MarkdownSpanKind.code
      ? text
      : children.map((c) => c.visible).join();

  /// [visible], but covered text as [Markdown.coveredMask] (obf-1190).
  String get _screen => switch (kind) {
    MarkdownSpanKind.covered => Markdown.coveredMask,
    MarkdownSpanKind.text || MarkdownSpanKind.code => text,
    _ => children.map((c) => c._screen).join(),
  };
}

/// A line of a formatted text: its [kind], the [line] it is, counted as
/// [Markdown.lineAt] counts lines, where it lies in the text from
/// [start] to [end] without its line break, and where its content begins
/// after the mark, [contentStart]. Offsets are UTF-16 code units.
///
/// A line of a table holds the [table] it belongs to and, a row of it,
/// its [row] there, the header row 0; its [spans] are those of its cells,
/// left to right. The delimiter row and the line marking the first
/// column as headings have no [row].
///
/// A line of a fenced code block holds the [code] block it belongs to;
/// a line of its content is one part shown as written, a fence none.
///
/// An image holds the [image] it is; its [spans] are those of its alt
/// text, runs shown as written and escaped characters.
class MarkdownBlock {
  final MarkdownBlockKind kind;
  final int line;

  /// How far in an item is: 0, 1 or 2 (obf-1187); 0 for any other line.
  final int level;

  /// The number a numbered item shows; 0 for any other line.
  final int number;
  final int start;
  final int end;
  final int contentStart;
  final List<MarkdownSpan> spans;
  final MarkdownTable? table;
  final int? row;
  final MarkdownCodeBlock? code;
  final MarkdownImage? image;

  const MarkdownBlock(
    this.kind, {
    required this.line,
    required this.level,
    required this.number,
    required this.start,
    required this.end,
    required this.contentStart,
    required this.spans,
    this.table,
    this.row,
    this.code,
    this.image,
  });

  /// The text this line shows, without its marks: a table's row its
  /// cells that show something, a space between them, its other lines
  /// nothing; a code block's fence nothing.
  String get visible => switch ((table, row)) {
    (final table?, final row?) => table.rows[row].visible,
    (_?, null) => '',
    _ when code?.isFence(line) ?? false => '',
    _ => spans.map((s) => s.visible).join(),
  };

  /// [visible], but each covered text as [Markdown.coveredMask]
  /// (obf-1190); a table's row, which never holds any, as it reads.
  String get _screen => table == null && !(code?.isFence(line) ?? false)
      ? spans.map((s) => s._screen).join()
      : visible;

  /// The table or the image it is a line of ([MarkdownEmbed]).
  MarkdownEmbed? get embed {
    if (table case final table?) return table;
    return image;
  }

  /// Whether it shows nothing and goes with a line break: a table's
  /// delimiter row and the line marking its first column as headings,
  /// and a code block's fence.
  bool get _hidden =>
      (table != null && row == null) || (code?.isFence(line) ?? false);

  /// Whether formats, links and line formats leave it as it is: a line
  /// of a code block or an image.
  bool get _asWritten => code != null || image != null;
}

/// A block of a formatted text that stands in place of its lines, drawn
/// as a thing of its own rather than as lines of words (ADR 0060): a
/// [MarkdownTable] on the lines from its first to its last, or a
/// [MarkdownImage] on its one line. A later kind of such a block is
/// another class here, so every switch that draws them is told of it.
sealed class MarkdownEmbed {
  /// Where it lies in the text, from the start of its first line, in
  /// UTF-16 code units.
  int get start;

  /// Where it ends in the text, at the end of its last line without its
  /// line break.
  int get end;

  /// Its first line, counted as [Markdown.lineAt] counts lines.
  int get firstLine;

  /// Its last line.
  int get lastLine;
}

/// A text after an edit and the selection in it, in UTF-16 code units;
/// [start] and [end] are equal for a cursor.
typedef MarkdownChange = ({String text, int start, int end});

/// Reading formatted text and the edits the editors make on it.
abstract final class Markdown {
  /// Every line of [text] as a block, top line first.
  static List<MarkdownBlock> parse(String text) {
    final blocks = <MarkdownBlock>[];
    final lines = _lines(text);
    // How far in each item of the list above is written, the outer
    // first: the items it is further in than (obf-1187).
    final widths = <int>[];
    for (var i = 0; i < lines.length; i++) {
      if (_codeAt(text, lines, i) case final code?) {
        for (; i <= code.lastLine; i++) {
          final (start, end) = lines[i];
          blocks.add(
            MarkdownBlock(
              MarkdownBlockKind.code,
              line: i,
              level: 0,
              number: 0,
              start: start,
              end: end,
              contentStart: start,
              spans: [
                if (!code.isFence(i) && start < end)
                  MarkdownSpan(
                    MarkdownSpanKind.text,
                    start: start,
                    end: end,
                    contentStart: start,
                    contentEnd: end,
                    text: text.substring(start, end),
                  ),
              ],
              code: code,
            ),
          );
        }
        i--;
        continue;
      }
      if (_tableAt(text, lines, i) case final table?) {
        final header = table.rows.first.line;
        for (; i <= table.lastLine; i++) {
          final row = i == header
              ? 0
              : i > table.delimiterLine
              ? i - table.delimiterLine
              : null;
          blocks.add(
            MarkdownBlock(
              MarkdownBlockKind.table,
              line: i,
              level: 0,
              number: 0,
              start: lines[i].$1,
              end: lines[i].$2,
              contentStart: lines[i].$1,
              spans: [
                if (row != null)
                  for (final cell in table.rows[row].cells) ...cell.spans,
              ],
              table: table,
              row: row,
            ),
          );
        }
        i--;
        continue;
      }
      final (start, end) = lines[i];
      if (_imageAt(text, start, end, i) case final image?) {
        blocks.add(
          MarkdownBlock(
            MarkdownBlockKind.image,
            line: i,
            level: 0,
            number: 0,
            start: start,
            end: end,
            contentStart: start,
            spans: _altSpans(text, image.altStart, image.altEnd),
            image: image,
          ),
        );
        continue;
      }
      final (kind, width, written, content) = _block(text, start, end);
      var level = 0;
      if (_listed(kind)) {
        // A line that is no item ends the list above.
        if (blocks.isNotEmpty && !_listed(blocks.last.kind)) widths.clear();
        while (widths.isNotEmpty && width < widths.last + 2) {
          widths.removeLast();
        }
        level = widths.length < 2 ? widths.length : 2;
        widths.add(width);
      }
      blocks.add(
        MarkdownBlock(
          kind,
          line: i,
          level: level,
          number: kind == MarkdownBlockKind.numbered
              ? _shown(blocks, level, written)
              : 0,
          start: start,
          end: end,
          contentStart: content,
          spans: _Inline(text, content, end, links: true).parse(),
        ),
      );
    }
    return blocks;
  }

  /// Every table and image of [text], top first, each once
  /// ([MarkdownEmbed]).
  static List<MarkdownEmbed> embeds(String text) => [
    for (final b in parse(text))
      if (b.embed case final e? when e.firstLine == b.line) e,
  ];

  /// [text] as it reads without its marks, its line breaks as they are:
  /// what search looks in and what a preview shows. A table's delimiter
  /// row and the line marking its first column as headings go with a
  /// line break; each of its rows reads as its cells that show
  /// something, a space between them. So does a code block's fence, its
  /// other lines reading as written. An image reads as its alt text, its
  /// escapes resolved, an empty line when it has none.
  static String plain(String text) => _read(text, (block) => block.visible);

  /// What covered text reads as where a text shows as a plain string
  /// (obf-1190, ADR 0062): the same three dots for any words, so their
  /// length tells nothing either.
  static const coveredMask = '•••';

  /// [text] as it reads on the screen where no tap uncovers it, such as
  /// a notification, a row of the Agenda or a calendar entry (obf-1190,
  /// ADR 0062): [plain], but each covered text as [coveredMask]. Search,
  /// Copy, Share, the AI and the sync go on taking [plain].
  static String screenText(String text) =>
      text.contains('||') ? _read(text, (block) => block._screen) : plain(text);

  /// [text] as [plain] reads it, each line that shows as [shows] gives it.
  static String _read(String text, String Function(MarkdownBlock) shows) {
    final out = StringBuffer();
    var at = 0;
    final blocks = parse(text);
    for (final (i, block) in blocks.indexed) {
      if (block._hidden) {
        // The line break before it goes, or the one after the first
        // line.
        at = i == 0 && blocks.length > 1 ? blocks[1].start : block.end;
        continue;
      }
      out
        ..write(text.substring(at, block.start))
        ..write(shows(block));
      at = block.end;
    }
    return out.toString();
  }

  /// [text] as HTML, for an app that shows formatted text another app
  /// hands it (#129), the same in both cores. Lines in a row of
  /// paragraph lines are one `<p>`, of quote lines one `<blockquote>`,
  /// with `<br>` between them; a line of only spaces and tabs ends either
  /// and shows nothing. Headings are `<h1>` and `<h2>`. Items in a row
  /// are one `<ul>` or `<ol>`, `start` its first number unless that is
  /// 1, those one level further in a list inside the item above them,
  /// three levels deep at most (obf-1187); another kind of item starts a
  /// list of its own. A table is a `<table>`, its header row in `<thead>`
  /// with `<th>` cells, the first cell of each other row a `<th>` too
  /// when its first column holds headings, a column's alignment as
  /// `align`. A code block is a `<pre><code>`,
  /// `class="language-…"` its language when it has one, each line of its
  /// content followed by a line break. Bold is `<strong>`, italic `<em>`,
  /// strike-through `<del>`, underline `<u>`, code `<code>`, a bracketed
  /// span a `<span>` styled with its colour's light shade and its size
  /// from their fixed tables, a highlight a `<mark>` with its colour's
  /// light shade as its background (ADR 0059), a doodle's span its words
  /// alone (ADR 0061), covered text its words in a `<span>`, not covered
  /// (ADR 0062); a link is an `<a>` only when
  /// its destination is a web or e-mail address [mayOpen] allows, else
  /// its label alone, an app link's too (ADR 0046). An image is its alt
  /// text as a `<p>` of its own, nothing when it has none: no `<img>`, as
  /// no address of the text names a photo another app could load (ADR
  /// 0060). Every character of the text is escaped, so nothing in it is
  /// markup; status marks and tags are text. A line break follows each
  /// part at the top.
  static String html(String text) {
    final out = StringBuffer();
    // The paragraph or quote open, and the kinds of the lists open, the
    // outer one first, each with an item open.
    String? open;
    final lists = <MarkdownBlockKind>[];
    void closeLists(int keep) {
      while (lists.length > keep) {
        final kind = lists.removeLast();
        out.write(
          kind == MarkdownBlockKind.numbered ? '</li></ol>' : '</li></ul>',
        );
        if (lists.isEmpty) out.write('\n');
      }
    }

    void close() {
      if (open != null) out.write('</$open>\n');
      open = null;
      closeLists(0);
    }

    void openAs(String tag) {
      if (open == tag) {
        out.write('<br>');
      } else {
        close();
        out.write('<$tag>');
        open = tag;
      }
    }

    final blocks = parse(text);
    for (final block in blocks) {
      switch (block.kind) {
        case MarkdownBlockKind.code:
          final code = block.code;
          if (code == null || block.line != code.firstLine) continue;
          close();
          out.write(
            code.language.isEmpty
                ? '<pre><code>'
                : '<pre><code class="language-${_htmlEscape(code.language)}">',
          );
          for (var l = code.firstLine + 1; l <= code.lastLine; l++) {
            if (code.isFence(l)) continue;
            out
              ..write(
                _htmlEscape(text.substring(blocks[l].start, blocks[l].end)),
              )
              ..write('\n');
          }
          out.write('</code></pre>\n');
        case MarkdownBlockKind.table:
          final table = block.table;
          if (table == null || block.line != table.firstLine) continue;
          close();
          _htmlTable(out, table);
        case MarkdownBlockKind.image:
          close();
          if (block.spans.isNotEmpty) {
            out.write('<p>');
            _htmlSpans(out, block.spans);
            out.write('</p>\n');
          }
        case MarkdownBlockKind.paragraph:
          if (_skipBlank(text, block.start, block.end) == block.end) {
            close();
            continue;
          }
          openAs('p');
          _htmlSpans(out, block.spans);
        case MarkdownBlockKind.quote:
          openAs('blockquote');
          _htmlSpans(out, block.spans);
        case MarkdownBlockKind.heading1 || MarkdownBlockKind.heading2:
          close();
          final tag = block.kind == MarkdownBlockKind.heading1 ? 'h1' : 'h2';
          out.write('<$tag>');
          _htmlSpans(out, block.spans);
          out.write('</$tag>\n');
        case MarkdownBlockKind.bullet || MarkdownBlockKind.numbered:
          if (open != null) close();
          // One level further in only inside an item.
          final level = block.level < lists.length ? block.level : lists.length;
          closeLists(level + 1);
          if (lists.length == level + 1 && lists[level] == block.kind) {
            out.write('</li><li>');
          } else {
            closeLists(level);
            out.write(switch (block.kind) {
              MarkdownBlockKind.numbered when block.number != 1 =>
                '<ol start="${block.number}"><li>',
              MarkdownBlockKind.numbered => '<ol><li>',
              _ => '<ul><li>',
            });
            lists.add(block.kind);
          }
          _htmlSpans(out, block.spans);
      }
    }
    close();
    return out.toString();
  }

  static void _htmlTable(StringBuffer out, MarkdownTable table) {
    void row(MarkdownTableRow row, bool header) {
      out.write('<tr>');
      for (final (c, cell) in row.cells.indexed) {
        final tag = header || (c == 0 && table.headingColumn) ? 'th' : 'td';
        final align = c < table.aligns.length
            ? table.aligns[c]
            : MarkdownAlign.none;
        out.write(
          align == MarkdownAlign.none
              ? '<$tag>'
              : '<$tag align="${align.name}">',
        );
        _htmlSpans(out, cell.spans);
        out.write('</$tag>');
      }
      out.write('</tr>');
    }

    out.write('<table><thead>');
    row(table.rows.first, true);
    out.write('</thead>');
    if (table.rows.length > 1) {
      out.write('<tbody>');
      for (final r in table.rows.skip(1)) {
        row(r, false);
      }
      out.write('</tbody>');
    }
    out.write('</table>\n');
  }

  static void _htmlSpans(StringBuffer out, List<MarkdownSpan> spans) {
    for (final s in spans) {
      switch (s.kind) {
        case MarkdownSpanKind.text:
          out.write(_htmlEscape(s.text));
        case MarkdownSpanKind.code:
          out.write('<code>${_htmlEscape(s.text)}</code>');
        case MarkdownSpanKind.link when _webOrMail(s.url):
          out.write('<a href="${_htmlEscape(s.url)}">');
          _htmlSpans(out, s.children);
          out.write('</a>');
        case MarkdownSpanKind.link:
          _htmlSpans(out, s.children);
        case MarkdownSpanKind.bold ||
            MarkdownSpanKind.italic ||
            MarkdownSpanKind.strike ||
            MarkdownSpanKind.underline:
          final tag = switch (s.kind) {
            MarkdownSpanKind.bold => 'strong',
            MarkdownSpanKind.italic => 'em',
            MarkdownSpanKind.underline => 'u',
            _ => 'del',
          };
          out.write('<$tag>');
          _htmlSpans(out, s.children);
          out.write('</$tag>');
        case MarkdownSpanKind.styled:
          // Only the tables' own values, never a character of the text.
          final style = [
            if (s.colour case final colour?) 'color:${colour.css}',
            if (s.size case final size?) 'font-size:${size.css}',
          ].join(';');
          out.write('<span style="$style">');
          _htmlSpans(out, s.children);
          out.write('</span>');
        case MarkdownSpanKind.highlight:
          final ground = (s.highlight ?? MarkdownHighlight.yellow).css;
          out.write('<mark style="background:$ground">');
          _htmlSpans(out, s.children);
          out.write('</mark>');
        // Its words alone: a doodle is drawn by the apps, and nothing of
        // its braces is written (ADR 0061).
        case MarkdownSpanKind.doodle:
          _htmlSpans(out, s.children);
        // Its words, not covered: a copy takes them as text (ADR 0062).
        case MarkdownSpanKind.covered:
          out.write('<span>');
          _htmlSpans(out, s.children);
          out.write('</span>');
      }
    }
  }

  /// [text] with `&`, `<`, `>`, `"` and `'` written as HTML references.
  static String _htmlEscape(String text) {
    final out = StringBuffer();
    for (final c in text.codeUnits) {
      out.write(switch (c) {
        0x26 => '&amp;',
        0x3C => '&lt;',
        0x3E => '&gt;',
        0x22 => '&quot;',
        0x27 => '&#39;',
        _ => String.fromCharCode(c),
      });
    }
    return out.toString();
  }

  /// Whether [text] uses any format: a line other than a paragraph line,
  /// or bold, italic, strike-through, underline, code, a link, a
  /// bracketed span, a highlight, a doodle's span or covered text. An
  /// escaped character is none.
  static bool uses(String text) => parse(text).any(
    (b) =>
        b.kind != MarkdownBlockKind.paragraph ||
        b.spans.any((s) => s.kind != MarkdownSpanKind.text),
  );

  /// [text], taken as plain text, written so that it reads as itself:
  /// [plain] of the result is [text], and it uses no format. For a
  /// Transcript or Photo Text put into a formatted text. A `\` goes
  /// before a line's mark, every `*`, `` ` ``, `[` and `|`, a `~`, a `+`
  /// or a `=` next to another of its kind, a `_` not between two characters
  /// that are neither space nor punctuation, and a `\` before ASCII
  /// punctuation. With every `|` escaped no line is a table's, so a
  /// line's mark is the one it has as a line of its own, and none is
  /// covered text.
  static String escape(String text) {
    final out = StringBuffer();
    var at = 0;
    for (final block in parse(text)) {
      out.write(text.substring(at, block.start));
      final mark = switch (_block(text, block.start, block.end).$1) {
        MarkdownBlockKind.paragraph => -1,
        MarkdownBlockKind.numbered => text.indexOf('.', block.start),
        _ => _skipBlank(text, block.start, block.end),
      };
      var from = block.start;
      for (var i = block.start; i < block.end; i++) {
        if (i == mark || _needsEscape(text, i, block.start, block.end)) {
          out
            ..write(text.substring(from, i))
            ..write(r'\');
          from = i;
        }
      }
      out.write(text.substring(from, block.end));
      at = block.end;
    }
    return out.toString();
  }

  /// The tags of [text] as [TextTags.find] finds them, but those in code,
  /// in a code block, in a link's destination or in a web address
  /// ([autolinks]).
  static List<FoundTag> tags(String text) =>
      _outside(literalRanges(text), text);

  /// The tags of the plain text [text] as [TextTags.find] finds them, but
  /// those in a web address ([plainAutolinks]).
  static List<FoundTag> plainTags(String text) =>
      _outside(plainAutolinks(text), text);

  static List<FoundTag> _outside(List<(int, int)> hidden, String text) => [
    for (final tag in TextTags.find(text))
      if (!hidden.any((h) => tag.start < h.$2 && h.$1 < tag.end)) tag,
  ];

  /// The bare web addresses of the plain text [text], each drawn as a
  /// link and opened as one (#222), as (start, end) in UTF-16 code
  /// units; nothing about them is stored. One starts with `http://` or
  /// `https://`, in any case of ASCII letters, not right after an ASCII
  /// letter or digit, and an ASCII letter or digit or a character beyond
  /// ASCII must follow. It runs up to a space of any kind (Unicode's
  /// White_Space), a `<`, a `>` or the end, then, as GitHub's autolinks
  /// do, loses its last character while that is one of `.,:;!?`, or a
  /// `)` with more `)` than `(` in it.
  static List<(int, int)> plainAutolinks(String text) {
    final found = <(int, int)>[];
    _addresses(text, 0, text.length, found);
    return found;
  }

  /// The bare web addresses of the formatted [text] as [plainAutolinks]
  /// finds them, each within the characters a part shows as written:
  /// none in code, in a code block or in a link, its label included.
  static List<(int, int)> autolinks(String text) {
    final found = <(int, int)>[];
    void walk(List<MarkdownSpan> spans) {
      for (final s in spans) {
        switch (s.kind) {
          // An escaped character starts none.
          case MarkdownSpanKind.text:
            _addresses(text, s.start, s.end, found);
          case MarkdownSpanKind.bold ||
              MarkdownSpanKind.italic ||
              MarkdownSpanKind.strike ||
              MarkdownSpanKind.underline ||
              MarkdownSpanKind.styled ||
              MarkdownSpanKind.highlight ||
              MarkdownSpanKind.doodle ||
              MarkdownSpanKind.covered:
            walk(s.children);
          case MarkdownSpanKind.code || MarkdownSpanKind.link:
            break;
        }
      }
    }

    for (final block in parse(text)) {
      if (!block._asWritten) walk(block.spans);
    }
    return found;
  }

  /// Adds the web addresses between [from] and [to] of [text] to [found].
  static void _addresses(
    String text,
    int from,
    int to,
    List<(int, int)> found,
  ) {
    var i = from;
    while (i < to) {
      final after = _scheme(text, i, to);
      if (after == null ||
          (i > 0 && _asciiWord(text.codeUnitAt(i - 1))) ||
          after >= to ||
          !_hostStart(text.codeUnitAt(after))) {
        i++;
        continue;
      }
      var end = after;
      while (end < to && !_endsAddress(text.codeUnitAt(end))) {
        end++;
      }
      while (true) {
        final last = text.codeUnitAt(end - 1);
        if ('.,:;!?'.codeUnits.contains(last)) {
          end--;
        } else if (last == 0x29 &&
            _count(text, i, end, 0x29) > _count(text, i, end, 0x28)) {
          end--;
        } else {
          break;
        }
      }
      found.add((i, end));
      i = end;
    }
  }

  /// Where the address after `http://` or `https://` at [at] of [text]
  /// starts, or null when none starts there.
  static int? _scheme(String text, int at, int to) {
    for (final scheme in const ['https://', 'http://']) {
      if (at + scheme.length > to) continue;
      var k = 0;
      while (k < scheme.length) {
        final c = text.codeUnitAt(at + k);
        final lower = c >= 0x41 && c <= 0x5A ? c | 0x20 : c;
        if (lower != scheme.codeUnitAt(k)) break;
        k++;
      }
      if (k == scheme.length) return at + k;
    }
    return null;
  }

  static int _count(String text, int from, int to, int c) {
    var n = 0;
    for (var i = from; i < to; i++) {
      if (text.codeUnitAt(i) == c) n++;
    }
    return n;
  }

  static bool _asciiWord(int c) =>
      (c >= 0x30 && c <= 0x39) || ((c | 0x20) >= 0x61 && (c | 0x20) <= 0x7A);

  static bool _hostStart(int c) =>
      _asciiWord(c) || (c > 0x7F && !_whiteSpace(c));

  static bool _endsAddress(int c) => c == 0x3C || c == 0x3E || _whiteSpace(c);

  /// Whether [c] is a space of Unicode's White_Space property, as Rust's
  /// `char::is_whitespace` takes it.
  static bool _whiteSpace(int c) =>
      (c >= 0x09 && c <= 0x0D) ||
      c == 0x20 ||
      c == 0x85 ||
      c == 0xA0 ||
      c == 0x1680 ||
      (c >= 0x2000 && c <= 0x200A) ||
      c == 0x2028 ||
      c == 0x2029 ||
      c == 0x202F ||
      c == 0x205F ||
      c == 0x3000;

  /// Where [text] holds characters taken as written, so no tag and no
  /// box: code, a code block, its fences included, a link's destination,
  /// a web address ([autolinks]) and an image's line, as (start, end) in
  /// UTF-16 code units.
  static List<(int, int)> literalRanges(String text) {
    final hidden = <(int, int)>[...autolinks(text)];
    void hide(List<MarkdownSpan> spans) {
      for (final s in spans) {
        if (s.kind == MarkdownSpanKind.code) hidden.add((s.start, s.end));
        if (s.kind == MarkdownSpanKind.link) hidden.add((s.contentEnd, s.end));
        hide(s.children);
      }
    }

    for (final block in parse(text)) {
      if (block.code case final code?) {
        if (block.line == code.firstLine) hidden.add((code.start, code.end));
        continue;
      }
      if (block.image != null) {
        // Its alt text holds no tag and no box (ADR 0060).
        hidden.add((block.start, block.end));
        continue;
      }
      hide(block.spans);
    }
    return hidden;
  }

  /// Whether a link to [url] may be opened: a web address, `http://` or
  /// `https://`, or an e-mail address, `mailto:`, in any case of ASCII
  /// letters, or an app link [AppLink.parse] reads (#261, ADR 0046). A
  /// text may come from another person's Device, so nothing else is
  /// opened from it: no file outside the shared folder, no other app's
  /// address, no script.
  static bool mayOpen(String url) =>
      _webOrMail(url) || AppLink.parse(url) != null;

  /// Whether [url] is a web or an e-mail address, which another app can
  /// open too.
  static bool _webOrMail(String url) {
    final lower = String.fromCharCodes([
      for (final c in url.codeUnits) c >= 0x41 && c <= 0x5A ? c | 0x20 : c,
    ]);
    return lower.startsWith('https://') ||
        lower.startsWith('http://') ||
        lower.startsWith('mailto:');
  }

  /// The word at the UTF-16 offset [offset] of [text], from where to
  /// where: letters, digits and `_`, and `'`, `’` and `-` between them,
  /// with a tag's `#` before it. A word ending at [offset] counts. Both
  /// are [offset] when there is none.
  static (int, int) wordAt(String text, int offset) {
    var at = offset.clamp(0, text.length);
    if (at > 0 &&
        at < text.length &&
        _low(text.codeUnitAt(at)) &&
        _high(text.codeUnitAt(at - 1))) {
      at--;
    }
    bool wordAfter(int i) => i < text.length && _word(_at(text, i));
    bool wordBefore(int i) => i > 0 && _word(_before(text, i));
    var end = at;
    while (true) {
      if (wordAfter(end)) {
        end += _at(text, end) > 0xFFFF ? 2 : 1;
      } else if (end < text.length &&
          _joiner(text.codeUnitAt(end)) &&
          wordBefore(end) &&
          wordAfter(end + 1)) {
        end++;
      } else {
        break;
      }
    }
    var start = at;
    while (true) {
      if (wordBefore(start)) {
        start -= _before(text, start) > 0xFFFF ? 2 : 1;
      } else if (start > 0 &&
          _joiner(text.codeUnitAt(start - 1)) &&
          wordAfter(start) &&
          wordBefore(start - 1)) {
        start--;
      } else {
        break;
      }
    }
    if (start == end) return (at, at);
    if (start > 0 &&
        text.codeUnitAt(start - 1) == _hash &&
        TextTags.find(text).any((t) => t.start == start - 1)) {
      start--;
    }
    return (start, end);
  }

  /// [text] with bold, italic, strike-through, underline, code or covered
  /// text ([kind]) put on the selection from [start] to [end], or taken
  /// off when it has it.
  ///
  /// A cursor takes the format off the part its content holds the cursor
  /// in, puts it on the word at the cursor, or, without a word, puts both
  /// marks there with the cursor between them. A selection is taken line
  /// by line without the spaces at its ends: when every such piece lies
  /// in a part of that kind, marks included, those parts lose their
  /// marks; otherwise every piece that does not gets them. Code gets more
  /// backticks than any run inside it, and a space inside when it starts
  /// or ends with one. The selection keeps what it selected. The lines
  /// of a code block and an image stay as they are, and for covered text
  /// the lines of a table too, as its `||` would split a cell there (ADR
  /// 0062).
  static MarkdownChange toggle(
    String text,
    int start,
    int end,
    MarkdownSpanKind kind,
  ) {
    if (!_inline.contains(kind)) {
      throw ArgumentError.value(
        kind,
        'kind',
        'not bold, italic, strike, underline, code or covered',
      );
    }
    bool kept(MarkdownBlock block) =>
        block._asWritten ||
        (kind == MarkdownSpanKind.covered && block.table != null);
    final (s, e) = _ordered(text, start, end);
    final blocks = parse(text);
    if (s == e) {
      final block = blocks[lineAt(text, s)];
      if (kept(block)) return (text: text, start: s, end: e);
      final inside = _deepest(
        block.spans,
        kind,
        (span) => span.contentStart <= s && s <= span.contentEnd,
      );
      if (inside != null) return _apply(text, _unwrap(inside), s, e);
      final (from, to) = wordAt(text, s);
      if (from == to) {
        final (open, close) = _marks(kind, '');
        return (
          text: text.replaceRange(s, s, '$open$close'),
          start: s + open.length,
          end: s + open.length,
        );
      }
      return _apply(text, _wrap(text, from, to, kind), s, e);
    }
    final pieces = [
      for (final piece in _pieces(text, blocks, s, e))
        if (!kept(piece.$1)) piece,
    ];
    if (pieces.isEmpty) return (text: text, start: s, end: e);
    final within = [
      for (final (block, from, to) in pieces)
        _deepest(
          block.spans,
          kind,
          (span) => span.start <= from && to <= span.end,
        ),
    ];
    final found = within.nonNulls.toList();
    if (found.length == within.length) {
      return _apply(text, [for (final span in found) ..._unwrap(span)], s, e);
    }
    return _apply(
      text,
      [
        for (final (i, (_, from, to)) in pieces.indexed)
          if (within[i] == null) ..._wrap(text, from, to, kind),
      ],
      s,
      e,
    );
  }

  /// [text] with a link to [url] on the selection from [start] to [end]
  /// on its first line, or on the word at a cursor. In a link already,
  /// its destination becomes [url], and a blank [url] takes the link
  /// off. Without a word, the link is put at the cursor with [label],
  /// or [url] without one, as its label, selected. Spaces and control
  /// characters in [url] are written %-encoded, `(`, `)` and `\`
  /// escaped. A code block's lines and an image stay as they are.
  static MarkdownChange link(
    String text,
    int start,
    int end,
    String url, {
    String? label,
  }) {
    var (s, e) = _ordered(text, start, end);
    final block = parse(text)[lineAt(text, s)];
    if (block._asWritten) return (text: text, start: s, end: e);
    if (e > block.end) e = block.end;
    final address = _trimmedUrl(url);
    final destination = _destination(address);
    final inside = _deepest(
      block.spans,
      MarkdownSpanKind.link,
      (span) => span.start <= s && e <= span.end,
    );
    if (inside != null) {
      if (destination.isEmpty) return _apply(text, _unwrap(inside), s, e);
      return _apply(
        text,
        [
          _Edit(
            inside.contentEnd,
            inside.end - inside.contentEnd,
            ']($destination)',
          ),
        ],
        s,
        e,
      );
    }
    if (destination.isEmpty) return (text: text, start: s, end: e);
    final (from, to) = s == e ? wordAt(text, s) : _trimmed(text, s, e);
    if (from == to) {
      // A `]` would end the label.
      final shown = escape(label ?? address).replaceAll(']', r'\]');
      return (
        text: text.replaceRange(s, s, '[$shown]($destination)'),
        start: s + 1,
        end: s + 1 + shown.length,
      );
    }
    return _apply(
      text,
      [_Edit(from, 0, '[', after: true), _Edit(to, 0, ']($destination)')],
      s,
      e,
    );
  }

  /// [text] with the colour [colour] put on the selection from [start] to
  /// [end] as a bracketed span, or a colour taken off with null (ADR
  /// 0059).
  ///
  /// At a cursor, the innermost bracketed span around it that has a
  /// colour gets [colour] in place of its own, or loses it; else, putting
  /// one on, a span whose `]{…}` holds the cursor gets it, else the word
  /// at the cursor, and without a word an empty span goes at the cursor,
  /// the cursor in it. A selection is taken line by line without the
  /// spaces at its ends: a piece that is a bracketed span, with or
  /// without its marks, gets [colour] in place of its own or loses it,
  /// and any other piece becomes a span with [colour]; the spans lying
  /// within a piece lose their colours. Taking the colour off a piece
  /// that holds no span with one takes it off the innermost span around
  /// it that has one. A span is written `{.colour .size}`, and one left
  /// with neither loses its marks. The selection keeps what it selected.
  /// The lines of a code block and an image stay as they are.
  static MarkdownChange colour(
    String text,
    int start,
    int end,
    MarkdownColour? colour,
  ) => _style(text, start, end, _Styling(true, colour, null));

  /// [text] with the size [size] put on the selection from [start] to
  /// [end] as a bracketed span, or a size taken off with null, as
  /// [colour] puts on a colour (ADR 0059).
  static MarkdownChange size(
    String text,
    int start,
    int end,
    MarkdownSize? size,
  ) => _style(text, start, end, _Styling(false, null, size));

  /// The colour and the size the selection from [start] to [end] shows,
  /// for the format bars: those of the innermost bracketed spans on the
  /// line of [start] whose content holds the selection; null for none.
  static ({MarkdownColour? colour, MarkdownSize? size}) styleAt(
    String text,
    int start,
    int end,
  ) {
    final (s, e) = _ordered(text, start, end);
    final block = parse(text)[lineAt(text, s)];
    MarkdownColour? colour;
    MarkdownSize? size;
    void walk(List<MarkdownSpan> spans) {
      for (final span in spans) {
        if (span.kind == MarkdownSpanKind.text ||
            s < span.contentStart ||
            span.contentEnd < e) {
          continue;
        }
        colour = span.colour ?? colour;
        size = span.size ?? size;
        walk(span.children);
      }
    }

    walk(block.spans);
    return (colour: colour, size: size);
  }

  /// [text] with the highlight [highlight] put on the selection from
  /// [start] to [end], or a highlight taken off with null (ADR 0059):
  /// `==` around it, its colour's `{.name}` after the closing one but for
  /// [MarkdownHighlight.yellow].
  ///
  /// At a cursor, the innermost highlight around it, its marks included,
  /// gets [highlight] in place of its own colour, or loses its marks;
  /// else, putting one on, the word at the cursor gets it, and without a
  /// word an empty highlight goes at the cursor, the cursor in it. A
  /// selection is taken line by line without the spaces at its ends: a
  /// piece within a highlight, its marks included, changes the innermost
  /// highlight around it, which gets [highlight] in place of its own
  /// colour or loses its marks, as a highlight is neither split nor put
  /// in another by an edit; any other piece gets one, or with null
  /// stays as it is; the highlights lying within a piece lose their
  /// marks. The selection keeps what it selected. The lines of a code
  /// block and an image stay as they are.
  static MarkdownChange highlight(
    String text,
    int start,
    int end,
    MarkdownHighlight? highlight,
  ) {
    final (s, e) = _ordered(text, start, end);
    final blocks = parse(text);
    if (s == e) {
      final block = blocks[lineAt(text, s)];
      if (block._asWritten) return (text: text, start: s, end: e);
      final holder = _deepest(
        block.spans,
        MarkdownSpanKind.highlight,
        (span) => span.start < s && s < span.end,
      );
      if (holder != null) {
        return _apply(text, _rehighlighted(holder, highlight), s, e);
      }
      if (highlight == null) return (text: text, start: s, end: e);
      final (from, to) = wordAt(text, s);
      if (from == to) {
        final mark = '====${_highlightMark(highlight)}';
        return (text: text.replaceRange(s, s, mark), start: s + 2, end: s + 2);
      }
      return _apply(text, _highlightedPiece(block, from, to, highlight), s, e);
    }
    final edits = [
      for (final (block, from, to) in _pieces(text, blocks, s, e))
        if (!block._asWritten) ..._highlightedPiece(block, from, to, highlight),
    ];
    if (edits.isEmpty) return (text: text, start: s, end: e);
    return _apply(text, edits, s, e);
  }

  /// The colour of the highlight the selection from [start] to [end]
  /// shows, for the format bars: that of the innermost highlight on the
  /// line of [start] whose content holds the selection; null for none.
  static MarkdownHighlight? highlightAt(String text, int start, int end) {
    final (s, e) = _ordered(text, start, end);
    final block = parse(text)[lineAt(text, s)];
    MarkdownHighlight? found;
    void walk(List<MarkdownSpan> spans) {
      for (final span in spans) {
        if (span.kind == MarkdownSpanKind.text ||
            s < span.contentStart ||
            span.contentEnd < e) {
          continue;
        }
        found = span.highlight ?? found;
        walk(span.children);
      }
    }

    walk(block.spans);
    return found;
  }

  /// The edits that put [highlight] on the piece from [from] to [to] of
  /// the line [block], or take a highlight off with null.
  static List<_Edit> _highlightedPiece(
    MarkdownBlock block,
    int from,
    int to,
    MarkdownHighlight? highlight,
  ) {
    final holder = _deepest(
      block.spans,
      MarkdownSpanKind.highlight,
      (span) => span.start <= from && to <= span.end,
    );
    final edits = <_Edit>[];
    void within(List<MarkdownSpan> spans) {
      for (final span in spans) {
        if (span.kind == MarkdownSpanKind.highlight &&
            span.start != holder?.start &&
            from <= span.start &&
            span.end <= to) {
          edits.addAll(_unwrap(span));
        }
        within(span.children);
      }
    }

    within(block.spans);
    if (holder != null) {
      return [...edits, ..._rehighlighted(holder, highlight)];
    }
    if (highlight == null) return edits;
    return [
      ...edits,
      _Edit(from, 0, '==', after: true),
      _Edit(to, 0, '==${_highlightMark(highlight)}'),
    ];
  }

  /// The edits that give the highlight [span] the colour [highlight], its
  /// `{…}` after the closing `==` written anew, or take its marks off with
  /// null.
  static List<_Edit> _rehighlighted(
    MarkdownSpan span,
    MarkdownHighlight? highlight,
  ) => highlight == null
      ? _unwrap(span)
      : [
          _Edit(
            span.contentEnd + 2,
            span.end - span.contentEnd - 2,
            _highlightMark(highlight),
            after: true,
          ),
        ];

  /// What follows a highlight's closing `==`: nothing for yellow, else
  /// `{.name}`.
  static String _highlightMark(MarkdownHighlight highlight) =>
      highlight == MarkdownHighlight.yellow ? '' : '{.${highlight.name}}';

  static MarkdownChange _style(
    String text,
    int start,
    int end,
    _Styling styling,
  ) {
    final (s, e) = _ordered(text, start, end);
    final blocks = parse(text);
    if (s == e) {
      final block = blocks[lineAt(text, s)];
      if (block._asWritten) return (text: text, start: s, end: e);
      bool around(MarkdownSpan span) => span.start < s && s < span.end;
      final holder = _deepest(
        block.spans,
        MarkdownSpanKind.styled,
        (span) => around(span) && styling.has(span),
      );
      if (holder != null) {
        return _apply(text, _restyled(holder, styling.onto(holder)), s, e);
      }
      if (styling.off) return (text: text, start: s, end: e);
      final marked = _deepest(
        block.spans,
        MarkdownSpanKind.styled,
        (span) => around(span) && s > span.contentEnd,
      );
      if (marked != null) {
        return _apply(text, _restyled(marked, styling.onto(marked)), s, e);
      }
      final (from, to) = wordAt(text, s);
      if (from == to) {
        final mark = '[]${_attributes(styling.onto(null))}';
        return (text: text.replaceRange(s, s, mark), start: s + 1, end: s + 1);
      }
      return _apply(text, _styledPiece(block, from, to, styling), s, e);
    }
    final edits = [
      for (final (block, from, to) in _pieces(text, blocks, s, e))
        if (!block._asWritten) ..._styledPiece(block, from, to, styling),
    ];
    if (edits.isEmpty) return (text: text, start: s, end: e);
    return _apply(text, edits, s, e);
  }

  /// The edits that put [styling] on the piece from [from] to [to] of the
  /// line [block], or take it off.
  static List<_Edit> _styledPiece(
    MarkdownBlock block,
    int from,
    int to,
    _Styling styling,
  ) {
    final fit = _deepest(
      block.spans,
      MarkdownSpanKind.styled,
      (span) =>
          span.start <= from &&
          to <= span.end &&
          from <= span.contentStart &&
          span.contentEnd <= to,
    );
    final edits = <_Edit>[];
    void within(List<MarkdownSpan> spans) {
      for (final span in spans) {
        if (span.kind == MarkdownSpanKind.styled &&
            span.start != fit?.start &&
            from <= span.start &&
            span.end <= to &&
            styling.has(span)) {
          edits.addAll(_restyled(span, styling.without(span)));
        }
        within(span.children);
      }
    }

    within(block.spans);
    if (fit != null) return [...edits, ..._restyled(fit, styling.onto(fit))];
    if (!styling.off) {
      return [
        ...edits,
        _Edit(from, 0, '[', after: true),
        _Edit(to, 0, ']${_attributes(styling.onto(null))}'),
      ];
    }
    if (edits.isNotEmpty) return edits;
    final holder = _deepest(
      block.spans,
      MarkdownSpanKind.styled,
      (span) => span.start <= from && to <= span.end && styling.has(span),
    );
    return holder == null ? edits : _restyled(holder, styling.without(holder));
  }

  /// The edits that give the bracketed span [span] the colour and the
  /// size of [style], its `{…}` written anew, or take its marks off when
  /// it has neither.
  static List<_Edit> _restyled(MarkdownSpan span, _Style style) =>
      style.colour == null && style.size == null
      ? _unwrap(span)
      : [
          _Edit(
            span.contentEnd + 1,
            span.end - span.contentEnd - 1,
            _attributes(style),
            after: true,
          ),
        ];

  /// The `{…}` of a bracketed span of [style]: the colour first.
  static String _attributes(_Style style) =>
      '{${[if (style.colour case final colour?) '.${colour.name}', if (style.size case final size?) '.${size.mark}'].join(' ')}}';

  /// [text] with every line the selection from [start] to [end] touches
  /// made a [kind] line, or made paragraph lines when they all are of
  /// [kind] already. A selection ending at a line's start leaves that
  /// line out. The old mark goes and the new one comes at the line's
  /// start, an item keeping how far in it is; numbered items count on
  /// from one of their level right above, or from 1. A cursor in a
  /// line's mark goes after the new one. A table's, a code block's and an
  /// image's lines stay as they are, and [MarkdownBlockKind.table],
  /// [MarkdownBlockKind.code] and [MarkdownBlockKind.image] change
  /// nothing; [codeBlock] makes one.
  static MarkdownChange toggleLine(
    String text,
    int start,
    int end,
    MarkdownBlockKind kind,
  ) {
    final (s, e) = _ordered(text, start, end);
    if (kind == MarkdownBlockKind.table ||
        kind == MarkdownBlockKind.code ||
        kind == MarkdownBlockKind.image) {
      return (text: text, start: s, end: e);
    }
    final blocks = parse(text);
    final (first, last) = _touched(text, blocks, s, e);
    // A table's, a code block's and an image's lines stay their own.
    final lines = [
      for (final b in blocks.sublist(first, last + 1))
        if (b.kind != MarkdownBlockKind.table &&
            b.kind != MarkdownBlockKind.code &&
            b.kind != MarkdownBlockKind.image)
          b,
    ];
    final target =
        kind != MarkdownBlockKind.paragraph &&
            lines.every((b) => b.kind == kind)
        ? MarkdownBlockKind.paragraph
        : kind;
    final next = [
      for (final level in [0, 1, 2])
        switch (_numberAfter(blocks, first, level)) {
          0 => 1,
          final n => n,
        },
    ];
    final edits = <_Edit>[];
    for (final b in lines) {
      final listed = _listed(b.kind);
      final level = listed ? b.level : 0;
      final lead = listed
          ? text.substring(b.start, _skipBlank(text, b.start, b.end))
          : '';
      final prefix = switch (target) {
        MarkdownBlockKind.paragraph ||
        MarkdownBlockKind.table ||
        MarkdownBlockKind.code ||
        MarkdownBlockKind.image => '',
        MarkdownBlockKind.heading1 => '# ',
        MarkdownBlockKind.heading2 => '## ',
        MarkdownBlockKind.quote => '> ',
        MarkdownBlockKind.bullet => '$lead- ',
        MarkdownBlockKind.numbered => '$lead${next[level]++}. ',
      };
      // The levels further in count anew under it.
      for (var l = level + 1; l < next.length; l++) {
        next[l] = 1;
      }
      if (target == MarkdownBlockKind.paragraph &&
          b.kind == MarkdownBlockKind.paragraph) {
        continue;
      }
      final markEnd = b.kind == MarkdownBlockKind.paragraph
          ? _skipBlank(text, b.start, b.end)
          : b.contentStart;
      if (text.substring(b.start, markEnd) == prefix) continue;
      edits.add(_Edit(b.start, markEnd - b.start, prefix, after: true));
    }
    return _apply(text, edits, s, e);
  }

  /// [text] with every item the selection from [start] to [end] touches
  /// one level in, or one level out with [out] (obf-1187); other lines
  /// stay as they are. An item goes in under the item of its level above
  /// it, its start under that one's words, as CommonMark nests it, and
  /// only up to the third level; the first item of a list, or of the
  /// items under another, stays. An item goes out to where the item it
  /// is in starts. The items further in under one that moves go along,
  /// each under the words of the item it is in, so the list keeps its
  /// shape. A numbered item that moves and is then the first of its
  /// level is numbered 1. The selection moves along.
  static MarkdownChange indent(
    String text,
    int start,
    int end, {
    bool out = false,
  }) {
    final (s, e) = _ordered(text, start, end);
    final blocks = parse(text);
    final (first, last) = _touched(text, blocks, s, e);
    // The indent each item that moves gets, by its line, and the lines
    // of those that move by themselves rather than along.
    final leads = <int, String>{};
    final own = <int>[];
    final edits = <_Edit>[];
    for (var i = first; i < blocks.length; i++) {
      final b = blocks[i];
      if (!_listed(b.kind)) {
        if (i > last) break;
        continue;
      }
      final parent = _itemAbove(blocks, i, b.level - 1);
      final along = parent == null ? null : leads[parent.line];
      String? lead;
      if (parent != null && along != null) {
        // Along with the item it is in.
        lead = '$along${_under(text, parent)}';
      } else if (i > last) {
        break;
      } else if (out) {
        if (parent != null) lead = _lead(text, parent);
      } else if (b.level < 2) {
        if (_itemAbove(blocks, i, b.level) case final sibling?
            when sibling.level == b.level) {
          lead = '${_lead(text, sibling)}${_under(text, sibling)}';
        }
      }
      if (lead == null) continue;
      leads[i] = lead;
      final leadEnd = _skipBlank(text, b.start, b.end);
      if (text.substring(b.start, leadEnd) == lead) continue;
      if (along == null) own.add(i);
      edits.add(_Edit(b.start, leadEnd - b.start, lead, after: true));
    }
    final moved = _apply(text, edits, s, e);
    // A numbered item now the first of its level counts from 1.
    final now = parse(moved.text);
    final numbers = <_Edit>[];
    for (final line in own) {
      final b = now[line];
      if (b.kind != MarkdownBlockKind.numbered ||
          _numberAfter(now, line, b.level) != 0) {
        continue;
      }
      final digits = _skipBlank(moved.text, b.start, b.end);
      final dot = moved.text.indexOf('.', digits);
      if (moved.text.substring(digits, dot) == '1') continue;
      numbers.add(_Edit(digits, dot - digits, '1', after: true));
    }
    return numbers.isEmpty
        ? moved
        : _apply(moved.text, numbers, moved.start, moved.end);
  }

  /// The nearest item above the line [line] of [blocks] whose level is
  /// [level] or less, only items further in between; null when a line
  /// that is no item comes first, or for a [level] below 0.
  static MarkdownBlock? _itemAbove(
    List<MarkdownBlock> blocks,
    int line,
    int level,
  ) {
    if (level < 0) return null;
    for (var i = line - 1; i >= 0; i--) {
      final b = blocks[i];
      if (!_listed(b.kind)) return null;
      if (b.level <= level) return b;
    }
    return null;
  }

  /// The spaces and tabs [item] of [text] starts with.
  static String _lead(String text, MarkdownBlock item) =>
      text.substring(item.start, _skipBlank(text, item.start, item.end));

  /// What puts an item under the words of [item] of [text] after its
  /// lead: a space for each character of its mark and the spaces after
  /// it, a tab kept a tab, two at least.
  static String _under(String text, MarkdownBlock item) {
    final out = StringBuffer();
    var width = 0;
    for (
      var i = _skipBlank(text, item.start, item.end);
      i < item.contentStart;
      i++
    ) {
      final tab = text.codeUnitAt(i) == _tab;
      out.write(tab ? '\t' : ' ');
      width += tab ? 4 : 1;
    }
    for (; width < 2; width++) {
      out.write(' ');
    }
    return out.toString();
  }

  /// [text] with the lines the selection from [start] to [end] touches
  /// put into a fenced code block, or, when they all are lines of one
  /// block, that block's fences taken off. A selection ending at a
  /// line's start leaves that line out; a code block or a table it
  /// touches goes in whole. The fences are backticks, more than any run
  /// of them inside and at least three, on lines of their own with the
  /// text's first kind of line break, `\n` when there is none. At an
  /// empty line the block is empty, the cursor in it. The selection keeps
  /// what it selected.
  static MarkdownChange codeBlock(String text, int start, int end) {
    final (s, e) = _ordered(text, start, end);
    final blocks = parse(text);
    var (first, last) = _touched(text, blocks, s, e);
    final code = blocks[first].code;
    if (code != null && blocks[last].code == code) {
      return _unfence(text, blocks, code, s, e);
    }
    first = blocks[first].table?.firstLine ?? code?.firstLine ?? first;
    last = blocks[last].table?.lastLine ?? blocks[last].code?.lastLine ?? last;
    final from = blocks[first].start;
    final to = blocks[last].end;
    final br = MarkdownTables._firstBreak(text);
    var longest = 0;
    var run = 0;
    for (final c in text.substring(from, to).codeUnits) {
      run = c == _backtick ? run + 1 : 0;
      if (run > longest) longest = run;
    }
    final fence = '`' * (longest < 3 ? 3 : longest + 1);
    if (from == to) {
      return (
        text: text.replaceRange(from, from, '$fence$br$br$fence'),
        start: from + fence.length + br.length,
        end: from + fence.length + br.length,
      );
    }
    return _apply(
      text,
      [_Edit(from, 0, '$fence$br', after: true), _Edit(to, 0, '$br$fence')],
      s,
      e,
    );
  }

  /// [text] with the fences of [code] taken off, each with the line break
  /// between it and the content; a block without content goes whole.
  static MarkdownChange _unfence(
    String text,
    List<MarkdownBlock> blocks,
    MarkdownCodeBlock code,
    int s,
    int e,
  ) {
    final last = code.closed ? code.lastLine - 1 : code.lastLine;
    if (last <= code.firstLine) {
      return _apply(text, [_Edit(code.start, code.end - code.start, '')], s, e);
    }
    final contentStart = blocks[code.firstLine + 1].start;
    final contentEnd = blocks[last].end;
    return _apply(
      text,
      [
        _Edit(code.start, contentStart - code.start, '', after: true),
        if (code.end > contentEnd) _Edit(contentEnd, code.end - contentEnd, ''),
      ],
      s,
      e,
    );
  }

  /// Whether a shortcut ends at the UTF-16 offset [cursor] of [text]: a
  /// line's mark with its space typed just before it, such as "# ",
  /// "- " or "1. ", or the closing mark of bold, italic,
  /// strike-through, underline, code, a link, a bracketed span, a
  /// highlight, its `{…}` when it has one, or covered text, or a code
  /// block's closing fence. A plain text becomes formatted when one is
  /// typed.
  static bool shortcutAt(String text, int cursor) {
    final at = cursor.clamp(0, text.length);
    final block = parse(text)[lineAt(text, at)];
    if (block.code case final code?) {
      if (!code.closed || block.line != code.lastLine) return false;
      var end = _skipBlank(text, block.start, block.end);
      while (end < block.end &&
          text.codeUnitAt(end) == code.fence.codeUnitAt(0)) {
        end++;
      }
      return at == end;
    }
    if (block.kind != MarkdownBlockKind.paragraph &&
        at == block.contentStart &&
        at > block.start &&
        _blank(text.codeUnitAt(at - 1))) {
      return true;
    }
    bool ends(List<MarkdownSpan> spans) => spans.any(
      (s) =>
          (s.kind != MarkdownSpanKind.text && s.end == at) || ends(s.children),
    );
    return ends(block.spans);
  }

  /// [text] with every task list item of GFM on the lines the selection
  /// from [start] to [end] touches made an item with a box (#263): a
  /// bulleted or numbered item whose content starts with `[ ]`, `[x]` or
  /// `[X]` and a space gets ☐ for `[ ]` and ✅ for the others in place of
  /// those three characters. A selection ending at a line's start leaves
  /// that line out. A code block's and a table's lines are no items, so
  /// they stay as they are. The selection keeps what it selected, a
  /// cursor right after a mark going after its glyph.
  static MarkdownChange taskBoxes(String text, int start, int end) {
    final (s, e) = _ordered(text, start, end);
    final blocks = parse(text);
    final (first, last) = _touched(text, blocks, s, e);
    final edits = <_Edit>[
      for (final b in blocks.sublist(first, last + 1))
        if (_taskMark(text, b) case final glyph?)
          _Edit(b.contentStart, 3, glyph, after: true),
    ];
    if (edits.isEmpty) return (text: text, start: s, end: e);
    return _apply(text, edits, s, e);
  }

  /// The glyph of the box a task list item [block] of [text] becomes, or
  /// null when it is none.
  static String? _taskMark(String text, MarkdownBlock block) {
    final at = block.contentStart;
    if (!_listed(block.kind) ||
        at + 4 > block.end ||
        text.codeUnitAt(at) != 0x5B ||
        text.codeUnitAt(at + 2) != 0x5D ||
        text.codeUnitAt(at + 3) != _space) {
      return null;
    }
    return switch (text.codeUnitAt(at + 1)) {
      _space => '☐',
      0x78 || 0x58 => '✅',
      _ => null,
    };
  }

  /// [text], a formatted text as it shows ([TextBoxes.shown]), with each
  /// bulleted or numbered item whose content starts with a box and a
  /// space written as a task list item of GFM (#263), so another
  /// Markdown app reads it: ☐ as `[ ]`, ✅ as `[x]`, and ❌ as `[x]` with
  /// the rest of its content struck through, `~~` around it without the
  /// spaces at its ends, unless it is one strike-through already or
  /// empty. Any other box, a code block's lines and a table's stay as
  /// they are.
  static String taskLists(String text) {
    final edits = <_Edit>[];
    for (final b in parse(text)) {
      final at = b.contentStart;
      if (!_listed(b.kind) ||
          at + 2 > b.end ||
          text.codeUnitAt(at + 1) != _space) {
        continue;
      }
      switch (text.codeUnitAt(at)) {
        case 0x2610:
          edits.add(_Edit(at, 1, '[ ]'));
        case 0x2705:
          edits.add(_Edit(at, 1, '[x]'));
        case 0x274C:
          edits.add(_Edit(at, 1, '[x]'));
          final from = _skipBlank(text, at + 2, b.end);
          var to = b.end;
          while (to > from && _blank(text.codeUnitAt(to - 1))) {
            to--;
          }
          final struck = b.spans.any(
            (s) =>
                s.kind == MarkdownSpanKind.strike &&
                s.start == from &&
                s.end == to,
          );
          if (from < to && !struck) {
            edits
              ..add(_Edit(from, 0, '~~'))
              ..add(_Edit(to, 0, '~~'));
          }
      }
    }
    return edits.isEmpty ? text : _apply(text, edits, 0, 0).text;
  }

  /// What Enter does in a list item of [text] (obf-1186): the selection
  /// from [start] to [end] replaced by a line break and the next item's
  /// mark, the cursor after it; null where Enter puts in a line break
  /// alone. The next item has the indent, the mark and the spaces after
  /// it as written, a numbered one the number after the one the item
  /// shows, and in a quote, `> - a`, the quote's marks in front, a
  /// numbered item there the number after the written one. An item
  /// whose content starts with a box ([TextBoxes.boxEnd]) gives the next
  /// one a ☐ and a space when the cursor is after the box. The words
  /// after the cursor go into the next item, the blanks in front of them
  /// dropped. Enter in an empty item, its mark and its box alone, ends
  /// the list: they go, the line stays, empty but for a quote's marks,
  /// the cursor on it; an empty item further in goes one level out
  /// instead ([indent], obf-1187). A selection over more than one line,
  /// a cursor before an item's content or inside its box, a line of a
  /// code block, a line that is no item and a number past nine digits
  /// give null. The line break is the text's first kind, `\n` when it
  /// has none.
  static MarkdownChange? enter(String text, int start, int end) {
    final (s, e) = _ordered(text, start, end);
    // The cursor's line read alone first: a long text is parsed only
    // for a line that is an item.
    bool breaks(int c) => c == _lf || c == _cr;
    var lineStart = s;
    while (lineStart > 0 && !breaks(text.codeUnitAt(lineStart - 1))) {
      lineStart--;
    }
    var lineEnd = s;
    while (lineEnd < text.length && !breaks(text.codeUnitAt(lineEnd))) {
      lineEnd++;
    }
    if (e > lineEnd) return null;
    var from = lineStart;
    var read = _block(text, from, lineEnd);
    final quoted = read.$1 == MarkdownBlockKind.quote;
    while (read.$1 == MarkdownBlockKind.quote) {
      from = read.$4;
      read = _block(text, from, lineEnd);
    }
    final (kind, _, written, content) = read;
    if (!_listed(kind)) return null;
    final block = parse(text)[lineAt(text, s)];
    if (block.kind != (quoted ? MarkdownBlockKind.quote : kind)) return null;
    final boxEnd = TextBoxes.boxEnd(text, content);
    final head = boxEnd == null ? content : _skipBlank(text, boxEnd, lineEnd);
    if (_skipBlank(text, head, lineEnd) == lineEnd) {
      if (s < content) return null;
      if (!quoted && block.level > 0) return indent(text, s, s, out: true);
      return (
        text: text.replaceRange(from, lineEnd, ''),
        start: from,
        end: from,
      );
    }
    if (s < content || (boxEnd != null && s > content && s < boxEnd)) {
      return null;
    }
    final marked = _skipBlank(text, from, lineEnd);
    var mark = text.substring(lineStart, content);
    if (kind == MarkdownBlockKind.numbered) {
      final next = (quoted ? written : block.number) + 1;
      if (next > 999999999) return null;
      var digits = marked;
      while (digits < lineEnd && _digit(text.codeUnitAt(digits))) {
        digits++;
      }
      mark =
          '${text.substring(lineStart, marked)}$next'
          '${text.substring(digits, content)}';
    }
    if (boxEnd != null && s >= boxEnd) mark = '$mark${BoxState.open.glyph} ';
    final put = '${MarkdownTables._firstBreak(text)}$mark';
    final rest = _skipBlank(text, e, lineEnd);
    return (
      text: text.replaceRange(s, rest, put),
      start: s + put.length,
      end: s + put.length,
    );
  }

  /// What Backspace does at [at] of [text] when it is where an item's
  /// words start, right after its mark (obf-1187): the bullet or number
  /// taken off with the spaces and tabs in front of it and after it, the
  /// words staying as a paragraph line, the cursor where the mark began;
  /// an item in a quote, `> - a`, keeps the quote's marks. A box at the
  /// start of the words stays with them. Null anywhere else, where
  /// Backspace deletes as it does: elsewhere in an item, on a line of a
  /// code block or a table, on an image's line, on a line that is no
  /// item, and on `1)`, which shows as written.
  static MarkdownChange? unlist(String text, int at) {
    final a = at.clamp(0, text.length);
    bool breaks(int c) => c == _lf || c == _cr;
    var lineStart = a;
    while (lineStart > 0 && !breaks(text.codeUnitAt(lineStart - 1))) {
      lineStart--;
    }
    var lineEnd = a;
    while (lineEnd < text.length && !breaks(text.codeUnitAt(lineEnd))) {
      lineEnd++;
    }
    var from = lineStart;
    var read = _block(text, from, lineEnd);
    final quoted = read.$1 == MarkdownBlockKind.quote;
    while (read.$1 == MarkdownBlockKind.quote) {
      from = read.$4;
      read = _block(text, from, lineEnd);
    }
    final (kind, _, _, content) = read;
    if (!_listed(kind) || a != content) return null;
    final block = parse(text)[lineAt(text, a)];
    if (block.kind != (quoted ? MarkdownBlockKind.quote : kind)) return null;
    return (text: text.replaceRange(from, content, ''), start: from, end: from);
  }

  static const _inline = {
    MarkdownSpanKind.bold,
    MarkdownSpanKind.italic,
    MarkdownSpanKind.strike,
    MarkdownSpanKind.underline,
    MarkdownSpanKind.code,
    MarkdownSpanKind.covered,
  };

  static const _lf = 0x0A;
  static const _cr = 0x0D;
  static const _space = 0x20;
  static const _tab = 0x09;
  static const _hash = 0x23;
  static const _backslash = 0x5C;
  static const _backtick = 0x60;
  static const _star = 0x2A;
  static const _underscore = 0x5F;
  static const _tilde = 0x7E;
  static const _plus = 0x2B;
  static const _equals = 0x3D;

  static final _alphabetic = RegExp(r'^\p{Alphabetic}$', unicode: true);
  static final _number = RegExp(r'^\p{N}$', unicode: true);

  /// The line the UTF-16 offset [offset] of [text] lies on, as [parse]
  /// counts lines: a cursor between the `\r` and the `\n` of a line
  /// break is still on the line before. An offset outside the text is
  /// taken as its start or its end.
  static int lineAt(String text, int offset) {
    final stop = offset.clamp(0, text.length);
    var line = 0;
    for (var i = 0; i < stop; i++) {
      final c = text.codeUnitAt(i);
      if (c == _cr && i + 1 < text.length && text.codeUnitAt(i + 1) == _lf) {
        if (i + 1 < stop) line++;
        i++;
      } else if (c == _lf || c == _cr) {
        line++;
      }
    }
    return line;
  }

  /// The lines of [text] as offsets, from the first character to the
  /// line break: split at `\n`, `\r\n` and a lone `\r`.
  static List<(int, int)> _lines(String text) {
    final lines = <(int, int)>[];
    var start = 0;
    var i = 0;
    while (i < text.length) {
      final c = text.codeUnitAt(i);
      if (c != _lf && c != _cr) {
        i++;
        continue;
      }
      lines.add((start, i));
      final pair =
          c == _cr && i + 1 < text.length && text.codeUnitAt(i + 1) == _lf;
      i += pair ? 2 : 1;
      start = i;
    }
    lines.add((start, text.length));
    return lines;
  }

  static bool _blank(int c) => c == _space || c == _tab;

  static int _skipBlank(String text, int at, int end) {
    while (at < end && _blank(text.codeUnitAt(at))) {
      at++;
    }
    return at;
  }

  /// The run of backticks or tildes a fence from [start] to [end] is
  /// written with, and where it ends: up to three spaces, at least three
  /// of one of them; a run of backticks with no backtick after it. Null
  /// when the line is no fence.
  static (String, int)? _fence(String text, int start, int end) {
    var at = start;
    while (at < end && at - start < 4 && text.codeUnitAt(at) == _space) {
      at++;
    }
    if (at - start > 3 || at == end) return null;
    final c = text.codeUnitAt(at);
    if (c != _backtick && c != _tilde) return null;
    var to = at;
    while (to < end && text.codeUnitAt(to) == c) {
      to++;
    }
    if (to - at < 3) return null;
    if (c == _backtick && text.substring(to, end).contains('`')) return null;
    return (text.substring(at, to), to);
  }

  /// The code block whose opening fence is the line [first] of [lines],
  /// or null: up to the first line that closes it, a fence of its
  /// character at least as long with only spaces and tabs after it, or to
  /// the last line.
  static MarkdownCodeBlock? _codeAt(
    String text,
    List<(int, int)> lines,
    int first,
  ) {
    final (start, end) = lines[first];
    final opening = _fence(text, start, end);
    if (opening == null) return null;
    final (fence, after) = opening;
    var last = first + 1;
    var closed = false;
    for (; last < lines.length; last++) {
      final (s, e) = lines[last];
      if (_fence(text, s, e) case (final f, final to)
          when f.codeUnitAt(0) == fence.codeUnitAt(0) &&
              f.length >= fence.length &&
              _skipBlank(text, to, e) == e) {
        closed = true;
        break;
      }
    }
    if (!closed) last = lines.length - 1;
    final infoStart = _skipBlank(text, after, end);
    var infoEnd = end;
    while (infoEnd > infoStart && _blank(text.codeUnitAt(infoEnd - 1))) {
      infoEnd--;
    }
    return MarkdownCodeBlock._(
      start: start,
      end: lines[last].$2,
      firstLine: first,
      lastLine: last,
      fence: fence,
      info: text.substring(infoStart, infoEnd),
      closed: closed,
    );
  }

  /// A line's kind, how far in an item is written, spaces counting one
  /// and a tab four, the number written for a numbered item and where its
  /// content starts.
  static (MarkdownBlockKind, int, int, int) _block(
    String text,
    int start,
    int end,
  ) {
    var at = start;
    var width = 0;
    while (at < end && _blank(text.codeUnitAt(at))) {
      width += text.codeUnitAt(at) == _tab ? 4 : 1;
      at++;
    }
    bool endsMark(int i) => i == end || _blank(text.codeUnitAt(i));
    if (at < end && width <= 3) {
      final c = text.codeUnitAt(at);
      if (c == _hash) {
        var hashes = 1;
        while (at + hashes < end && text.codeUnitAt(at + hashes) == _hash) {
          hashes++;
        }
        if (hashes <= 2 && endsMark(at + hashes)) {
          final kind = hashes == 1
              ? MarkdownBlockKind.heading1
              : MarkdownBlockKind.heading2;
          return (kind, 0, 0, _skipBlank(text, at + hashes, end));
        }
      }
      if (c == 0x3E) {
        final content = at + 1 < end && _blank(text.codeUnitAt(at + 1))
            ? at + 2
            : at + 1;
        return (MarkdownBlockKind.quote, 0, 0, content);
      }
    }
    if (at < end && '-*+'.contains(text[at]) && endsMark(at + 1)) {
      final content = _skipBlank(text, at + 1, end);
      return (MarkdownBlockKind.bullet, width, 0, content);
    }
    var digits = 0;
    while (at + digits < end && _digit(text.codeUnitAt(at + digits))) {
      digits++;
    }
    if (digits >= 1 &&
        digits <= 9 &&
        at + digits < end &&
        text.codeUnitAt(at + digits) == 0x2E &&
        endsMark(at + digits + 1)) {
      final number = int.parse(text.substring(at, at + digits));
      final content = _skipBlank(text, at + digits + 1, end);
      return (MarkdownBlockKind.numbered, width, number, content);
    }
    return (MarkdownBlockKind.paragraph, 0, 0, start);
  }

  static bool _digit(int c) => c >= 0x30 && c <= 0x39;

  static bool _listed(MarkdownBlockKind kind) =>
      kind == MarkdownBlockKind.bullet || kind == MarkdownBlockKind.numbered;

  /// The number a numbered item of [level] written as [written] shows
  /// after [blocks].
  static int _shown(List<MarkdownBlock> blocks, int level, int written) {
    final after = _numberAfter(blocks, blocks.length, level);
    return after == 0 ? written : after;
  }

  /// One more than the number of the numbered item of [level] above the
  /// line [line], only items further in between; 0 when there is none.
  static int _numberAfter(List<MarkdownBlock> blocks, int line, int level) {
    for (var i = line - 1; i >= 0; i--) {
      final b = blocks[i];
      if (_listed(b.kind) && b.level > level) continue;
      if (b.kind == MarkdownBlockKind.numbered && b.level == level) {
        return b.number + 1;
      }
      return 0;
    }
    return 0;
  }

  /// Whether [c] counts as space for the flanking rules.
  static bool _white(int c) =>
      c == _space ||
      c == _tab ||
      c == 0x0C ||
      c == 0xA0 ||
      c == 0x1680 ||
      (c >= 0x2000 && c <= 0x200A) ||
      c == 0x202F ||
      c == 0x205F ||
      c == 0x3000;

  static bool _punct(int c) =>
      (c >= 0x21 && c <= 0x2F) ||
      (c >= 0x3A && c <= 0x40) ||
      (c >= 0x5B && c <= 0x60) ||
      (c >= 0x7B && c <= 0x7E);

  static bool _needsEscape(String text, int i, int start, int end) {
    final c = text.codeUnitAt(i);
    switch (c) {
      case _backslash:
        return i + 1 < end && _punct(text.codeUnitAt(i + 1));
      case _star || _backtick || 0x5B || 0x7C:
        return true;
      case _tilde || _plus || _equals:
        return (i > start && text.codeUnitAt(i - 1) == c) ||
            (i + 1 < end && text.codeUnitAt(i + 1) == c);
      case _underscore:
        bool plain(int j) {
          final d = text.codeUnitAt(j);
          return !_white(d) && !_punct(d);
        }
        return !(i > start && i + 1 < end && plain(i - 1) && plain(i + 1));
      default:
        return false;
    }
  }

  static bool _high(int c) => c >= 0xD800 && c < 0xDC00;
  static bool _low(int c) => c >= 0xDC00 && c < 0xE000;

  /// The code point at the UTF-16 offset [i] of [text].
  static int _at(String text, int i) {
    final c = text.codeUnitAt(i);
    if (_high(c) && i + 1 < text.length && _low(text.codeUnitAt(i + 1))) {
      return 0x10000 + ((c - 0xD800) << 10) + (text.codeUnitAt(i + 1) - 0xDC00);
    }
    return c;
  }

  /// The code point before the UTF-16 offset [i] of [text], [i] above 0.
  static int _before(String text, int i) {
    final c = text.codeUnitAt(i - 1);
    if (_low(c) && i >= 2 && _high(text.codeUnitAt(i - 2))) {
      return _at(text, i - 2);
    }
    return c;
  }

  static bool _word(int c) {
    if (c < 0x80) {
      return (c | 0x20) >= 0x61 && (c | 0x20) <= 0x7A ||
          _digit(c) ||
          c == _underscore;
    }
    final s = String.fromCharCode(c);
    return _alphabetic.hasMatch(s) || _number.hasMatch(s);
  }

  static bool _joiner(int c) => c == 0x27 || c == 0x2019 || c == 0x2D;

  static (int, int) _ordered(String text, int start, int end) {
    final a = start.clamp(0, text.length);
    final b = end.clamp(0, text.length);
    return a <= b ? (a, b) : (b, a);
  }

  /// [start] and [end] moved in past the spaces at both ends.
  static (int, int) _trimmed(String text, int start, int end) {
    var s = start;
    var e = end;
    while (s < e && _white(text.codeUnitAt(s))) {
      s++;
    }
    while (e > s && _white(text.codeUnitAt(e - 1))) {
      e--;
    }
    return (s, e);
  }

  /// The first and the last line the selection from [s] to [e] touches.
  static (int, int) _touched(
    String text,
    List<MarkdownBlock> blocks,
    int s,
    int e,
  ) {
    final first = lineAt(text, s);
    var last = lineAt(text, e);
    if (last > first && e == blocks[last].start) last--;
    return (first, last);
  }

  /// The pieces of the selection from [s] to [e], one per line, without
  /// the spaces at their ends; blank ones left out.
  static List<(MarkdownBlock, int, int)> _pieces(
    String text,
    List<MarkdownBlock> blocks,
    int s,
    int e,
  ) {
    final (first, last) = _touched(text, blocks, s, e);
    return [
      for (final b in blocks.sublist(first, last + 1))
        if (_trimmed(text, s > b.start ? s : b.start, e < b.end ? e : b.end)
            case (final from, final to) when from < to)
          (b, from, to),
    ];
  }

  /// The innermost part of [kind] among [spans] that [test] holds for.
  static MarkdownSpan? _deepest(
    List<MarkdownSpan> spans,
    MarkdownSpanKind kind,
    bool Function(MarkdownSpan) test,
  ) {
    for (final span in spans) {
      if (_deepest(span.children, kind, test) case final inner?) return inner;
      if (span.kind == kind && test(span)) return span;
    }
    return null;
  }

  /// The marks [kind] puts around [content].
  static (String, String) _marks(MarkdownSpanKind kind, String content) {
    switch (kind) {
      case MarkdownSpanKind.bold:
        return ('**', '**');
      case MarkdownSpanKind.strike:
        return ('~~', '~~');
      case MarkdownSpanKind.underline:
        return ('++', '++');
      case MarkdownSpanKind.covered:
        return ('||', '||');
      case MarkdownSpanKind.code:
        var longest = 0;
        var run = 0;
        for (final c in content.codeUnits) {
          run = c == _backtick ? run + 1 : 0;
          if (run > longest) longest = run;
        }
        final ticks = '`' * (longest + 1);
        final pad = content.startsWith('`') || content.endsWith('`') ? ' ' : '';
        return ('$ticks$pad', '$pad$ticks');
      default:
        return ('*', '*');
    }
  }

  static List<_Edit> _wrap(
    String text,
    int from,
    int to,
    MarkdownSpanKind kind,
  ) {
    final (open, close) = _marks(kind, text.substring(from, to));
    return [_Edit(from, 0, open, after: true), _Edit(to, 0, close)];
  }

  static List<_Edit> _unwrap(MarkdownSpan span) => [
    _Edit(span.start, span.contentStart - span.start, ''),
    _Edit(span.contentEnd, span.end - span.contentEnd, ''),
  ];

  /// [text] with [edits] made, and the selection from [s] to [e] moved
  /// along; of two edits at one offset, one that only puts in comes
  /// first.
  static MarkdownChange _apply(String text, List<_Edit> edits, int s, int e) {
    edits.sort(
      (a, b) => a.at != b.at
          ? a.at.compareTo(b.at)
          : (a.remove == 0 ? 0 : 1).compareTo(b.remove == 0 ? 0 : 1),
    );
    final out = StringBuffer();
    var at = 0;
    for (final edit in edits) {
      out
        ..write(text.substring(at, edit.at))
        ..write(edit.insert);
      at = edit.at + edit.remove;
    }
    out.write(text.substring(at));
    int moved(int p) {
      var shift = 0;
      for (final edit in edits) {
        if (p < edit.at) break;
        if (p > edit.at + edit.remove) {
          shift += edit.insert.length - edit.remove;
          continue;
        }
        return edit.at + shift + (edit.after ? edit.insert.length : 0);
      }
      return p + shift;
    }

    return (text: out.toString(), start: moved(s), end: moved(e));
  }

  /// [url] without the spaces and control characters at its ends.
  static String _trimmedUrl(String url) {
    bool blank(int c) => c <= _space || c == 0x7F || _white(c);
    var s = 0;
    var e = url.length;
    while (s < e && blank(url.codeUnitAt(s))) {
      s++;
    }
    while (e > s && blank(url.codeUnitAt(e - 1))) {
      e--;
    }
    return url.substring(s, e);
  }

  /// [url] as a link's destination.
  static String _destination(String url) {
    final out = StringBuffer();
    for (final c in url.runes) {
      if (c <= 0x20 || c == 0x7F || _white(c)) {
        for (final byte in _utf8(c)) {
          out.write('%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}');
        }
      } else if (c == 0x28 || c == 0x29 || c == _backslash) {
        out.write('\\${String.fromCharCode(c)}');
      } else {
        out.writeCharCode(c);
      }
    }
    return out.toString();
  }

  static List<int> _utf8(int c) {
    if (c < 0x80) return [c];
    if (c < 0x800) return [0xC0 | (c >> 6), 0x80 | (c & 0x3F)];
    return [0xE0 | (c >> 12), 0x80 | ((c >> 6) & 0x3F), 0x80 | (c & 0x3F)];
  }
}

/// An edit of a text: [remove] code units at [at] replaced by [insert];
/// an offset within it goes after [insert] when [after], else before.
class _Edit {
  final int at;
  final int remove;
  final String insert;
  final bool after;

  _Edit(this.at, this.remove, this.insert, {this.after = false});
}

/// The colour and the size of a bracketed span (ADR 0059).
typedef _Style = ({MarkdownColour? colour, MarkdownSize? size});

/// A colour, when [isColour], or a size to put on, or to take off when
/// it is null.
class _Styling {
  final bool isColour;
  final MarkdownColour? colour;
  final MarkdownSize? size;

  _Styling(this.isColour, this.colour, this.size);

  /// Whether it takes its colour or size off.
  bool get off => isColour ? colour == null : size == null;

  /// Whether [span] has a colour, or a size.
  bool has(MarkdownSpan span) =>
      isColour ? span.colour != null : span.size != null;

  /// The style of [span] with it put on, or taken off when [off]; of a
  /// new span when [span] is null.
  _Style onto(MarkdownSpan? span) => isColour
      ? (colour: colour, size: span?.size)
      : (colour: span?.colour, size: size);

  /// The style of [span] with its colour, or its size, taken off.
  _Style without(MarkdownSpan span) => isColour
      ? (colour: null, size: span.size)
      : (colour: span.colour, size: null);
}

/// A run of `*`, `_`, `~`, `+`, `=` or `|` that may open or close
/// emphasis, as far as it is not used yet: from [start] to [end]. A
/// highlight's closing `==` may have its colour's `{…}` after it, the
/// [attribute] with where it ends.
class _Delim {
  final int char;
  final int length;
  final bool open;
  final bool close;
  final (MarkdownHighlight, int)? attribute;
  int start;
  int end;

  _Delim(
    this.char,
    this.start,
    this.end, {
    required this.open,
    required this.close,
    this.attribute,
  }) : length = end - start;

  int get count => end - start;
}

/// The parts of the content of a line from [from] to [to].
class _Inline {
  final String text;
  final int from;
  final int to;
  final bool links;

  /// Whether it is a table's cell, where `\|` in code shows `|`, as GFM
  /// takes a cell's escaped pipes out before reading it.
  final bool cell;

  _Inline(
    this.text,
    this.from,
    this.to, {
    required this.links,
    this.cell = false,
  });

  List<MarkdownSpan> parse() {
    final items = <Object>[];
    var literal = -1;
    void flush(int p) {
      if (literal >= 0 && literal < p) items.add(_literal(literal, p));
      literal = -1;
    }

    // Where the last `!` shown as written is, before [from] when none.
    var bang = from - 2;
    var p = from;
    while (p < to) {
      final c = text.codeUnitAt(p);
      if (c == Markdown._backslash &&
          p + 1 < to &&
          Markdown._punct(text.codeUnitAt(p + 1))) {
        flush(p);
        items.add(
          MarkdownSpan(
            MarkdownSpanKind.text,
            start: p,
            end: p + 2,
            contentStart: p + 1,
            contentEnd: p + 2,
            text: text[p + 1],
          ),
        );
        p += 2;
        continue;
      }
      if (c == Markdown._backtick) {
        final n = _run(p);
        final close = _closing(p + n, n);
        if (close >= 0) {
          flush(p);
          items.add(_code(p, n, close));
          p = close + n;
        } else {
          if (literal < 0) literal = p;
          p += n;
        }
        continue;
      }
      if (c == 0x5B && bang != p - 1) {
        if (_bracket(p) case final span?) {
          flush(p);
          items.add(span);
          p = span.end;
          continue;
        }
      }
      // A `|` is never one of a table's here: its line is split into
      // cells first (ADR 0062).
      if (c == Markdown._star ||
          c == Markdown._underscore ||
          c == Markdown._tilde ||
          c == Markdown._plus ||
          c == Markdown._equals ||
          c == _pipe) {
        final n = _run(p);
        if ((c != Markdown._tilde &&
                c != Markdown._plus &&
                c != Markdown._equals &&
                c != _pipe) ||
            n == 2) {
          flush(p);
          items.add(_delim(c, p, p + n));
        } else if (literal < 0) {
          literal = p;
        }
        p += n;
        continue;
      }
      if (c == 0x21) bang = p;
      if (literal < 0) literal = p;
      p++;
    }
    flush(to);
    _emphasis(items);
    return _merged([for (final item in items) _span(item)]);
  }

  /// The length of the run of the character at [p].
  int _run(int p) {
    final c = text.codeUnitAt(p);
    var q = p;
    while (q < to && text.codeUnitAt(q) == c) {
      q++;
    }
    return q - p;
  }

  /// Where the next run of exactly [n] backticks from [p] on starts, or
  /// -1.
  int _closing(int p, int n) {
    var q = p;
    while (q < to) {
      if (text.codeUnitAt(q) != Markdown._backtick) {
        q++;
        continue;
      }
      final m = _run(q);
      if (m == n) return q;
      q += m;
    }
    return -1;
  }

  MarkdownSpan _code(int p, int n, int close) {
    var content = text.substring(p + n, close);
    if (cell) content = content.replaceAll(r'\|', '|');
    if (content.length >= 2 &&
        content.startsWith(' ') &&
        content.endsWith(' ') &&
        content.codeUnits.any((c) => c != Markdown._space)) {
      content = content.substring(1, content.length - 1);
    }
    return MarkdownSpan(
      MarkdownSpanKind.code,
      start: p,
      end: close + n,
      contentStart: p + n,
      contentEnd: close,
      text: content,
    );
  }

  /// The link at the `[` at [p] when links are read here, else the
  /// bracketed span there, or null when there is neither.
  MarkdownSpan? _bracket(int p) {
    final labelEnd = _labelEnd(p);
    if (labelEnd < 0) return null;
    return (links ? _link(p, labelEnd) : null) ?? _styled(p, labelEnd);
  }

  /// Where the `]` of the `[` at [p] is, or -1: past escapes, code and
  /// the brackets in between.
  int _labelEnd(int p) {
    var depth = 1;
    var q = p + 1;
    while (q < to) {
      final c = text.codeUnitAt(q);
      if (c == Markdown._backslash &&
          q + 1 < to &&
          Markdown._punct(text.codeUnitAt(q + 1))) {
        q += 2;
        continue;
      }
      if (c == Markdown._backtick) {
        final n = _run(q);
        final close = _closing(q + n, n);
        q = close >= 0 ? close + n : q + n;
        continue;
      }
      if (c == 0x5B) depth++;
      if (c == 0x5D && --depth == 0) break;
      q++;
    }
    return q >= to ? -1 : q;
  }

  /// The link at the `[` at [p], its `]` at [labelEnd], or null when
  /// there is none.
  MarkdownSpan? _link(int p, int labelEnd) {
    var q = labelEnd + 1;
    if (q >= to || text.codeUnitAt(q) != 0x28) return null;
    q = Markdown._skipBlank(text, q + 1, to);
    final url = StringBuffer();
    var parens = 0;
    while (q < to) {
      final c = text.codeUnitAt(q);
      if (c == Markdown._backslash &&
          q + 1 < to &&
          Markdown._punct(text.codeUnitAt(q + 1))) {
        url.write(text[q + 1]);
        q += 2;
        continue;
      }
      if (Markdown._white(c)) break;
      if (c < 0x20 || c == 0x7F) return null;
      if (c == 0x28) parens++;
      if (c == 0x29) {
        if (parens == 0) break;
        parens--;
      }
      url.write(text[q]);
      q++;
    }
    if (parens != 0) return null;
    q = Markdown._skipBlank(text, q, to);
    if (q >= to || text.codeUnitAt(q) != 0x29) return null;
    return MarkdownSpan(
      MarkdownSpanKind.link,
      start: p,
      end: q + 1,
      contentStart: p + 1,
      contentEnd: labelEnd,
      url: url.toString(),
      children: _Inline(
        text,
        p + 1,
        labelEnd,
        links: false,
        cell: cell,
      ).parse(),
    );
  }

  /// The bracketed span at the `[` at [p], its `]` at [labelEnd], or
  /// null when there is none (ADR 0059): `{` right after the `]`, then
  /// `.` and a name for each of a colour and a size, at most one of
  /// each and one at least, spaces and tabs between them and inside the
  /// braces, and `}`. A name is matched as written; any other `{…}` is
  /// no span, so the whole shows as written. Braces holding only the
  /// names of doodles, each once, make a doodle's span instead (ADR
  /// 0061, [MarkdownDoodles]); with a colour or a size among them, none.
  MarkdownSpan? _styled(int p, int labelEnd) {
    var q = labelEnd + 1;
    if (q >= to || text.codeUnitAt(q) != 0x7B) return null;
    q++;
    MarkdownColour? colour;
    MarkdownSize? size;
    final doodles = <String>{};
    while (true) {
      q = Markdown._skipBlank(text, q, to);
      if (q >= to) return null;
      if (text.codeUnitAt(q) == 0x7D) break;
      if (text.codeUnitAt(q) != 0x2E) return null;
      var nameEnd = q + 1;
      while (nameEnd < to &&
          !Markdown._blank(text.codeUnitAt(nameEnd)) &&
          text.codeUnitAt(nameEnd) != 0x7D) {
        nameEnd++;
      }
      final name = text.substring(q + 1, nameEnd);
      if (MarkdownColour.values.where((c) => c.name == name).firstOrNull
          case final found?) {
        if (colour != null) return null;
        colour = found;
      } else if (MarkdownSize.values.where((s) => s.mark == name).firstOrNull
          case final found?) {
        if (size != null) return null;
        size = found;
      } else if (!MarkdownDoodles._isName(name) || !doodles.add(name)) {
        return null;
      }
      q = nameEnd;
    }
    if (doodles.isNotEmpty) {
      if (colour != null || size != null) return null;
      return MarkdownSpan(
        MarkdownSpanKind.doodle,
        start: p,
        end: q + 1,
        contentStart: p + 1,
        contentEnd: labelEnd,
        children: _Inline(
          text,
          p + 1,
          labelEnd,
          links: links,
          cell: cell,
        ).parse(),
      );
    }
    if (colour == null && size == null) return null;
    return MarkdownSpan(
      MarkdownSpanKind.styled,
      start: p,
      end: q + 1,
      contentStart: p + 1,
      contentEnd: labelEnd,
      colour: colour,
      size: size,
      children: _Inline(
        text,
        p + 1,
        labelEnd,
        links: links,
        cell: cell,
      ).parse(),
    );
  }

  _Delim _delim(int c, int start, int end) {
    final before = start == from ? Markdown._space : text.codeUnitAt(start - 1);
    final after = end == to ? Markdown._space : text.codeUnitAt(end);
    final left =
        !Markdown._white(after) &&
        (!Markdown._punct(after) ||
            Markdown._white(before) ||
            Markdown._punct(before));
    final right =
        !Markdown._white(before) &&
        (!Markdown._punct(before) ||
            Markdown._white(after) ||
            Markdown._punct(after));
    if (c == Markdown._underscore) {
      return _Delim(
        c,
        start,
        end,
        open: left && (!right || Markdown._punct(before)),
        close: right && (!left || Markdown._punct(after)),
      );
    }
    if (c == Markdown._equals) {
      // A `{…}` naming no colour of a highlight keeps it from closing
      // one, so the whole shows as written.
      return switch (_attribute(end)) {
        (final highlight?, final to) => _Delim(
          c,
          start,
          end,
          open: left,
          close: right,
          attribute: (highlight, to),
        ),
        (null, _) => _Delim(c, start, end, open: left, close: false),
        null => _Delim(c, start, end, open: left, close: right),
      };
    }
    return _Delim(c, start, end, open: left, close: right);
  }

  /// The `{…}` at [p], right after a run of `==`, as a highlight's colour
  /// (ADR 0059): null when there is none, no `{` there or no `}` after it
  /// within the line; else the colour, null when it does not name
  /// exactly one, as `.` and its name with spaces and tabs around, and
  /// where it ends.
  (MarkdownHighlight?, int)? _attribute(int p) {
    if (p >= to || text.codeUnitAt(p) != 0x7B) return null;
    final close = text.indexOf('}', p);
    if (close < 0 || close >= to) return null;
    final names = [
      for (final name in text.substring(p + 1, close).split(RegExp('[ \t]')))
        if (name.isNotEmpty) name,
    ];
    final found = switch (names) {
      [final name] when name.startsWith('.') =>
        MarkdownHighlight.values
            .where((h) => h.name == name.substring(1))
            .firstOrNull,
      _ => null,
    };
    return (found, close + 1);
  }

  /// Matches openers and closers, as CommonMark's emphasis does: each
  /// closer, left to right, with the nearest opener of its character
  /// before it, two of each for bold when both have two, a pair whose
  /// lengths add up to a multiple of three left alone when one of them
  /// can both open and close, unless both are multiples of three.
  void _emphasis(List<Object> items) {
    var c = 0;
    while (c < items.length) {
      final closer = items[c];
      if (closer is! _Delim || !closer.close || closer.count == 0) {
        c++;
        continue;
      }
      var o = c - 1;
      for (; o >= 0; o--) {
        final d = items[o];
        if (d is _Delim &&
            d.char == closer.char &&
            d.open &&
            d.count > 0 &&
            !_third(d, closer)) {
          break;
        }
      }
      if (o < 0) {
        c++;
        continue;
      }
      final opener = items[o] as _Delim;
      final use =
          closer.char == Markdown._tilde ||
              closer.char == Markdown._plus ||
              closer.char == Markdown._equals ||
              closer.char == _pipe ||
              (opener.count >= 2 && closer.count >= 2)
          ? 2
          : 1;
      final kind = closer.char == Markdown._tilde
          ? MarkdownSpanKind.strike
          : closer.char == Markdown._plus
          ? MarkdownSpanKind.underline
          : closer.char == Markdown._equals
          ? MarkdownSpanKind.highlight
          : closer.char == _pipe
          ? MarkdownSpanKind.covered
          : use == 2
          ? MarkdownSpanKind.bold
          : MarkdownSpanKind.italic;
      // A highlight's `{…}` is the start of the run shown as written
      // after its closing `==`; it goes with the highlight.
      final attribute = switch ((
        closer.attribute,
        items.elementAtOrNull(c + 1),
      )) {
        ((final highlight, final to), final MarkdownSpan next)
            when _written(next) && next.start == closer.end && next.end >= to =>
          (highlight, to),
        _ => null,
      };
      final span = MarkdownSpan(
        kind,
        start: opener.end - use,
        end: attribute?.$2 ?? closer.start + use,
        contentStart: opener.end,
        contentEnd: closer.start,
        highlight: kind == MarkdownSpanKind.highlight
            ? attribute?.$1 ?? MarkdownHighlight.yellow
            : null,
        children: _merged([
          for (final item in items.sublist(o + 1, c)) _span(item),
        ]),
      );
      opener.end -= use;
      closer.start += use;
      items.replaceRange(o + 1, c, [span]);
      c = o + 2;
      if (opener.count == 0) {
        items.removeAt(o);
        c--;
      }
      if (closer.count == 0) items.removeAt(c);
      // Right after it, as it was found above.
      if (attribute case (_, final to)) {
        if (items[c] case final MarkdownSpan next when next.end > to) {
          items[c] = _literal(to, next.end);
        } else {
          items.removeAt(c);
        }
      }
    }
  }

  static bool _third(_Delim opener, _Delim closer) {
    if (opener.char == Markdown._tilde ||
        opener.char == Markdown._plus ||
        opener.char == Markdown._equals ||
        opener.char == _pipe) {
      return false;
    }
    final sum = opener.length + closer.length;
    return (opener.close || closer.open) &&
        sum % 3 == 0 &&
        !(opener.length % 3 == 0 && closer.length % 3 == 0);
  }

  MarkdownSpan _literal(int start, int end) => MarkdownSpan(
    MarkdownSpanKind.text,
    start: start,
    end: end,
    contentStart: start,
    contentEnd: end,
    text: text.substring(start, end),
  );

  MarkdownSpan _span(Object item) =>
      item is _Delim ? _literal(item.start, item.end) : item as MarkdownSpan;

  /// [spans] with neighbouring runs of characters shown as written
  /// joined into one.
  List<MarkdownSpan> _merged(List<MarkdownSpan> spans) {
    final out = <MarkdownSpan>[];
    for (final span in spans) {
      if (out.isNotEmpty &&
          _written(out.last) &&
          _written(span) &&
          out.last.end == span.start) {
        out.last = _literal(out.last.start, span.end);
      } else {
        out.add(span);
      }
    }
    return out;
  }

  static bool _written(MarkdownSpan span) =>
      span.kind == MarkdownSpanKind.text && span.contentStart == span.start;
}
