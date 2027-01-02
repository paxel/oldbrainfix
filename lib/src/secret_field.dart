import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'pictograms.dart';

/// A field that hides what is typed, with an eye at its end that shows
/// it and hides it again (obf-1398), as a Login's password has it. It
/// starts hidden every time it is built anew. The text field has the
/// key [name], its eye that name with "-show" after it.
class SecretField extends StatefulWidget {
  final TextEditingController controller;
  final String? name;
  final InputDecoration decoration;
  final bool enabled;
  final bool autofocus;
  final TextInputType? keyboardType;
  final int? maxLength;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  const SecretField({
    super.key,
    required this.controller,
    required this.decoration,
    this.name,
    this.enabled = true,
    this.autofocus = false,
    this.keyboardType,
    this.maxLength,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  State<SecretField> createState() => _SecretFieldState();
}

class _SecretFieldState extends State<SecretField> {
  var _shown = false;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final name = widget.name;
    return TextField(
      key: name == null ? null : ValueKey(name),
      controller: widget.controller,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      obscureText: !_shown,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: widget.keyboardType,
      maxLength: widget.maxLength,
      textInputAction: widget.textInputAction,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      decoration: widget.decoration.copyWith(
        suffixIcon: IconButton(
          key: name == null ? null : ValueKey('$name-show'),
          tooltip: _shown ? t.secretHide : t.secretShow,
          icon: ActionIcon(
            Icon(
              _shown
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
            _shown ? t.secretHide : t.secretShow,
          ),
          onPressed: () => setState(() => _shown = !_shown),
        ),
      ),
    );
  }
}
