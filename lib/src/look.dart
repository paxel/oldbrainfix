import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'l10n.dart';
import 'pictograms.dart';
import 'tap_mark.dart';

/// The colours of one brightness (UI laws, "Look"): a light teal ground
/// or an anthracite one, question marks a touch darker or brighter than
/// it, and cards that clearly stand out from both.
class LookTones {
  final Color background;
  final Color mark;
  final Color card;

  /// The emboss: a shade below and right, a highlight above and left.
  final Color shade;
  final Color highlight;

  /// The teal accent.
  final Color accent;

  const LookTones({
    required this.background,
    required this.mark,
    required this.card,
    required this.shade,
    required this.highlight,
    required this.accent,
  });

  static const light = LookTones(
    background: Color(0xFFCDE8E4),
    mark: Color(0xFFBCDDD8),
    card: Color(0xFFF8FCFB),
    shade: Color(0x663E7A73),
    highlight: Color(0xCCFFFFFF),
    accent: Color(0xFF00796B),
  );

  static const dark = LookTones(
    background: Color(0xFF26292C),
    mark: Color(0xFF31363A),
    card: Color(0xFF3E454A),
    shade: Color(0x99000000),
    highlight: Color(0x1FFFFFFF),
    accent: Color(0xFF4DB6AC),
  );

  static LookTones of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
}

/// The outlined button's tonal fill in the light look (obf-1106), set off
/// from the light ground as the desktop's secondary buttons are: Material's
/// `secondaryContainer` there is the ground's own tone. The dark look keeps
/// `secondaryContainer`.
const lightButtonFill = Color(0xFFB2DFDB);

/// How much "Fat fingers" grows text, icons and tap targets (#224).
const fatFingersScale = 1.3;

/// How much this Device grows text, icons and tap targets (#224): 1, or
/// [fatFingersScale] with "Fat fingers" on. The theme carries it, so
/// the measures of the Agenda's rows follow it with the icons.
class LookScale extends ThemeExtension<LookScale> {
  final double factor;

  const LookScale(this.factor);

  /// The factor of the theme around [context]; 1 without one.
  static double of(BuildContext context) =>
      Theme.of(context).extension<LookScale>()?.factor ?? 1;

  @override
  LookScale copyWith({double? factor}) => LookScale(factor ?? this.factor);

  @override
  LookScale lerp(LookScale? other, double t) =>
      other == null ? this : LookScale(factor + (other.factor - factor) * t);
}

/// The text scaler of [base], the system's font size, times [factor]
/// (#224): "Fat fingers" grows the text on top of what the system set.
class TimesTextScaler extends TextScaler {
  final TextScaler base;
  final double factor;

  const TimesTextScaler(this.base, this.factor);

  @override
  double scale(double fontSize) => base.scale(fontSize) * factor;

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is TimesTextScaler && other.base == base && other.factor == factor;

  @override
  int get hashCode => Object.hash(base, factor);
}

/// Grows the text of everything under it by [fatFingersScale] while [on]
/// (#224), on top of the system's font size.
class FatFingersText extends StatelessWidget {
  final bool on;
  final Widget child;

  const FatFingersText({super.key, required this.on, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!on) return child;
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        textScaler: TimesTextScaler(media.textScaler, fatFingersScale),
      ),
      child: child,
    );
  }
}

/// How large this Device shows its text (#326, obf-1019): the factor of
/// its [TextSize], 1 for normal. The theme carries it, so a change shows
/// at once; [ContentText] applies it.
class TextSizeScale extends ThemeExtension<TextSizeScale> {
  final double factor;

  const TextSizeScale(this.factor);

  /// The factor of the theme around [context]; 1 without one.
  static double of(BuildContext context) =>
      Theme.of(context).extension<TextSizeScale>()?.factor ?? 1;

  @override
  TextSizeScale copyWith({double? factor}) =>
      TextSizeScale(factor ?? this.factor);

  @override
  TextSizeScale lerp(TextSizeScale? other, double t) => other == null
      ? this
      : TextSizeScale(factor + (other.factor - factor) * t);
}

