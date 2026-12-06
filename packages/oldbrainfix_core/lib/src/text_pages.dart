/// Long Notes read in pages (obf-1240, ADR 0074): where a text's pages
/// start and end, the same in both cores (`text_pages.rs`), so the phone
/// and the desktop show the same page by the same number.
library;

import 'markdown.dart';

/// A page of a text: its lines from [first] to [last], both included,
/// counted as [Markdown.lineAt] counts them.
typedef TextPage = ({int first, int last});

/// Splitting a text into pages of about [lines] lines, each ending at a
/// paragraph end.
///
/// A line counts as one line per [width] characters begun, at least one,
/// its characters counted in code points, so a long paragraph written on
/// one line counts as the lines it wraps to on a screen of about that
/// width, whatever the Device's width. A page ends after the last blank
/// line it holds, a line of nothing but spaces and tabs, or before a heading of a formatted text, when that
/// leaves at least half of [lines] on it; else after its last line that
/// fits. A page never ends inside a fenced code block or a table of a
/// formatted text: one that does not fit ends the page after it. A page
/// takes up to [lines] lines; a text whose rest fits into [lines] and
/// [slack] more stays on the page, so no page holds only a few lines at
/// the end. A text that fits is one page.
abstract final class TextPages {
  /// About how many lines a page shows.
  static const lines = 25;

  /// How many characters a line holds before it counts as one more.
  static const width = 70;

  /// How many lines more the last page may take rather than leave a
  /// short one.
  static const slack = 5;

  /// The pages of [text], the first first; one for a text that fits,
  /// an empty one too. A [formatted] text keeps its code blocks and
  /// tables on one page and starts a page at a heading where it can.
  static List<TextPage> of(String text, {required bool formatted}) {
    final spans = _lines(text);
    final n = spans.length;
    final cost = [
      for (final (start, end) in spans)
        _cost(text.substring(start, end).runes.length),
    ];
    final blocks = formatted ? Markdown.parse(text) : const <MarkdownBlock>[];
    bool breaks(int i) => !formatted || _apart(blocks[i - 1], blocks[i]);
    bool paragraph(int i) {
      final (start, end) = spans[i - 1];
      if (_blank(text, start, end)) return true;
      return formatted &&
          (blocks[i].kind == MarkdownBlockKind.heading1 ||
              blocks[i].kind == MarkdownBlockKind.heading2);
    }

    final pages = <TextPage>[];
    var start = 0;
    while (start < n) {
      var used = 0;
      var i = start;
      int? best;
      var bestUsed = 0;
      int? any;
      while (i < n) {
        if (i > start && used + cost[i] > lines) break;
        used += cost[i];
        i++;
        if (i < n && breaks(i)) {
          any = i;
          if (paragraph(i)) {
            best = i;
            bestUsed = used;
          }
        }
      }
      var end = i;
      if (i < n) {
        var rest = used;
        for (var j = i; j < n; j++) {
          rest += cost[j];
        }
        if (rest <= lines + slack) {
          end = n;
        } else if (best != null && bestUsed * 2 >= lines) {
          end = best;
        } else if (any != null) {
          end = any;
        } else {
          while (end < n && !breaks(end)) {
            end++;
          }
        }
      }
      pages.add((first: start, last: end - 1));
      start = end;
    }
    return pages;
  }

  /// Where [page] lies in [text], in UTF-16 code units: from the start of
  /// its first line to the end of its last, without its line break. A
  /// page past the text's lines is taken as its end.
  static (int, int) span(String text, TextPage page) {
    final spans = _lines(text);
    final last = spans.length - 1;
    final first = spans[page.first.clamp(0, last)].$1;
    final end = spans[page.last.clamp(0, last)].$2;
    return (first, end < first ? first : end);
  }

  /// The page of [pages] that holds the line [line]; the last one for a
  /// line after them.
  static int at(List<TextPage> pages, int line) {
    for (var p = 0; p < pages.length; p++) {
      if (line <= pages[p].last) return p;
    }
    return pages.isEmpty ? 0 : pages.length - 1;
  }

  static int _cost(int points) =>
      points <= width ? 1 : (points + width - 1) ~/ width;

  /// Whether a page may end between the lines [above] and [below]: not
  /// inside a code block or a table.
  static bool _apart(MarkdownBlock above, MarkdownBlock below) {
    final (code, table) = (above.code, above.table);
    if (code != null && below.code?.firstLine == code.firstLine) return false;
    if (table != null && below.table?.firstLine == table.firstLine) {
      return false;
    }
    return true;
  }

  /// Whether [text] from [start] to [end] holds nothing but spaces and
  /// tabs.
  static bool _blank(String text, int start, int end) {
    for (var i = start; i < end; i++) {
      final c = text.codeUnitAt(i);
      if (c != 0x20 && c != 0x09) return false;
    }
    return true;
  }

  /// The lines of [text] as offsets, split as [Markdown.lineAt] counts
  /// them: at `\n`, `\r\n` and a lone `\r`.
  static List<(int, int)> _lines(String text) {
    final lines = <(int, int)>[];
    var start = 0;
    var i = 0;
    while (i < text.length) {
      final c = text.codeUnitAt(i);
      if (c != 0x0a && c != 0x0d) {
        i++;
        continue;
      }
      lines.add((start, i));
      final pair =
          c == 0x0d && i + 1 < text.length && text.codeUnitAt(i + 1) == 0x0a;
      i += pair ? 2 : 1;
      start = i;
    }
    lines.add((start, text.length));
    return lines;
  }
}
