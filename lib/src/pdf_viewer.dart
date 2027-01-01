import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'announcements.dart';
import 'attachment_views.dart';
import 'failure_dialog.dart';
import 'file_platform.dart';
import 'l10n.dart';
import 'page_bar.dart';
import 'page_turn.dart';

/// How many pixels wide the [page], of that size in points, is drawn to
/// fill a [screen] of that logical size at [ratio] device pixels per
/// logical one, zoomed [scale] times (#286): as wide as it shows, at most
/// [maxRenderSide] pixels a side and [maxRenderPixels] in all.
int pdfRenderWidth(Size page, Size screen, double ratio, double scale) {
  final aspect = page.width / page.height;
  final shown = math.min(screen.width, screen.height * aspect);
  final width = shown * ratio * scale;
  final height = width / aspect;
  final shrink = [
    1.0,
    maxRenderSide / math.max(width, height),
    math.sqrt(maxRenderPixels / (width * height)),
  ].reduce(math.min);
  return math.max(1, (width * shrink).floor());
}

/// A page drawn: the [width] it was asked for, and its picture.
typedef _Drawn = ({int width, Uint8List png});

/// How far a page zooms at most.
const pdfMaxScale = 6.0;

/// How far a double-tap zooms the page shown (obf-1406).
const pdfDoubleTapScale = 2.5;

/// An attached PDF over the whole screen (#286), as a photo shows: its
/// pages swiped sideways, each zoomed and panned with two fingers, the
/// page shown and their count at the top. A double-tap zooms to the
/// spot tapped, the next one back to the whole page (obf-1406). The system's own renderer
/// ([FilePlatform.pdfRender]) draws only the page shown and the one on
/// either side, as large as they show, the page shown anew when it is
/// zoomed. The ⋮ opens it in another app. The copy at [path] goes
/// when the viewer closes, unless another app was handed it.
class PdfViewerScreen extends StatefulWidget {
  final Attachment file;
  final String path;
  final List<Size> pages;

  const PdfViewerScreen({
    super.key,
    required this.file,
    required this.path,
    required this.pages,
  });

  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  /// How many viewers show the copy at each path: a file opened again
  /// before its viewer is gone is written to the same path, and only the
  /// last viewer closed takes it away.
  static final _viewers = <String, int>{};

  final _pager = PageController();
  final _zoom = TransformationController();
  final _turn = PageTurn();

  /// The pages drawn, by their index, never more than three.
  final _drawn = <int, _Drawn>{};

  /// The pages the renderer could not draw, not asked for again.
  final _failed = <int>{};

  /// For a page drawn whose sharper drawing failed, as one too large for
  /// the memory left: the width that failed, not asked for again.
  final _ceiling = <int, int>{};

  FilePlatform _files = const NoFiles();
  Size _screen = Size.zero;
  double _ratio = 1;
  int _page = 0;

  /// How far the page shown is zoomed, as its last gesture left it.
  double _scale = 1;
  bool _drawing = false;

  /// Whether another app was handed the copy, which then stays.
  bool _handed = false;

  /// The fingers on the pages now, each where it is on the pages' view.
  /// Two of them are a pinch, followed here and not left to the gesture
  /// arena (obf-1406): there the swipe takes the first finger's move
  /// before the second one makes it a pinch, and the page never zoomed.
  final _fingers = <int, Offset>{};

  /// The pinch under way: the zoom it began at, how far apart and where
  /// between them its fingers were then.
  ({Matrix4 from, double apart, Offset middle})? _pinch;

  /// The size of the pages' view.
  Size _view = Size.zero;

  /// Where the double-tap under way went down, on the page's view.
  Offset _tapped = Offset.zero;

  bool get _zoomed => _scale > 1;

  bool get _pinching => _fingers.length > 1;

  ({double apart, Offset middle}) get _span {
    final [a, b, ...] = _fingers.values.toList();
    return (apart: (a - b).distance, middle: (a + b) / 2);
  }

  void _fingerDown(PointerDownEvent event) {
    final before = _pinching;
    _fingers[event.pointer] = event.localPosition;
    if (_fingers.length == 2) {
      final span = _span;
      _pinch = (
        from: _zoom.value.clone(),
        apart: math.max(span.apart, 1),
        middle: span.middle,
      );
    }
    if (before != _pinching) setState(() {});
  }