/// Grows the text under it by the Device's [TextSizeScale] (#326,
/// obf-1019), on top of the system's font size and "Fat fingers": the
/// text of Notes, Lines, Sections, the Agenda's rows and Ask's answers,
/// not the buttons and labels around them. Icons keep their size, as
/// they do not follow the text scaler. Once only: a [ContentText] inside
/// another leaves the text as it is.
class ContentText extends StatelessWidget {
  final Widget child;

  const ContentText({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final factor = TextSizeScale.of(context);
    if (factor == 1 ||
        context.dependOnInheritedWidgetOfExactType<_InContentText>() != null) {
      return child;
    }
    final media = MediaQuery.of(context);
    return _InContentText(
      child: MediaQuery(
        data: media.copyWith(
          textScaler: TimesTextScaler(media.textScaler, factor),
        ),
        child: child,
      ),
    );
  }
}

/// Marks what a [ContentText] already grew.
class _InContentText extends InheritedWidget {
  const _InContentText({required super.child});

  @override
  bool updateShouldNotify(_InContentText oldWidget) => false;
}

/// [child] grown by the [LookScale] of the theme, in its room and on the
/// screen alike, for a control whose size the density does not reach:
/// the switch (#224).
class LookGrown extends SingleChildRenderObjectWidget {
  const LookGrown({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderGrown(LookScale.of(context));

  @override
  void updateRenderObject(BuildContext context, RenderGrown renderObject) =>
      renderObject.factor = LookScale.of(context);
}

class RenderGrown extends RenderProxyBox {
  double _factor;

  RenderGrown(this._factor);

  set factor(double factor) {
    if (factor == _factor) return;
    _factor = factor;
    markNeedsLayout();
  }

  Matrix4 get _transform => Matrix4.diagonal3Values(_factor, _factor, 1);

  BoxConstraints _shrunk(BoxConstraints constraints) => BoxConstraints(
    minWidth: constraints.minWidth / _factor,
    maxWidth: constraints.maxWidth / _factor,
    minHeight: constraints.minHeight / _factor,
    maxHeight: constraints.maxHeight / _factor,
  );

  // Without a child it is what a RenderProxyBox without one is: as
  // small as allowed, with nothing to paint or hit.

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = computeSizeForNoChild(constraints);
      return;
    }
    child.layout(_shrunk(constraints), parentUsesSize: true);
    size = constraints.constrain(child.size * _factor);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => switch (child) {
    final child? => constraints.constrain(
      child.getDryLayout(_shrunk(constraints)) * _factor,
    ),
    null => computeSizeForNoChild(constraints),
  };

  @override
  double computeMinIntrinsicWidth(double height) =>
      (child?.getMinIntrinsicWidth(height / _factor) ?? 0) * _factor;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      (child?.getMaxIntrinsicWidth(height / _factor) ?? 0) * _factor;

  @override
  double computeMinIntrinsicHeight(double width) =>
      (child?.getMinIntrinsicHeight(width / _factor) ?? 0) * _factor;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      (child?.getMaxIntrinsicHeight(width / _factor) ?? 0) * _factor;

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    if (_factor == 1) return context.paintChild(child, offset);
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      (context, offset) => context.paintChild(child, offset),
      oldLayer: layer as TransformLayer?,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, position) => child.hitTest(result, position: position),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(_transform);
}

/// The app's theme for [brightness]. Pages are transparent: the
/// question-mark background under them is the ground. With [fatFingers]
/// (#224) icons and tap targets are [fatFingersScale] times their size:
/// the icons through the icon themes, the targets through the density,
/// whose largest step adds 4 dp a side to a 48 dp target.
///
/// [textSize] (#326, obf-1019) rides along as its [TextSizeScale], for
/// [ContentText].
ThemeData lookTheme(
  Brightness brightness, {
  bool fatFingers = false,
  bool pictograms = false,
  TextSize textSize = TextSize.normal,
  TapMarkSplashFactory? tapMarks,
}) {
  final tones = LookTones.of(brightness);
  final scheme = ColorScheme.fromSeed(
    seedColor: tones.accent,
    brightness: brightness,
  ).copyWith(primary: tones.accent, surface: tones.card);
  final scale = fatFingers ? fatFingersScale : 1.0;
  // Material's own sizes, grown: 24 for an icon, 18 for a button's.
  final icon = 24 * scale;
  final buttonIcon = WidgetStatePropertyAll(18 * scale);
  final density = kMinInteractiveDimension * (scale - 1) / 4;
  final grown = VisualDensity(horizontal: density, vertical: density);
  // Every button's ink marks its taps with [tapMarks] (obf-1143), and so
  // does every other ink, of menu entries, chips, cards and rows, set as
  // the theme's (obf-1204); the "+" takes it through [TapMarked].
  ButtonStyle? marked(ButtonStyle? style) => tapMarks == null
      ? style
      : (style ?? const ButtonStyle()).copyWith(splashFactory: tapMarks);
  // With Pictograms on (obf-1422) every bar is high enough for the words
  // under its symbols.
  final barHeight = pictograms
      ? pictogramBarHeight * scale
      : fatFingers
      ? kToolbarHeight * scale
      : null;
  // A pill's round ends would cut into a button two lines high.
  final pictogramShape = pictograms
      ? WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        )
      : null;
  final iconButton = marked(
    fatFingers || pictograms
        ? ButtonStyle(
            padding: pictograms
                ? const WidgetStatePropertyAll(EdgeInsets.all(4))
                : null,
            iconSize: WidgetStatePropertyAll(icon),
            shape: pictogramShape,
            minimumSize: WidgetStatePropertyAll(
              Size.square(kMinInteractiveDimension * scale),
            ),
          )
        : null,
  );
  final pictogramPadding = pictograms
      ? const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        )
      : null;
  final textButton = marked(
    fatFingers || pictograms
        ? ButtonStyle(
            iconSize: fatFingers ? buttonIcon : null,
            padding: pictogramPadding,
            shape: pictogramShape,
          )
        : null,
  );
  final filledButton = marked(
    fatFingers || pictograms
        ? ButtonStyle(
            iconSize: fatFingers ? buttonIcon : null,
            padding: pictogramPadding,
            shape: pictogramShape,
          )
        : null,
  );
  final elevatedButton = marked(
    fatFingers || pictograms
        ? ButtonStyle(
            iconSize: fatFingers ? buttonIcon : null,
            padding: pictogramPadding,
            shape: pictogramShape,
          )
        : null,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    extensions: [
      LookScale(scale),
      TextSizeScale(textSize.factor),
      Pictograms(pictograms),
      if (tapMarks != null) TapMarkTheme(tapMarks),
    ],
    splashFactory: tapMarks,
    visualDensity: fatFingers ? grown : null,
    iconTheme: fatFingers ? IconThemeData(size: icon) : null,
    // Material 3's icon buttons take no density: their target is set
    // as their least size, 48 grown.
    iconButtonTheme: iconButton == null
        ? null
        : IconButtonThemeData(style: iconButton),
    segmentedButtonTheme: pictograms
        ? SegmentedButtonThemeData(style: ButtonStyle(shape: pictogramShape))
        : null,
    textButtonTheme: textButton == null
        ? null
        : TextButtonThemeData(style: textButton),
    filledButtonTheme: filledButton == null
        ? null
        : FilledButtonThemeData(style: filledButton),
    // The outlined button, a standing action that is not the main one
    // (UI laws, "Design system", obf-1081): a tonal fill with its 1 px
    // outline, so it reads as a button on the question marks too.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style:
          OutlinedButton.styleFrom(
            backgroundColor: brightness == Brightness.light
                ? lightButtonFill
                : scheme.secondaryContainer,
            foregroundColor: scheme.onSecondaryContainer,
            disabledBackgroundColor: scheme.onSurface.withValues(alpha: 0.12),
          ).copyWith(
            iconSize: fatFingers ? buttonIcon : null,
            padding: pictogramPadding,
            shape: pictogramShape,
            splashFactory: tapMarks,
          ),
    ),
    elevatedButtonTheme: elevatedButton == null
        ? null
        : ElevatedButtonThemeData(style: elevatedButton),
    // The bar is plain ground: titles stay readable over scrolled cards.
    appBarTheme: AppBarTheme(
      backgroundColor: tones.background,
      scrolledUnderElevation: 0,
      toolbarHeight: barHeight,
      leadingWidth: pictograms
          ? (barPictogramWidth + 16) * scale
          : fatFingers
          ? kToolbarHeight * scale
          : null,
      // Material's colours of the bar's icons, with their size.
      iconTheme: fatFingers
          ? IconThemeData(color: scheme.onSurface, size: icon)
          : null,
      actionsIconTheme: fatFingers
          ? IconThemeData(color: scheme.onSurfaceVariant, size: icon)
          : null,
    ),
    // The "+" is a control over the question marks: the full accent,
    // not a pale container that melts into the light teal ground.
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      iconSize: fatFingers ? icon : null,
      sizeConstraints: pictograms
          ? BoxConstraints.tight(Size.square(88 * scale))
          : null,
      extendedSizeConstraints: pictograms
          ? BoxConstraints(minHeight: 72 * scale)
          : null,
    ),
    actionIconTheme: pictograms
        ? ActionIconThemeData(
            backButtonIconBuilder: (context) => ActionIcon(
              const Icon(Icons.arrow_back),
              MaterialLocalizations.of(context).backButtonTooltip,
            ),
            closeButtonIconBuilder: (context) => ActionIcon(
              const Icon(Icons.close),
              MaterialLocalizations.of(context).closeButtonTooltip,
            ),
          )
        : null,
    // Its higher buttons need a low window's whole height, as with the
    // keyboard open sideways. The page behind a dialog is dimmed as
    // before material_ui 1.12, which lightened its default.
    dialogTheme: pictograms
        ? const DialogThemeData(
            barrierColor: Colors.black54,
            insetPadding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            actionsPadding: EdgeInsets.fromLTRB(24, 0, 24, 8),
          )
        : const DialogThemeData(barrierColor: Colors.black54),
    // Chips are full pills, round ends at half their height, 32 high
    // inside their outline (UI laws, "Design system", obf-1081):
    // Material's 8 above and below its 20 high words made them 36. The
    // 1 px outline is in the outline colour in every state, picked too,
    // so it shows on the cards in dark as well (obf-1115).
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: scheme.outline),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    ),
    // Text fields sit on the question marks too and must stand out.
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: tones.card,
    ),
  );
}

