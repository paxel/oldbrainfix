part of 'file_text.dart';

// A rich paste (obf-1174, ADR 0033): the HTML a clipboard carries, as
// Word, Teams, a mail or a web page put it there, as Markdown of the
// subset: headings, bold, italic, struck through, links, lists, tables,
// code and code blocks, written by `file_markdown.dart`'s writer; as the
// desktop core's `file_text/html.rs` reads it, character for character.

/// The elements that stand on lines of their own: the paragraph being
/// read ends where one starts or ends.
const _htmlBlocks = {
  'address',
  'article',
  'aside',
  'blockquote',
  'body',
  'caption',
  'dd',
  'details',
  'dialog',
  'div',
  'dl',
  'dt',
  'fieldset',
  'figcaption',
  'figure',
  'footer',
  'form',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'header',
  'hr',
  'html',
  'li',
  'main',
  'nav',
  'ol',
  'p',
  'pre',
  'section',
  'summary',
  'table',
  'tbody',
  'td',
  'tfoot',
  'th',
  'thead',
  'tr',
  'ul',
};

/// The elements that have no end and hold nothing.
const _htmlVoid = {
  'area',
  'base',
  'br',
  'col',
  'embed',
  'hr',
  'img',
  'input',
  'link',
  'meta',
  'param',
  'source',
  'track',
  'wbr',
};

/// An element open while the HTML is read, and what it does to the text
/// in it: each format it sets or unsets, null where it says nothing.
class _HtmlFrame {
  final String name;
  bool? bold;
  bool? italic;
  bool? strike;
  var code = false;

  /// Whether it is a link, and where it leads.
  var isLink = false;
  String? link;

  /// A heading's level, 1 to 6; 0 for none.
  var heading = 0;

  /// Whether its text is never shown: the head, a script, a style.
  var skip = false;

  /// A list's kind: numbered or bulleted; null for no list.
  bool? list;

  /// Whether an item's mark is written, on its first line.
  var marked = false;

  /// The level of a Word list paragraph (`mso-list: … level2 …`), from 1.
  int? msoLevel;

  _HtmlFrame(this.name);
}

/// The formats of the text being read.
class _HtmlFormats {
  var bold = false;
  var italic = false;
  var strike = false;
  var code = false;
  String? link;
  var heading = 0;
  var skip = false;
  var pre = false;
}

class _HtmlReader {
  final out = _MarkdownOut();
  final frames = <_HtmlFrame>[];

  /// Whether a paragraph is open, and whether what it holds ends in a
  /// space, so the next one is dropped; line breaks still to come.
  var open = false;
  var space = true;
  var breaks = 0;

  /// The code of the `<pre>` being read, outside a table; null outside.
  StringBuffer? code;

  /// Whether the next text of [code] is its first, whose first line
  /// break HTML drops.
  var codeStart = false;

  /// How deep in Word's `<![if …]>` blocks the reading is, and their
  /// text: a Word list's mark.
  var ifs = 0;
  var marker = StringBuffer();

  /// How deep in tables the reading is.
  var tables = 0;

  _HtmlFormats formats() {
    final f = _HtmlFormats();
    for (final frame in frames) {
      f.bold = frame.bold ?? f.bold;
      f.italic = frame.italic ?? f.italic;
      f.strike = frame.strike ?? f.strike;
      f.code = f.code || frame.code;
      if (frame.isLink) f.link = frame.link;
      if (frame.heading > 0) f.heading = frame.heading;
      f.skip = f.skip || frame.skip;
      f.pre = f.pre || frame.name == 'pre';
    }
    return f;
  }

  void start(_Tag tag) {
    final name = tag.name;
    if (name == '![if') {
      ifs++;
      return;
    }
    if (ifs > 0) return;
    if (_htmlBlocks.contains(name)) closeParagraph();
    switch (name) {
      case 'p':
        closeOpen(
          const ['p'],
          const {'td', 'th', 'li', 'div', 'blockquote', 'table', 'body'},
        );
      case 'li':
        closeOpen(const ['li'], const {'ul', 'ol', 'table'});
      case 'td' || 'th':
        closeOpen(const ['td', 'th'], const {'tr', 'table'});
      case 'tr':
        closeOpen(const ['tr'], const {'table'});
    }
    if (_htmlBlocks.contains(name)) marker = StringBuffer();
    if (name == 'br') lineBreak();
    if (tag.empty || _htmlVoid.contains(name)) return;
    final frame = _HtmlFrame(name);
    switch (name) {
      case 'b' || 'strong':
        frame.bold = true;
      case 'i' || 'em':
        frame.italic = true;
      case 's' || 'strike' || 'del':
        frame.strike = true;
      case 'code' || 'kbd' || 'samp' || 'tt':
        frame.code = true;
      case 'a':
        frame.isLink = true;
        frame.link = _htmlAttribute(tag.attributes, 'href');
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        frame.heading = name.codeUnitAt(1) - 0x30;
      case 'head' || 'title' || 'script' || 'style' || 'template':
        frame.skip = true;
      case 'ul':
        frame.list = false;
      case 'ol':
        frame.list = true;
      case 'table':
        tables++;
        out.table();
      case 'tr':
        out.row();
      case 'td' || 'th':
        out.cell();
        final span = FileTexts._whole(
          _htmlAttribute(tag.attributes, 'colspan') ?? '',
        );
        if (span != null) {
          out.span(span < 1 ? 1 : math.min(span, FileTexts._maxRepeat));
        }
      case 'pre' when tables == 0 && code == null:
        code = StringBuffer();
        codeStart = true;
    }
    final style = _htmlAttribute(tag.attributes, 'style');
    if (style != null) _style(frame, style);
    frames.add(frame);
  }

