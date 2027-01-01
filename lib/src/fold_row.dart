import 'package:material_ui/material_ui.dart';

/// How wide the + or − in front of a folding row is (obf-1371).
const foldWidth = 48.0;

/// A row of a folding tree (obf-1371): the [fold] that shows or hides
/// what is under it in front, outside the row and with a tap of its own,
/// or as much room where nothing folds, so the names stay lined up; then
/// the row, [indent] in from the left.
class FoldRow extends StatelessWidget {
  final Widget? fold;
  final Widget child;
  final double indent;

  const FoldRow({
    super.key,
    required this.fold,
    required this.child,
    this.indent = 0,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(left: indent),
    child: Row(
      children: [
        SizedBox(width: foldWidth, child: fold),
        Expanded(child: child),
      ],
    ),
  );
}

/// The + of a folded row and the − of an open one (obf-1371), without
/// words also with Pictograms on: they would be too small to read.
Widget foldButton({
  Key? key,
  required bool open,
  required String tooltip,
  required VoidCallback onPressed,
}) => IconButton(
  key: key,
  tooltip: tooltip,
  onPressed: onPressed,
  icon: Icon(
    open ? Icons.indeterminate_check_box_outlined : Icons.add_box_outlined,
  ),
);