/// The heading of a card or a section, 16 medium, the one style every
/// such heading takes (UI laws, "Spacing and type", obf-1124).
TextStyle? sectionHeading(BuildContext context) =>
    Theme.of(context).textTheme.titleMedium;

/// The Device's theme choice as Flutter's theme mode.
ThemeMode themeModeOf(ThemeChoice choice) => switch (choice) {
  ThemeChoice.system => ThemeMode.system,
  ThemeChoice.light => ThemeMode.light,
  ThemeChoice.dark => ThemeMode.dark,
};

/// A softly embossed panel, visibly above the background (UI laws,
/// "Cards").
class Embossed extends StatelessWidget {
  final Widget child;

  /// Raised further above the background, for important cards.
  final bool strong;

  const Embossed({super.key, required this.child, this.strong = false});

  @override
  Widget build(BuildContext context) {
    final tones = LookTones.of(Theme.of(context).brightness);
    final lift = strong ? 2.0 : 1.0;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tones.card,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: tones.shade,
            offset: Offset(4 * lift, 4 * lift),
            blurRadius: 10 * lift,
          ),
          BoxShadow(
            color: tones.highlight,
            offset: Offset(-3 * lift, -3 * lift),
            blurRadius: 8 * lift,
          ),
        ],
      ),
      child: child,
    );
  }
}

