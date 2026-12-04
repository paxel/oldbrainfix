part of 'markdown.dart';

/// An image of a formatted text (obf-1183, ADR 0060): a line that is,
/// without the spaces and tabs at its ends, `![alt](photo:<hash>)`, one
/// of the Note's photos placed in the text by the hash it is kept under.
/// It lies in the text from [start] to [end], its line without the line
/// break, on the [line] counted as [Markdown.lineAt] counts lines; its
/// alt text lies between `![` and `]`, from [altStart] to [altEnd] as
/// written, and shows as [alt], its escapes resolved; [photo] is the hash
/// of the photo it places. Offsets are UTF-16 code units.
///
/// The text only names the photo: it shows one only when that is one of
/// the photos of the Note or the merged Note whose text holds it
/// ([shows]), never another blob of the store by its hash, as the text
/// may be another person's.
final class MarkdownImage implements MarkdownEmbed {
  @override
  final int start;
  @override
  final int end;
  final int line;
  final int altStart;
  final int altEnd;
  final String alt;
  final String photo;

  const MarkdownImage._({
    required this.start,
    required this.end,
    required this.line,
    required this.altStart,
    required this.altEnd,
    required this.alt,
    required this.photo,
  });

  @override
  int get firstLine => line;

  @override
  int get lastLine => line;

  /// Whether it shows its photo: only when that is one of [photos], the
  /// photos of the Note or the merged Note whose text holds it, never
  /// another blob by its hash. Else it shows as a placeholder.
  bool shows(List<String> photos) => photos.contains(photo);
}

/// Reading the images of a formatted text and the edits that place,
/// remove and move them (obf-1183, ADR 0060), the same in both cores
/// (`markdown/image.rs`). The alt text runs to the first `]` that is not
/// escaped, a `\` before ASCII punctuation showing that character; the
/// hash is a blob's name, 64 lowercase hex digits. Anything else, an
/// image inside a line among them, shows as written.
///
/// An image of a photo the Note does not have, not synced yet or
/// removed, stays in the text and shows as a placeholder; removing an
/// image from the text leaves the photo the Note's, shown beside the
/// text ([beside]).
abstract final class MarkdownImages {
  /// What an image's destination starts with, the hash after it.
  static const photoScheme = 'photo:';

  /// Every image of [text], top first.
  static List<MarkdownImage> all(String text) => [
    for (final b in Markdown.parse(text)) ?b.image,
  ];

  /// The image on the line of the offset [offset] of [text], or null.
  static MarkdownImage? at(String text, int offset) {
    final blocks = Markdown.parse(text);
    return blocks[Markdown.lineAt(text, offset.clamp(0, text.length))].image;
  }

  /// The photos [text] places, by hash, each once, in the order they
  /// first come.
  static List<String> photos(String text) {
    final placed = <String>[];
    for (final image in all(text)) {
      if (!placed.contains(image.photo)) placed.add(image.photo);
    }
    return placed;
  }

  /// The photos of [photos] that [text], in the format [format], does not
  /// place, in their order: those shown beside the text. A text of
  /// another format than [TextFormats.markdown] places none.
  static List<String> beside(String format, String text, List<String> photos) {
    if (format != TextFormats.markdown) return [...photos];
    final placed = MarkdownImages.photos(text);
    return [
      for (final p in photos)
        if (!placed.contains(p)) p,
    ];
  }