  /// Sets the formats the CSS [style] says on [frame].
  static void _style(_HtmlFrame frame, String style) {
    for (final declaration in style.split(';')) {
      final colon = declaration.indexOf(':');
      if (colon < 0) continue;
      final property = FileTexts._asciiLower(
        _trimEndXml(_trimStartXml(declaration.substring(0, colon))),
      );
      final value = FileTexts._asciiLower(
        _trimEndXml(_trimStartXml(declaration.substring(colon + 1))),
      );
      switch (property) {
        case 'font-weight':
          if (value == 'bold' || value == 'bolder') {
            frame.bold = true;
          } else if (value == 'normal' || value == 'lighter') {
            frame.bold = false;
          } else if (FileTexts._whole(value) case final weight?) {
            frame.bold = weight >= 600;
          }
        case 'font-style':
          if (value.startsWith('italic') || value.startsWith('oblique')) {
            frame.italic = true;
          } else if (value == 'normal') {
            frame.italic = false;
          }
        case 'text-decoration' || 'text-decoration-line':
          if (value.contains('line-through')) {
            frame.strike = true;
          } else if (value.contains('none')) {
            frame.strike = false;
          }
        case 'mso-list':
          for (final word in value.split(' ')) {
            if (word.startsWith('level')) {
              frame.msoLevel = FileTexts._whole(word.substring(5));
            }
          }
      }
    }
  }

  /// Ends the innermost element of one of [names] the way HTML does
  /// when another starts, unless one of [stops] is open inside it.
  void closeOpen(List<String> names, Set<String> stops) {
    for (var i = frames.length - 1; i >= 0; i--) {
      final name = frames[i].name;
      if (names.contains(name)) {
        endTo(i);
        return;
      }
      if (stops.contains(name)) return;
    }
  }

  void end(String name) {
    if (name == '![if') {
      if (ifs > 0) ifs--;
      return;
    }
    if (ifs > 0) return;
    for (var i = frames.length - 1; i >= 0; i--) {
      if (frames[i].name == name) {
        endTo(i);
        return;
      }
    }
    if (_htmlBlocks.contains(name)) closeParagraph();
  }

  /// Ends the elements open from the innermost to the one at [index].
  void endTo(int index) {
    while (frames.length > index) {
      final frame = frames.removeLast();
      final name = frame.name;
      if (_htmlBlocks.contains(name)) closeParagraph();
      switch (name) {
        case 'pre':
          if (code case final kept? when !frames.any((f) => f.name == 'pre')) {
            out.codeBlock(kept.toString());
            code = null;
          }
        case 'td' || 'th':
          out.endCell();
        case 'tr':
          out.endRow();
        case 'table':
          if (tables > 0) tables--;
          out.endTable();
      }
    }
  }

  void lineBreak() {
    if (code case final kept?) {
      kept.write('\n');
      codeStart = false;
      return;
    }
    if (formats().skip) return;
    if (open) {
      breaks++;
    } else {
      openParagraph(formats());
      closeParagraph();
    }
  }

  void text(String raw) {
    if (ifs > 0) {
      marker.write(raw);
      return;
    }
    final f = formats();
    if (f.skip) return;
    if (code case final kept?) {
      var text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
      if (codeStart && text.isNotEmpty) {
        if (text.startsWith('\n')) text = text.substring(1);
        codeStart = false;
      }
      kept.write(text);
      return;
    }
    var text = f.pre ? raw : _collapse(raw);
    if (!open) {
      if (text.startsWith(' ')) text = text.substring(1);
      if (text.isEmpty) return;
      openParagraph(f);
    }
    if (breaks > 0) {
      out.text('\n' * breaks);
      breaks = 0;
      space = true;
    }
    if (space && text.startsWith(' ')) text = text.substring(1);
    if (text.isEmpty) return;
    out.text(
      text,
      bold: f.bold,
      italic: f.italic,
      link: f.link,
      strike: f.strike,
      code: f.code || f.pre,
    );
    space = text.endsWith(' ');
  }