/// The button of an action that deletes or removes, in a dialog's action
/// row or a page's group (Delete, Remove, Move to trash): filled on the
/// error colour, with its words in the colour on it (UI laws, "Design
/// system", obf-1081), its [icon] before them where one is given.
class DestructiveButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final Widget? icon;

  const DestructiveButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = FilledButton.styleFrom(
      backgroundColor: scheme.error,
      foregroundColor: scheme.onError,
    );
    final icon = this.icon;
    return icon == null
        ? FilledButton(style: style, onPressed: onPressed, child: child)
        : FilledButton.icon(
            style: style,
            onPressed: onPressed,
            icon: icon,
            label: child,
          );
  }
}

/// The tear line between the parts of a Note (#307): its text and each
/// of its Sections read on as one text, parted only by a row of short
/// dashes like the perforation of a roll of paper.
class TearLine extends StatelessWidget {
  const TearLine({super.key});

  /// How long a dash is and the gap after it, in logical pixels.
  static const dash = 4.0;
  static const gap = 4.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 24,
    width: double.infinity,
    child: CustomPaint(
      painter: _TearPainter(Theme.of(context).colorScheme.outline),
    ),
  );
}

class _TearPainter extends CustomPainter {
  final Color colour;

  const _TearPainter(this.colour);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = colour
      ..strokeWidth = 1;
    final y = size.height / 2;
    for (var x = 0.0; x < size.width; x += TearLine.dash + TearLine.gap) {
      final end = (x + TearLine.dash).clamp(0.0, size.width);
      canvas.drawLine(Offset(x, y), Offset(end, y), paint);
    }
  }

  @override
  bool shouldRepaint(_TearPainter old) => old.colour != colour;
}