  /// [text] with an image of the photo [photo], `![](photo:<hash>)`, its
  /// alt text empty, on a line of its own, the cursor at the start of the
  /// line after it: at a blank line in place of it; before the words of a
  /// line at their start; after the words of a line at their end; in a
  /// table, a code block or an image after it, and in a code block that
  /// runs to the end of the text before it; anywhere else in a line
  /// between its two parts, the line split there. At the end of the text
  /// an empty line comes after it. It takes the text's first kind of
  /// line break, `\n` when there is none. As it was when [photo] is no
  /// hash.
  static MarkdownChange insert(String text, int at, String photo) {
    final offset = at.clamp(0, text.length);
    if (!_isHash(photo)) return (text: text, start: offset, end: offset);
    final blocks = Markdown.parse(text);
    final block = blocks[Markdown.lineAt(text, offset)];
    final br = MarkdownTables._firstBreak(text);
    final image = '![]($photoScheme$photo)';
    // After the line [line]: before the line under it, or at the end.
    (int, int, String) after(int line) {
      final end = blocks[line].end;
      if (end >= text.length) return (end, end, '$br$image$br');
      final next = end + MarkdownTables._breakAt(text, end).length;
      return (next, next, '$image$br');
    }

    final words = Markdown._skipBlank(text, block.start, block.end);
    var wordsEnd = block.end;
    while (wordsEnd > words && Markdown._blank(text.codeUnitAt(wordsEnd - 1))) {
      wordsEnd--;
    }
    (int, int, String, int) edit() {
      final code = block.code;
      if (code != null && !code.closed) {
        final insert = '$image$br';
        return (code.start, code.start, insert, code.start + insert.length);
      }
      if (block.table != null || code != null || block.image != null) {
        final last = block.table?.lastLine ?? code?.lastLine ?? block.line;
        final (from, to, insert) = after(last);
        return (from, to, insert, from + insert.length);
      }
      if (words == block.end) {
        // A blank line becomes the image.
        if (block.end >= text.length) {
          final insert = '$image$br';
          return (block.start, block.end, insert, block.start + insert.length);
        }
        final cursor =
            block.start +
            image.length +
            MarkdownTables._breakAt(text, block.end).length;
        return (block.start, block.end, image, cursor);
      }
      if (offset <= words) {
        final insert = '$image$br';
        return (block.start, block.start, insert, block.start + insert.length);
      }
      if (offset >= wordsEnd) {
        final (from, to, insert) = after(block.line);
        return (from, to, insert, from + insert.length);
      }
      final insert = '$br$image$br';
      return (offset, offset, insert, offset + insert.length);
    }

    final (from, to, insert, cursor) = edit();
    return (
      text: text.replaceRange(from, to, insert),
      start: cursor,
      end: cursor,
    );
  }

  /// [text] without the image at [at], its line gone with the line break
  /// after it, or the one before it on the last line, the cursor where it
  /// was. The photo stays the Note's, beside the text. As it was where
  /// there is none.
  static MarkdownChange remove(String text, int at) {
    final offset = at.clamp(0, text.length);
    final image = MarkdownImages.at(text, offset);
    if (image == null) return (text: text, start: offset, end: offset);
    var start = image.start;
    var end = image.end;
    if (end < text.length) {
      end += MarkdownTables._breakAt(text, end).length;
    } else if (start > 0) {
      start -=
          start >= 2 &&
              text.codeUnitAt(start - 2) == Markdown._cr &&
              text.codeUnitAt(start - 1) == Markdown._lf
          ? 2
          : 1;
    }
    return (text: text.replaceRange(start, end, ''), start: start, end: start);
  }

  /// [text] with the image at [at] moved one block up, past the line
  /// above it, a whole table or code block, the cursor at the image's
  /// start. As it was where there is none, at the top, or where it would
  /// be no image any more.
  static MarkdownChange moveUp(String text, int at) => _moved(text, at, true);

  /// [text] with the image at [at] moved one block down, as [moveUp]
  /// moves it up; never into a code block that runs to the end of the
  /// text.
  static MarkdownChange moveDown(String text, int at) =>
      _moved(text, at, false);