  void openParagraph(_HtmlFormats f) {
    out.paragraph();
    open = true;
    space = true;
    breaks = 0;
    final p = out.para;
    if (p == null || tables > 0) return;
    if (f.heading > 0) {
      p.heading = f.heading == 1 ? 1 : 2;
      return;
    }
    for (var i = frames.length - 1; i >= 0; i--) {
      final frame = frames[i];
      if (frame.name == 'li') {
        if (frame.marked) return;
        frame.marked = true;
        var lists = 0;
        bool? numbered;
        for (final outer in frames.take(i)) {
          if (outer.list case final kind?) {
            lists++;
            numbered = kind;
          }
        }
        p.numbered = numbered ?? false;
        p.level = math.min(math.max(lists - 1, 0), 2);
        return;
      }
      if (frame.msoLevel case final level?) {
        p.numbered = _numberedMark(marker.toString());
        p.level = math.min(math.max(level - 1, 0), 2);
        return;
      }
    }
  }

  void closeParagraph() {
    if (!open) return;
    open = false;
    breaks = 0;
    final runs = out.para?.runs;
    while (runs != null && runs.isNotEmpty) {
      final last = runs.last;
      var end = last.text.length;
      while (end > 0 && last.text.codeUnitAt(end - 1) == 0x20) {
        end--;
      }
      last.text = last.text.substring(0, end);
      if (end > 0) break;
      runs.removeLast();
    }
    out.endParagraph();
  }

  /// Whether a Word list's [mark], such as `1.` or `a)`, numbers its
  /// item; a bullet such as `·` or `o` does not.
  static bool _numberedMark(String mark) {
    final kept = mark.runes
        .where((c) => c != 0x20 && c != 0x09 && c != 0x0A && c != 0x0D)
        .where((c) => c != 0xA0)
        .toList();
    return kept.length >= 2 && (kept.last == 0x2E || kept.last == 0x29);
  }

  /// [text] with each run of HTML's blanks as one space.
  static String _collapse(String text) {
    final out = StringBuffer();
    var blank = false;
    for (final c in text.codeUnits) {
      if (c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0x0C) {
        if (!blank) out.write(' ');
        blank = true;
      } else {
        out.writeCharCode(c);
        blank = false;
      }
    }
    return out.toString();
  }

  String read(String html) {
    for (final event in _htmlEvents(html)) {
      switch (event) {
        case _Start(:final tag):
          start(tag);
        case _End(:final name):
          end(name);
        case _Text(:final text):
          if (text.isNotEmpty) this.text(text);
      }
    }
    endTo(0);
    closeParagraph();
    final written = out.written.replaceAll(' ', ' ');
    var from = 0;
    var to = written.length;
    while (from < to && written.codeUnitAt(from) == 0x0A) {
      from++;
    }
    while (to > from && written.codeUnitAt(to - 1) == 0x0A) {
      to--;
    }
    return written.substring(from, to);
  }
}

/// The value of the attribute [wanted] in the [attributes] of an HTML
/// tag, by its name in any case, quoted or not, its references resolved;
/// null where it is not there.
String? _htmlAttribute(String attributes, String wanted) {
  var at = 0;
  final n = attributes.length;
  bool blank(int c) =>
      c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D || c == 0x0C;
  while (at < n) {
    while (at < n &&
        (blank(attributes.codeUnitAt(at)) ||
            attributes.codeUnitAt(at) == 0x2F)) {
      at++;
    }
    final nameStart = at;
    while (at < n &&
        !blank(attributes.codeUnitAt(at)) &&
        attributes.codeUnitAt(at) != 0x3D &&
        attributes.codeUnitAt(at) != 0x2F) {
      at++;
    }
    if (at == nameStart) break;
    final name = FileTexts._asciiLower(attributes.substring(nameStart, at));
    while (at < n && blank(attributes.codeUnitAt(at))) {
      at++;
    }
    String? value;
    if (at < n && attributes.codeUnitAt(at) == 0x3D) {
      at++;
      while (at < n && blank(attributes.codeUnitAt(at))) {
        at++;
      }
      final quote = at < n ? attributes.codeUnitAt(at) : 0;
      if (quote == 0x22 || quote == 0x27) {
        final close = attributes.indexOf(String.fromCharCode(quote), at + 1);
        final valueEnd = close < 0 ? n : close;
        value = attributes.substring(at + 1, valueEnd);
        at = close < 0 ? n : close + 1;
      } else {
        final valueStart = at;
        while (at < n && !blank(attributes.codeUnitAt(at))) {
          at++;
        }
        value = attributes.substring(valueStart, at);
      }
    }
    if (name == wanted) return _htmlUnescape(value ?? '');
  }
  return null;
}