/// A row of text with its control (a switch, button or dropdown) on its
/// own line below the text, start-aligned with it, never beside it (UI
/// laws, "Dialogs and pages").
class ControlBelow extends StatelessWidget {
  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final Widget control;
  final EdgeInsetsGeometry padding;

  /// A tap on the text, for a row whose text opens something. It is a
  /// convenience for the finger: the control stays the one target for
  /// assistive technology.
  final VoidCallback? onTap;

  const ControlBelow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    required this.control,
    this.padding = const EdgeInsetsDirectional.fromSTEB(16, 8, 24, 8),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget text = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DefaultTextStyle.merge(
          style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurface),
          child: title,
        ),
        if (subtitle case final subtitle?)
          DefaultTextStyle.merge(
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
            child: subtitle,
          ),
      ],
    );
    if (onTap case final onTap?) {
      text = InkWell(onTap: onTap, excludeFromSemantics: true, child: text);
    }
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (leading case final leading?) ...[
            IconTheme.merge(
              data: IconThemeData(color: scheme.onSurfaceVariant),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 24),
                child: leading,
              ),
            ),
            const SizedBox(width: 16),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [text, const SizedBox(height: 4), control],
            ),
          ),
        ],
      ),
    );
  }
}

/// A checkbox as a [ControlBelow]'s control: pulled to the start by the
/// tap room around its box, so the box's edge lines up with the text
/// above it and not 15 in from it (UI laws, "Design system": rows align
/// on one grid, obf-1134). Its tap room stays as large.
class StartCheckbox extends StatelessWidget {
  /// The checkbox's own key, for finding and tapping it.
  final Key? boxKey;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const StartCheckbox({
    super.key,
    this.boxKey,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final boxTheme = theme.checkboxTheme;
    // The checkbox's own size, as Material lays it out.
    final room =
        switch (boxTheme.materialTapTargetSize ?? theme.materialTapTargetSize) {
          MaterialTapTargetSize.padded => kMinInteractiveDimension,
          MaterialTapTargetSize.shrinkWrap => kMinInteractiveDimension - 8,
        } +
        (boxTheme.visualDensity ?? theme.visualDensity).baseSizeAdjustment.dx;
    final inset = (room - Checkbox.width) / 2;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final changed = onChanged;
    return Transform.translate(
      offset: Offset(rtl ? inset : -inset, 0),
      child: Checkbox(
        key: boxKey,
        value: value,
        onChanged: markedChange(
          context,
          changed == null ? null : (on) => changed(on ?? false),
        ),
      ),
    );
  }
}

/// A [ControlBelow] with a switch: its text is the switch's semantic
/// label, as in a [SwitchListTile]. Only the switch toggles; the row
/// around it does not (UI laws, "Gestures").
class SwitchBelow extends StatelessWidget {
  /// The switch's own key, for finding and tapping it.
  final Key? switchKey;
  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final EdgeInsetsGeometry padding;

  /// See [ControlBelow.onTap].
  final VoidCallback? onTap;

