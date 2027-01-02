import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'found_marks.dart';
import 'l10n.dart';
import 'person_screen.dart';
import 'pictograms.dart';
import 'spotlight.dart';

/// The local setting that shows a long Note's text whole instead of in
/// pages (obf-1240, ADR 0008): 'true' while it does; nothing kept reads
/// it in pages, the default.
const readWholeNoteSetting = 'readWholeNote';

/// The page each Note was last read at, by its id, as the first line of
/// that page (obf-1240): kept in memory only, so a card scrolled away and
/// back shows it again, and the Note editor opens there ([readLineOf]).
final _readLines = <String, int>{};

/// The first line of the page [noteId] was last read at; null on its
/// first page or when it was not read in pages.
int? readLineOf(String noteId) => _readLines[noteId];

/// Whether this Device shows long Notes whole, per store, so every card
/// follows the switch at once.
final _wholeOf = Expando<ValueNotifier<bool>>();

ValueNotifier<bool> _wholeFor(Store store) => _wholeOf[store] ??= ValueNotifier(
  store.localSetting(readWholeNoteSetting) == 'true',
);

/// A Note's text read in pages of about [TextPages.lines] lines (obf-1240,
/// ADR 0074): [build] draws the part of [shown] from a start to an end,
/// and under it stand Back, "Page 2 of 5" and Next, then Whole Note,
/// which shows the whole text on every long Note of this Device until
/// "Read in pages". A text of one page shows as it is, with none of them.
/// The pages are those of [source], the text as stored, in [format]; a
/// place of [found] in [shown] turns to its page, its current one first.
class PagedText extends StatefulWidget {
  final String noteId;
  final String shown;
  final String source;
  final String format;
  final FoundMarks? found;
  final Widget Function(int? start, int? end) build;

  const PagedText({
    super.key,
    required this.noteId,
    required this.shown,
    required this.source,
    required this.format,
    required this.build,
    this.found,
  });

  @override
  State<PagedText> createState() => _PagedTextState();
}

class _PagedTextState extends State<PagedText> {
  List<TextPage> _pages = const [];
  String? _pagedSource;
  String? _pagedFormat;
  ValueNotifier<bool>? _whole;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = PersonScope.of(context)?.store;
    final whole = store == null ? null : _wholeFor(store);
    if (whole == _whole) return;
    _whole?.removeListener(_switched);
    _whole = whole?..addListener(_switched);
  }

  @override
  void didUpdateWidget(PagedText old) {
    super.didUpdateWidget(old);
    // A place found anew turns to its page.
    if (!_sameFound(old.found, widget.found)) _turnToFound();
  }

  @override
  void initState() {
    super.initState();
    _turnToFound();
  }

  @override
  void dispose() {
    _whole?.removeListener(_switched);
    super.dispose();
  }

  void _switched() => setState(() {});

  List<TextPage> get pages {
    if (_pagedSource != widget.source || _pagedFormat != widget.format) {
      _pagedSource = widget.source;
      _pagedFormat = widget.format;
      _pages = TextPages.of(
        widget.source,
        formatted: widget.format == TextFormats.markdown,
      );
    }
    return _pages;
  }

  static bool _sameFound(FoundMarks? a, FoundMarks? b) {
    if (a == null || b == null) return a == b;
    if (a.current != b.current || a.ranges.length != b.ranges.length) {
      return false;
    }
    for (var i = 0; i < a.ranges.length; i++) {
      if (a.ranges[i] != b.ranges[i]) return false;
    }
    return true;
  }

  void _turnToFound() {
    final found = widget.found;
    if (found == null || found.isEmpty) return;
    final at = found.ranges[found.current ?? 0].$1;
    final line = Markdown.lineAt(widget.shown, at);
    final page = pages[TextPages.at(pages, line)];
    _setLine(page.first);
  }

  int get _page => TextPages.at(pages, _readLines[widget.noteId] ?? 0);

  void _setLine(int line) {
    line == 0
        ? _readLines.remove(widget.noteId)
        : _readLines[widget.noteId] = line;
  }

  void _turn(int page) {
    setState(() => _setLine(pages[page].first));
    // Its first line in view again, where the page was read further down.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    });
  }

  void _setWhole(bool on) {
    final store = PersonScope.of(context)?.store;
    if (store == null) return;
    on
        ? store.setLocalSetting(readWholeNoteSetting, 'true')
        : store.removeLocalSetting(readWholeNoteSetting);
    _whole?.value = on;
  }

  @override
  Widget build(BuildContext context) {
    final pages = this.pages;
    if (pages.length < 2) return widget.build(null, null);
    final t = context.t;
    final id = widget.noteId;
    if (_whole?.value ?? false) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          widget.build(null, null),
          TextButton.icon(
            key: ValueKey('read-in-pages:$id'),
            onPressed: () => _setWhole(false),
            icon: besideWords(context, const Icon(Icons.auto_stories_outlined)),
            label: ActionWords(
              Icons.auto_stories_outlined,
              Text(t.readInPages),
            ),
          ),
        ],
      );
    }
    final page = _page;
    final (start, end) = TextPages.span(widget.shown, pages[page]);
    final turns = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        TextButton.icon(
          key: ValueKey('read-back:$id'),
          onPressed: page == 0 ? null : () => _turn(page - 1),
          icon: besideWords(context, const Icon(Icons.chevron_left)),
          label: ActionWords(Icons.chevron_left, Text(t.readPageBack)),
        ),
        Text(
          t.readPageOf(page + 1, pages.length),
          key: ValueKey('read-page:$id'),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        TextButton.icon(
          key: ValueKey('read-next:$id'),
          onPressed: page == pages.length - 1 ? null : () => _turn(page + 1),
          icon: besideWords(context, const Icon(Icons.chevron_right)),
          iconAlignment: IconAlignment.end,
          label: ActionWords(Icons.chevron_right, Text(t.readPageNext)),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        widget.build(start, end),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            // Its tip in an Area's or a Topic's list (obf-1240).
            Spotlight(id: 'area-pages', child: turns),
            TextButton.icon(
              key: ValueKey('read-whole:$id'),
              onPressed: () => _setWhole(true),
              icon: besideWords(
                context,
                const Icon(Icons.receipt_long_outlined),
              ),
              label: ActionWords(
                Icons.receipt_long_outlined,
                Text(t.readWholeNote),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