/// A forgiving reader of HTML, the same in both cores: start tags with
/// their names in lower case, end tags, and text with its references
/// resolved; comments, declarations and processing instructions skipped,
/// Word's `<![if …]>` and `<![endif]>` as the start and end of `![if`,
/// the insides of scripts and styles skipped, and a `<` that starts no
/// tag as text. It stops at the first tag that does not end.
Iterable<_Event> _htmlEvents(String html) sync* {
  bool letter(int c) => (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);
  bool nameEnd(int c) =>
      c == 0x20 ||
      c == 0x09 ||
      c == 0x0A ||
      c == 0x0D ||
      c == 0x0C ||
      c == 0x2F ||
      c == 0x3E;
  var at = 0;
  while (at < html.length) {
    if (html.codeUnitAt(at) != 0x3C) {
      final end = html.indexOf('<', at);
      final stop = end < 0 ? html.length : end;
      yield _Text(_htmlUnescape(html.substring(at, stop)));
      at = stop;
      continue;
    }
    if (html.startsWith('<!--', at)) {
      final end = html.indexOf('-->', at + 4);
      if (end < 0) return;
      at = end + 3;
      continue;
    }
    if (html.startsWith('<![', at)) {
      final end = html.indexOf('>', at + 3);
      if (end < 0) return;
      final inner = FileTexts._asciiLower(html.substring(at + 3, end));
      if (inner.startsWith('if')) {
        yield _Start(_Tag('![if', '', false));
      } else if (inner.startsWith('endif')) {
        yield _End('![if');
      }
      at = end + 1;
      continue;
    }
    if (html.startsWith('<!', at) || html.startsWith('<?', at)) {
      final end = html.indexOf('>', at + 2);
      if (end < 0) return;
      at = end + 1;
      continue;
    }
    final closing = html.startsWith('</', at);
    final nameAt = closing ? at + 2 : at + 1;
    if (nameAt >= html.length || !letter(html.codeUnitAt(nameAt))) {
      yield _Text('<');
      at++;
      continue;
    }
    final end = _Xml._tagEnd(html, at);
    if (end < 0) return;
    var nameStop = nameAt;
    while (nameStop < end && !nameEnd(html.codeUnitAt(nameStop))) {
      nameStop++;
    }
    final name = FileTexts._asciiLower(html.substring(nameAt, nameStop));
    at = end + 1;
    if (closing) {
      yield _End(name);
      continue;
    }
    var attributes = html.substring(nameStop, end);
    final empty = attributes.endsWith('/');
    if (empty) attributes = attributes.substring(0, attributes.length - 1);
    yield _Start(_Tag(name, attributes, empty));
    if (!empty && (name == 'script' || name == 'style')) {
      final close = FileTexts._asciiLower(html).indexOf('</$name', at);
      if (close < 0) return;
      at = close;
    }
  }
}

/// [text] with HTML's character and entity references resolved: the
/// XML ones and a few named ones; one that is not known stays as
/// written.
String _htmlUnescape(String text) {
  if (!text.contains('&')) return text;
  final out = StringBuffer();
  var rest = text;
  while (true) {
    final at = rest.indexOf('&');
    if (at < 0) break;
    out.write(rest.substring(0, at));
    rest = rest.substring(at);
    final end = rest.indexOf(';');
    final code = end < 0 ? null : _htmlReference(rest.substring(1, end));
    if (code != null) {
      out.writeCharCode(code);
      rest = rest.substring(end + 1);
    } else {
      out.write('&');
      rest = rest.substring(1);
    }
  }
  out.write(rest);
  return out.toString();
}

/// The code point the HTML reference [name] stands for.
int? _htmlReference(String name) => switch (name) {
  'nbsp' => 0xA0,
  'shy' => 0xAD,
  'copy' => 0xA9,
  'reg' => 0xAE,
  'trade' => 0x2122,
  'deg' => 0xB0,
  'times' => 0xD7,
  'euro' => 0x20AC,
  'hellip' => 0x2026,
  'ndash' => 0x2013,
  'mdash' => 0x2014,
  'lsquo' => 0x2018,
  'rsquo' => 0x2019,
  'sbquo' => 0x201A,
  'ldquo' => 0x201C,
  'rdquo' => 0x201D,
  'bdquo' => 0x201E,
  'laquo' => 0xAB,
  'raquo' => 0xBB,
  'bull' => 0x2022,
  'middot' => 0xB7,
  'auml' => 0xE4,
  'ouml' => 0xF6,
  'uuml' => 0xFC,
  'Auml' => 0xC4,
  'Ouml' => 0xD6,
  'Uuml' => 0xDC,
  'szlig' => 0xDF,
  _ => _reference(name),
};
