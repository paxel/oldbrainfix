import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'pictograms.dart';

/// Asks once whether the passwords and one-time codes of the [count]
/// Logins an export holds go along (obf-1200, ADR 0064): Send to a
/// person, Share to an app, Copy text, Export as Pack… and Export as AXT
/// file…. "No", picked at the start, leaves them out and the Logins go
/// with their names, usernames and addresses; "Include them" puts them
/// in. An export without a Login asks nothing and goes without them
/// (false). Null when the dialog is left without an answer: the export
/// does not run.
Future<bool?> askLoginSecrets(BuildContext context, int count) async {
  if (count == 0) return false;
  final t = context.t;
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('login-secrets'),
      title: Text(t.loginSecretsTitle(count)),
      content: Text(t.loginSecretsText),
      actions: [
        TextButton(
          key: const ValueKey('login-secrets-include'),
          onPressed: () => Navigator.of(context).pop(true),
          child: ActionWords(Icons.check, Text(t.loginSecretsInclude)),
        ),
        FilledButton(
          key: const ValueKey('login-secrets-no'),
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(false),
          child: ActionWords(Icons.close, Text(t.loginSecretsNo)),
        ),
      ],
    ),
  );
}