  void _fingerMoved(PointerMoveEvent event) {
    if (!_fingers.containsKey(event.pointer)) return;
    _fingers[event.pointer] = event.localPosition;
    final pinch = _pinch;
    if (pinch == null || _fingers.length != 2) return;
    final span = _span;
    final was = pinch.from.getMaxScaleOnAxis();
    final by = (was * span.apart / pinch.apart).clamp(1.0, pdfMaxScale);
    // The spot of the page between the fingers stays between them, and
    // the page never leaves its view.
    final spot = (pinch.middle - _shift(pinch.from)) / was;
    final shift = span.middle - spot * by;
    _zoom.value = Matrix4.diagonal3Values(by, by, 1)
      ..setTranslationRaw(
        shift.dx.clamp(-_view.width * (by - 1), 0.0),
        shift.dy.clamp(-_view.height * (by - 1), 0.0),
        0,
      );
  }

  void _fingerUp(PointerEvent event) {
    if (_fingers.remove(event.pointer) == null) return;
    if (_pinch == null || _pinching) return;
    _pinch = null;
    _zoomSettled();
  }

  static Offset _shift(Matrix4 zoom) {
    final moved = zoom.getTranslation();
    return Offset(moved.x, moved.y);
  }

  /// Zooms the page shown to the spot tapped twice, or back to the whole
  /// page when it is zoomed.
  void _doubleTapped() {
    setState(() {
      if (_zoomed) {
        _scale = 1;
        _zoom.value = Matrix4.identity();
      } else {
        const by = pdfDoubleTapScale;
        _scale = by;
        _zoom.value = Matrix4.diagonal3Values(
          by,
          by,
          1,
        )..setTranslationRaw(-_tapped.dx * (by - 1), -_tapped.dy * (by - 1), 0);
      }
    });
    unawaited(_draw());
  }

