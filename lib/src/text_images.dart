import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'l10n.dart';
import 'photo_platform.dart';
import 'photo_views.dart';

/// What every image line of a formatted text holds (ADR 0060): a text
/// without it places no photo, and is not read for one.
const _photoMark = '](${MarkdownImages.photoScheme}';

/// Whether [text] may hold an image (obf-1183), read without parsing it.
bool mayHoldImages(String text) => text.contains(_photoMark);

/// The photos of [photos] shown beside a text [text] in [format]: those
/// it does not place as images (obf-1183, ADR 0060), in their order. A
/// text that holds no image line is not parsed.
List<String> photosBesideText(String format, String text, List<String> photos) {
  if (photos.isEmpty || !mayHoldImages(text)) return photos;
  return MarkdownImages.beside(format, text, photos);
}

/// The photos a formatted [text] places as images, each once, in the
/// order they first come; none when it holds no image line.
List<String> placedPhotos(String text) =>
    mayHoldImages(text) ? MarkdownImages.photos(text) : const <String>[];

/// An image of a formatted text (obf-1183, ADR 0060), a block of its own:
/// the photo it places as wide as it is, never wider than the column and
/// never enlarged, its alt text under it. Only one of [photos], the
/// photos of the Note or Section whose text holds it, shows, never
/// another photo of the Device by its hash; one it lacks, or whose file
/// is not on this Device yet, shows as a placeholder with the alt text,
/// else "Photo not here yet". A tap or a long press runs [onTap] with
/// where the finger is.
class TextImage extends StatefulWidget {
  final MarkdownImage image;
  final List<String> photos;
  final TextStyle? style;
  final void Function(Offset at)? onTap;

  const TextImage({
    super.key,
    required this.image,
    required this.photos,
    this.style,
    this.onTap,
  });

  @override
  State<TextImage> createState() => _TextImageState();
}

class _TextImageState extends State<TextImage> {
  Uint8List? _bytes;
  String? _read;
  var _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(TextImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _load();
  }

  /// Reads the photo's bytes once for each photo it shows, never while
  /// building, and only for one of the Note's.
  void _load() {
    final image = widget.image;
    final hash = image.shows(widget.photos) ? image.photo : null;
    if (_loaded && hash == _read) return;
    _loaded = true;
    _read = hash;
    _bytes = hash == null ? null : PhotoScope.bytesOf(context, hash);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final weak = theme.colorScheme.onSurfaceVariant;
    final style =
        (widget.style ?? theme.textTheme.bodyLarge ?? const TextStyle())
            .copyWith(color: weak);
    final alt = widget.image.alt.trim();
    final bytes = _bytes;
    final hash = _read;
    final missing = _Missing(
      words: alt.isEmpty ? t.textImageMissing : alt,
      style: style,
    );
    final Widget shown;
    if (bytes == null || hash == null) {
      shown = missing;
    } else {
      final screen = MediaQuery.sizeOf(context);
      final ratio = MediaQuery.devicePixelRatioOf(context);
      shown = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            // A very tall photo stays within the screen's height.
            constraints: BoxConstraints(maxHeight: screen.height),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              // As large as its pixels, smaller where the column or the
              // screen is: decoded no larger than the screen shows.
              child: Image(
                image: BoundedPhoto(
                  hash,
                  bytes,
                  maxWidth: (screen.width * ratio).ceil(),
                  maxHeight: (screen.height * ratio).ceil(),
                ),
                fit: BoxFit.scaleDown,
                gaplessPlayback: true,
                semanticLabel: alt.isEmpty ? t.photo : alt,
                frameBuilder: (context, child, frame, sync) =>
                    frame == null && !sync
                    ? const SizedBox(height: NotePhoto.minHeight)
                    : child,
                errorBuilder: (_, _, _) => missing,
              ),
            ),
          ),
          if (alt.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                alt,
                style: theme.textTheme.bodySmall?.copyWith(color: weak),
              ),
            ),
        ],
      );
    }
    // A block of its own at the column's start, large enough to tap.
    final block = ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: NotePhoto.minHeight,
        minHeight: NotePhoto.minHeight,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: 1,
        child: shown,
      ),
    );
    final onTap = widget.onTap;
    if (onTap == null) return block;
    return Semantics(
      button: true,
      // A screen reader has no finger: the menu opens at the image.
      onTap: () {
        final box = context.findRenderObject() as RenderBox?;
        if (box == null || !box.hasSize) return;
        onTap(box.localToGlobal(box.size.center(Offset.zero)));
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTapUp: (details) => onTap(details.globalPosition),
        onLongPressStart: (details) => onTap(details.globalPosition),
        child: block,
      ),
    );
  }
}

