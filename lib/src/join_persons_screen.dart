import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'announcements.dart';
import 'l10n.dart';
import 'look.dart';
import 'page_bar.dart';
import 'person_note_view.dart' show personBirthdayText;
import 'photo_views.dart';
import 'pictograms.dart';
import 'system_bars.dart';

/// Joins the Person [other] into the Person [keep] (obf-1281): at once
/// when no field differs, else after the Join page, where the user picks
/// Left, Right or Both for each field both hold differently. Offers Undo
/// afterwards. True once they are joined; false when the page was left
/// or they may not be joined, which it announces with the reason.
Future<bool> joinPersons(
  BuildContext context,
  Store store,
  String keep,
  String other,
) async {
  final join = PersonJoin(store);
  bool refused() {
    final why = join.refusal(keep, other);
    if (why == null) return false;
    AnnouncementsScope.of(context)?.announce(joinRefusalText(context.t, why));
    return true;
  }

  if (refused()) return false;
  final differences = join.differences(keep, other);
  var picks = const <String, JoinPick>{};
  if (differences.isNotEmpty) {
    final picked = await Navigator.of(context).push<Map<String, JoinPick>>(
      MaterialPageRoute(
        builder: (_) => JoinPersonsScreen(
          store: store,
          keep: keep,
          other: other,
          differences: differences,
        ),
      ),
    );
    if (picked == null || !context.mounted) return false;
    picks = picked;
  }
  // A sync while the page was open may have changed them.
  if (!context.mounted || refused()) return false;
  final done = join.join(keep, other, picks: picks);
  if (context.mounted) {
    AnnouncementsScope.of(context)
        ?.offerUndo(context.t.peopleJoined, () => join.undo(done));
  }
  return true;
}

/// Why two Persons may not be joined, as the phone and the desktop say it.
String joinRefusalText(AppLocalizations t, JoinRefusal why) => switch (why) {
  JoinRefusal.same => t.peopleJoinRefusedSame,
  JoinRefusal.mayNotChange => t.peopleJoinRefusedMayNotChange,
  JoinRefusal.sharedArea => t.peopleJoinRefusedSharedArea,
  JoinRefusal.hiddenFromAi => t.peopleJoinRefusedHiddenFromAi,
};

/// The Join page (obf-1281): under its bar the line naming the Person
/// kept and the one going to the trash, then for each field both hold
/// differently its label, both values side by side, the kept Person's on
/// the left, a picture as itself (obf-1319), and Left, Right and, for the
/// Name and the Description, Both; Left at first. Join at the end gives the picks back.
class JoinPersonsScreen extends StatefulWidget {
  final Store store;
  final String keep;
  final String other;
  final List<JoinDifference> differences;

  const JoinPersonsScreen({
    super.key,
    required this.store,
    required this.keep,
    required this.other,
    required this.differences,
  });

  @override
  State<JoinPersonsScreen> createState() => _JoinPersonsScreenState();
}

class _JoinPersonsScreenState extends State<JoinPersonsScreen> {
  final _picks = <String, JoinPick>{};

  String _name(String id) {
    final text = Notes(widget.store).byId(id)?.shownText ?? '';
    return NoteKinds.name(text);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    final weak = theme.colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: pageBar(context, title: t.peopleJoin),
      body: ListView(
        padding: clearOfSystemBars(context, const EdgeInsets.all(16)),
        children: [
          Text(
            t.peopleJoinKeeps(_name(widget.keep), _name(widget.other)),
            key: const ValueKey('join-keeps'),
          ),
          for (final d in widget.differences) ...[
            const SizedBox(height: 24),
            Text(_label(t, d.field), style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            // The pictures themselves, side by side (obf-1319).
            if (d.field == JoinFields.picture)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: NotePhoto(
                        key: const ValueKey('join-picture-left'),
                        hash: d.left,
                        size: 96,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: NotePhoto(
                        key: const ValueKey('join-picture-right'),
                        hash: d.right,
                        size: 96,
                      ),
                    ),
                  ),
                ],
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Text(_shown(context, d.field, d.left))),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      _shown(context, d.field, d.right),
                      style: TextStyle(color: weak),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 8),
            ChoiceChips<JoinPick>(
              key: ValueKey('join-${d.field}'),
              value: _picks[d.field] ?? JoinPick.left,
              options: [
                RadioOption(
                  key: ValueKey('join-${d.field}-left'),
                  value: JoinPick.left,
                  title: Text(t.peopleJoinLeft),
                ),
                RadioOption(
                  key: ValueKey('join-${d.field}-right'),
                  value: JoinPick.right,
                  title: Text(t.peopleJoinRight),
                ),
                if (d.offersBoth)
                  RadioOption(
                    key: ValueKey('join-${d.field}-both'),
                    value: JoinPick.both,
                    title: Text(t.peopleJoinBoth),
                  ),
              ],
              onChanged: (pick) => setState(() => _picks[d.field] = pick),
            ),
          ],
          const SizedBox(height: 32),
          FilledButton(
            key: const ValueKey('join-do'),
            onPressed: () => Navigator.of(context).pop(Map.of(_picks)),
            child: ActionWords(Icons.join_full_outlined, Text(t.peopleJoinDo)),
          ),
        ],
      ),
    );
  }

  /// [value] of [field] as the Person's page shows it: a birthday in
  /// words, any other as it is.
  String _shown(BuildContext context, String field, String value) {
    if (field != PersonKeys.birthday) return value;
    final birthday = Birthday.parse(value);
    if (birthday == null) return value;
    final locale = Localizations.localeOf(context).toString();
    return personBirthdayText(context.t, locale, birthday);
  }

  static String _label(AppLocalizations t, String field) => switch (field) {
    JoinFields.name => t.noteName,
    JoinFields.description => t.noteDescription,
    JoinFields.picture => t.personNotePicture,
    PersonKeys.prefix => t.personNotePrefix,
    PersonKeys.givenName => t.personNoteGivenName,
    PersonKeys.middleName => t.personNoteMiddleName,
    PersonKeys.familyName => t.personNoteFamilyName,
    PersonKeys.suffix => t.personNoteSuffix,
    PersonKeys.birthday => t.personNoteBirthday,
    PersonKeys.company => t.personNoteCompany,
    PersonKeys.role => t.personNoteRole,
    PersonKeys.website => t.personNoteWebsite,
    _ => field,
  };
}