  static MarkdownChange _moved(String text, int at, bool up) {
    final offset = at.clamp(0, text.length);
    final unchanged = (text: text, start: offset, end: offset);
    final blocks = Markdown.parse(text);
    final image = blocks[Markdown.lineAt(text, offset)].image;
    if (image == null) return unchanged;
    final line = up ? image.line - 1 : image.line + 1;
    if (line < 0 || line >= blocks.length) return unchanged;
    final other = blocks[line];
    // A table or a code block is passed whole.
    final (first, last) = switch ((other.table, other.code)) {
      (final table?, _) => (table.firstLine, table.lastLine),
      (_, final code?) => (code.firstLine, code.lastLine),
      _ => (other.line, other.line),
    };
    final passed = (blocks[first].start, blocks[last].end);
    final own = (image.start, image.end);
    // [upper] lies above [lower]; the line break between them stays.
    final (upper, lower) = up ? (passed, own) : (own, passed);
    final moved =
        '${text.substring(0, upper.$1)}'
        '${text.substring(lower.$1, lower.$2)}'
        '${text.substring(upper.$2, lower.$1)}'
        '${text.substring(upper.$1, upper.$2)}'
        '${text.substring(lower.$2)}';
    final start = up ? upper.$1 : upper.$1 + (lower.$2 - upper.$2);
    final still = MarkdownImages.at(moved, start);
    if (still == null || still.start != start || still.photo != image.photo) {
      return unchanged;
    }
    return (text: moved, start: start, end: start);
  }

  /// Whether [hash] is a blob's name: 64 lowercase hex digits.
  static bool _isHash(String hash) =>
      hash.length == 64 &&
      hash.codeUnits.every(
        (c) => (c >= 0x30 && c <= 0x39) || (c >= 0x61 && c <= 0x66),
      );
}

/// Whether a `\` at [at] of [text] escapes the ASCII punctuation after
/// it, before [to].
bool _escapedAt(String text, int at, int to) =>
    text.codeUnitAt(at) == Markdown._backslash &&
    at + 1 < to &&
    Markdown._punct(text.codeUnitAt(at + 1));

/// The image the line from [start] to [end] of [text], the line [line],
/// is, or null.
MarkdownImage? _imageAt(String text, int start, int end, int line) {
  final from = Markdown._skipBlank(text, start, end);
  var to = end;
  while (to > from && Markdown._blank(text.codeUnitAt(to - 1))) {
    to--;
  }
  if (from + 2 > to || !text.startsWith('![', from)) return null;
  final altStart = from + 2;
  var at = altStart;
  while (at < to && text.codeUnitAt(at) != 0x5D) {
    at += _escapedAt(text, at, to) ? 2 : 1;
  }
  if (at >= to) return null;
  const open = '](${MarkdownImages.photoScheme}';
  final rest = text.substring(at, to);
  if (rest.length <= open.length ||
      !rest.startsWith(open) ||
      !rest.endsWith(')')) {
    return null;
  }
  final photo = rest.substring(open.length, rest.length - 1);
  if (!MarkdownImages._isHash(photo)) return null;
  return MarkdownImage._(
    start: start,
    end: end,
    line: line,
    altStart: altStart,
    altEnd: at,
    alt: _altSpans(text, altStart, at).map((s) => s.visible).join(),
    photo: photo,
  );
}

/// The parts of an alt text from [from] to [to] of [text]: runs shown as
/// written and escaped characters.
List<MarkdownSpan> _altSpans(String text, int from, int to) {
  final spans = <MarkdownSpan>[];
  MarkdownSpan written(int start, int end) => MarkdownSpan(
    MarkdownSpanKind.text,
    start: start,
    end: end,
    contentStart: start,
    contentEnd: end,
    text: text.substring(start, end),
  );
  var run = from;
  var at = from;
  while (at < to) {
    if (!_escapedAt(text, at, to)) {
      at++;
      continue;
    }
    if (run < at) spans.add(written(run, at));
    spans.add(
      MarkdownSpan(
        MarkdownSpanKind.text,
        start: at,
        end: at + 2,
        contentStart: at + 1,
        contentEnd: at + 2,
        text: text[at + 1],
      ),
    );
    at += 2;
    run = at;
  }
  if (run < to) spans.add(written(run, to));
  return spans;
}