/// What stands in place of a photo the Note lacks or whose file is not
/// here yet: a framed line with [words].
class _Missing extends StatelessWidget {
  final String words;
  final TextStyle style;

  const _Missing({required this.words, required this.style});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('text-image-missing'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined, color: style.color),
          const SizedBox(width: 8),
          Flexible(child: Text(words, style: style)),
        ],
      ),
    );
  }
}

/// What a tap on an image in the Note editor's text offers (obf-1183).
enum TextImageAction { open, up, down, remove }

/// A menu of [items] at [at] (global), where the finger is.
Future<V?> _menuAt<V>(
  BuildContext context,
  Offset at,
  List<PopupMenuEntry<V>> items,
) async {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  if (overlay == null) return null;
  return showMenu<V>(
    context: context,
    position: RelativeRect.fromRect(
      overlay.globalToLocal(at) & Size.zero,
      Offset.zero & overlay.size,
    ),
    items: items,
  );
}

PopupMenuItem<V> _item<V>(
  String key,
  V value,
  IconData icon,
  String label, {
  bool enabled = true,
}) => PopupMenuItem(
  key: ValueKey(key),
  value: value,
  enabled: enabled,
  child: Row(
    children: [
      Icon(icon),
      const SizedBox(width: 12),
      Flexible(child: Text(label)),
    ],
  ),
);

/// The menu of an image in the text at [at], the finger: Open while its
/// photo shows ([open]), Move up and Move down where it can go there,
/// and Remove from the text, which leaves the photo beside the text.
Future<TextImageAction?> showTextImageMenu(
  BuildContext context,
  Offset at, {
  required bool open,
  required bool up,
  required bool down,
}) {
  final t = context.t;
  return _menuAt(context, at, [
    _item(
      'text-image-open',
      TextImageAction.open,
      Icons.open_in_full,
      t.textImageOpen,
      enabled: open,
    ),
    _item(
      'text-image-up',
      TextImageAction.up,
      Icons.arrow_upward,
      t.textImageMoveUp,
      enabled: up,
    ),
    _item(
      'text-image-down',
      TextImageAction.down,
      Icons.arrow_downward,
      t.textImageMoveDown,
      enabled: down,
    ),
    _item(
      'text-image-remove',
      TextImageAction.remove,
      Icons.hide_image_outlined,
      t.textImageRemove,
    ),
  ]);
}

/// Where a photo to place in the text comes from when it is none of the
/// Note's yet.
enum NewTextImage { take, pick }

/// What the format bar's Image picked: one of the Note's photos, or a
/// photo to take or pick first.
typedef TextImagePick = ({String? photo, NewTextImage? source});

/// Asks at [at], the finger, what the format bar's Image places
/// (obf-1183): one of [beside], the Note's photos beside its text, each
/// by its thumbnail, or a photo to take with the camera ([take]) or to
/// pick from the Device's pictures ([pick]); null when nothing is picked
/// or there is nothing to offer.
Future<TextImagePick?> pickTextImage(
  BuildContext context,
  Offset at, {
  required List<String> beside,
  required bool take,
  required bool pick,
}) async {
  final t = context.t;
  final items = <PopupMenuEntry<TextImagePick>>[
    for (final (i, hash) in beside.indexed)
      PopupMenuItem(
        key: ValueKey('text-image-photo-$hash'),
        value: (photo: hash, source: null),
        child: Row(
          children: [
            NotePhoto(hash: hash, size: 40),
            const SizedBox(width: 12),
            Flexible(child: Text(t.textImagePhoto(i + 1))),
          ],
        ),
      ),
    if (take)
      _item(
        'text-image-take',
        (photo: null, source: NewTextImage.take),
        Icons.photo_camera_outlined,
        t.textImageTake,
      ),
    if (pick)
      _item(
        'text-image-pick',
        (photo: null, source: NewTextImage.pick),
        Icons.photo_library_outlined,
        t.textImagePick,
      ),
  ];
  if (items.isEmpty) return null;
  return _menuAt(context, at, items);
}
