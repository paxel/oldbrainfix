import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'file_platform.dart';
import 'l10n.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'settings_search.dart';
import 'spotlight.dart';
import 'system_bars.dart';

/// Opens the Code languages page; returns once the user left it.
Future<void> openCodeLanguages(BuildContext context, Store store) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CodeLanguagesScreen(store: store),
      ),
    );

/// Code languages (obf-1037; out of the Settings, reached from the text
/// format badge's Language since obf-1285): the person's own grammars, a
/// setting of the person synced to all of their own Devices, each with
/// Remove, and "Add grammar…", which picks a file of any kind with the
/// system's picker, as a Sublime syntax definition has no media type. A
/// file the cores refuse is said in red under the button, with what is
/// wrong, and nothing is added.
class CodeLanguagesScreen extends StatefulWidget {
  final Store store;

  const CodeLanguagesScreen({super.key, required this.store});

  @override
  State<CodeLanguagesScreen> createState() => _CodeLanguagesScreenState();
}

class _CodeLanguagesScreenState extends State<CodeLanguagesScreen> {
  late List<Grammar> _added = widget.store.grammars.added;

  /// The file the last pick refused and why; null once one was added.
  ({String file, String reason})? _refused;

  var _picking = false;

  Future<void> _add() async {
    if (_picking) return;
    final files = FileScope.of(context);
    setState(() => _picking = true);
    var picked = const <DeviceFile>[];
    try {
      picked = await files.pickFiles();
    } finally {
      if (mounted) setState(() => _picking = false);
    }
    ({String file, String reason})? refused;
    var added = false;
    try {
      for (final file in picked) {
        try {
          widget.store.addGrammar(_grammarBytes(file.path));
          added = true;
        } on GrammarRefused catch (e) {
          refused ??= (file: _fileName(file), reason: e.reason);
        } on FileSystemException catch (e) {
          refused ??= (file: _fileName(file), reason: e.message);
        }
      }
    } finally {
      dropDeviceFiles(picked);
    }
    if (!mounted) return;
    setState(() {
      _added = widget.store.grammars.added;
      if (refused != null) {
        _refused = refused;
      } else if (added) {
        _refused = null;
      }
    });
  }

  void _remove(String scope) {
    widget.store.removeGrammar(scope);
    setState(() => _added = widget.store.grammars.added);
  }

  /// An added grammar: its name, the built-in one it replaces or else its
  /// scope, and Remove, which removes it at once.
  Widget _grammarRow(AppLocalizations t, Grammar grammar) {
    final detail = switch (Grammars.builtIn.byScope(grammar.scope)) {
      final builtIn? => t.grammarInPlaceOf(builtIn.name),
      null => grammar.scope,
    };
    return ListTile(
      key: ValueKey('grammar-${grammar.scope}'),
      leading: const Icon(Icons.code),
      title: Text(grammar.name),
      subtitle: Text(detail),
      visualDensity: actionTileDensity(context),
      trailing: TextButton(
        key: ValueKey('grammar-remove-${grammar.scope}'),
        onPressed: () => _remove(grammar.scope),
        child: ActionWords(Icons.delete_outline, Text(t.grammarRemove)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final refused = _refused;
    return Scaffold(
      appBar: pageBar(context, title: t.grammarsTitle),
      body: ListView(
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.symmetric(vertical: 8),
        ),
        children: [
          SettingsSection(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(t.grammarsHint),
              ),
              for (final grammar in _added) _grammarRow(t, grammar),
              if (FileScope.of(context).pickable) ...[
                Spotlight(
                  id: 'settings-grammar',
                  child: ListTile(
                    key: const ValueKey('grammarAdd'),
                    leading: const Icon(Icons.add),
                    title: Text(t.grammarAdd),
                    enabled: !_picking,
                    onTap: () => unawaited(_add()),
                  ),
                ),
                if (refused != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Text(
                      t.grammarRefused(refused.file, refused.reason),
                      key: const ValueKey('grammarRefused'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// A picked file's name as the picker gave it, else its copy's.
String _fileName(DeviceFile file) => file.name.isNotEmpty
    ? file.name
    : file.path.substring(file.path.lastIndexOf(Platform.pathSeparator) + 1);

/// The first [maxGrammarBytes] and one more of the file at [path]: enough
/// for the core to refuse a larger one, without reading a large one whole.
List<int> _grammarBytes(String path) {
  final file = File(path).openSync();
  try {
    return file.readSync(maxGrammarBytes + 1);
  } finally {
    file.closeSync();
  }
}
