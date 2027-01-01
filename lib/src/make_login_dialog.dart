import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'l10n.dart';
import 'pictograms.dart';

/// What "Make a Login" was given for the Login's fields (obf-1287): its
/// first web address, its username and its password, each empty for
/// none.
typedef LoginPicks = ({String address, String username, String password});

/// Asks for the fields a Plain Note of the text [text] becomes a Login
/// with (obf-1287): its web address, its username and its password, each
/// an editable combo box offering every line of the Note ([loginLines])
/// and starting on what the Kind badge would fill it with
/// ([loginOfText]), else empty. A line picked puts in the value its label
/// fills ([loginLineValue]). Null when left by Cancel or Back.
Future<LoginPicks?> askLoginPicks(
  BuildContext context,
  String text, {
  bool markdown = false,
}) => showDialog<LoginPicks>(
  context: context,
  builder: (_) => _MakeLoginDialog(text: text, markdown: markdown),
);

class _MakeLoginDialog extends StatefulWidget {
  final String text;
  final bool markdown;

  const _MakeLoginDialog({required this.text, required this.markdown});

  @override
  State<_MakeLoginDialog> createState() => _MakeLoginDialogState();
}

class _MakeLoginDialogState extends State<_MakeLoginDialog> {
  late final _lines = loginLines(widget.text, markdown: widget.markdown);
  late final _made = loginOfText(widget.text, markdown: widget.markdown);
  late final _address = TextEditingController(
    text: _made.addresses.firstOrNull ?? '',
  );
  late final _username = TextEditingController(text: _made.username ?? '');
  late final _password = TextEditingController(text: _made.password ?? '');

  @override
  void dispose() {
    _address.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop((
    address: _address.text,
    username: _username.text,
    password: _password.text,
  ));

  /// The combo box of the field [field] named [label], its text in
  /// [controller]: every line offered, the one picked giving its value.
  Widget _box(
    String name,
    String label,
    String field,
    TextEditingController controller,
  ) => DropdownMenu<String>(
    key: ValueKey('make-login-$name'),
    controller: controller,
    expandedInsets: EdgeInsets.zero,
    // Every line stays offered, whatever the box holds.
    enableFilter: false,
    enableSearch: false,
    requestFocusOnTap: true,
    label: Text(label),
    inputDecorationTheme: Theme.of(context).inputDecorationTheme
        .copyWith(border: const OutlineInputBorder()),
    dropdownMenuEntries: [
      for (final line in _lines) DropdownMenuEntry(value: line, label: line),
    ],
    onSelected: (line) {
      if (line == null) return;
      final value = loginLineValue(line, field);
      controller.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AlertDialog(
      title: Text(t.makeLoginTitle),
      // As wide as the dialog lets it be: the boxes take its width.
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t.makeLoginText),
              const SizedBox(height: 16),
              _box(
                'address',
                t.makeLoginAddress,
                LoginKeys.addresses,
                _address,
              ),
              const SizedBox(height: 16),
              _box('username', t.loginUsername, LoginKeys.username, _username),
              const SizedBox(height: 16),
              _box('password', t.loginPassword, LoginKeys.password, _password),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: ActionWords(Icons.close, Text(t.cancel)),
        ),
        FilledButton(
          key: const ValueKey('make-login-create'),
          onPressed: _done,
          child: ActionWords(Icons.add, Text(t.create)),
        ),
      ],
    );
  }
}
