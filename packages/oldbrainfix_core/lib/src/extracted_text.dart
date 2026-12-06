import 'checklists.dart';
import 'markdown.dart';
import 'text_boxes.dart';
import 'text_format.dart';

/// Text read out of a Note's file, a Transcript, Photo Text or
/// Attachment Text, as it goes into the Note's own text (obf-1234): a
/// block of its own after the text, under [header].
abstract final class ExtractedText {
  /// The first line of each block, a line to cut along.
  static const scissors = '-----8<--------';

  /// The two lines each block starts with, before the text read out.
  static const header = '$scissors\n$_title';

  /// The block [text] read out goes into a Note's text in [format] as:
  /// [header], then the text trimmed, escaped into a formatted text so
  /// that it reads as itself ([TextFormats.literal]).
  static String block(String format, String text) =>
      '$header\n${TextFormats.literal(format, text.trim())}';

  /// The block the formatted text [text], read out of a file as Markdown
  /// (`FileKind.givesMarkdown`, obf-1235), goes into a Note's text in
  /// [format] as: [header], then the text trimmed, as written; into a
  /// Note's text that is not formatted, a text that uses no format as it
  /// reads ([Markdown.plain]), so it shows no `\` that escapes a mark.
  static String markdownBlock(String format, String text) {
    final trimmed = text.trim();
    final kept = format != TextFormats.markdown && !Markdown.uses(trimmed)
        ? Markdown.plain(trimmed)
        : trimmed;
    return '$header\n$kept';
  }

  /// Whether the editor offers to show the Note's text [text] in
  /// [format] as formatted text (obf-1235): it is plain, and a block read
  /// out into it ([split]) uses a format ([Markdown.uses]).
  static bool offersFormatting(String format, String text) =>
      format == TextFormats.plain && split(text).$2.any(Markdown.uses);

  /// [text] with [block] after it, a blank line between; [block] alone
  /// when [text] is blank.
  static String append(String text, String block) =>
      text.trim().isEmpty ? block : '${text.trimRight()}\n\n$block';

  /// What [after] has appended to [before], the Note's text as a field
  /// showed it, without the ids of their boxes (ADR 0035): the blocks
  /// read out meanwhile, to put after what the field holds by [append].
  /// Empty when [after] does not go on from [before].
  static String appended(String before, String after) {
    final was = TextBoxes.strip(before).trimRight();
    final now = TextBoxes.strip(after);
    if (now.length <= was.length || !now.startsWith(was)) return '';
    return now.substring(was.length).trim();
  }

  /// [text] as it names a Note (obf-1234): from [nameStart] on.
  static String unheaded(String text) => text.substring(nameStart(text));

  /// Where the name of a Note whose text is [text] starts (obf-1234):
  /// past the [header] of a block it starts with, of one right after that
  /// too, and the blank lines before and after them, at the first line
  /// after them with words; the end of [text] when none follows, 0 when it
  /// does not start with a block. Counted in UTF-16 code units.
  static int nameStart(String text) {
    // Where each line starts and ends, at "\n", "\r\n" or "\r".
    final lines = <(int, int)>[];
    var start = 0;
    for (var i = 0; i < text.length; i++) {
      final c = text.codeUnitAt(i);
      if (c != 0x0A && c != 0x0D) continue;
      lines.add((start, i));
      if (c == 0x0D && i + 1 < text.length && text.codeUnitAt(i + 1) == 0x0A) {
        i++;
      }
      start = i + 1;
    }
    lines.add((start, text.length));
    String row(int k) => text.substring(lines[k].$1, lines[k].$2).trim();
    var at = 0;
    var headed = false;
    while (true) {
      var i = at;
      while (i < lines.length && row(i).isEmpty) {
        i++;
      }
      if (i + 1 < lines.length && row(i) == scissors && row(i + 1) == _title) {
        at = i + 2;
        headed = true;
        continue;
      }
      if (!headed) return 0;
      return i < lines.length ? lines[i].$1 : text.length;
    }
  }

  /// The second line of each block.
  static const _title = '# Extracted text';

  /// [text] split at each block's [header]: what stands before the first
  /// one, and the text of each block, in their order.
  static (String, List<String>) split(String text) {
    final rows = splitLines(text);
    final starts = [
      for (var i = 0; i + 1 < rows.length; i++)
        if (rows[i].trim() == scissors && rows[i + 1].trim() == _title) i,
    ];
    if (starts.isEmpty) return (text, const []);
    return (
      rows.sublist(0, starts.first).join('\n'),
      [
        for (var k = 0; k < starts.length; k++)
          rows
              .sublist(
                starts[k] + 2,
                k + 1 < starts.length ? starts[k + 1] : rows.length,
              )
              .join('\n'),
      ],
    );
  }
}