  @override
  void initState() {
    super.initState();
    _viewers.update(widget.path, (n) => n + 1, ifAbsent: () => 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _files = FileScope.of(context);
    _screen = MediaQuery.sizeOf(context);
    _ratio = MediaQuery.devicePixelRatioOf(context);
    unawaited(_draw());
  }

  @override
  void dispose() {
    _turn.dispose();
    _pager.dispose();
    _zoom.dispose();
    for (final drawn in _drawn.values) {
      unawaited(MemoryImage(drawn.png).evict());
    }
    final left = (_viewers[widget.path] ?? 1) - 1;
    if (left > 0) {
      _viewers[widget.path] = left;
    } else {
      _viewers.remove(widget.path);
    }
    if (!_handed && left <= 0) {
      try {
        File(widget.path).deleteSync();
      } on FileSystemException {
        // Gone already.
      }
    }
    super.dispose();
  }

  /// The width the page [index] is wanted at now.
  int _wanted(int index) => pdfRenderWidth(
    widget.pages[index],
    _screen,
    _ratio,
    index == _page ? _scale : 1,
  );

  /// The next page to draw: the one shown first, then the next and the
  /// one before; one drawn smaller than wanted is drawn anew.
  int? _next() {
    for (final index in [_page, _page + 1, _page - 1]) {
      if (index < 0 || index >= widget.pages.length) continue;
      if (_failed.contains(index)) continue;
      final drawn = _drawn[index];
      if (drawn == null) return index;
      final wanted = _wanted(index);
      if (wanted >= (_ceiling[index] ?? wanted + 1)) continue;
      if (drawn.width * 1.25 < wanted) return index;
    }
    return null;
  }

  /// Whether the page [index] drawn [width] wide is still wanted once it
  /// comes: not when the pages turned away from it, or it was drawn for
  /// a zoom left since.
  bool _stillWanted(int index, int width) =>
      (index - _page).abs() <= 1 && width <= _wanted(index) * 1.25;

  /// Draws the pages wanted, one at a time, so at most one page is
  /// being drawn in memory.
  Future<void> _draw() async {
    if (_drawing) return;
    _drawing = true;
    try {
      while (mounted) {
        final index = _next();
        if (index == null) return;
        final width = _wanted(index);
        final png = await _files.pdfRender(widget.path, index, width);
        if (!mounted) return;
        if (png == null) {
          setState(() {
            if (_drawn.containsKey(index)) {
              _ceiling[index] = width;
            } else {
              _failed.add(index);
            }
          });
        } else if (_stillWanted(index, width)) {
          setState(() {
            _forget(index);
            _drawn[index] = (width: width, png: png);
          });
        }
      }
    } finally {
      _drawing = false;
    }
  }

  /// Lets go of the page [index] drawn, and of its decoded picture.
  void _forget(int index) {
    final drawn = _drawn.remove(index);
    if (drawn != null) unawaited(MemoryImage(drawn.png).evict());
  }

  void _turned(int page) {
    setState(() {
      _page = page;
      _scale = 1;
      _zoom.value = Matrix4.identity();
      // Pages out of reach go, and a neighbour drawn zoomed goes back to
      // the size it shows at.
      for (final MapEntry(key: index, value: drawn)
          in _drawn.entries.toList()) {
        if ((index - page).abs() > 1 ||
            (index != page && drawn.width > _wanted(index) * 1.25)) {
          _forget(index);
        }
      }
    });
    unawaited(_draw());
  }

  void _zoomEnded(ScaleEndDetails _) {
    if (_pinch == null) _zoomSettled();
  }

  /// Takes the zoom as the gesture left it and draws the page for it.
  void _zoomSettled() {
    setState(() {
      _scale = _zoom.value.getMaxScaleOnAxis();
      // Barely zoomed is back at its size, so the page turns again.
      if (_scale < 1.1) {
        _scale = 1;
        _zoom.value = Matrix4.identity();
      }
    });
    unawaited(_draw());
  }

  Future<void> _openElsewhere() async {
    final t = context.t;
    final announcements = AnnouncementsScope.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    _handed = true;
    if (await _files.open(widget.path, widget.file.mediaType)) return;
    announceFailureWith(
      announcements,
      navigator,
      t.fileNotOpened,
      title: t.fileNotOpenedTitle,
      cause: t.fileNoAppCause,
      fix: t.fileNoAppFix,
      details: 'file ${widget.file.hash}: no app took ${widget.file.mediaType}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final count = widget.pages.length;
    return Scaffold(
      appBar: pageBar(
        context,
        title: aloneFileTitle(context, widget.file),
        actions: [
          ..._turn.button(context),
          PopupMenuButton<bool>(
            key: const ValueKey('pdf-menu'),
            tooltip: t.more,
            icon: const Icon(Icons.more_vert),
            onSelected: (_) => unawaited(_openElsewhere()),
            itemBuilder: (_) => [
              PopupMenuItem<bool>(
                key: const ValueKey('pdf-open'),
                value: true,
                child: Row(
                  children: [
                    const Icon(Icons.open_in_new),
                    const SizedBox(width: 12),
                    Flexible(child: Text(t.openInOtherApp)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (count > 1)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  t.pdfPageOf(_page + 1, count),
                  key: const ValueKey('pdf-page-of'),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  _view = box.biggest;
                  return Listener(
                    onPointerDown: _fingerDown,
                    onPointerMove: _fingerMoved,
                    onPointerUp: _fingerUp,
                    onPointerCancel: _fingerUp,
                    child: PageView.builder(
                      controller: _pager,
                      // A zoomed page pans; it turns again at its size.
                      // Two fingers are a pinch, never a turn.
                      physics: _zoomed || _pinching
                          ? const NeverScrollableScrollPhysics()
                          : null,
                      itemCount: count,
                      onPageChanged: _turned,
                      itemBuilder: _pageAt,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pageAt(BuildContext context, int index) {
    final size = widget.pages[index];
    final drawn = _drawn[index];
    final shown = index == _page;
    return GestureDetector(
      onDoubleTapDown: shown ? (down) => _tapped = down.localPosition : null,
      onDoubleTap: shown ? _doubleTapped : null,
      child: _zoomable(context, index, size, drawn, shown),
    );
  }

  Widget _zoomable(
    BuildContext context,
    int index,
    Size size,
    _Drawn? drawn,
    bool shown,
  ) {
    return InteractiveViewer(
      key: ValueKey('pdf-zoom-$index'),
      transformationController: shown ? _zoom : null,
      panEnabled: shown && _zoomed && !_pinching,
      // The pinch is followed by the pages' view itself.
      scaleEnabled: false,
      maxScale: pdfMaxScale,
      onInteractionEnd: shown ? _zoomEnded : null,
      child: Center(
        child: Semantics(
          image: true,
          label: context.t.pdfPageOf(index + 1, widget.pages.length),
          child: AspectRatio(
            aspectRatio: size.width / size.height,
            child: ColoredBox(
              color: Colors.white,
              child: drawn != null
                  ? Image.memory(
                      drawn.png,
                      key: ValueKey('pdf-page-$index'),
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    )
                  : _failed.contains(index)
                  ? const Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: Colors.black54,
                      ),
                    )
                  : const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}