  const SwitchBelow({
    super.key,
    this.switchKey,
    this.leading,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.padding = const EdgeInsetsDirectional.fromSTEB(16, 8, 24, 8),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: ControlBelow(
      leading: leading,
      title: title,
      subtitle: subtitle,
      padding: padding,
      onTap: onTap,
      control: LookGrown(
        child: Switch(
          key: switchKey,
          value: value,
          onChanged: markedChange(context, onChanged),
        ),
      ),
    ),
  );
}

/// One option of a [RadioColumn] or of [ChoiceChips].
class RadioOption<T> {
  final T value;
  final Widget title;
  final Widget? subtitle;

  /// An icon at the line's end.
  final Widget? secondary;

  /// The option's own key, for finding and tapping it.
  final Key? key;

  const RadioOption({
    required this.value,
    required this.title,
    this.subtitle,
    this.secondary,
    this.key,
  });
}

/// A long or wordy single choice: a column of radio buttons, one option
/// per line (UI laws, "Dialogs and pages"); a short one is [ChoiceChips].
/// Without [onChanged] the options show but do not change.
class RadioColumn<T> extends StatelessWidget {
  final T value;
  final List<RadioOption<T>> options;
  final ValueChanged<T>? onChanged;

  const RadioColumn({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return RadioGroup<T>(
      groupValue: value,
      onChanged: (picked) {
        // A tap on the chosen option changes nothing.
        if (onChanged == null || picked == null || picked == value) return;
        TapMarks.markTap(context);
        onChanged(picked);
      },
      // Its own transparent Material, so the ink shows on an [Embossed]
      // panel too.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final option in options)
              RadioListTile<T>(
                key: option.key,
                contentPadding: EdgeInsets.zero,
                enabled: onChanged != null,
                value: option.value,
                title: option.title,
                subtitle: option.subtitle,
                secondary: option.secondary,
              ),
          ],
        ),
      ),
    );
  }
}

/// A short single choice (#226): a wrapping row of choice chips, the one
/// [value] selected, as the Routine editor's weekday chips look (UI laws,
/// "Dialogs and pages"). An option's [RadioOption.secondary] is its chip's
/// icon; one with a subtitle belongs in a [RadioColumn]. A screen reader
/// hears a radio group of buttons, the chosen one selected. Without
/// [onChanged] the chips show but do not change.
class ChoiceChips<T> extends StatelessWidget {
  final T value;
  final List<RadioOption<T>> options;
  final ValueChanged<T>? onChanged;

  const ChoiceChips({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    assert(
      options.every((o) => o.subtitle == null),
      'a choice with details is a RadioColumn',
    );
    final onChanged = this.onChanged;
    return Semantics(
      container: true,
      role: SemanticsRole.radioGroup,
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final option in options)
            MergeSemantics(
              child: Semantics(
                inMutuallyExclusiveGroup: true,
                child: ChoiceChip(
                  key: option.key,
                  avatar: option.secondary,
                  // A check over the icon would hide it.
                  showCheckmark: option.secondary == null,
                  label: option.title,
                  selected: option.value == value,
                  // A tap on the chosen option changes nothing.
                  onSelected: onChanged == null
                      ? null
                      : (_) {
                          if (option.value != value) onChanged(option.value);
                        },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A number with a minus and a plus button, and its [unit] after it: the
/// one way to pick a small count, never a typed field, so it holds no
/// invalid value. Minus stops at [min], plus at [max] when given.
class CountStepper extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int? max;
  final String? unit;

  const CountStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max,
    this.unit,
  });

  @override
  Widget build(BuildContext context) {
    final max = this.max;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        IconButton(
          tooltip: context.t.fewer,
          onPressed: value > min ? () => onChanged(value - 1) : null,
          icon: ActionIcon(Icon(Icons.remove), context.t.fewer),
        ),
        Text('$value', style: Theme.of(context).textTheme.titleMedium),
        IconButton(
          tooltip: context.t.more,
          onPressed: max == null || value < max
              ? () => onChanged(value + 1)
              : null,
          icon: ActionIcon(Icon(Icons.add), context.t.more),
        ),
        if (unit case final unit?) Text(unit),
      ],
    );
  }
}
